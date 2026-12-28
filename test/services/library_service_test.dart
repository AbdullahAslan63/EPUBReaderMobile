import 'dart:io';

import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/models/bookmark.dart';
import 'package:epub_kutuphanesi/models/reading_progress.dart';
import 'package:epub_kutuphanesi/services/bookmark_service.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:epub_kutuphanesi/services/library_service.dart';
import 'package:epub_kutuphanesi/services/reading_progress_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../support/fake_paths.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('epub_lib_test_');
    PathProviderPlatform.instance = FakePathProvider(tempDir.path);
    Hive.init(tempDir.path);
    await HiveBoxes.openAll();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('addBook ve getBooks sıralı çalışır', () async {
    final service = LibraryService();
    final older = Book(
      id: '1',
      title: 'Eski',
      author: 'A',
      filePath: '${tempDir.path}/a.epub',
      addedAt: DateTime(2024, 1, 1),
    );
    final newer = Book(
      id: '2',
      title: 'Yeni',
      author: 'B',
      filePath: '${tempDir.path}/b.epub',
      addedAt: DateTime(2024, 6, 1),
    );

    await service.addBook(older);
    await service.addBook(newer);

    final books = await service.getBooks();
    expect(books.map((b) => b.id), ['2', '1']);
  });

  test('deleteBook dosya, progress ve işaretleri temizler', () async {
    final epub = File('${tempDir.path}/book.epub')..writeAsStringSync('x');
    final cover = File('${tempDir.path}/cover.jpg')..writeAsStringSync('y');
    final source = File('${tempDir.path}/book.pdf')..writeAsStringSync('p');

    final library = LibraryService();
    final progress = ReadingProgressService();
    final bookmarks = BookmarkService();

    const id = 'book-1';
    await library.addBook(
      Book(
        id: id,
        title: 'Test',
        author: 'Yazar',
        filePath: epub.path,
        coverImagePath: cover.path,
        addedAt: DateTime.now(),
        localSourcePath: source.path,
      ),
    );
    await progress.saveProgress(
      ReadingProgress(
        bookId: id,
        cfi: 'epubcfi(/6/2)',
        percent: 0.2,
        updatedAt: DateTime.now(),
      ),
    );
    await bookmarks.add(
      Bookmark(
        id: 'bm-1',
        bookId: id,
        cfi: 'epubcfi(/6/2)',
        createdAt: DateTime.now(),
      ),
    );

    await library.deleteBook(id);

    expect(await library.getBook(id), isNull);
    expect(await progress.getProgress(id), isNull);
    expect(await bookmarks.getByBookId(id), isEmpty);
    expect(epub.existsSync(), isFalse);
    expect(cover.existsSync(), isFalse);
    expect(source.existsSync(), isFalse);
  });

  Future<Book> addWithFiles(LibraryService library) async {
    final epub = File('${tempDir.path}/epubs/k1.epub');
    await epub.create(recursive: true);
    final book = Book(
      id: 'k1',
      title: 'Kitap',
      author: 'Yazar',
      filePath: epub.path,
      addedAt: DateTime(2024),
    );
    await library.addBook(book);
    await ReadingProgressService().saveProgress(
      ReadingProgress(
        bookId: 'k1',
        cfi: 'epubcfi(/6/2)',
        percent: 0.2,
        updatedAt: DateTime(2024),
      ),
    );
    return book;
  }

  test('yollar göreli saklanır, mutlak okunur', () async {
    final library = LibraryService();
    final book = await addWithFiles(library);
    expect(HiveBoxes.booksBox.get('k1')!['filePath'], 'epubs/k1.epub');
    expect(File((await library.getBook('k1'))!.filePath).existsSync(), isTrue);
    expect(book.filePath, startsWith(tempDir.path));
  });

  test('kapsayıcı yolu değişen eski kayıt dosyasını bulur', () async {
    final library = LibraryService();
    await addWithFiles(library);
    final raw = Map.of(HiveBoxes.booksBox.get('k1')!);
    raw['filePath'] = '/var/mobile/ESKI-KAPSAYICI/Documents/epubs/k1.epub';
    await HiveBoxes.booksBox.put('k1', raw);

    final books = await LibraryService().getBooks();
    expect(books.single.fileMissing, isFalse);
  });

  test('silme geri alınınca dosya, ilerleme ve kayıt yerindedir', () async {
    final library = LibraryService();
    final book = await addWithFiles(library);
    final removed = await library.removeRecords('k1');
    expect(await library.getBook('k1'), isNull);
    expect(File(book.filePath).existsSync(), isTrue);

    await library.restore(removed!);
    await library.finishPendingPurges();
    expect(await library.getBook('k1'), isNotNull);
    expect(await ReadingProgressService().getProgress('k1'), isNotNull);
    expect(File(book.filePath).existsSync(), isTrue);
  });

  test('uygulama kapanırsa bekleyen silme sonraki açılışta biter', () async {
    final library = LibraryService();
    final book = await addWithFiles(library);
    final bystander = File('${tempDir.path}/epubs/baska.epub')
      ..writeAsStringSync('x');
    await library.removeRecords('k1');

    await LibraryService().finishPendingPurges();
    expect(File(book.filePath).existsSync(), isFalse);
    expect(bystander.existsSync(), isTrue);
  });
}
