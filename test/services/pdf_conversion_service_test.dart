import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/services/epub_import_service.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:epub_kutuphanesi/services/library_service.dart';
import 'package:epub_kutuphanesi/services/pdf_conversion_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getLibraryPath() async => root;
}

enum _ServerMode { success, failed, badEpub, unauthorized }

class _FakeConverter {
  _FakeConverter(this.epubBytes);

  final List<int> epubBytes;
  var mode = _ServerMode.success;
  var posts = 0;
  var polls = 0;
  var deletes = 0;

  /// Bu kadar durum sorusu 503 ile yanıtlanır.
  var outages = 0;

  /// Sunucunun unuttuğu iş numaraları.
  final gone = <String>{};
  HttpServer? _server;

  Future<String> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen((request) async {
      if (request.method == 'POST') {
        await request.drain<void>();
      }
      final auth = request.headers.value('authorization');
      final path = request.uri.path;
      final authOk = auth == null || auth == 'Bearer test-key';
      if (mode == _ServerMode.unauthorized || !authOk) {
        request.response.statusCode = 401;
        request.response.write(jsonEncode({'error': 'Yetkisiz.'}));
        await request.response.close();
        return;
      }
      if (request.method == 'POST' && path == '/v1/conversions') {
        posts += 1;
        request.response.statusCode = 202;
        request.response.write(jsonEncode({'id': 'job-1', 'status': 'queued'}));
        await request.response.close();
        return;
      }
      if (request.method == 'DELETE') {
        deletes += 1;
        request.response.statusCode = 204;
        await request.response.close();
        return;
      }
      if (gone.any(path.contains)) {
        request.response.statusCode = 404;
        request.response.write(jsonEncode({'error': 'İş bulunamadı.'}));
        await request.response.close();
        return;
      }
      if (outages > 0) {
        outages -= 1;
        request.response.statusCode = 503;
        await request.response.close();
        return;
      }
      if (request.method == 'GET' && path == '/v1/conversions/job-1/epub') {
        request.response.statusCode = 200;
        request.response.add(
          mode == _ServerMode.badEpub ? [1, 2, 3, 4] : epubBytes,
        );
        await request.response.close();
        return;
      }
      if (request.method == 'GET' && path == '/v1/conversions/job-1') {
        polls += 1;
        final status = switch (mode) {
          _ServerMode.failed => 'failed',
          _ => polls < 2 ? 'ocr' : 'ready',
        };
        request.response.write(
          jsonEncode({
            'id': 'job-1',
            'status': status,
            'error': status == 'failed' ? 'OCR başarısız.' : null,
            'progress': {'stage': status, 'page': polls, 'total': 4},
            'quality': {'reviewPages': 3},
          }),
        );
        await request.response.close();
        return;
      }
      request.response.statusCode = 404;
      request.response.write(jsonEncode({'error': 'Yol yok: $path'}));
      await request.response.close();
    });
    return 'http://${server.address.host}:${server.port}';
  }

  Future<void> close() async {
    await _server?.close(force: true);
  }
}

