import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';

import '../../models/book.dart';
import '../../models/reading_progress.dart';
import '../../services/epub_inspector.dart';
import '../../services/library_service.dart';
import '../../services/reading_progress_service.dart';
import '../../utils/chapter_index.dart';
import '../../utils/resume_cfi.dart';
import '../../utils/turkish_text.dart';
import 'scroll_flow.dart';

/// Okurun kitaptaki yeri.
@immutable
class ReaderPosition {
  const ReaderPosition({this.cfi, this.percent = 0, this.chapter});

  final String? cfi;
  final double percent;
  final EpubChapter? chapter;

  String? get chapterTitle {
    final title = chapter?.title.trim();
    return title == null || title.isEmpty ? null : title;
  }
}

/// Okuma iş mantığı — widget dışında (AGENTS.md).
///
/// CFI doğruluk kaynağı: [ReadingProgressService] (progress Hive box).
/// [Book.lastCfi] / [Book.progressPercent] kitaplık listesi için denormalize
/// ayna. Durum parça parça yayınlanır; sayfa çevirmek ekranı yeniden kurmaz.
class ReaderController {
  ReaderController({
    required this.book,
    required LibraryService libraryService,
    required ReadingProgressService progressService,
    String? startCfi,
    String? resumeCfi,
    bool scrolls = false,
    this.onBookUpdated,
    this.saveDelay = const Duration(milliseconds: 600),
    EpubController? epubController,
  }) : _library = libraryService,
       _progress = progressService,
       _placing = scrolls,
       initialCfi = startCfi ?? resumeCfi,
       epubController = epubController ?? EpubController(),
       position = ValueNotifier(
         ReaderPosition(
           cfi: startCfi ?? resumeCfi,
           percent: book.progressPercent,
         ),
       ) {
    // Dosya yenilendiyse CFI yoktur ama yüzde bilinir: konumlar hazır olunca
    // o yüzdeye gidilir, o ana kadar baştaki konum kaydedilmez.
    // Büyük kitapta arama paketin 20 sn sınırını aşabilir.
    this.epubController.requestTimeout = const Duration(seconds: 90);
    if (initialCfi == null && book.progressPercent > 0.005) {
      _pendingPercent = book.progressPercent;
    }
  }

  /// Kaydı okuyup denetleyiciyi hazırlar.
  static Future<ReaderController> open({
    required Book book,
    required LibraryService library,
    required ReadingProgressService progress,
    String? startCfi,
    bool scrolls = false,
    void Function(Book book)? onBookUpdated,
  }) async {
    final saved = await progress.getProgress(book.id);
    final opened = book.copyWith(
      lastOpenedAt: DateTime.now(),
      progressPercent: saved?.percent ?? book.progressPercent,
    );
    await library.updateBook(opened);
    final controller = ReaderController(
      book: opened,
      libraryService: library,
      progressService: progress,
      startCfi: startCfi,
      scrolls: scrolls,
      resumeCfi: resolveResumeCfi(
        progressCfi: saved?.cfi,
        bookLastCfi: book.lastCfi,
      ),
      onBookUpdated: onBookUpdated,
    );
    controller.locationsJson = await progress.getLocations(book.id);
    controller._spine = await controller._loadSpine();
    return controller;
  }

  Book book;
  final LibraryService _library;
  final ReadingProgressService _progress;
  final void Function(Book book)? onBookUpdated;
  final Duration saveDelay;
  final EpubController epubController;
  final String? initialCfi;

  final ValueNotifier<ReaderPosition> position;
  final chapters = ValueNotifier<List<EpubChapter>>(const []);
  final stops = ValueNotifier<List<ChapterStop>>(const []);

  /// Sıçramadan önceki yer; "Önceki yere dön" bunu kullanır.
  final returnTo = ValueNotifier<ReaderPosition?>(null);

  /// İlk sayfa yerleşti mi (yükleme perdesi bunu bekler).
  final ready = ValueNotifier<bool>(false);

  /// Yüzdeler güvenilir mi; konum çubuğu bununla açılır.
  final locationsReady = ValueNotifier<bool>(false);

