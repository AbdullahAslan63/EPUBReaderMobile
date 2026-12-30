import 'dart:io';

import 'package:epub_kutuphanesi/app.dart';
import 'package:epub_kutuphanesi/models/app_settings.dart';
import 'package:epub_kutuphanesi/providers/library_provider.dart';
import 'package:epub_kutuphanesi/providers/settings_provider.dart';
import 'package:epub_kutuphanesi/screens/reader/reader_chrome.dart';
import 'package:epub_kutuphanesi/screens/reader/reader_controller.dart';
import 'package:epub_kutuphanesi/screens/reader/reader_screen.dart';
import 'package:epub_kutuphanesi/services/epub_import_service.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:epub_kutuphanesi/services/library_service.dart';
import 'package:epub_kutuphanesi/services/reading_progress_service.dart';
import 'package:epub_kutuphanesi/services/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/epub_builder.dart';

/// Gerçek web görünümünde okuma akışı: aç, çevir, görünümü değiştir, ara,
/// kapat, aynı yerden aç.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('okuyucu uçtan uca', (tester) async {
    await Hive.initFlutter('okuyucu_testi');
    await HiveBoxes.openAll();
    addTearDown(Hive.deleteFromDisk);

    final docs = await getApplicationDocumentsDirectory();
    final source = File('${docs.path}/okuyucu_testi/kaynak.epub');
    await source.parent.create(recursive: true);
    await source.writeAsBytes(
      buildEpub(
        title: 'Okuma Testi',
        chapters: {
          'Birinci Bölüm':
              '<p>Başlangıç cümlesi burada'
              '<a epub:type="noteref" href="#n1"><sup>1</sup></a>. '
              '${'Bu satır sayfayı doldurmak için yazıldı. ' * 160}</p>'
              '<p lang="ar" dir="rtl">بسم الله الرحمن الرحيم</p>'
              '<aside epub:type="footnote" id="n1"><p>Dipnot metni.</p></aside>',
          'İkinci Bölüm': '<p>${'Akşam oldu, IŞIK söndü. ' * 220}</p>',
          'Üçüncü Bölüm': '<p>${'Sonunda herkes evine döndü. ' * 220}</p>',
        },
      ),
      flush: true,
    );
    final book = await EpubImportService().importFromPath(source.path);
    await LibraryService().addBook(book);
    // Önce isteğe bağlı sayfa düzeni, sonra varsayılan kaydırma denenir.
    await SettingsService().saveSettings(const AppSettings(paginated: true));

    Future<void> until(
      bool Function() check,
      String what, {
      int seconds = 30,
    }) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!check()) {
        if (DateTime.now().isAfter(end)) {
          final open = find.byType(ReaderChrome).evaluate();
          final place = open.isEmpty
              ? null
              : (open.first.widget as ReaderChrome).controller.position.value;
          fail(
            'Beklenen olmadı: $what '
            '(${place?.cfi}, ${place?.percent}, ${place?.chapterTitle})',
          );
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.pumpWidget(const ProviderScope(child: EpubKutuphanesiApp()));
    // Etiket bulucusu bütün raf satırını seçebiliyor; kitabın kendisi aranır.
    final spine = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label ?? '').startsWith('Okuma Testi'),
    );
    await until(() => spine.evaluate().isNotEmpty, 'kitap rafta');

    ReaderController reader() =>
        tester.widget<ReaderChrome>(find.byType(ReaderChrome)).controller;
    Future<void> openBook() async {
      await tester.tap(spine);
      await until(
        () => find.byType(ReaderChrome).evaluate().isNotEmpty,
        'okuyucu',
      );
      await until(() => reader().ready.value, 'ilk sayfa');
      await until(() => reader().locationsReady.value, 'konumlar');
      final top = await reader().epubController.webViewController!.callMethod(
        "(function(){return document.getElementById('viewer')"
        '.getBoundingClientRect().top;})',
      );
      expect((top as num).abs(), lessThan(8), reason: 'sayfa aşağı kaymış');
    }

    final clock = Stopwatch()..start();
    await openBook();
    debugPrint(
      'ÖLÇÜM ilk açılış (konumlar dâhil): ${clock.elapsedMilliseconds} ms',
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderScreen)),
    );
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    Offset at(double x) => Offset(size.width * x, size.height * 0.6);
    Future<Object?> js(String body) async => reader()
        .epubController
        .webViewController!
        .callMethod('(function(){$body})');
    Future<void> settle([int ms = 700]) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 40));
      }
    }

    await until(() => reader().chapters.value.length == 3, 'bölümler');
    expect(reader().stops.value.length, 3);

    // Okuma stili ilk sayfada da uygulanmış olmalı (18 px × 1,5).
    expect(
      await js(
        'var d=rendition.getContents()[0].document;'
        "return d.defaultView.getComputedStyle(d.querySelector('p')).lineHeight;",
      ),
      '27px',
    );

    // Kenara dokununca sayfa ilerler, ortaya dokununca denetimler açılır.
    final first = reader().position.value.cfi;
    await tester.tapAt(at(0.95));
    await until(() => reader().position.value.cfi != first, 'sonraki sayfa');
    await settle();
    await tester.tapAt(at(0.05));
    await until(() => reader().position.value.cfi == first, 'önceki sayfa');
    await settle();
    // Dipnot sayfayı çevirmeden panelde açılır.
    final link =
        await js(
              'var c=rendition.getContents()[0];'
              'var f=c.document.defaultView.frameElement.getBoundingClientRect();'
              "var r=c.document.querySelector('a').getBoundingClientRect();"
              'return [f.left+r.left+r.width/2,f.top+r.top+r.height/2];',
            )
            as List;
    await tester.tapAt(
      tester.getTopLeft(find.byType(EpubViewer)) +
          Offset((link[0] as num).toDouble(), (link[1] as num).toDouble()),
    );
    await until(
      () => find.textContaining('Dipnot metni').evaluate().isNotEmpty,
      'dipnot paneli',
    );
    expect(reader().position.value.cfi, first);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle();

    // İki parmakla açınca yazı büyür, parmak kalkınca kaydedilir.
    final left = await tester.startGesture(at(0.4), pointer: 21);
    final right = await tester.startGesture(at(0.6), pointer: 22);
    for (var i = 0; i < 10; i++) {
      await left.moveBy(Offset(-size.width * 0.01, 0));
      await right.moveBy(Offset(size.width * 0.01, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await left.up();
    await right.up();
    await settle(1500);
    expect(
      container.read(appSettingsProvider).requireValue.fontSize,
      greaterThan(24),
    );
    expect(
      await js(
        'var d=rendition.getContents()[0].document;'
        "return d.defaultView.getComputedStyle(d.querySelector('p')).fontSize;",
      ),
      '${container.read(appSettingsProvider).requireValue.fontSize.round()}px',
    );
    expect(reader().position.value.cfi, first);

    await tester.tapAt(at(0.5));
    await settle();
    final chrome = tester.widget<ReaderChrome>(find.byType(ReaderChrome));
    expect(chrome.visible.value, isTrue);
    expect(reader().position.value.cfi, first);

    // Bölüme git, yerini bil, geri dön.
    reader().goToChapter(reader().chapters.value[1]);
    await until(
      () => reader().position.value.chapterTitle == 'İkinci Bölüm',
      'ikinci bölüm',
    );
    // Bölümün ilk sayfası önceki bölümün sonu olarak kaydedilmez.
    expect(reader().position.value.cfi, startsWith('epubcfi(/6/4'));
    expect(reader().returnTo.value, isNotNull);
    reader().goBack();
    await until(
      () => reader().position.value.chapterTitle == 'Birinci Bölüm',
      'geri dönüş',
    );
    await settle();

    // Yazı tipi, boyut ve renk kitabı yeniden yüklemeden uygulanır.
    const computed =
        'var d=rendition.getContents()[0].document;'
        "var p=d.querySelector('p');var s=d.defaultView.getComputedStyle(p);"
        'var b=d.defaultView.getComputedStyle(d.body);';
    final settings = container.read(appSettingsProvider.notifier);
    await settings.save(
      const AppSettings(
        paginated: true,
        readingFont: ReadingFont.literata,
        readingTheme: ReadingTheme.sepia,
        fontSize: 26,
        lineHeight: 2,
      ),
    );
    await settle(1800);
    expect(await js('$computed return s.fontFamily;'), contains('Literata'));
    expect(await js('$computed return s.fontSize;'), '26px');
    expect(
      await js('$computed return b.backgroundColor;'),
      'rgb(241, 228, 203)',
    );
    expect(
      await js(
        '$computed return Array.from(d.fonts)'
        '.filter(f=>f.status==="loaded")'
        '.map(f=>f.family).join();',
      ),
      contains('Literata'),
    );
    // Sonradan yüklenen bölüm de aynı stili alır.
    reader().goToChapter(reader().chapters.value[2]);
    await until(
      () => reader().position.value.chapterTitle == 'Üçüncü Bölüm',
      'üçüncü bölüm',
    );
    await settle();
    expect(
      await js(
        'var c=rendition.getContents();var d=c[c.length-1].document;'
        "return d.defaultView.getComputedStyle(d.querySelector('p')).fontFamily;",
      ),
      contains('Literata'),
    );

    // Türkçe arama.
    final hits = await reader().search('ışık');
    expect(hits, isNotEmpty);
    expect(hits.first.excerpt, contains('IŞIK'));
    reader().goToCfi(hits.first.cfi);
    await until(
      () => reader().position.value.chapterTitle == 'İkinci Bölüm',
      'arama sonucu',
    );
    expect(await reader().pageExcerpt(), isNotEmpty);

    // Kaydırma düzeni aynı yerde açılır.
    await settings.change((s) => s.copyWith(paginated: false));
    await settle(300);
    await until(() => reader().ready.value, 'kaydırma düzeni');
    await settle();
    expect(reader().position.value.chapterTitle, 'İkinci Bölüm');

    // timedDragFrom'un olayları web görünümüne sıkışık varır ve gerçek
    // parmağın on katı savurur; burada olaylar gerçek zamanla gönderilir.
    Future<void> swipe(Offset from, Offset by) async {
      const length = Duration(milliseconds: 250);
      final time = Stopwatch()..start();
      final finger = await tester.startGesture(from);
      var done = 0.0;
      while (done < 1) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = time.elapsed;
        final next = (now.inMicroseconds / length.inMicroseconds).clamp(
          0.0,
          1.0,
        );
        await finger.moveBy(by * (next - done), timeStamp: now);
        done = next;
      }
      await finger.up(timeStamp: time.elapsed);
    }

    // Parmakla dikey kaydırma bölüm sınırında durmaz: metin sonraki bölüme
    // akar, geri kaydırınca önceki bölüm başa sıçramadan gelir.
    Future<void> swipeTo(String chapter, double dy) async {
      for (var i = 0; i < 60; i++) {
        if (reader().position.value.chapterTitle == chapter) return;
        final from = reader().position.value;
        await swipe(at(0.5), Offset(0, size.height * dy));
        // Yer, savrulma durunca bildirilir.
        await settle(1100);
        final to = reader().position.value;
        expect(
          (to.percent - from.percent).abs(),
          lessThan(0.2),
          reason:
              'kaydırırken sıçradı ($chapter, $i. hamle): '
              '${from.percent} ${from.cfi} → ${to.percent} ${to.cfi}',
        );
      }
      fail('Kaydırarak ulaşılamadı: $chapter');
    }

    await swipeTo('Üçüncü Bölüm', -0.4);
    await swipeTo('Birinci Bölüm', 0.4);
    await swipeTo('İkinci Bölüm', -0.4);

    // Bölümden yalnızca son satırın altı görünürken okunan yer bölümün
    // sonudur; paragrafın başı bildirilirse okur kapatıp açınca geri düşer.
    await js(
      'var m=rendition.manager;var v=m.views.all().find('
      'v=>v.section.index===1);m.container.scrollTop='
      'v.element.offsetTop+v.element.offsetHeight-10;',
    );
    await settle(1200);
    final end = reader().position.value.cfi!;
    expect(end, startsWith('epubcfi(/6/4!'));
    expect(
      int.parse(RegExp(r':(\d+)\)$').firstMatch(end)!.group(1)!),
      greaterThan(5000),
      reason: 'bölümün sonu değil: $end',
    );

    // Bölüme gidince ekranın üstünde o bölümün başı durur.
    reader().goToChapter(reader().chapters.value[2]);
    await until(
      () => reader().position.value.chapterTitle == 'Üçüncü Bölüm',
      'kaydırmada üçüncü bölüm',
    );
    await settle(1200);
    final top = await js(
      'var m=rendition.manager;return m.views.all().find('
      'v=>v.section.index===2).position().top-'
      'm.container.getBoundingClientRect().top;',
    );
    expect((top! as num).abs(), lessThan(3), reason: 'bölüm başında değil');

    // Arama sonucu, boşaltılmış komşu bölümde de bulunur.
    reader().goToCfi(hits.last.cfi);
    await until(
      () => reader().position.value.chapterTitle == 'İkinci Bölüm',
      'kaydırmada arama sonucu',
    );
    await settle(1200);
    expect(await reader().pageExcerpt(), isNotEmpty);

    // Kapat; kayıt aynı CFI ile durur ve kitap oradan açılır.
    final last = reader().position.value;
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.pop();
    await settle(1200);
    final saved = await ReadingProgressService().getProgress(book.id);
    expect(saved?.cfi, last.cfi);
    expect(
      container.read(booksProvider).requireValue.single.progressPercent,
      closeTo(last.percent, 1e-9),
    );
    clock.reset();
    await openBook();
    debugPrint('ÖLÇÜM ikinci açılış: ${clock.elapsedMilliseconds} ms');
    expect(reader().position.value.chapterTitle, last.chapterTitle);
    expect(reader().position.value.percent, closeTo(last.percent, 0.02));
    navigator.pop();
    await settle();
  });
}
