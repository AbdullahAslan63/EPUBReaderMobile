import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/book.dart';
import 'epub_import_service.dart';
import 'library_service.dart';

class PdfConversionException implements Exception {
  const PdfConversionException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  /// Sunucu işi artık tanımıyor (süresi dolmuş ya da silinmiş).
  bool get jobIsGone => statusCode == 404;

  /// Bir süre sonra kendiliğinden geçebilecek sunucu yanıtları.
  bool get isTransient {
    final code = statusCode;
    return code != null &&
        (code == 408 || code == 425 || code == 429 || code >= 500);
  }

  @override
  String toString() => message;
}

/// Sunucudaki işin adımı ve sayfa sayacı. Kalıcı değildir.
class ConversionProgress {
  const ConversionProgress({
    required this.stage,
    this.page,
    this.total,
    this.offline = false,
  });

  /// `uploading`, `queued`, `ocr`, `converting` veya `downloading`.
  final String stage;
  final int? page;
  final int? total;

  /// Sunucuya şu an ulaşılamıyor; iş sürüyor olabilir.
  final bool offline;

  double? get fraction {
    final done = page;
    final all = total;
    if (done == null || all == null || all <= 0) return null;
    return (done / all).clamp(0.0, 1.0);
  }

  String get label {
    if (offline) return 'Bağlantı bekleniyor';
    final counter = page != null && total != null ? ', $page / $total' : '';
    return switch (stage) {
      'uploading' => 'Gönderiliyor',
      'queued' => 'Sırada',
      'ocr' => 'Metin okunuyor$counter',
      'converting' => 'Kitap diziliyor$counter',
      'downloading' => 'İndiriliyor',
      _ => 'Dönüştürülüyor',
    };
  }

  ConversionProgress asOffline() =>
      ConversionProgress(stage: stage, page: page, total: total, offline: true);
}

class ConversionSnapshot {
  const ConversionSnapshot({
    required this.status,
    this.error,
    this.page,
    this.total,
    this.reviewPages = 0,
  });

  final String status;
  final String? error;
  final int? page;
  final int? total;
  final int reviewPages;
}

/// Sunucu dönüştürme HTTP uçları.
class HttpConversionApi {
  HttpConversionApi({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 20),
    this.uploadTimeout = const Duration(minutes: 20),
    this.stallTimeout = const Duration(seconds: 45),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration requestTimeout;
  final Duration uploadTimeout;

  /// İndirme sırasında veri gelmeden beklenecek en uzun süre.
  final Duration stallTimeout;

  void close() => _client.close();

  Future<String> startJob({
    required Uri conversionsUri,
    String apiKey = '',
    required File pdf,
    String? title,
  }) async {
    final request = http.MultipartRequest('POST', conversionsUri);
    request.headers.addAll(_headers(apiKey));
    if (title != null && title.isNotEmpty) request.fields['title'] = title;
    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        pdf.path,
        filename: p.basename(pdf.path),
      ),
    );
    final streamed = await _client.send(request).timeout(uploadTimeout);
    final body = await streamed.stream.bytesToString().timeout(requestTimeout);
    if (streamed.statusCode != 202) {
      throw _failure(streamed.statusCode, body);
    }
    final decoded = _decodeMap(body);
    final id = decoded['id'];
    if (id is! String || id.isEmpty) {
      throw const PdfConversionException('Sunucu iş numarası döndürmedi.');
    }
    return id;
  }

  Future<ConversionSnapshot> fetchJob({
    required Uri conversionsUri,
    String apiKey = '',
    required String jobId,
  }) async {
    final response = await _client
        .get(_jobUri(conversionsUri, jobId), headers: _headers(apiKey))
        .timeout(requestTimeout);
    if (response.statusCode != 200) {
      throw _failure(response.statusCode, response.body);
    }
    final decoded = _decodeMap(response.body);
    final status = decoded['status'];
    if (status is! String || status.isEmpty) {
      throw const PdfConversionException('Sunucu iş durumu döndürmedi.');
    }
    final error = decoded['error'];
    final progress = decoded['progress'];
    final quality = decoded['quality'];
    return ConversionSnapshot(
      status: status,
      error: error is String && error.isNotEmpty ? error : null,
      page: progress is Map ? (progress['page'] as num?)?.toInt() : null,
      total: progress is Map ? (progress['total'] as num?)?.toInt() : null,
      reviewPages: quality is Map
          ? (quality['reviewPages'] as num?)?.toInt() ?? 0
          : 0,
    );
  }

  Future<void> downloadEpub({
    required Uri conversionsUri,
    String apiKey = '',
    required String jobId,
    required File dest,
  }) async {
    final request = http.Request('GET', _jobUri(conversionsUri, '$jobId/epub'));
    request.headers.addAll(_headers(apiKey));
    final streamed = await _client.send(request).timeout(requestTimeout);
    if (streamed.statusCode != 200) {
      final body = await streamed.stream.bytesToString();
      throw _failure(streamed.statusCode, body);
    }
    await dest.parent.create(recursive: true);
    // Yarım indirme asıl dosya adına hiç yazılmaz.
    final partial = File('${dest.path}.part');
    final sink = partial.openWrite();
    try {
      await sink.addStream(streamed.stream.timeout(stallTimeout));
      await sink.close();
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      await _deleteQuiet(partial);
      rethrow;
    }
    await _deleteQuiet(dest);
    await partial.rename(dest.path);
  }

  /// Sunucudaki işi durdurup dosyalarını sildirir.
  Future<void> deleteJob({
    required Uri conversionsUri,
    String apiKey = '',
    required String jobId,
  }) async {
    await _client
        .delete(_jobUri(conversionsUri, jobId), headers: _headers(apiKey))
        .timeout(requestTimeout);
  }

  Map<String, String> _headers(String apiKey) {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) return const {};
    return {'Authorization': 'Bearer $trimmed'};
  }

  Map<String, dynamic> _decodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {}
    throw const PdfConversionException('Sunucu yanıtı okunamadı.');
  }

  PdfConversionException _failure(int status, String body) {
    var message = 'Dönüştürme sunucusu hata verdi ($status).';
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is String) {
        message = _clip(decoded['error'] as String);
      }
    } catch (_) {}
    return PdfConversionException(message, statusCode: status);
  }
}

