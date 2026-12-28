import 'dart:io';

import 'package:hive/hive.dart';

import '../models/book.dart';
import '../models/bookmark.dart';
import 'document_paths.dart';
import 'hive_boxes.dart';

/// Silinen kitabın geri alınabilmesi için kayıtları. Dosyalar
/// [LibraryService.purgeFiles] çağrılana kadar yerinde kalır.
class RemovedBook {
  const RemovedBook({
    required this.book,
    required this.progress,
    required this.bookmarks,
  });

  final Book book;
  final Map? progress;
  final List<Bookmark> bookmarks;
}

/// Kitaplık CRUD — Hive `books` box.
class LibraryService {
  LibraryService({
    Box<Map>? booksBox,
    Box<Map>? bookmarksBox,
    Box<Map>? progressBox,
    LazyBox<Map>? cacheBox,
    Box? settingsBox,
    DocumentPaths? paths,
  }) : _books = booksBox ?? HiveBoxes.booksBox,
       _bookmarks = bookmarksBox ?? HiveBoxes.bookmarksBox,
       _progress = progressBox ?? HiveBoxes.progressBox,
       _cache = cacheBox ?? HiveBoxes.readingCacheBox,
       _settings = settingsBox ?? HiveBoxes.settingsBox,
       _paths = paths ?? DocumentPaths();

  final Box<Map> _books;
  final Box<Map> _bookmarks;
  final Box<Map> _progress;
  final LazyBox<Map> _cache;
  final Box _settings;
  final DocumentPaths _paths;

  /// Kitapları yükler; dosya varlığını burada bir kez denetler, böylece liste
  /// çizimi diske dokunmaz.
  Future<List<Book>> getBooks() async {
    final root = await _paths.root();
    final books = <Book>[];
    for (final raw in _books.values) {
      final book = _decode(raw, root);
      final missing =
          book.conversionStatus == ConversionStatus.ready &&
          (book.filePath.isEmpty || !await File(book.filePath).exists());
      books.add(book.copyWith(fileMissing: missing));
    }
    books.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return books;
  }

  Future<Book?> getBook(String id) async {
    final raw = _books.get(id);
    if (raw == null) return null;
    return _decode(raw, await _paths.root());
  }

  Future<Book?> findByHash(String hash) async {
    for (final raw in _books.values) {
      if (raw['contentHash'] == hash) {
        return _decode(raw, await _paths.root());
      }
    }
    return null;
  }

  Future<void> addBook(Book book) => _write(book);

  Future<void> updateBook(Book book) => _write(book);

  /// EPUB + kapak dosyaları, progress ve işaretleri birlikte siler.
  Future<void> deleteBook(String id) async {
    final removed = await removeRecords(id);
    if (removed != null) await purgeFiles(removed);
  }

  /// Kayıtları kaldırır, dosyalara dokunmaz ("Geri al" penceresi için).
  Future<RemovedBook?> removeRecords(String id) async {
    final book = await getBook(id);
    if (book == null) return null;
    final marks = <Bookmark>[
      for (final raw in _bookmarks.values)
        if (raw['bookId'] == id) Bookmark.fromMap(raw),
    ];
    final progress = _progress.get(id);
    final root = await _paths.root();
    await _setPending(id, [
      for (final path in [
        book.filePath,
        book.localSourcePath,
        book.coverImagePath,
      ])
        if (path != null && path.isNotEmpty) _paths.toStored(path, root)!,
    ]);
    await _books.delete(id);
    await _progress.delete(id);
    await _bookmarks.deleteAll(marks.map((mark) => mark.id));
    return RemovedBook(book: book, progress: progress, bookmarks: marks);
  }

  Future<void> restore(RemovedBook removed) async {
    final progress = removed.progress;
    if (progress != null) await _progress.put(removed.book.id, progress);
    await _bookmarks.putAll({
      for (final mark in removed.bookmarks) mark.id: mark.toMap(),
    });
    await _write(removed.book);
    await _setPending(removed.book.id, null);
  }

  Future<void> purgeFiles(RemovedBook removed) async {
    final book = removed.book;
    await _cache.delete(book.id);
    await _deleteIfExists(book.filePath);
    await _deleteIfExists(book.localSourcePath);
    await _deleteIfExists(book.coverImagePath);
    await _setPending(book.id, null);
  }

  /// "Geri al" beklerken uygulama kapandıysa yarım kalan silmeyi bitirir.
  /// Yalnızca kullanıcının sildiği kitapların kayıtlı yollarına dokunur.
  Future<void> finishPendingPurges() async {
    final root = await _paths.root();
    for (final entry in _pending().entries) {
      if (_books.containsKey(entry.key)) continue;
      for (final path in (entry.value as List).cast<String>()) {
        await _deleteIfExists(_paths.toAbsolute(path, root));
      }
      await _cache.delete(entry.key);
    }
    await _settings.delete(_pendingKey);
  }

  static const _pendingKey = 'pendingPurge';

  Map<String, Object?> _pending() {
    final raw = _settings.get(_pendingKey);
    return raw is Map ? raw.cast<String, Object?>() : {};
  }

  Future<void> _setPending(String id, List<String>? paths) async {
    final next = {..._pending()};
    if (paths == null) {
      next.remove(id);
    } else {
      next[id] = paths;
    }
    await _settings.put(_pendingKey, next);
  }

  Future<void> _write(Book book) async {
    final root = await _paths.root();
    final map = book.toMap();
    for (final key in _pathKeys) {
      map[key] = _paths.toStored(map[key] as String?, root);
    }
    await _books.put(book.id, map);
  }

  Book _decode(Map raw, String root) {
    final map = Map<dynamic, dynamic>.of(raw);
    for (final key in _pathKeys) {
      map[key] = _paths.toAbsolute(map[key] as String?, root);
    }
    return Book.fromMap(map);
  }

  static const _pathKeys = ['filePath', 'coverImagePath', 'localSourcePath'];

  Future<void> _deleteIfExists(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Kilitli dosya yerinde kalır; kitap kaydı yine de silinmiştir.
    }
  }
}
