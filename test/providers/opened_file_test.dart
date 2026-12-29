import 'dart:io';

import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/providers/library_provider.dart';
import 'package:epub_kutuphanesi/services/epub_import_service.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:epub_kutuphanesi/services/opened_files_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../support/epub_builder.dart';
import '../support/fake_paths.dart';

/// Başka uygulamadan açılan dosyanın kitaplığa alınması.
void main() {
  late Directory dir;
  late ProviderContainer container;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gelen_test_');
    PathProviderPlatform.instance = FakePathProvider(dir.path);
    Hive.init(dir.path);
    await HiveBoxes.openAll();
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  OpenedFile incoming(List<int> bytes, {String name = 'Gelen.epub'}) {
    final file = File(p.join(dir.path, 'gelen.epub'))..writeAsBytesSync(bytes);
    return OpenedFile(name: name, path: file.path);
  }

  BooksNotifier books() => container.read(booksProvider.notifier);
  List<Book> shelf() => container.read(booksProvider).requireValue;

  test('kitaplık yüklenmeden gelen kitap rafta kalır', () async {
    final book = await books().addOpenedFile(
      incoming(buildEpub(title: 'Hediye')),
    );
    expect(book.isReady, isTrue);
    await container.read(booksProvider.future);
    expect(shelf().single.title, 'Hediye');
  });

  test('aynı kitap ikinci kez eklenmez, kayıtlı olan açılır', () async {
    final bytes = buildEpub(title: 'Hediye');
    final first = await books().addOpenedFile(incoming(bytes));
    await books().rename(first, title: 'Benim adım', author: '');
    final second = await books().addOpenedFile(incoming(bytes));
    expect(second.id, first.id);
    expect(second.title, 'Benim adım');
    expect(shelf(), hasLength(1));
    expect(Directory(p.join(dir.path, 'epubs')).listSync(), hasLength(1));
  });

  test('dosyası silinmiş kitap gelen dosyayla onarılır', () async {
    final bytes = buildEpub(title: 'Hediye');
    final first = await books().addOpenedFile(incoming(bytes));
    await books().rename(first, title: 'Benim adım', author: '');
    File(first.filePath).deleteSync();
    final second = await books().addOpenedFile(incoming(bytes));
    expect(second.id, first.id);
    expect(second.title, 'Benim adım');
    expect(File(second.filePath).existsSync(), isTrue);
    expect(shelf(), hasLength(1));
  });

  test('bozuk veya alınamayan dosya kayıt bırakmaz', () async {
    final failed = throwsA(isA<EpubImportException>());
    await expectLater(books().addOpenedFile(incoming([1, 2, 3])), failed);
    await expectLater(
      books().addOpenedFile(const OpenedFile(name: 'yok.epub')),
      failed,
    );
    expect(shelf(), isEmpty);
    expect(Directory(p.join(dir.path, 'epubs')).listSync(), isEmpty);
  });
}
