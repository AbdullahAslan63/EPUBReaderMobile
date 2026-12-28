import 'dart:async';
import 'dart:io';

import 'package:epub_kutuphanesi/models/book.dart';
import 'package:epub_kutuphanesi/screens/reader/book_search_sheet.dart';
import 'package:epub_kutuphanesi/screens/reader/reader_controller.dart';
import 'package:epub_kutuphanesi/services/hive_boxes.dart';
import 'package:epub_kutuphanesi/services/library_service.dart';
import 'package:epub_kutuphanesi/services/reading_progress_service.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
// ignore: implementation_imports
import 'package:flutter_epub_viewer/src/platform/epub_web_view_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../support/fake_paths.dart';

class _FakeEpub extends EpubController {
  final calls = <String>[];
  Map<String, List<EpubSearchResult>> hits = {};

  @override
  void display({String? cfi, String? xpath}) => calls.add('display $cfi');

  @override
  void toProgressPercentage(double progressPercent) =>
      calls.add('percent $progressPercent');

  @override
  Future<List<EpubSearchResult>> search({
    required String query,
    Duration? timeout,
  }) async => hits[query] ?? [];
}

class _FakeWeb implements EpubWebViewController {
  final flow = Completer<Object?>();
  List<dynamic>? flowArgs;

  @override
  Future<dynamic> callMethod(String name, [List<dynamic> args = const []]) =>
      Future.value();

  @override
  Future<dynamic> callAsync(String name, [List<dynamic> args = const []]) {
    flowArgs = args;
    return flow.future;
  }

  @override
  void addHandler(String name, EpubJsHandler callback) {}

  @override
  void dispose() {}
}

EpubLocation _at(String cfi, double progress) =>
    EpubLocation(startCfi: cfi, endCfi: cfi, progress: progress);

void main() {
  late Directory dir;
  late LibraryService library;
  late ReadingProgressService progress;
  late _FakeEpub epub;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader_controller_');
    PathProviderPlatform.instance = FakePathProvider(dir.path);
    Hive.init(dir.path);
    await HiveBoxes.openAll();
    library = LibraryService();
    progress = ReadingProgressService();
    epub = _FakeEpub();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  Future<ReaderController> open({
    double percent = 0,
    String? cfi,
    bool scrolls = false,
  }) async {
    final book = Book(
      id: 'k',
      title: 'Kitap',
      author: 'Yazar',
      filePath: '${dir.path}/epubs/k.epub',
      addedAt: DateTime(2024),
      progressPercent: percent,
    );
    await library.addBook(book);
    return ReaderController(
      book: book,
      libraryService: library,
      progressService: progress,
      resumeCfi: cfi,
      scrolls: scrolls,
      epubController: epub,
      saveDelay: const Duration(milliseconds: 20),
    );
  }

  test('ardışık sayfalar tek kayıtta, son CFI ile yazılır', () async {
    final reader = await open();
    reader.onLocationsReady();
    reader.onRelocated(_at('epubcfi(/6/2!/4/2)', 0.1));
    reader.onRelocated(_at('epubcfi(/6/4!/4/2)', 0.2));
    expect(await progress.getProgress('k'), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final saved = await progress.getProgress('k');
    expect(saved?.cfi, 'epubcfi(/6/4!/4/2)');
    expect(saved?.percent, 0.2);
    await reader.dispose();
  });

  test('kaydırma akışı kurulmadan bildirilen yer kaydedilmez', () async {
    const saved = 'epubcfi(/6/8!/4/2)';
    final web = _FakeWeb();
    epub.webViewController = web;
    final reader = await open(percent: 0.6, cfi: saved, scrolls: true);
    final prepared = reader.preparePage();
    reader.onRelocated(_at('epubcfi(/6/2!/4/2)', 0));
    expect(reader.ready.value, isFalse);
    expect(reader.position.value.cfi, saved);
    expect(web.flowArgs, [saved]);

    web.flow.complete(true);
    await prepared;
    reader.onRelocated(_at(saved, 0));
    expect(reader.ready.value, isTrue);
    await reader.dispose();
    expect((await progress.getProgress('k'))?.cfi, saved);
  });

  test('kapanışta bekleyen konum yazılır', () async {
    final reader = await open();
    reader.onRelocated(_at('epubcfi(/6/8!/4/2)', 0));
    await reader.dispose();
    expect((await progress.getProgress('k'))?.cfi, 'epubcfi(/6/8!/4/2)');
  });

  test('konumlar hazır değilken bilinen yüzde sıfırlanmaz', () async {
    final reader = await open(percent: 0.6, cfi: 'epubcfi(/6/8!/4/2)');
    reader.onRelocated(_at('epubcfi(/6/8!/4/4)', 0));
    expect(reader.position.value.percent, 0.6);
    await reader.dispose();
  });

  test('CFI yoksa yüzdeye gidilir; baştaki yer kaydedilmez', () async {
    final reader = await open(percent: 0.5);
    reader.onRelocated(_at('epubcfi(/6/2!/4/2)', 0));
    await reader.flush();
    expect(await progress.getProgress('k'), isNull);
    reader.onLocationsReady();
    expect(epub.calls, ['percent 0.5']);
    reader.onRelocated(_at('epubcfi(/6/20!/4/2)', 0.5));
    await reader.dispose();
    expect((await progress.getProgress('k'))?.percent, 0.5);
  });

  test('sıçramadan sonra önceki yere dönülür', () async {
    final reader = await open();
    reader.onLocationsReady();
    reader.onRelocated(_at('epubcfi(/6/4!/4/2)', 0.2));
    reader.goToPercent(0.8);
    expect(reader.returnTo.value?.cfi, 'epubcfi(/6/4!/4/2)');
    reader.goBack();
    expect(epub.calls.last, 'display epubcfi(/6/4!/4/2)');
    expect(reader.returnTo.value, isNull);
    await reader.dispose();
  });

  test('okurken değişen başlık ezilmez, silinen kitap geri gelmez', () async {
    final reader = await open();
    final renamed = (await library.getBook('k'))!.copyWith(title: 'Yeni ad');
    await library.updateBook(renamed);
    reader.onRelocated(_at('epubcfi(/6/4!/4/2)', 0.2));
    await reader.flush();
    expect((await library.getBook('k'))?.title, 'Yeni ad');

    await library.removeRecords('k');
    reader.onRelocated(_at('epubcfi(/6/6!/4/2)', 0.3));
    await reader.dispose();
    expect(await library.getBook('k'), isNull);
  });

  test('Türkçe büyük harfli geçişler de bulunur ve sıralanır', () async {
    final reader = await open();
    EpubSearchResult hit(String cfi, String excerpt) =>
        EpubSearchResult(cfi: cfi, excerpt: excerpt);
    epub.hits = {
      'ışık': [hit('epubcfi(/6/8!/4/2)', 'bir ışık')],
      'IŞIK': [hit('epubcfi(/6/4!/4/2)', 'IŞIK')],
    };
    final results = await reader.search('ışık');
    expect(results.map((r) => r.excerpt), ['IŞIK', 'bir ışık']);
    await reader.dispose();
  });

  test('arama vurgusu Türkçe harflerde doğru yeri işaretler', () {
    final spans = highlightMatches('Eski IŞIK söndü', 'ışık');
    expect(spans.map((s) => s.text), ['Eski ', 'IŞIK', ' söndü']);
    expect(spans[1].style, isNotNull);
  });
}