/// PDF kopyasını sunucuya yollar, EPUB’u indirir, kitabı hazır işaretler.
///
/// Geçici ağ hataları işi düşürmez: aynı iş numarası artan aralıkla yeniden
/// sorulur. Sunucu işi unuttuysa PDF bir kez kendiliğinden yeniden yüklenir.
class PdfConversionService {
  PdfConversionService({
    required LibraryService library,
    required EpubImportService epubImport,
    HttpConversionApi? api,
    this.pollInterval = const Duration(seconds: 2),
    this.maxPollInterval = const Duration(seconds: 15),
    this.maxOfflineAttempts = 40,
    this.maxUploadAttempts = 4,
  }) : _library = library,
       _epubImport = epubImport,
       _api = api ?? HttpConversionApi();

  final LibraryService _library;
  final EpubImportService _epubImport;
  final HttpConversionApi _api;
  final Duration pollInterval;
  final Duration maxPollInterval;

  /// Art arda bu kadar ulaşılamayınca (~10 dk) kullanıcıya bırakılır.
  final int maxOfflineAttempts;
  final int maxUploadAttempts;
  final Set<String> _inflight = {};
  final Set<String> _cancelled = {};

  static const _unreachable =
      'Sunucuya ulaşılamıyor. Bağlantı gelince dokunup sürdürün.';

  void cancel(String bookId) {
    _cancelled.add(bookId);
  }

  /// Silinen kitabın sunucudaki işini de durdurur; hata yutulur.
  Future<void> cancelRemote(
    Book book, {
    required String baseUrl,
    String apiKey = '',
  }) async {
    cancel(book.id);
    final jobId = book.conversionJobId;
    if (jobId == null || jobId.isEmpty || baseUrl.trim().isEmpty) return;
    try {
      await _api.deleteJob(
        conversionsUri: _conversionsUri(baseUrl),
        apiKey: apiKey.trim(),
        jobId: jobId,
      );
    } catch (_) {}
  }

  Future<void> convert(
    Book book, {
    required String baseUrl,
    String apiKey = '',
    void Function(Book book)? onUpdated,
    void Function(String message)? onMessage,
    void Function(ConversionProgress? progress)? onProgress,
  }) async {
    _cancelled.remove(book.id);
    if (!_inflight.add(book.id)) return;
    try {
      await _run(
        book,
        baseUrl: baseUrl,
        apiKey: apiKey.trim(),
        onUpdated: onUpdated,
        onMessage: onMessage,
        onProgress: (progress) => _notify(() => onProgress?.call(progress)),
      );
    } finally {
      _inflight.remove(book.id);
      _notify(() => onProgress?.call(null));
    }
  }

