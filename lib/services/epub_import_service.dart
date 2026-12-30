import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/book.dart';
import 'epub_inspector.dart';
import 'reading_progress_service.dart';

/// Kullanıcıya gösterilecek import hataları.
class EpubImportException implements Exception {
  const EpubImportException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// EPUB seçimi, PDF kopyalama ve metadata.
class EpubImportService {
  EpubImportService({Uuid? uuid, ReadingProgressService? progress})
    : _uuid = uuid ?? const Uuid(),
      _progress = progress ?? ReadingProgressService();

  final Uuid _uuid;
  final ReadingProgressService _progress;

  static const allowedExtensions = ['epub', 'pdf'];

  /// Dosya seçtirir; iptalde boş liste döner.
  Future<List<PlatformFile>> pickFiles({bool multiple = true}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      allowMultiple: multiple,
      withData: false,
    );
    return result?.files ?? const [];
  }

  /// Seçicinin bıraktığı geçici kopyaları siler. Android ve iOS dışında
  /// seçilen yol dosyanın aslıdır; orada hiçbir şey silinmez.
  Future<void> clearPickedCopies() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } catch (_) {
      // Önbelleği sistem de temizler; kitap eklenmiş sayılır.
    }
  }

  /// Seçilen dosyayı kopyalar. Hive’a yazılmamış [Book] döner:
  /// PDF ise `converting`, EPUB ise metadata okunmuş hazır kitap.
  Future<Book> importPicked(PlatformFile picked, {Book? replacing}) async {
    final path = picked.path;
    if (path == null) {
      throw const EpubImportException(
        'Dosya yolu alınamadı. Lütfen başka bir konumdan tekrar deneyin.',
      );
    }
    if (isPdf(path)) {
      return stagePdfCopy(
        path,
        fallbackTitle: picked.name,
        existingId: replacing?.id,
        addedAt: replacing?.addedAt,
      );
    }
    return importFromPath(
      path,
      fallbackTitle: picked.name,
      existingId: replacing?.id,
    );
  }

  /// Test ve yeniden-ekleme için yol üzerinden EPUB import.
  Future<Book> importFromPath(
    String sourcePath, {
    String? fallbackTitle,
    String? existingId,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const EpubImportException('Seçilen dosya bulunamadı.');
    }

    final id = existingId ?? _uuid.v4();
    final docs = await getApplicationDocumentsDirectory();
    final epubsDir = Directory(p.join(docs.path, 'epubs'));
    await epubsDir.create(recursive: true);

    final destPath = p.join(epubsDir.path, '$id.epub');
    final dest = File(destPath);

    try {
      await source.copy(destPath);
    } on FileSystemException {
      throw const EpubImportException(
        'Dosya kopyalanamadı. Depolama alanını kontrol edin.',
      );
    }

    final fileName = fallbackTitle ?? p.basename(sourcePath);
    try {
      return await _bookFromEpubFile(
        id: id,
        epubPath: destPath,
        fallbackTitle: fileName,
        addedAt: DateTime.now(),
      );
    } catch (e) {
      await _safeDelete(dest);
      if (e is EpubImportException) rethrow;
      throw const EpubImportException(
        'Bu dosya geçerli bir EPUB değil veya bozulmuş.',
      );
    }
  }

  /// PDF’yi belge klasörüne kopyalar. Orijinal dosyaya dokunulmaz.
  /// Hive kaydı yazılmaz.
  Future<Book> stagePdfCopy(
    String sourcePath, {
    String? fallbackTitle,
    String? existingId,
    DateTime? addedAt,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const EpubImportException('Seçilen dosya bulunamadı.');
    }

    final id = existingId ?? _uuid.v4();
    final docs = await getApplicationDocumentsDirectory();
    final sourcesDir = Directory(p.join(docs.path, 'sources'));
    await sourcesDir.create(recursive: true);
    final destPath = p.join(sourcesDir.path, '$id.pdf');

    try {
      await source.copy(destPath);
    } on FileSystemException {
      await _safeDelete(File(destPath));
      throw const EpubImportException(
        'Dosya kopyalanamadı. Depolama alanını kontrol edin.',
      );
    }

    final fileName = fallbackTitle ?? p.basename(sourcePath);
    final title = p.basenameWithoutExtension(fileName).replaceAll('_', ' ');
    return Book(
      id: id,
      title: title.trim().isEmpty ? 'Bilinmeyen' : title.trim(),
      author: 'Bilinmeyen',
      filePath: '',
      addedAt: addedAt ?? DateTime.now(),
      conversionStatus: ConversionStatus.converting,
      localSourcePath: destPath,
    );
  }

  /// İndirilmiş EPUB’dan metadata okur. Geçersizse dosyayı siler.
  /// Dosya değiştiği için eski CFI bırakılır, yüzde korunur.
  Future<Book> describeCopiedEpub(Book book, String epubPath) async {
    try {
      final described = await _bookFromEpubFile(
        id: book.id,
        epubPath: epubPath,
        fallbackTitle: book.title,
        addedAt: book.addedAt,
        titleIsReliable: false,
      );
      return described.copyWith(
        lastOpenedAt: book.lastOpenedAt,
        progressPercent: book.progressPercent,
      );
    } catch (e) {
      await _safeDelete(File(epubPath));
      if (e is EpubImportException) rethrow;
      throw const EpubImportException(
        'Bu dosya geçerli bir EPUB değil veya bozulmuş.',
      );
    }
  }

  Future<void> discardStagedFile(String? path) => _safeDeletePath(path);

  /// Kitaplığa eklenmeyecek kopyayı (ör. yinelenen kitap) geri alır.
  Future<void> discardImport(Book book) async {
    await _progress.forgetFile(book.id);
    await _safeDeletePath(book.filePath);
    await _safeDeletePath(book.coverImagePath);
    await _safeDeletePath(book.localSourcePath);
  }

  static bool isPdf(String sourcePath) =>
      p.extension(sourcePath).toLowerCase() == '.pdf';

  Future<Book> _bookFromEpubFile({
    required String id,
    required String epubPath,
    required String fallbackTitle,
    required DateTime addedAt,
    bool titleIsReliable = true,
  }) async {
    final EpubInspection info;
    try {
      info = await EpubInspector.inspect(epubPath);
    } catch (_) {
      throw const EpubImportException(
        'Bu dosya geçerli bir EPUB değil veya bozulmuş.',
      );
    }

    String? coverPath;
    final cover = info.coverJpg;
    if (cover != null) {
      try {
        final docs = await getApplicationDocumentsDirectory();
        final coversDir = Directory(p.join(docs.path, 'covers'));
        await coversDir.create(recursive: true);
        coverPath = p.join(coversDir.path, '$id.jpg');
        await File(coverPath).writeAsBytes(cover, flush: true);
      } catch (_) {
        coverPath = null;
      }
    }

    await _progress.forgetFile(id);
    await _progress.saveSpine(id, info.spine);

    var title = _nonEmpty(info.title);
    var author = _nonEmpty(info.author);
    // Araçların boş alana yazdığı sözcükler ad sayılmaz.
    if (_isFiller(title)) title = null;
    if (_isFiller(author)) author = null;
    if (!titleIsReliable) {
      if (_isConverterTitle(title)) title = null;
      if (_isConverterTitle(author)) author = null;
    }
    return Book(
      id: id,
      title: title ?? _titleFromFileName(fallbackTitle),
      author: author ?? 'Bilinmeyen',
      filePath: epubPath,
      coverImagePath: coverPath,
      addedAt: addedAt,
      clothIndex: info.clothIndex,
      textLength: info.textLength,
      contentHash: info.contentHash,
    );
  }

  static String _titleFromFileName(String name) {
    final base = name.toLowerCase().endsWith('.epub')
        ? p.basenameWithoutExtension(name)
        : name;
    final title = base.replaceAll('_', ' ').trim();
    return title.isEmpty ? 'Bilinmeyen' : title;
  }

  static bool _isFiller(String? value) => const {
    'unknown',
    'anonymous',
    'untitled',
    'adsız kitap',
  }.contains(value?.toLowerCase());

  /// PDF'te başlık yoksa dönüştürücü ara dosyanın adını ("ocr") yazıyor.
  static bool _isConverterTitle(String? title) => const {
    'ocr',
    'input',
    'out',
    'unknown',
    'untitled',
    'bilinmeyen',
  }.contains(title?.toLowerCase());

  String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _safeDelete(File file) => _safeDeletePath(file.path);

  Future<void> _safeDeletePath(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
