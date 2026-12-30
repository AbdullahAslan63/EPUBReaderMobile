import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/converter_config.dart';
import '../models/app_settings.dart';
import '../models/book.dart';
import '../services/epub_import_service.dart';
import '../services/library_service.dart';
import '../services/opened_files_service.dart';
import '../services/pdf_conversion_service.dart';
import '../utils/turkish_text.dart';
import 'bookmarks_provider.dart';
import 'navigation_provider.dart';
import 'services_provider.dart';
import 'settings_provider.dart';

final booksProvider = AsyncNotifierProvider<BooksNotifier, List<Book>>(
  BooksNotifier.new,
);

/// Arka plan dönüşümünden gelen kısa kullanıcı mesajı.
final conversionNoticeProvider = StateProvider<String?>((ref) => null);

/// Süren dönüşümlerin anlık adımı; kitap kimliğine göre.
final conversionProgressProvider =
    StateProvider<Map<String, ConversionProgress>>((ref) => const {});

/// Çoklu eklemenin sonucu.
class ImportSummary {
  const ImportSummary({
    this.added = const [],
    this.duplicates = const [],
    this.errors = const [],
  });

  final List<Book> added;
  final List<Book> duplicates;
  final List<({String file, String message})> errors;

  bool get cancelled => added.isEmpty && duplicates.isEmpty && errors.isEmpty;

  String get message {
    final parts = <String>[
      if (added.length == 1)
        added.single.isConverting
            ? '“${added.single.title}” dönüştürülüyor'
            : '“${added.single.title}” eklendi'
      else if (added.length > 1)
        '${added.length} kitap eklendi',
      if (duplicates.length == 1)
        '“${duplicates.single.title}” zaten kitaplıkta'
      else if (duplicates.length > 1)
        '${duplicates.length} kitap zaten kitaplıkta',
      if (errors.length == 1)
        // Tek dosya seçildiyse hangisi olduğu bellidir.
        added.isEmpty && duplicates.isEmpty
            ? errors.single.message
            : '“${errors.single.file}” eklenemedi: ${errors.single.message}'
      else if (errors.length > 1)
        '${errors.length} dosya eklenemedi: '
            '${errors.take(3).map((error) => error.file).join(', ')}'
            '${errors.length > 3 ? '…' : ''}',
    ];
    return parts.join('. ');
  }
}

class BooksNotifier extends AsyncNotifier<List<Book>> {
  @override
  Future<List<Book>> build() async {
    final library = ref.read(libraryServiceProvider);
    await library.finishPendingPurges();
    final books = await library.getBooks();
    final pending = books.where((book) => book.isConverting).toList();
    if (pending.isNotEmpty) {
      Future<void>.delayed(Duration.zero, () {
        for (final book in pending) {
          unawaited(_convert(book));
        }
      });
    }
    return books;
  }

