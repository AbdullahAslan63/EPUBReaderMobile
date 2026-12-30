@Tags(['visual'])
library;

import 'dart:io';

import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/models/bookmark.dart';
import 'package:epub_kutuphanesi/services/pdf_conversion_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_shot.dart';
import '../support/sample_library.dart';

List<Bookmark> _marks() => [
  Bookmark(
    id: '1',
    bookId: 'kitap-0',
    cfi: 'epubcfi(/6/2)',
    note: 'Selim ile ilk karşılaşma',
    excerpt:
        'Hep aynı sokaktan geçiyor, her seferinde başka bir kapıya '
        'bakıyordu.',
    chapterTitle: 'Birinci Bölüm',
    createdAt: DateTime(2024, 3, 12),
  ),
  Bookmark(
    id: '2',
    bookId: 'kitap-4',
    cfi: 'epubcfi(/6/4)',
    excerpt: 'Bahçedeki kiraz ağacı o yıl geç çiçek açtı.',
    chapterTitle: 'Üçüncü Kısım',
    createdAt: DateTime(2024, 2, 3),
  ),
];

void main() {
  setUpAll(loadAppFonts);

  const phone = Size(393, 852);
  const tablet = Size(1024, 768);

  void shot(
    String name, {
    Size size = phone,
    Brightness brightness = Brightness.light,
    double text = 1,
    int tab = 0,
    LibraryView view = LibraryView.shelf,
    Future<void> Function(WidgetTester tester)? act,
  }) {
    testWidgets(name, (tester) async {
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      tester.platformDispatcher
        ..platformBrightnessTestValue = brightness
        ..textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        appWith(
          books: sampleBooks(),
          bookmarks: _marks(),
          view: view,
          tab: tab,
          conversions: const {
            'kitap-1': ConversionProgress(stage: 'ocr', page: 84, total: 312),
          },
        ),
      );
      await tester.pumpAndSettle();
      await act?.call(tester);
      // Taşma, çizim hatası olarak testi düşürür.
      expect(tester.takeException(), isNull);
      // Yazı yumuşatması platforma göre değişir; görüntüler Windows'ta alınır.
      if (Platform.isWindows) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.png'),
        );
      }
    });
  }

  shot('raf_acik');
  shot('raf_koyu', brightness: Brightness.dark);
  shot('raf_buyuk_yazi', text: 2);
  shot('raf_tablet', size: tablet);
  shot('raf_tablet_koyu', size: tablet, brightness: Brightness.dark);
  shot('kapaklar', view: LibraryView.grid);
  shot('kapaklar_buyuk_yazi', view: LibraryView.grid, text: 2);
  shot('liste', view: LibraryView.list);
  shot('liste_buyuk_yazi', view: LibraryView.list, text: 2);
  shot('isaretler', tab: 1);
  shot('isaretler_koyu', tab: 1, brightness: Brightness.dark);
  shot('ayarlar', tab: 2);
  shot('ayarlar_buyuk_yazi', tab: 2, text: 2);
  shot(
    'kitap_bilgisi',
    act: (tester) async {
      await tester.longPress(find.bySemanticsLabel(RegExp('^Çalıkuşu')));
      await tester.pumpAndSettle();
    },
  );
}
