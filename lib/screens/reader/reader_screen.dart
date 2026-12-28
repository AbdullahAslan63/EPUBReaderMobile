import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../models/app_settings.dart';
import '../../models/book.dart';
import '../../providers/bookmarks_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/settings_provider.dart';
import '../../theme/app_tokens.dart';
import '../../theme/cloth_palette.dart';
import '../../theme/reading_palette.dart';
import '../../utils/font_size_limits.dart';
import '../../widgets/app_page_header.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/book_cover.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/reading_style_controls.dart';
import 'book_open_route.dart';
import 'book_search_sheet.dart';
import 'contents_sheet.dart';
import 'page_gestures.dart';
import 'reader_chrome.dart';
import 'reader_controller.dart';
import 'reading_css.dart';

/// Paket yalnızca bu platformlarda çalışır.
bool get readerSupported =>
    kIsWeb || Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.bookId,
    this.initialCfiOverride,
  });

  final String bookId;
  final String? initialCfiOverride;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  ReaderController? _controller;
  Book? _book;
  String? _error;
  List<Map<String, String>> _faces = const [];

  /// Sayfaya en son uygulanan görünüm.
  AppSettings? _applied;
  ReadingPalette? _appliedPalette;
  Timer? _styleTimer;

  final _chrome = ValueNotifier(false);
  final _pinchSize = ValueNotifier<double?>(null);
  final _searchMemory = BookSearchMemory();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bootstrap());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(_controller?.flush() ?? Future<void>.value());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _styleTimer?.cancel();
    unawaited(_controller?.dispose() ?? Future<void>.value());
    if (_controller != null) unawaited(_keepAwake(false));
    _chrome.dispose();
    _pinchSize.dispose();
    super.dispose();
  }

  static Future<void> _keepAwake(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // Ekranın açık kalması okuma için şart değil.
    }
  }

  Future<void> _bootstrap() async {
    // Sayfa kapandıktan sonraki son kayıt da kitaplığa yansısın.
    final books = ref.read(booksProvider.notifier);
    try {
      final library = ref.read(libraryServiceProvider);
      final book = await library.getBook(widget.bookId);
      final problem = switch (book) {
        null => 'Kitap bulunamadı.',
        Book(isConverting: true) => 'Dönüşüm bitmeden kitap açılamaz.',
        Book(isFailed: true) => 'Bu PDF EPUB’a dönüştürülemedi.',
        _ when !readerSupported =>
          'Okuma ekranı bu bilgisayarda çalışmıyor. Kitabı Android, iOS veya '
              'macOS cihazınızda açabilirsiniz.',
        _ when book.filePath.isEmpty || !File(book.filePath).existsSync() =>
          'EPUB dosyası bulunamadı.',
        _ => null,
      };
      if (problem != null) {
        if (mounted) setState(() => _error = problem);
        return;
      }
      final settings = await ref.read(appSettingsProvider.future);
      final faces = await ReadingCss.loadFaces(settings.readingFont);
      final controller = await ReaderController.open(
        book: book!,
        library: library,
        progress: ref.read(readingProgressServiceProvider),
        startCfi: widget.initialCfiOverride,
        scrolls: !settings.paginated,
        onBookUpdated: books.upsert,
      );
      if (!mounted) {
        await controller.dispose();
        return;
      }
      unawaited(_keepAwake(true));
      setState(() {
        _book = controller.book;
        _controller = controller;
        _faces = faces;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Kitap açılamadı. Yeniden deneyin.');
      }
    }
  }

  ReadingPalette _palette(AppSettings settings) =>
      ReadingPalette.of(settings.readingTheme, Theme.of(context).brightness);

  /// Görünüm değişikliğini sayfaya kısa bir beklemeyle uygular; kaydırıcı
  /// sürüklenirken her ara değer kitabı yeniden bölmez.
  void _syncStyle(AppSettings settings, ReadingPalette palette) {
    final before = _applied;
    if (before == null) {
      _applied = settings;
      _appliedPalette = palette;
      return;
    }
    if (before.paginated != settings.paginated) {
      // Görüntüleyici yeni düzenle ve yeni stille baştan kurulur.
      _applied = settings;
      _appliedPalette = palette;
      return;
    }
    if (_sameStyle(before, settings) && _appliedPalette == palette) return;
    _styleTimer?.cancel();
    _styleTimer = Timer(const Duration(milliseconds: 90), () async {
      final fontChanged = before.readingFont != settings.readingFont;
      if (fontChanged) {
        _faces = await ReadingCss.loadFaces(settings.readingFont);
      }
      if (!mounted) return;
      _applied = settings;
      _appliedPalette = palette;
      await _controller?.applyStyle(
        rules: ReadingCss(settings: settings, palette: palette).rules(),
        fontFaces: fontChanged ? _faces : null,
        fontSize: settings.fontSize,
        reflow: !_sameStyle(before, settings, ignoreTheme: true),
      );
    });
  }

  static bool _sameStyle(
    AppSettings a,
    AppSettings b, {
    bool ignoreTheme = false,
  }) =>
      a.fontSize == b.fontSize &&
      a.lineHeight == b.lineHeight &&
      a.justify == b.justify &&
      a.readingFont == b.readingFont &&
      (ignoreTheme || a.readingTheme == b.readingTheme);

  Future<T?> _sheet<T>(SheetTheme theme, Widget child) =>
      showAppSheet<T>(context, theme: theme, builder: (_) => child);

  Future<void> _openContents(SheetTheme theme) async {
    final controller = _controller!;
    final chapter = await _sheet<EpubChapter>(
      theme,
      ContentsSheet(
        chapters: controller.chapters.value,
        active: controller.position.value.chapter,
      ),
    );
    if (chapter != null) controller.goToChapter(chapter);
  }

  Future<void> _openSearch(SheetTheme theme) async {
    final controller = _controller!;
    final cfi = await _sheet<String>(
      theme,
      BookSearchSheet(controller: controller, memory: _searchMemory),
    );
    if (cfi == null) return;
    controller.goToCfi(cfi);
    _chrome.value = false;
  }

  Future<void> _addBookmark(SheetTheme theme) async {
    final controller = _controller!;
    final place = controller.position.value;
    final cfi = place.cfi;
    if (cfi == null) return;
    final excerpt = controller.pageExcerpt();
    final note = await showNoteSheet(context, title: 'İşaretle', theme: theme);
    if (note == null) return;
    await ref
        .read(bookmarksProvider.notifier)
        .addBookmark(
          bookId: widget.bookId,
          cfi: cfi,
          note: note.isEmpty ? null : note,
          excerpt: await excerpt,
          chapterTitle: place.chapterTitle,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('İşaret eklendi'),
          // Okuyucu denetimlerinin üstünde durduğu için kısa kalır.
          duration: Duration(milliseconds: 1600),
        ),
      );
  }

  /// Panel açıkken sayfa görünür kalır; değişiklik arkada izlenir.
  Future<void> _openAppearance(Cloth cloth) async {
    _chrome.value = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      barrierColor: Colors.transparent,
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * 0.52,
      ),
      builder: (_) => _AppearanceSheet(cloth: cloth),
    );
  }

  Future<void> _showFootnote(SheetTheme theme, EpubFootnote note) async {
    final open = await _sheet<bool>(theme, _FootnoteSheet(note: note));
    if (open ?? false) _controller?.goToCfi(note.href);
  }

  void _finishPinch(double size) {
    _pinchSize.value = null;
    unawaited(
      ref
          .read(appSettingsProvider.notifier)
          .change((current) => current.copyWith(fontSize: size)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final controller = _controller;
    if (_error != null) return _ReaderProblem(message: _error!);

    final settings =
        ref.watch(appSettingsProvider).valueOrNull ?? const AppSettings();
    final palette = _palette(settings);
    if (book == null || controller == null) {
      final known = ref
          .read(booksProvider)
          .valueOrNull
          ?.where((item) => item.id == widget.bookId)
          .firstOrNull;
      return ColoredBox(
        color: palette.background,
        child: known == null ? null : _CoverVeil(book: known),
      );
    }

    if (_applied != null && _applied!.paginated != settings.paginated) {
      scheduleMicrotask(
        () => controller.prepareReload(scrolls: !settings.paginated),
      );
    }
    _syncStyle(settings, palette);
    final cloth = ClothPalette.of(id: book.id, index: book.clothIndex);
    final theme = palette.chrome(cloth);
    ThemeData sheetTheme(Brightness app) =>
        ReadingPalette.of(settings.readingTheme, app).chrome(cloth);
    final insets = MediaQuery.viewPaddingOf(context);
    final page = EdgeInsets.fromLTRB(
      insets.left + settings.margin,
      insets.top + 10,
      insets.right + settings.margin,
      insets.bottom + _PageFoot.height,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (palette.brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
      child: Theme(
        data: theme,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                controller.turnPage(forward: true),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                controller.turnPage(forward: false),
            const SingleActivator(LogicalKeyboardKey.space): () =>
                controller.turnPage(forward: true),
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: palette.background,
              resizeToAvoidBottomInset: false,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  PageGestures(
                    page: page,
                    fontSize: settings.fontSize,
                    turnsPages: settings.paginated,
                    touchesLink: controller.touchesLink,
                    onTurn: (forward) => controller.turnPage(forward: forward),
                    onToggleChrome: () => _chrome.value = !_chrome.value,
                    onPinch: (size) => _pinchSize.value = size,
                    onPinchEnd: _finishPinch,
                    child: Padding(
                      padding: page,
                      child: _viewer(
                        book,
                        controller,
                        settings,
                        palette,
                        sheetTheme,
                      ),
                    ),
                  ),
                  Positioned(
                    left: page.left,
                    right: page.right,
                    bottom: insets.bottom,
                    child: _PageFoot(controller: controller),
                  ),
                  _PinchLabel(size: _pinchSize),
                  ReaderChrome(
                    controller: controller,
                    visible: _chrome,
                    onContents: () => _openContents(sheetTheme),
                    onSearch: () => _openSearch(sheetTheme),
                    onBookmark: () => _addBookmark(sheetTheme),
                    onAppearance: () => _openAppearance(cloth),
                  ),
                  ValueListenableBuilder(
                    valueListenable: controller.ready,
                    builder: (context, ready, child) => IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: ready ? 0 : 1,
                        duration: AppTokens.motion(
                          context,
                          const Duration(milliseconds: 260),
                        ),
                        child: child,
                      ),
                    ),
                    child: ColoredBox(
                      color: palette.background,
                      child: _CoverVeil(book: book),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _viewer(
    Book book,
    ReaderController controller,
    AppSettings settings,
    ReadingPalette palette,
    SheetTheme theme,
  ) {
    return EpubViewer(
      // Sayfa/kaydırma değişince web görünümünün kaydırma ayarı da değişir;
      // bu yalnızca yeni görünümle olur.
      key: ValueKey(settings.paginated),
      epubController: controller.epubController,
      epubSource: EpubSource.fromFile(File(book.filePath)),
      initialCfi: controller.position.value.cfi,
      initialLocations: controller.locationsJson,
      displaySettings: EpubDisplaySettings(
        flow: settings.paginated ? EpubFlow.paginated : EpubFlow.scrolled,
        snap: settings.paginated,
        // Android'de paket, bu kapalıyken yatay parmak algılayıcısı kurar ve
        // her parmak hareketini iptal eder; metin aşağı kaymaz. snap kapalı
        // olduğundan başka etkisi yoktur.
        useSnapAnimationAndroid: !settings.paginated,
        fontSize: settings.fontSize.round(),
        // foregroundColor verilmez: verilince paket yükleme sonunda temayı
        // customCss olmadan yeniden kaydedip okuma stilini siler. Metin
        // rengi ReadingCss içindedir.
        theme: EpubTheme.custom(
          backgroundDecoration: BoxDecoration(color: palette.background),
          customCss: ReadingCss(
            settings: settings,
            palette: palette,
            fontFaces: _faces,
          ).rules(),
        ),
      ),
      onEpubLoaded: controller.preparePage,
      onRelocated: controller.onRelocated,
      onChaptersLoaded: controller.onChaptersLoaded,
      onLocationsGenerated: controller.onLocationsGenerated,
      onLocationLoaded: controller.onLocationsReady,
      onFootnoteTapped: (note) => _showFootnote(theme, note),
      onLoadError: (_) {
        if (mounted) {
          setState(
            () => _error =
                'Bu EPUB açılamadı. Dosya bozuk olabilir; kitabı silip '
                'yeniden eklemeyi deneyin.',
          );
        }
      },
    );
  }
}

class _ReaderProblem extends StatelessWidget {
  const _ReaderProblem({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            title: 'Okuma',
            leading: IconButton(
              tooltip: 'Geri',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back),
            ),
          ),
          Expanded(
            child: EmptyState(title: 'Kitap açılamıyor', message: message),
          ),
        ],
      ),
    );
  }
}

/// Kitap yüklenirken açılış hareketinin bıraktığı yerde duran kapak.
class _CoverVeil extends StatelessWidget {
  const _CoverVeil({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final rect = openedCoverRect(MediaQuery.sizeOf(context));
    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect,
          child: BookCover(book: book, width: rect.width, height: rect.height),
        ),
      ],
    );
  }
}