  Future<void> _run(
    Book book, {
    required String baseUrl,
    required String apiKey,
    required void Function(ConversionProgress progress) onProgress,
    void Function(Book book)? onUpdated,
    void Function(String message)? onMessage,
  }) async {
    Future<void> fail(String message, {bool forgetJob = false}) => _fail(
      book,
      message,
      forgetJob: forgetJob,
      onUpdated: onUpdated,
      onMessage: onMessage,
    );

    if (baseUrl.trim().isEmpty) {
      return fail('Dönüştürme sunucusu yapılandırılmamış.');
    }

    try {
      final conversionsUri = _conversionsUri(baseUrl);
      var current = await _library.getBook(book.id) ?? book;
      var reuploaded = false;

      while (_alive(current.id)) {
        var jobId = current.conversionJobId;
        if (jobId == null || jobId.isEmpty) {
          final sourcePath = current.localSourcePath;
          if (sourcePath == null || !await File(sourcePath).exists()) {
            return await fail(
              'PDF kopyası bulunamadı. Kitabı yeniden ekleyin.',
            );
          }
          onProgress(const ConversionProgress(stage: 'uploading'));
          jobId = await _upload(
            conversionsUri: conversionsUri,
            apiKey: apiKey,
            book: current,
            onProgress: onProgress,
          );
          if (jobId == null) return;
          current = current.copyWith(
            conversionStatus: ConversionStatus.converting,
            conversionJobId: jobId,
            conversionError: null,
          );
          if (!await _save(current, onUpdated: onUpdated)) {
            // Yükleme sürerken kitap silindi: sunucuda sahipsiz iş kalmasın.
            await cancelRemote(current, baseUrl: baseUrl, apiKey: apiKey);
            return;
          }
        }

        try {
          final snapshot = await _waitUntilReady(
            conversionsUri: conversionsUri,
            apiKey: apiKey,
            jobId: jobId,
            bookId: current.id,
            onProgress: onProgress,
          );
          if (snapshot == null) return;
          if (snapshot.status == 'failed') {
            return await fail(
              snapshot.error ?? 'Dönüştürme başarısız.',
              forgetJob: true,
            );
          }
          return await _finish(
            current,
            jobId: jobId,
            reviewPages: snapshot.reviewPages,
            conversionsUri: conversionsUri,
            apiKey: apiKey,
            onProgress: onProgress,
            onUpdated: onUpdated,
            onMessage: onMessage,
          );
        } on PdfConversionException catch (e) {
          if (!e.jobIsGone || reuploaded) rethrow;
          reuploaded = true;
          current = current.copyWith(conversionJobId: null);
          if (!await _save(current, onUpdated: onUpdated)) return;
        }
      }
    } on PdfConversionException catch (e) {
      await fail(e.message, forgetJob: e.jobIsGone);
    } on EpubImportException catch (e) {
      await fail(e.message, forgetJob: true);
    } on FileSystemException {
      await fail('Dosya yazılamadı. Depolama alanını kontrol edin.');
    } catch (_) {
      await fail(_unreachable);
    }
  }

  Future<String?> _upload({
    required Uri conversionsUri,
    required String apiKey,
    required Book book,
    required void Function(ConversionProgress progress) onProgress,
  }) async {
    for (var attempt = 1; _alive(book.id); attempt++) {
      try {
        return await _api.startJob(
          conversionsUri: conversionsUri,
          apiKey: apiKey,
          pdf: File(book.localSourcePath!),
          title: book.title,
        );
      } catch (e) {
        if (!_isTransient(e) || attempt >= maxUploadAttempts) rethrow;
        onProgress(const ConversionProgress(stage: 'uploading', offline: true));
        await _pause(attempt);
      }
    }
    return null;
  }

  /// İş bitene (`ready` / `failed`) kadar sorar. İptalde `null`.
  Future<ConversionSnapshot?> _waitUntilReady({
    required Uri conversionsUri,
    required String apiKey,
    required String jobId,
    required String bookId,
    required void Function(ConversionProgress progress) onProgress,
  }) async {
    var last = const ConversionProgress(stage: 'queued');
    var offline = 0;
    var unchanged = 0;
    while (_alive(bookId)) {
      try {
        final snapshot = await _api.fetchJob(
          conversionsUri: conversionsUri,
          apiKey: apiKey,
          jobId: jobId,
        );
        if (snapshot.status == 'ready' || snapshot.status == 'failed') {
          return _alive(bookId) ? snapshot : null;
        }
        final next = ConversionProgress(
          stage: snapshot.status,
          page: snapshot.page,
          total: snapshot.total,
        );
        final moved = next.stage != last.stage || next.page != last.page;
        unchanged = moved ? 0 : unchanged + 1;
        offline = 0;
        last = next;
        onProgress(next);
        await _pause(unchanged);
      } catch (e) {
        if (!_isTransient(e)) rethrow;
        offline += 1;
        if (offline >= maxOfflineAttempts) rethrow;
        onProgress(last.asOffline());
        await _pause(offline);
      }
    }
    return null;
  }

