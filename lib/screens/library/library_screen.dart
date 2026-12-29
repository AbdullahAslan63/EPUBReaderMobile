import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../models/book.dart';
import '../../providers/library_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/book_share_service.dart';
import '../../services/epub_import_service.dart';
import '../../services/opened_files_service.dart';
import '../../widgets/app_page_header.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/search_field.dart';
import '../reader/book_open_route.dart';
import '../reader/reader_screen.dart';
import 'book_details_sheet.dart';
import 'book_rows.dart';
import 'book_shelf.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  var _importing = false;
  var _receiving = false;
  final _searchController = TextEditingController();
  late final OpenedFilesService _openedFiles;

  @override
  void initState() {
    super.initState();
    _openedFiles = ref.read(openedFilesServiceProvider)
      ..listen(() => unawaited(_receive()));
    // Uygulama bir dosyayla açılmış olabilir.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_receive()));
  }

  @override
  void dispose() {
    _openedFiles.listen(null);
    _searchController.dispose();
    super.dispose();
  }

  void _say(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final summary = await ref.read(booksProvider.notifier).importBooks();
      if (!summary.cancelled) _say(summary.message);
    } catch (_) {
      _say('Kitap eklenemedi. Dosyayı başka bir klasörden deneyin.');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Başka uygulamadan "Şiraze ile aç" denen kitapları ekler, sonuncuyu açar.
  Future<void> _receive() async {
    // Sürerken gelen dosyayı aşağıdaki döngü alır.
    if (_receiving) return;
    _receiving = true;
    Book? latest;
    try {
      while (mounted) {
        final files = await _openedFiles.take();
        if (files.isEmpty || !mounted) break;
        setState(() => _importing = true);
        for (final file in files) {
          try {
            latest = await ref.read(booksProvider.notifier).addOpenedFile(file);
          } on EpubImportException catch (e) {
            _say('“${file.name}” açılamadı: ${e.message}');
          } catch (_) {
            _say('“${file.name}” açılamadı.');
          } finally {
            await _openedFiles.discard(file);
          }
        }
      }
    } finally {
      _receiving = false;
      if (mounted) setState(() => _importing = false);
    }
    if (latest == null || !mounted) return;
    // Açık okuyucu veya panel kapanır; geri dönünce kitaplık görünür.
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref.read(navigationIndexProvider.notifier).state = 0;
    await _open(latest, null);
  }

  Future<void> _share(Book book) async {
    final box = context.findRenderObject() as RenderBox?;
    try {
      await ref
          .read(bookShareServiceProvider)
          .share(
            book,
            origin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size,
          );
    } catch (_) {
      _say('Kitap paylaşılamadı. Depolama alanını kontrol edin.');
    }
  }

  Future<void> _open(Book book, Rect? origin) async {
    if (book.isConverting) {
      _say('Bu kitap hâlâ dönüştürülüyor. Bitince buradan açabilirsiniz.');
      return;
    }
    if (book.isFailed) {
      await ref.read(booksProvider.notifier).retryConversion(book);
      _say('Dönüşüm yeniden başlatıldı.');
      return;
    }
    var target = book;
    if (book.fileMissing) {
      final restored = await _reimport(book);
      if (restored == null || !restored.isReady) return;
      target = restored;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      bookOpenRoute(
        context,
        book: target,
        origin: origin,
        child: ReaderScreen(bookId: target.id),
      ),
    );
  }

  Future<Book?> _reimport(Book book) async {
    final ok = await showConfirmSheet(
      context: context,
      title: 'Kitabın dosyası bulunamadı',
      message:
          '“${book.title}” cihazdan silinmiş görünüyor. Aynı dosyayı yeniden '
          'seçerseniz işaretleriniz ve ilerlemeniz korunur.',
      confirmLabel: 'Dosya seç',
    );
    if (!ok) return null;
    try {
      return await ref.read(booksProvider.notifier).reimportMissingFile(book);
    } on EpubImportException catch (e) {
      _say(e.message);
      return null;
    }
  }

  Future<void> _details(Book book) async {
    final action = await showBookDetails(context, book);
    if (action == null || !mounted) return;
    final books = ref.read(booksProvider.notifier);
    switch (action) {
      case BookAction.open:
        await _open(book, null);
      case BookAction.share:
        await _share(book);
      case BookAction.edit:
        final values = await showBookDetailsSheet(
          context,
          title: book.title,
          author: book.author == 'Bilinmeyen' ? '' : book.author,
        );
        if (values == null) return;
        await books.rename(book, title: values.title, author: values.author);
      case BookAction.delete:
        await _delete(book);
    }
  }

  Future<void> _delete(Book book) async {
    final books = ref.read(booksProvider.notifier);
    final removed = await books.removeBook(book);
    if (removed == null || !mounted) return;
    var undone = false;
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    final bar = messenger.showSnackBar(
      SnackBar(
        content: Text('“${book.title}” silindi'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Geri al',
          onPressed: () {
            undone = true;
            unawaited(books.undoRemoval(removed));
          },
        ),
      ),
    );
    await bar.closed;
    if (!undone) await books.finishRemoval(removed);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(conversionNoticeProvider, (_, next) {
      if (next == null || next.isEmpty) return;
      _say(next);
      ref.read(conversionNoticeProvider.notifier).state = null;
    });

    final booksAsync = ref.watch(booksProvider);
    final hasBooks = booksAsync.valueOrNull?.isNotEmpty ?? false;
    return Column(
      children: [
        AppPageHeader(
          title: 'Kitaplık',
          actions: [
            if (hasBooks) const _ViewMenu(),
            IconButton(
              tooltip: _importing ? 'Ekleniyor' : 'Kitap ekle',
              onPressed: _importing ? null : _import,
              icon: _importing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Icon(Icons.add),
            ),
          ],
        ),
        Expanded(
          child: booksAsync.when(
            skipLoadingOnReload: true,
            loading: () => const SizedBox.shrink(),
            error: (_, _) => EmptyState(
              title: 'Kitaplık açılamadı',
              message: 'Kitaplarınız cihazda duruyor. Yeniden deneyin.',
              actionLabel: 'Yeniden dene',
              onAction: () => ref.invalidate(booksProvider),
            ),
            data: (books) => books.isEmpty
                ? EmptyState(
                    title: 'Rafınız boş',
                    message:
                        'EPUB dosyaları hemen açılır. PDF seçerseniz sunucuda '
                        'EPUB’a çevrilir, sonra çevrimdışı okunur.',
                    actionLabel: 'Kitap ekle',
                    onAction: _importing ? null : _import,
                  )
                : _books(),
          ),
        ),
      ],
    );
  }

  Widget _books() {
    final books = ref.watch(visibleBooksProvider);
    final progress = ref.watch(conversionProgressProvider);
    final searching = ref.watch(librarySearchQueryProvider).trim().isNotEmpty;
    final latest = ref.watch(continueReadingProvider);
    final view =
        ref.watch(
          appSettingsProvider.select((s) => s.valueOrNull?.libraryView),
        ) ??
        LibraryView.shelf;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SearchField(
              controller: _searchController,
              hint: 'Başlık veya yazar ara',
              onChanged: (value) =>
                  ref.read(librarySearchQueryProvider.notifier).state = value,
            ),
          ),
        ),
        if (books.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              title: 'Eşleşen kitap yok',
              message: 'Başlığın veya yazarın bir bölümünü yazmayı deneyin.',
              actionLabel: 'Aramayı temizle',
              onAction: () {
                _searchController.clear();
                ref.read(librarySearchQueryProvider.notifier).state = '';
              },
            ),
          )
        else
          switch (view) {
            LibraryView.shelf => BookShelf(
              books: books,
              progress: progress,
              faceOut: searching ? null : latest?.id,
              onOpen: _open,
              onDetails: _details,
            ),
            LibraryView.grid => BookGrid(
              books: books,
              progress: progress,
              onOpen: _open,
              onDetails: _details,
            ),
            LibraryView.list => BookList(
              books: books,
              progress: progress,
              onOpen: _open,
              onDetails: _details,
            ),
          },
        // Listede her satırın düğmesi var; ötekilerde menü görünmez.
        if (books.isNotEmpty && view != LibraryView.list)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              child: Text(
                BookShareService.supported
                    ? 'Adını değiştirmek veya paylaşmak için kitaba basılı '
                          'tutun.'
                    : 'Adını değiştirmek için kitaba basılı tutun.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
      ],
    );
  }
}

