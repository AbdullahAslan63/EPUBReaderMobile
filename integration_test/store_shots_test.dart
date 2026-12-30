import 'dart:io';

import 'package:epub_kutuphanesi/app.dart';
import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/providers/settings_provider.dart';
import 'package:epub_kutuphanesi/screens/reader/reader_chrome.dart';
import 'package:epub_kutuphanesi/services/epub_import_service.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:epub_kutuphanesi/services/library_service.dart';
import 'package:epub_kutuphanesi/services/settings_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/epub_builder.dart';

/// Mağaza için okuma ekranı. Görüntüyü test değil, günlükte `EKRAN <ad>`
/// satırını gören betik çeker (.github/workflows/ios-simulator.yml).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mağaza okuma görüntüleri', (tester) async {
    await Hive.initFlutter('magaza_goruntusu');
    await HiveBoxes.openAll();
    addTearDown(Hive.deleteFromDisk);

    final docs = await getApplicationDocumentsDirectory();
    final source = File('${docs.path}/magaza_goruntusu/kaynak.epub');
    await source.parent.create(recursive: true);
    await source.writeAsBytes(
      buildEpub(
        title: 'Kıyıdaki Ev',
        author: 'Şiraze',
        chapters: {
          for (final (i, name) in _chapterNames.indexed)
            name: [
              for (var p = 0; p < 12; p++)
                '<p>${_paragraphs[(i + p) % _paragraphs.length]}</p>',
            ].join(),
        },
      ),
      flush: true,
    );
    final book = await EpubImportService().importFromPath(source.path);
    await LibraryService().addBook(book);
    const reading = AppSettings(
      readingFont: ReadingFont.literata,
      readingTheme: ReadingTheme.light,
      fontSize: 20,
    );
    await SettingsService().saveSettings(reading);

    Future<void> settle(int ms) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 40));
      }
    }

    Future<void> until(bool Function() check, String what) async {
      final end = DateTime.now().add(const Duration(seconds: 60));
      while (!check()) {
        if (DateTime.now().isAfter(end)) fail('Beklenen olmadı: $what');
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> shot(String name) async {
      await settle(1500);
      debugPrint('EKRAN $name');
      await settle(6000);
    }

    await tester.pumpWidget(const ProviderScope(child: EpubKutuphanesiApp()));
    final spine = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label ?? '').startsWith('Kıyıdaki Ev'),
    );
    await until(() => spine.evaluate().isNotEmpty, 'kitap rafta');
    await tester.tap(spine);
    await until(
      () => find.byType(ReaderChrome).evaluate().isNotEmpty,
      'okuyucu',
    );
    final chrome = tester.widget<ReaderChrome>(find.byType(ReaderChrome));
    await until(() => chrome.controller.ready.value, 'ilk sayfa');
    await until(() => chrome.controller.locationsReady.value, 'konumlar');

    chrome.visible.value = false;
    await shot('6-okuma');

    // İlerleme çubuğu dolu görünsün; "önceki yere dön" önerisi gizlenir.
    chrome.controller.goToPercent(0.4);
    await settle(2000);
    chrome.controller.returnTo.value = null;
    chrome.visible.value = true;
    await shot('7-okuma-denetimler');

    chrome.visible.value = false;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderChrome)),
    );
    chrome.controller.goToChapter(chrome.controller.chapters.value[2]);
    await settle(2000);
    chrome.controller.returnTo.value = null;
    await container
        .read(appSettingsProvider.notifier)
        .save(reading.copyWith(readingTheme: ReadingTheme.sepia));
    await shot('8-okuma-sepya');

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(1200);
  });
}

const _chapterNames = ['Deniz Feneri', 'Eski Defter', 'Poyraz', 'Dönüş'];

// Bu görüntüler için yazıldı; bir kitaptan alıntı değildir.
const _paragraphs = [
  'Ev, yolun denize döndüğü yerde tek başına duruyordu. Pencereleri sabahları '
      'güneşi, akşamları fenerin ağır ağır dönen ışığını alırdı. Zeynep '
      'anahtarı çevirdiğinde kapı, yıllardır beklediği biri gelmiş gibi '
      'sessizce açıldı.',
  'İçeride kâğıt ve tuz kokusu vardı. Dedesinin kitapları duvar boyunca '
      'sıralanmıştı; kiminin sırtı solmuş, kiminin arasına kurumuş bir yaprak '
      'bırakılmıştı.',
  '“Bir kitabı yarım bırakmak ayıp değil,” derdi dedesi. “Yeter ki nerede '
      'kaldığını unutma.” Zeynep raftaki en kalın cildi indirdi ve kurdelenin '
      'durduğu sayfayı açtı.',
  'Dışarıda rüzgâr yön değiştirdi. Balıkçılar ağlarını topluyor, martılar '
      'mendireğin ucunda sırayla havalanıyordu. Zeynep çayını tazeledi, '
      'lambayı biraz daha yakına çekti ve okumayı sürdürdü.',
  'Satırların arasında küçük kurşun kalem işaretleri vardı. Bazıları yalnızca '
      'bir çizgi, bazıları tek bir sözcüktü: “dön”, “sor”, “unutma”.',
  'Gece ilerledikçe evin sesleri azaldı. Geriye yalnızca sayfaların hışırtısı '
      've uzaktan gelen dalgalar kaldı.',
];