  Future<void> _finish(
    Book current, {
    required String jobId,
    required int reviewPages,
    required Uri conversionsUri,
    required String apiKey,
    required void Function(ConversionProgress progress) onProgress,
    void Function(Book book)? onUpdated,
    void Function(String message)? onMessage,
  }) async {
    onProgress(const ConversionProgress(stage: 'downloading'));
    final docs = await getApplicationDocumentsDirectory();
    final dest = File(p.join(docs.path, 'epubs', '${current.id}.epub'));
    for (var attempt = 1; ; attempt++) {
      try {
        await _api.downloadEpub(
          conversionsUri: conversionsUri,
          apiKey: apiKey,
          jobId: jobId,
          dest: dest,
        );
        break;
      } catch (e) {
        if (!_isTransient(e) || attempt >= maxUploadAttempts) rethrow;
        await _pause(attempt);
        if (!_alive(current.id)) return;
      }
    }

    final latest = await _library.getBook(current.id);
    if (latest == null || !_alive(current.id)) {
      await _deleteQuiet(dest);
      return;
    }

    final described = await _epubImport.describeCopiedEpub(latest, dest.path);
    final ready = described.copyWith(
      conversionStatus: ConversionStatus.ready,
      conversionJobId: null,
      localSourcePath: null,
      conversionError: null,
      reviewPages: reviewPages,
      // Sunucu, gönderilen adı geri verir. Dönüşüm sürerken kitaplıkta
      // değiştirilen ad ve yazar bununla ezilmez.
      title: latest.title,
      author: latest.author == 'Bilinmeyen' ? null : latest.author,
    );
    if (!await _save(ready, onUpdated: onUpdated)) {
      await _deleteQuiet(dest);
      final cover = ready.coverImagePath;
      if (cover != null) await _deleteQuiet(File(cover));
      return;
    }
    await _epubImport.discardStagedFile(latest.localSourcePath);
    _notify(() => onMessage?.call('“${ready.title}” EPUB olarak hazır.'));
    // Kitap artık cihazda; sunucudaki kopya bekletilmez.
    try {
      await _api.deleteJob(
        conversionsUri: conversionsUri,
        apiKey: apiKey,
        jobId: jobId,
      );
    } catch (_) {}
  }

  Future<void> _pause(int step) {
    final factor = math.pow(1.5, math.min(step, 10)).toDouble();
    final wait = pollInterval * factor;
    return Future<void>.delayed(
      wait > maxPollInterval ? maxPollInterval : wait,
    );
  }

  static bool _isTransient(Object error) =>
      error is TimeoutException ||
      error is SocketException ||
      error is HttpException ||
      error is http.ClientException ||
      error is HandshakeException ||
      (error is PdfConversionException && error.isTransient);

  bool _alive(String id) => !_cancelled.contains(id);

  Future<bool> _save(Book book, {void Function(Book book)? onUpdated}) async {
    if (!_alive(book.id)) return false;
    final existing = await _library.getBook(book.id);
    if (existing == null || !_alive(book.id)) return false;
    await _library.updateBook(book);
    if (!_alive(book.id)) {
      await _library.deleteBook(book.id);
      return false;
    }
    _notify(() => onUpdated?.call(book));
    return true;
  }

  Future<void> _fail(
    Book book,
    String message, {
    bool forgetJob = false,
    void Function(Book book)? onUpdated,
    void Function(String message)? onMessage,
  }) async {
    final clipped = _clip(message);
    final existing = await _library.getBook(book.id);
    if (existing == null || !_alive(book.id)) return;
    final docs = await getApplicationDocumentsDirectory();
    await _deleteQuiet(File(p.join(docs.path, 'epubs', '${book.id}.epub')));
    final failed = existing.copyWith(
      filePath: '',
      conversionStatus: ConversionStatus.failed,
      conversionError: clipped,
      conversionJobId: forgetJob ? null : existing.conversionJobId,
    );
    if (!await _save(failed, onUpdated: onUpdated)) return;
    _notify(() => onMessage?.call(clipped));
  }

  void _notify(void Function() callback) {
    try {
      callback();
    } catch (_) {}
  }

  Uri _conversionsUri(String base) {
    var trimmed = base.trim();
    if (!trimmed.contains('://')) trimmed = 'http://$trimmed';
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      throw const PdfConversionException('Dönüştürme adresi geçersiz.');
    }
    var path = uri.path;
    if (path.endsWith('/')) path = path.substring(0, path.length - 1);
    if (!path.endsWith('/v1/conversions')) {
      path = '${path.isEmpty ? '' : path}/v1/conversions';
    }
    if (!path.startsWith('/')) path = '/$path';
    return uri.replace(path: path);
  }
}

Uri _jobUri(Uri conversions, String suffix) {
  final basePath = conversions.path.endsWith('/')
      ? conversions.path
      : '${conversions.path}/';
  return conversions.replace(path: basePath).resolve(suffix);
}

String _clip(String message) {
  final trimmed = message.trim();
  if (trimmed.length <= 240) return trimmed;
  return '${trimmed.substring(0, 237)}...';
}

Future<void> _deleteQuiet(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {}
}