class _ViewMenu extends ConsumerWidget {
  const _ViewMenu();

  static const _views = {
    LibraryView.shelf: 'Raf',
    LibraryView.grid: 'Kapaklar',
    LibraryView.list: 'Liste',
  };
  static const _sorts = {
    LibrarySort.recent: 'Son okunan',
    LibrarySort.added: 'Son eklenen',
    LibrarySort.title: 'Ada göre',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(appSettingsProvider).valueOrNull ?? const AppSettings();
    final heading = Theme.of(context).textTheme.labelMedium;
    PopupMenuEntry<Object> title(String text) => PopupMenuItem(
      enabled: false,
      height: 36,
      child: Text(text, style: heading),
    );
    return PopupMenuButton<Object>(
      tooltip: 'Görünüm ve sıralama',
      icon: const Icon(Icons.sort),
      onSelected: (value) => ref
          .read(appSettingsProvider.notifier)
          .change(
            (current) => switch (value) {
              final LibraryView view => current.copyWith(libraryView: view),
              final LibrarySort sort => current.copyWith(librarySort: sort),
              _ => current,
            },
          ),
      itemBuilder: (context) => [
        title('Görünüm'),
        for (final entry in _views.entries)
          CheckedPopupMenuItem(
            value: entry.key,
            checked: settings.libraryView == entry.key,
            child: Text(entry.value),
          ),
        const PopupMenuDivider(),
        title('Sıralama'),
        for (final entry in _sorts.entries)
          CheckedPopupMenuItem(
            value: entry.key,
            checked: settings.librarySort == entry.key,
            child: Text(entry.value),
          ),
      ],
    );
  }
}
