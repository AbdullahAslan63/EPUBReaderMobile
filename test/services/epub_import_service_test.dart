import 'dart:io';

import 'package:epub_kutuphanesi/providers/library_provider.dart';
import 'package:epub_kutuphanesi/services/epub_import_service.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../support/epub_builder.dart';
import '../support/fake_paths.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('epub_import_test_');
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

  test('bozuk dosya EpubImportException fırlatır ve kopya bırakmaz', () async {
    final bad = File('${tempDir.path}/bad.epub')
      ..writeAsStringSync('this is not an epub');

    final service = EpubImportService();
    expect(
      () => service.importFromPath(bad.path, fallbackTitle: 'bad.epub'),
      throwsA(isA<EpubImportException>()),
    );

    final epubs = Directory('${tempDir.path}/epubs');
    if (await epubs.exists()) {
      expect(epubs.listSync(), isEmpty);
    }
  });

  test(
    'PDF kopyalanır, orijinal yerinde kalır, kayıt henüz yazılmaz',
    () async {
      final original = File('${tempDir.path}/Risale_Nur.pdf')
        ..writeAsStringSync('%PDF-1.4');

      final service = EpubImportService();
      final book = await service.stagePdfCopy(
        original.path,
        fallbackTitle: 'Risale_Nur.pdf',
      );

      expect(book.isConverting, isTrue);
      expect(book.filePath, isEmpty);
      expect(book.title, 'Risale Nur');
      expect(book.author, 'Bilinmeyen');
      expect(original.existsSync(), isTrue);
      expect(book.localSourcePath, isNotNull);
      expect(File(book.localSourcePath!).existsSync(), isTrue);
      expect(File(book.localSourcePath!).readAsStringSync(), '%PDF-1.4');
    },
  );

  test(
    'paketi zip kökünde duran veya içindekileri olmayan kitap eklenir',
    () async {
      for (final bytes in [
        buildEpub(title: 'Kökte', folder: ''),
        buildEpub(title: 'Kökte', toc: false),
      ]) {
        final file = File('${tempDir.path}/kitap.epub')
          ..writeAsBytesSync(bytes);
        final book = await EpubImportService().importFromPath(file.path);
        expect(book.title, 'Kökte');
        expect(book.author, 'Test Yazar');
        expect(book.textLength, greaterThan(0));
      }
    },
  );

  test('araçların yazdığı dolgu ad ve yazar kullanılmaz', () async {
    final file = File('${tempDir.path}/Kara_Kitap.epub')
      ..writeAsBytesSync(buildEpub(title: 'Untitled', author: 'anonymous'));

    final book = await EpubImportService().importFromPath(file.path);

    expect(book.title, 'Kara Kitap');
    expect(book.author, 'Bilinmeyen');
  });

  test('toplu eklemede bozuk dosyanın adı söylenir', () async {
    final file = File('${tempDir.path}/a.epub')
      ..writeAsBytesSync(buildEpub(title: 'Sağlam'));
    final book = await EpubImportService().importFromPath(file.path);
    const bad = (file: 'bozuk.epub', message: 'Dosya bozulmuş.');

    expect(
      ImportSummary(added: [book], errors: const [bad]).message,
      '“Sağlam” eklendi. “bozuk.epub” eklenemedi: Dosya bozulmuş.',
    );
    expect(const ImportSummary(errors: [bad]).message, 'Dosya bozulmuş.');
    expect(
      const ImportSummary(errors: [bad, bad, bad, bad]).message,
      '4 dosya eklenemedi: bozuk.epub, bozuk.epub, bozuk.epub…',
    );
  });

  test('olmayan dosya Türkçe hata verir', () async {
    final service = EpubImportService();
    expect(
      () => service.importFromPath('${tempDir.path}/yok.epub'),
      throwsA(
        isA<EpubImportException>().having(
          (e) => e.message,
          'message',
          contains('bulunamadı'),
        ),
      ),
    );
  });

  Future<File> epub(String name, List<int>? cover) => File(
    '${tempDir.path}/$name.epub',
  ).writeAsBytes(buildEpub(title: name, cover: cover));

  test('kapağı bozuk kitap kapaksız eklenir', () async {
    final file = await epub('Bozuk Kapak', [1, 2, 3, 4]);
    final book = await EpubImportService().importFromPath(file.path);
    expect(book.title, 'Bozuk Kapak');
    expect(book.coverImagePath, isNull);
    expect(File(book.filePath).existsSync(), isTrue);
  });

  test('kapak küçültülür, metin uzunluğu ve özet kaydedilir', () async {
    final file = await epub('Kapaklı', solidPng(900, 1200, 0xFF27407A));
    final book = await EpubImportService().importFromPath(file.path);
    final cover = File(book.coverImagePath!);
    expect(cover.existsSync(), isTrue);
    expect(imageSize(cover.readAsBytesSync()).width, lessThanOrEqualTo(600));
    expect(book.clothIndex, isNotNull);
    expect(book.textLength, greaterThan(0));
    expect(book.contentHash, isNotEmpty);
  });
}