/// Sayfanın altındaki sessiz bilgi satırı: bölüm ve yüzde.
class _PageFoot extends StatelessWidget {
  const _PageFoot({required this.controller});

  static const height = 30.0;

  final ReaderController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return IgnorePointer(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SizedBox(
          height: height,
          child: ValueListenableBuilder(
            valueListenable: controller.position,
            builder: (context, place, _) => Row(
              children: [
                Expanded(
                  child: Text(
                    place.chapterTitle ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                const SizedBox(width: 12),
                Text('%${(place.percent * 100).round()}', style: style),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PinchLabel extends StatelessWidget {
  const _PinchLabel({required this.size});

  final ValueNotifier<double?> size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: size,
      builder: (context, value, _) => value == null
          ? const SizedBox.shrink()
          : Center(
              child: IgnorePointer(
                child: ColoredBox(
                  color: scheme.onSurface,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'Aa',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: scheme.surface,
                        fontSize: FontSizeLimits.clamp(value),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _AppearanceSheet extends ConsumerWidget {
  const _AppearanceSheet({required this.cloth});

  final Cloth cloth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(appSettingsProvider).valueOrNull ?? const AppSettings();
    final notifier = ref.read(appSettingsProvider.notifier);
    final theme = ReadingPalette.of(
      settings.readingTheme,
      Theme.of(context).brightness,
    ).chrome(cloth);
    return Theme(
      data: theme,
      child: Material(
        color: theme.colorScheme.surface,
        shape: Border(top: BorderSide(color: theme.colorScheme.outline)),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: ReadingStyleControls(
              settings: settings,
              onPreview: notifier.preview,
              onChanged: notifier.save,
            ),
          ),
        ),
      ),
    );
  }
}

class _FootnoteSheet extends StatelessWidget {
  const _FootnoteSheet({required this.note});

  final EpubFootnote note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              note.linkText.isEmpty ? 'Dipnot' : 'Dipnot ${note.linkText}',
              style: text.titleSmall,
            ),
            const SizedBox(height: 8),
            Text(
              note.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
              style: text.bodyLarge!.copyWith(
                fontFamily: 'Literata',
                fontFamilyFallback: const ['Amiri'],
                height: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Nota git'),
            ),
          ],
        ),
      ),
    );
  }
}
