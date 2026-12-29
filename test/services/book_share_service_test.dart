import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/services/book_share_service.dart';
import 'package:epub_kutuphanesi/services/epub_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../support/epub_builder.dart';
import '../support/fake_paths.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('paylas_test_');
    PathProviderPlatform.instance = FakePathProvider(dir.path);
  });

  tearDown(() => dir.delete(recursive: true));

  Book bookWith(
    List<int> bytes, {
    required String title,
    String author = 'Test Yazar',
  }) {
    final file = File(p.join(dir.path, 'kitap.epub'))..writeAsBytesSync(bytes);
    return Book(
      id: 'k',
      title: title,
      author: author,
      filePath: file.path,
      addedAt: DateTime(2024),
    );
  }

  test('düzenlenen ad ve yazar gönderilen kopyaya yazılır', () async {
    final original = buildEpub(
      title: 'tarama_0042',
      cover: solidPng(60, 90, 0xFF27407A),
    );
    final book = bookWith(
      original,
      title: 'Şiir & Işık',
      author: 'Âşık Veysel',
    );
    final file = await BookShareService().prepare(book);

    expect(p.basename(file.path), 'Şiir & Işık.epub');
    final before = await EpubInspector.inspect(book.filePath);
    final after = await EpubInspector.inspect(file.path);
    expect(after.title, 'Şiir & Işık');
    expect(after.author, 'Âşık Veysel');
    expect(after.spine, before.spine);
    expect(after.textLength, before.textLength);
    expect(after.coverJpg, isNotNull);
    // Kitaplıktaki dosya değişmez.
    expect(File(book.filePath).readAsBytesSync(), original);

    // EPUB kuralı: mimetype ilk sırada ve sıkıştırılmamış durur.
    final archive = ZipDecoder().decodeBytes(
      file.readAsBytesSync(),
      verify: true,
    );
    expect(archive.files.first.name, 'mimetype');
    expect(archive.files.first.compress, isFalse);
    expect(
      archive.files.map((file) => file.name),
      ZipDecoder().decodeBytes(original).files.map((file) => file.name),
    );
  });

  test('aynı kitap iki kez gönderilince dosyalar aynıdır', () async {
    final book = bookWith(buildEpub(title: 'Eski'), title: 'Yeni');
    final first = (await BookShareService().prepare(book)).readAsBytesSync();
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    final second = (await BookShareService().prepare(book)).readAsBytesSync();
    expect(second, first);
  });

  test('ad değişmediyse dosya olduğu gibi gider', () async {
    final original = buildEpub(title: 'Safahat');
    final book = bookWith(original, title: 'Safahat', author: 'Bilinmeyen');
    final file = await BookShareService().prepare(book);
    expect(file.readAsBytesSync(), original);
  });

  test('künyesi çözülemeyen kitap yine gönderilir', () async {
    final archive = Archive()
      ..addFile(ArchiveFile('a.txt', 1, utf8.encode('a')));
    final bytes = ZipEncoder().encode(archive)!;
    final file = await BookShareService().prepare(
      bookWith(bytes, title: 'Künyesiz'),
    );
    expect(file.readAsBytesSync(), bytes);
  });

  test('önceki paylaşımın kopyası birikmez', () async {
    final service = BookShareService();
    final bytes = buildEpub(title: 'Bir');
    await service.prepare(bookWith(bytes, title: 'Bir'));
    final file = await service.prepare(bookWith(bytes, title: 'İki'));
    expect(file.parent.listSync(), hasLength(1));
  });

  test('dosya adı her sistemde geçerlidir', () {
    String name(String title) => BookShareService.shareFileName(title);
    expect(name('Suç ve Ceza: 1/2?'), 'Suç ve Ceza 1 2.epub');
    expect(name(' ..gizli.. '), 'gizli.epub');
    expect(name('???'), 'Kitap.epub');
    expect(utf8.encode(name('ş' * 300)).length, lessThan(255));
  });
}