  String? locationsJson;
  List<String> _spine = const [];
  ChapterIndex _index = ChapterIndex.empty;
  EpubChapter? _lastChosen;
  Timer? _debounce;
  ReadingProgress? _pending;
  double? _pendingPercent;
  String? _anchorCfi;
  Timer? _anchorTimer;

  /// Kaydırma akışı kurulana kadar bildirilen yerler geçicidir; kaydedilmez.
  bool _placing;
  var _disposed = false;

  bool get canScrub => locationsJson != null && locationsJson!.isNotEmpty;

  Future<List<String>> _loadSpine() async {
    final cached = await _progress.getSpine(book.id);
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final spine = await EpubInspector.readSpine(book.filePath);
      await _progress.saveSpine(book.id, spine);
      return spine;
    } catch (_) {
      return const [];
    }
  }

  void onChaptersLoaded(List<EpubChapter> loaded) {
    chapters.value = loaded;
    _index = ChapterIndex(chapters: loaded, spine: _spine);
    stops.value = _index.stops(locationsJson);
    final here = position.value;
    position.value = ReaderPosition(
      cfi: here.cfi,
      percent: here.percent,
      chapter: _chapterAt(here.cfi),
    );
  }

  void onRelocated(EpubLocation location) {
    if (_disposed || _placing) return;
    if (_pendingPercent != null) {
      // Konumlar önbellekteyse sıçrama hemen gelir; perde onu bekler.
      if (!canScrub) ready.value = true;
      return;
    }
    ready.value = true;
    // Konumlar hazır olmadan epub.js 0 bildirir; bilinen yüzde korunur.
    final percent = locationsReady.value
        ? location.progress
        : position.value.percent;
    position.value = ReaderPosition(
      cfi: location.startCfi,
      percent: percent.clamp(0.0, 1.0),
      chapter: _chapterAt(location.startCfi),
    );
    _pending = ReadingProgress(
      bookId: book.id,
      cfi: location.startCfi,
      percent: percent.clamp(0.0, 1.0),
      updatedAt: DateTime.now(),
    );
    _debounce?.cancel();
    _debounce = Timer(saveDelay, flush);
  }

  Future<void> onLocationsGenerated(String json) async {
    if (_disposed) return;
    locationsJson = json;
    stops.value = _index.stops(json);
    await _progress.saveLocations(book.id, json);
  }

  /// Önbellekten de gelse yeni de üretilse yüzdeler artık güvenilirdir.
  void onLocationsReady() {
    if (_disposed) return;
    locationsReady.value = true;
    if (_pendingPercent != null) _jumpToPending();
  }

  /// Görünüm (sayfa/kaydırma) değişince görüntüleyici baştan kurulur.
  void prepareReload({required bool scrolls}) {
    _placing = scrolls;
    locationsReady.value = false;
    ready.value = false;
  }

  void _jumpToPending() {
    final percent = _pendingPercent;
    _pendingPercent = null;
    if (percent != null) epubController.toProgressPercentage(percent);
  }

  EpubChapter? _chapterAt(String? cfi) =>
      _index.chapterAt(cfi, lastChosen: _lastChosen);

  void _rememberPlace() {
    final here = position.value;
    if (here.cfi != null) returnTo.value = here;
  }

  void goToChapter(EpubChapter chapter) {
    if (chapter.href.isEmpty) return;
    _rememberPlace();
    _lastChosen = chapter;
    _pendingPercent = null;
    epubController.display(cfi: chapter.href);
  }

  void goToCfi(String cfi) {
    _rememberPlace();
    _pendingPercent = null;
    epubController.display(cfi: cfi);
  }

  void goToPercent(double percent) {
    if (!locationsReady.value) return;
    _rememberPlace();
    epubController.toProgressPercentage(percent.clamp(0.0, 1.0));
  }

  void turnPage({required bool forward}) {
    forward ? epubController.next() : epubController.prev();
  }

  void goBack() {
    final cfi = returnTo.value?.cfi;
    returnTo.value = null;
    if (cfi != null) epubController.display(cfi: cfi);
  }

  static const _preparePage = """
(function() {
  var viewer = document.getElementById('viewer');
  viewer.style.background = 'transparent';
  viewer.style.height = '100%';
  var manager = rendition && rendition.manager;
  if (!manager || manager._trimmed) return;
  manager._trimmed = true;
  var all = manager.visible.bind(manager);
  manager.visible = function() {
    var views = all();
    if (views.length < 2) return views;
    var box = manager.bounds(), sideways = manager.settings.axis === 'horizontal';
    var kept = views.filter(function(view) {
      var at = view.position();
      var shown = sideways
        ? Math.min(at.right, box.right) - Math.max(at.left, box.left)
        : Math.min(at.bottom, box.bottom) - Math.max(at.top, box.top);
      return shown >= 2;
    });
    return kept.length ? kept : views;
  };
  if (rendition.location) rendition.reportLocation();
})""";

  /// Sayfa kurulunca bir kez çalışır.
  ///
  /// Paketin sayfası beyaz zeminlidir; koyu temada kenarlar parlamasın.
  /// Yüksekliği de yükleme anındaki pencereden alır; web görünümü henüz
  /// yerleşmemişse bu 0'dır ve sayfa yarım ekran aşağı kayar.
  /// Ekran ölçeği kesirliyse komşu bölüm bir pikselden az taşar ve epub.js
  /// bölümün ilk sayfasında konumu önceki bölümden bildirir; o kadar az
  /// görünen bölüm hesaba katılmaz.
  ///
  /// Kaydırma düzeninde ayrıca akış kurulur ve okunan yere dönülür.
  Future<void> preparePage() async {
    final web = epubController.webViewController;
    if (web == null) return;
    unawaited(web.callMethod(_preparePage));
    if (!_placing) return;
    var placed = true;
    try {
      placed =
          await web
              .callAsync(installScrollFlow, [position.value.cfi])
              .timeout(const Duration(seconds: 10)) ==
          true;
    } catch (_) {
      // Akış kurulamazsa kitap epub.js'in kendi kaydırmasıyla okunur.
    }
    if (!placed || _disposed) return;
    if (!identical(web, epubController.webViewController)) return;
    _placing = false;
    unawaited(
      web.callMethod('(function(){if(rendition)rendition.reportLocation();})'),
    );
  }

  static const _applyStyle = """
(function(rules, faces, size, cfi) {
  if (!rendition) return;
  var key = 'user-theme', themes = rendition.themes, old = themes._themes[key];
  var kept = faces || (old && old.rules && old.rules['@font-face']);
  var all = kept ? {'@font-face': kept} : {};
  Object.assign(all, rules);
  themes._themes[key] = {rules: all};
  rendition.getContents().forEach(function(contents) {
    var node = contents._getStylesheetNode(key);
    if (node) node.textContent = '';
    themes.add(key, contents);
  });
  themes.fontSize(size + 'px');
  if (cfi) setTimeout(function() { rendition.display(cfi); }, 80);
})""";

  /// Stili kitabı yeniden yüklemeden değiştirir. epub.js kuralları üst üste
  /// eklediği için önce eski stil boşaltılır. [reflow] ise okunan yere dönülür.
  Future<void> applyStyle({
    required Map<String, dynamic> rules,
    required double fontSize,
    List<Map<String, String>>? fontFaces,
    bool reflow = true,
  }) async {
    final web = epubController.webViewController;
    if (web == null || _disposed) return;
    if (reflow) {
      // Art arda değişikliklerde yer kaymasın: ilk konum çapa olarak kalır.
      _anchorCfi ??= position.value.cfi;
      _anchorTimer?.cancel();
      _anchorTimer = Timer(
        const Duration(milliseconds: 900),
        () => _anchorCfi = null,
      );
    }
    await web.callMethod(_applyStyle, [
      rules,
      fontFaces,
      fontSize.round(),
      reflow ? _anchorCfi : null,
    ]);
  }

  static const _touchesLink = """
(function(x, y) {
  if (!rendition) return false;
  x *= window.innerWidth; y *= window.innerHeight;
  return rendition.getContents().some(function(contents) {
    var frame = contents.document.defaultView.frameElement;
    if (!frame) return false;
    var box = frame.getBoundingClientRect();
    if (x < box.left || x > box.right || y < box.top || y > box.bottom)
      return false;
    var selection = contents.window.getSelection();
    if (selection && !selection.isCollapsed) return true;
    var element = contents.document.elementFromPoint(
      x - box.left, y - box.top);
    return !!(element && element.closest &&
      element.closest('a[href], button, input, audio, video'));
  });
})""";

  /// Dokunulan yerde bağlantı veya açık seçim var mı; varsa dokunuş sayfayı
  /// çevirmez. [x] ve [y] sayfa alanına göre 0–1.
  Future<bool> touchesLink(double x, double y) async {
    try {
      final result = await epubController.webViewController
          ?.callMethod(_touchesLink, [x, y])
          .timeout(const Duration(milliseconds: 400));
      return result == true;
    } catch (_) {
      return false;
    }
  }

  /// epub.js yerelden bağımsız küçük harfe çevirir ("IŞIK" → "işik");
  /// Türkçe büyük harfli biçim ayrıca aranıp sonuçlar birleştirilir.
  Future<List<EpubSearchResult>> search(String query) async {
    final wanted = query.trim();
    if (wanted.length < 2) return const [];
    final variants = {
      wanted.toLowerCase(): wanted,
      turkishUpper(wanted).toLowerCase(): turkishUpper(wanted),
    };
    final found = <String, EpubSearchResult>{};
    for (final variant in variants.values) {
      for (final hit in await epubController.search(query: variant)) {
        found.putIfAbsent(hit.cfi, () => hit);
      }
    }
    final results = found.values.toList();
    if (variants.length > 1) {
      final order = {for (var i = 0; i < results.length; i++) results[i]: i};
      results.sort((a, b) {
        final left = ChapterIndex.spineIndexOfCfi(a.cfi) ?? 0;
        final right = ChapterIndex.spineIndexOfCfi(b.cfi) ?? 0;
        return left != right
            ? left.compareTo(right)
            : order[a]!.compareTo(order[b]!);
      });
    }
    return results;
  }

  String? chapterTitleAt(String cfi) => _index.chapterAt(cfi)?.title.trim();

  static const _pageText = '''
(function() {
  var first = rendition.manager.currentLocation()[0].mapping;
  return getTextFromCfi(first.start, first.end);
})''';

  /// Sayfanın ilk cümlesi; işaret listesinde yeri tanıtır. Ekranda iki bölüm
  /// birden görünüyorsa üstteki okunur; paket iki bölümden aralık alamaz.
  Future<String?> pageExcerpt() async {
    try {
      final page = await epubController.webViewController
          ?.callAsync(_pageText)
          .timeout(const Duration(seconds: 2));
      final text = ((page as Map?)?['text'] as String? ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isEmpty) return null;
      if (text.length <= 160) return text;
      final cut = text.lastIndexOf(' ', 160);
      return '${text.substring(0, cut > 80 ? cut : 160)}…';
    } catch (_) {
      return null;
    }
  }

  /// Bekleyen konumu hemen yazar (arka plana geçiş, kapanış).
  Future<void> flush() async {
    _debounce?.cancel();
    final pending = _pending;
    if (pending == null) return;
    _pending = null;
    // SoT: progress box
    await _progress.saveProgress(pending);
    // Ayna: kitaplıktaki kurdele. Bu sırada düzenlenmiş başlık ezilmez;
    // silinmiş kitap geri yazılmaz.
    final latest = await _library.getBook(book.id);
    if (latest == null) return;
    book = latest.copyWith(
      lastCfi: pending.cfi,
      progressPercent: pending.percent,
      lastOpenedAt: DateTime.now(),
    );
    await _library.updateBook(book);
    onBookUpdated?.call(book);
  }

  Future<void> dispose() async {
    _disposed = true;
    _anchorTimer?.cancel();
    await flush();
    position.dispose();
    chapters.dispose();
    stops.dispose();
    returnTo.dispose();
    ready.dispose();
    locationsReady.dispose();
  }
}
