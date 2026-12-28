@Tags(['visual'])
library;

import 'dart:io';

import 'package:epub_kutuphanesi/app.dart';
import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/models/bookmark.dart';
import 'package:epub_kutuphanesi/providers/bookmarks_provider.dart';
import 'package:epub_kutuphanesi/providers/library_provider.dart';
import 'package:epub_kutuphanesi/providers/navigation_provider.dart';
import 'package:epub_kutuphanesi/providers/settings_provider.dart';
import 'package:epub_kutuphanesi/services/pdf_conversion_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sample_library.dart';

class _Settings extends AppSettingsNotifier {
  _Settings(this.value);
  final AppSettings value;
  @override
  Future<AppSettings> build() async => value;
}

class _Marks extends BookmarksNotifier {
  @override
  Future<List<Bookmark>> build() async => [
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
}

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load(file));
    }
    await loader.load();
  }

  await load('Sofia Sans', ['assets/fonts/SofiaSans.ttf']);
  await load('Sofia Sans Condensed', ['assets/fonts/SofiaSansCondensed.ttf']);
  await load('Literata', ['assets/fonts/Literata.ttf']);
  await load('Atkinson Hyperlegible Next', ['assets/fonts/AtkinsonNext.ttf']);
  await load('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
}

void main() {
  setUpAll(_loadFonts);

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
        ProviderScope(
          overrides: [
            booksProvider.overrideWith(() => SampleBooks(sampleBooks())),
            bookmarksProvider.overrideWith(_Marks.new),
            appSettingsProvider.overrideWith(
              () => _Settings(AppSettings(libraryView: view)),
            ),
            navigationIndexProvider.overrideWith((ref) => tab),
            conversionProgressProvider.overrideWith(
              (ref) => const {
                'kitap-1': ConversionProgress(
                  stage: 'ocr',
                  page: 84,
                  total: 312,
                ),
              },
            ),
          ],
          child: const EpubKutuphanesiApp(),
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
