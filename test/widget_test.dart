import 'dart:io';

import 'package:epub_kutuphanesi/app.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'support/fake_paths.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('kabuk_test_');
    PathProviderPlatform.instance = FakePathProvider(dir.path);
    Hive.init(dir.path);
    await HiveBoxes.openAll();
  });

  tearDownAll(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  testWidgets('boş kitaplık açılır ve sistem temasını izler', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() async {
      await tester.pumpWidget(const ProviderScope(child: EpubKutuphanesiApp()));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    expect(find.text('Kitaplık'), findsWidgets);
    expect(find.text('Rafınız boş'), findsOneWidget);
    BuildContext context() => tester.element(find.text('Rafınız boş'));
    expect(Theme.of(context()).brightness, Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(Theme.of(context()).brightness, Brightness.light);
  });
}