  /// Listeyi yeniden okur; eski liste ekranda kalır.
  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(libraryServiceProvider).getBooks(),
    );
  }

  Future<ImportSummary> importBooks() async {
    final service = ref.read(epubImportServiceProvider);
    final added = <Book>[];
    final duplicates = <Book>[];
    final errors = <({String file, String message})>[];
    for (final file in await service.pickFiles()) {
      try {
        final result = await _addFile(file);
        (result.isNew ? added : duplicates).add(result.book);
      } on EpubImportException catch (e) {
        errors.add((file: file.name, message: e.message));
      }
    }
    await service.clearPickedCopies();
    return ImportSummary(added: added, duplicates: duplicates, errors: errors);
  }

  /// Başka uygulamadan açılan EPUB'u kitaplığa alır. Kitap zaten varsa
  /// kayıtlı olanı, ilerlemesi ve işaretleriyle verir.
  Future<Book> addOpenedFile(OpenedFile file) async {
    final path = file.path;
    if (path == null) {
      throw const EpubImportException(
        'Dosya alınamadı. Depolama alanını kontrol edip yeniden deneyin.',
      );
    }
    // Uygulama bu dosyayla açıldıysa kitaplık henüz yükleniyor olabilir.
    await future;
    final result = await _addFile(
      PlatformFile(name: file.name, path: path, size: 0),
    );
    return result.book;
  }

  Future<({Book book, bool isNew})> _addFile(PlatformFile file) async {
    final service = ref.read(epubImportServiceProvider);
    final library = ref.read(libraryServiceProvider);
    final book = await service.importPicked(file);
    final hash = book.contentHash;
    final twin = hash == null ? null : await library.findByHash(hash);
    if (twin != null) {
      await service.discardImport(book);
      if (await File(twin.filePath).exists()) return (book: twin, isNew: false);
      // Kaydı duran ama dosyası silinmiş kitap yerine konur.
      return (book: await _replaceFile(twin, file), isNew: true);
    }
    await library.addBook(book);
    upsert(book);
    if (book.isConverting) unawaited(_convert(book));
    return (book: book, isNew: true);
  }

  /// Dönüşümü arka planda sürdürür; hemen döner.
  Future<void> retryConversion(Book book) async {
    final next = book.copyWith(
      conversionStatus: ConversionStatus.converting,
      conversionError: null,
      filePath: '',
    );
    await ref.read(libraryServiceProvider).updateBook(next);
    upsert(next);
    unawaited(_convert(next));
  }

  /// Kitabı kitaplıktan kaldırır; dosyalar [finishRemoval] ile silinir.
  Future<RemovedBook?> removeBook(Book book) async {
    final conversion = ref.read(pdfConversionServiceProvider);
    conversion.cancel(book.id);
    final removed = await ref
        .read(libraryServiceProvider)
        .removeRecords(book.id);
    await refresh();
    ref.invalidate(bookmarksProvider);
    return removed;
  }

  Future<void> undoRemoval(RemovedBook removed) async {
    await ref.read(libraryServiceProvider).restore(removed);
    await refresh();
    ref.invalidate(bookmarksProvider);
    if (removed.book.isConverting) unawaited(_convert(removed.book));
  }

  Future<void> finishRemoval(RemovedBook removed) async {
    unawaited(
      ref
          .read(pdfConversionServiceProvider)
          .cancelRemote(removed.book, baseUrl: ConverterConfig.baseUrl),
    );
    await ref.read(libraryServiceProvider).purgeFiles(removed);
  }

  Future<void> rename(
    Book book, {
    required String title,
    required String author,
  }) async {
    final library = ref.read(libraryServiceProvider);
    final latest = await library.getBook(book.id);
    if (latest == null) return;
    final next = latest.copyWith(
      title: title.trim().isEmpty ? latest.title : title.trim(),
      author: author.trim().isEmpty ? 'Bilinmeyen' : author.trim(),
    );
    await library.updateBook(next);
    upsert(next);
  }

  /// Eksik dosyayı aynı kitap kaydı altında yeniden ekler. İptalde `null`.
  Future<Book?> reimportMissingFile(Book book) async {
    final service = ref.read(epubImportServiceProvider);
    final files = await service.pickFiles(multiple: false);
    if (files.isEmpty) return null;
    try {
      return await _replaceFile(book, files.single);
    } finally {
      await service.clearPickedCopies();
    }
  }

  Future<Book> _replaceFile(Book book, PlatformFile file) async {
    final service = ref.read(epubImportServiceProvider);
    final imported = await service.importPicked(file, replacing: book);
    // Yeni dosyanın CFI'leri farklı olabilir: konum yüzdeyle bulunur.
    final restored = imported.copyWith(
      title: book.title,
      author: book.author,
      addedAt: book.addedAt,
      lastOpenedAt: book.lastOpenedAt,
      progressPercent: book.progressPercent,
    );
    if (!restored.isConverting) {
      await service.discardStagedFile(book.localSourcePath);
    }
    await ref.read(libraryServiceProvider).updateBook(restored);
    upsert(restored);
    if (restored.isConverting) unawaited(_convert(restored));
    return restored;
  }

  Future<void> _convert(Book book) async {
    await ref
        .read(pdfConversionServiceProvider)
        .convert(
          book,
          baseUrl: ConverterConfig.baseUrl,
          onUpdated: upsert,
          onMessage: (message) {
            ref.read(conversionNoticeProvider.notifier).state = message;
          },
          onProgress: (progress) {
            final notifier = ref.read(conversionProgressProvider.notifier);
            final next = {...notifier.state};
            if (progress == null) {
              next.remove(book.id);
            } else {
              next[book.id] = progress;
            }
            notifier.state = next;
          },
        );
  }

  void upsert(Book book) {
    final current = state.valueOrNull ?? const <Book>[];
    state = AsyncData(
      [
        for (final item in current)
          if (item.id != book.id) item,
        book,
      ]..sort((a, b) => b.addedAt.compareTo(a.addedAt)),
    );
  }
}

/// Arama ve sıralama uygulanmış kitaplık.
final visibleBooksProvider = Provider<List<Book>>((ref) {
  final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
  final query = turkishSearchKey(ref.watch(librarySearchQueryProvider));
  final sort = ref.watch(
    appSettingsProvider.select(
      (value) => value.valueOrNull?.librarySort ?? LibrarySort.recent,
    ),
  );
  return arrangeBooks(books, query: query, sort: sort);
});

List<Book> arrangeBooks(
  List<Book> books, {
  required String query,
  required LibrarySort sort,
}) {
  final key = turkishSearchKey(query);
  final result = [
    for (final book in books)
      if (key.isEmpty ||
          turkishSearchKey(book.title).contains(key) ||
          turkishSearchKey(book.author).contains(key))
        book,
  ];
  switch (sort) {
    case LibrarySort.added:
      result.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    case LibrarySort.title:
      result.sort((a, b) => turkishCompare(a.title, b.title));
    case LibrarySort.recent:
      result.sort(
        (a, b) => (b.lastOpenedAt ?? b.addedAt).compareTo(
          a.lastOpenedAt ?? a.addedAt,
        ),
      );
  }
  return result;
}

/// En son okunan kitap: rafta kapağı öne dönük durur ve vurgu rengini verir.
final continueReadingProvider = Provider<Book?>((ref) {
  final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
  Book? latest;
  for (final book in books) {
    final opened = book.lastOpenedAt;
    if (!book.isReady || opened == null) continue;
    if (latest == null || opened.isAfter(latest.lastOpenedAt!)) latest = book;
  }
  return latest;
});