void main() {
  late Directory tempDir;
  late List<int> epubBytes;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pdf_conv_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    Hive.init(tempDir.path);
    await HiveBoxes.openAll();
    final fixture = File('test/fixtures/minimal.epub');
    expect(await fixture.exists(), isTrue);
    epubBytes = await fixture.readAsBytes();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Book stagedPdf() {
    final pdf = File('${tempDir.path}/kaynak.pdf')..writeAsStringSync('%PDF');
    return Book(
      id: 'pdf-1',
      title: 'kaynak',
      author: 'Bilinmeyen',
      filePath: '',
      addedAt: DateTime.utc(2024, 3, 1),
      conversionStatus: ConversionStatus.converting,
      localSourcePath: pdf.path,
    );
  }

  test('yükler, durumu sorar ve EPUB indirince kitabı hazırlar', () async {
    final converter = _FakeConverter(epubBytes);
    final base = await converter.start();
    final apiOwned = HttpConversionApi();
    final conversion = PdfConversionService(
      library: LibraryService(),
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    addTearDown(apiOwned.close);
    addTearDown(converter.close);

    final library = LibraryService();
    final book = stagedPdf();
    await library.addBook(book);
    final notices = <String>[];

    await conversion.convert(
      book,
      baseUrl: base,
      apiKey: 'test-key',
      onMessage: notices.add,
    );

    final saved = await library.getBook(book.id);
    expect(saved, isNotNull);
    expect(saved!.conversionStatus, ConversionStatus.ready);
    // Ad kitaplıktan gelir; sunucu gönderileni geri verir. Yazar EPUB'dan.
    expect(saved.title, 'kaynak');
    expect(saved.author, 'Test Yazar');
    expect(saved.conversionJobId, isNull);
    expect(saved.localSourcePath, isNull);
    expect(File(book.localSourcePath!).existsSync(), isFalse);
    expect(File(saved.filePath).existsSync(), isTrue);
    expect(converter.posts, 1);
    expect(converter.polls, greaterThanOrEqualTo(2));
    expect(notices.single, contains('EPUB olarak hazır'));
  });

  test('dönüşüm sürerken değiştirilen ad ve yazar korunur', () async {
    final converter = _FakeConverter(epubBytes);
    final base = await converter.start();
    final apiOwned = HttpConversionApi();
    final library = LibraryService();
    final conversion = PdfConversionService(
      library: library,
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    addTearDown(apiOwned.close);
    addTearDown(converter.close);

    final book = stagedPdf();
    await library.addBook(book);
    var renamed = false;
    await conversion.convert(
      book,
      baseUrl: base,
      apiKey: 'test-key',
      onUpdated: (current) {
        if (renamed || current.conversionJobId == null) return;
        renamed = true;
        unawaited(
          library.updateBook(
            current.copyWith(title: 'Yeni Ad', author: 'Yeni Yazar'),
          ),
        );
      },
    );

    final saved = await library.getBook(book.id);
    expect(renamed, isTrue);
    expect(saved!.isReady, isTrue);
    expect(saved.title, 'Yeni Ad');
    expect(saved.author, 'Yeni Yazar');
  });

  test('sunucu hatasında PDF durur, yarım EPUB kalmaz', () async {
    final converter = _FakeConverter(epubBytes)..mode = _ServerMode.failed;
    final base = await converter.start();
    final apiOwned = HttpConversionApi();
    final conversion = PdfConversionService(
      library: LibraryService(),
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    addTearDown(apiOwned.close);
    addTearDown(converter.close);

    final library = LibraryService();
    final book = stagedPdf();
    await library.addBook(book);

    await conversion.convert(book, baseUrl: base, apiKey: 'test-key');

    final saved = await library.getBook(book.id);
    expect(saved!.conversionStatus, ConversionStatus.failed);
    expect(saved.conversionError, 'OCR başarısız.');
    expect(File(book.localSourcePath!).existsSync(), isTrue);
    expect(File('${tempDir.path}/epubs/${book.id}.epub').existsSync(), isFalse);
  });

  test('bozuk indirme kitabı başarısız bırakır ve EPUB’u siler', () async {
    final converter = _FakeConverter(epubBytes)..mode = _ServerMode.badEpub;
    final base = await converter.start();
    final apiOwned = HttpConversionApi();
    final conversion = PdfConversionService(
      library: LibraryService(),
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    addTearDown(apiOwned.close);
    addTearDown(converter.close);

    final library = LibraryService();
    final book = stagedPdf();
    await library.addBook(book);

    await conversion.convert(book, baseUrl: base, apiKey: 'test-key');

    final saved = await library.getBook(book.id);
    expect(saved!.conversionStatus, ConversionStatus.failed);
    expect(saved.conversionError, contains('EPUB'));
    expect(File(book.localSourcePath!).existsSync(), isTrue);
    expect(File('${tempDir.path}/epubs/${book.id}.epub').existsSync(), isFalse);
  });

  test('yetkisiz yanıt Türkçe hata olarak kaydolur', () async {
    final converter = _FakeConverter(epubBytes)
      ..mode = _ServerMode.unauthorized;
    final base = await converter.start();
    final apiOwned = HttpConversionApi();
    final conversion = PdfConversionService(
      library: LibraryService(),
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    addTearDown(apiOwned.close);
    addTearDown(converter.close);

    final library = LibraryService();
    final book = stagedPdf();
    await library.addBook(book);

    await conversion.convert(book, baseUrl: base, apiKey: 'yanlis');

    final saved = await library.getBook(book.id);
    expect(saved!.conversionStatus, ConversionStatus.failed);
    expect(saved.conversionError, 'Yetkisiz.');
    expect(File(book.localSourcePath!).existsSync(), isTrue);
  });

  test('adres yokken ağ çağrısı yapmadan failed olur', () async {
    final apiOwned = HttpConversionApi();
    addTearDown(apiOwned.close);
    final conversion = PdfConversionService(
      library: LibraryService(),
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    final library = LibraryService();
    final book = stagedPdf();
    await library.addBook(book);

    await conversion.convert(book, baseUrl: '', apiKey: '');

    final saved = await library.getBook(book.id);
    expect(saved!.conversionStatus, ConversionStatus.failed);
    expect(saved.conversionError, contains('yapılandırılmamış'));
    expect(File(book.localSourcePath!).existsSync(), isTrue);
  });

  test('anahtarsız istek başarıyla EPUB indirir', () async {
    final converter = _FakeConverter(epubBytes);
    final base = await converter.start();
    final apiOwned = HttpConversionApi();
    final conversion = PdfConversionService(
      library: LibraryService(),
      epubImport: EpubImportService(),
      api: apiOwned,
      pollInterval: const Duration(milliseconds: 10),
    );
    addTearDown(apiOwned.close);
    addTearDown(converter.close);

    final library = LibraryService();
    final book = stagedPdf();
    await library.addBook(book);

    await conversion.convert(book, baseUrl: base);

    final saved = await library.getBook(book.id);
    expect(saved!.isReady, isTrue);
    expect(converter.posts, 1);
  });

  test(
    'mevcut iş numarasıyla yeniden yüklemeden indirmeye devam eder',
    () async {
      final converter = _FakeConverter(epubBytes);
      final base = await converter.start();
      final apiOwned = HttpConversionApi();
      final conversion = PdfConversionService(
        library: LibraryService(),
        epubImport: EpubImportService(),
        api: apiOwned,
        pollInterval: const Duration(milliseconds: 10),
      );
      addTearDown(apiOwned.close);
      addTearDown(converter.close);

      final library = LibraryService();
      final book = stagedPdf().copyWith(conversionJobId: 'job-1');
      await library.addBook(book);

      await conversion.convert(book, baseUrl: base, apiKey: 'test-key');

      final saved = await library.getBook(book.id);
      expect(saved!.isReady, isTrue);
      expect(converter.posts, 0);
    },
  );

  Future<(Book?, _FakeConverter, List<ConversionProgress>)> run(
    void Function(_FakeConverter converter) prepare, {
    String? jobId,
    int maxOfflineAttempts = 40,
  }) async {
    final converter = _FakeConverter(epubBytes);
    prepare(converter);
    final base = await converter.start();
    final api = HttpConversionApi();
    addTearDown(api.close);
    addTearDown(converter.close);
    final library = LibraryService();
    final book = stagedPdf().copyWith(conversionJobId: jobId);
    await library.addBook(book);
    final seen = <ConversionProgress>[];
    await PdfConversionService(
      library: library,
      epubImport: EpubImportService(),
      api: api,
      pollInterval: const Duration(milliseconds: 5),
      maxPollInterval: const Duration(milliseconds: 10),
      maxOfflineAttempts: maxOfflineAttempts,
    ).convert(
      book,
      baseUrl: base,
      onProgress: (progress) {
        if (progress != null) seen.add(progress);
      },
    );
    return (await library.getBook(book.id), converter, seen);
  }

  test('geçici sunucu hatası işi düşürmez, PDF yeniden yüklenmez', () async {
    final (saved, converter, seen) = await run((c) => c.outages = 3);
    expect(saved!.isReady, isTrue);
    expect(converter.posts, 1);
    expect(seen.any((step) => step.offline), isTrue);
  });

  test('bağlantı hiç dönmezse iş numarası saklı kalır', () async {
    final (saved, _, _) = await run(
      (c) => c.outages = 1000,
      maxOfflineAttempts: 3,
    );
    expect(saved!.isFailed, isTrue);
    expect(saved.conversionJobId, 'job-1');
    expect(File(saved.localSourcePath!).existsSync(), isTrue);
  });

  test('sunucu işi unuttuysa PDF bir kez yeniden yüklenir', () async {
    final (saved, converter, _) = await run(
      (c) => c.gone.add('eski-is'),
      jobId: 'eski-is',
    );
    expect(saved!.isReady, isTrue);
    expect(converter.posts, 1);
  });

  test('sayfa ilerlemesi ve kalite notu kitaba ulaşır', () async {
    final (saved, converter, seen) = await run((_) {});
    expect(seen.map((step) => step.label), contains('Metin okunuyor, 1 / 4'));
    expect(saved!.reviewPages, 3);
    expect(converter.deletes, 1);
  });
}
