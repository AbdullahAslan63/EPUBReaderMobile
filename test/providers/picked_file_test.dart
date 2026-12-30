import 'dart:io';

import 'package:epub_kutuphanesi/providers/library_provider.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../support/epub_builder.dart';
import '../support/fake_paths.dart';

/// Android'deki seçici gibi: dosyaların kopyasını önbellek klasöründen verir.
class _Picker extends FilePicker {
  _Picker(this.cache);
  final Directory cache;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([
    for (final file in cache.listSync().whereType<File>())
      PlatformFile(
        name: p.basename(file.path),
        path: file.path,
        size: file.lengthSync(),
      ),
  ]);

  @override
  Future<bool?> clearTemporaryFiles() async {
    cache.deleteSync(recursive: true);
    return true;
  }
}

void main() {
  late Directory dir;
  late Directory cache;
  late ProviderContainer container;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('secilen_test_');
    cache = Directory(p.join(dir.path, 'file_picker'))..createSync();
    PathProviderPlatform.instance = FakePathProvider(dir.path);
    FilePicker.platform = _Picker(cache);
    Hive.init(dir.path);
    await HiveBoxes.openAll();
    container = ProviderContainer();
    File(
      p.join(cache.path, 'iyi.epub'),
    ).writeAsBytesSync(buildEpub(title: 'İyi'));
    File(p.join(cache.path, 'bozuk.epub')).writeAsBytesSync([1, 2, 3]);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    container.dispose();
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  Future<void> import() async {
    await container.read(booksProvider.future);
    final summary = await container.read(booksProvider.notifier).importBooks();
    expect(summary.added.single.title, 'İyi');
    expect(summary.errors.single.file, 'bozuk.epub');
    expect(File(summary.added.single.filePath).existsSync(), isTrue);
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('seçicinin geçici kopyaları silinir ($platform)', () async {
      debugDefaultTargetPlatformOverride = platform;
      await import();
      expect(cache.existsSync(), isFalse);
    });
  }

  test('masaüstünde seçilen asıl dosyaya dokunulmaz', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await import();
    expect(cache.listSync(), hasLength(2));
  });
}
