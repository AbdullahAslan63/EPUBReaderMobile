import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/book.dart';
import '../../models/bookmark.dart';
import '../../providers/bookmarks_provider.dart';
import '../../providers/library_provider.dart';
import '../../widgets/app_page_header.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/book_cover.dart';
import '../../widgets/empty_state.dart';
import '../reader/reader_screen.dart';

class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marks = ref.watch(bookmarksProvider);
    final books = {
      for (final book in ref.watch(booksProvider).valueOrNull ?? <Book>[])
        book.id: book,
    };
    return Column(
      children: [
        const AppPageHeader(title: 'İşaretler'),
        Expanded(
          child: marks.when(
            skipLoadingOnReload: true,
            loading: () => const SizedBox.shrink(),
            error: (_, _) => EmptyState(
              title: 'İşaretler açılamadı',
              message: 'İşaretleriniz cihazda duruyor. Yeniden deneyin.',
              actionLabel: 'Yeniden dene',
              onAction: () => ref.invalidate(bookmarksProvider),
            ),
            data: (all) {
              final visible = all
                  .where((mark) => books.containsKey(mark.bookId))
                  .toList();
              if (visible.isEmpty) {
                return const EmptyState(
                  title: 'Henüz işaret yok',
                  message:
                      'Okurken sayfanın ortasına dokunup “İşaretle”yi seçin. '
                      'Sayfanın ilk cümlesi ve notunuz burada görünür.',
                );
              }
              // Kitap başlığı ve işaretler tek listede; uzun listede yalnızca
              // görünen satırlar kurulur.
              final rows = <Object>[];
              final grouped = <String, List<Bookmark>>{};
              for (final mark in visible) {
                grouped.putIfAbsent(mark.bookId, () => []).add(mark);
              }
              grouped.forEach((id, items) {
                rows.add(books[id]!);
                rows.addAll(items);
              });
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 32),
                itemCount: rows.length,
                itemBuilder: (context, index) => switch (rows[index]) {
                  final Book book => _BookHeading(book: book),
                  final Bookmark mark => _BookmarkRow(
                    key: ValueKey(mark.id),
                    mark: mark,
                    book: books[mark.bookId]!,
                  ),
                  _ => const SizedBox.shrink(),
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BookHeading extends StatelessWidget {
  const _BookHeading({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 6),
      child: Row(
        children: [
          BookCover(book: book, width: 30, height: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ],
      ),
    );
  }
}

class _BookmarkRow extends ConsumerWidget {
  const _BookmarkRow({super.key, required this.mark, required this.book});

  final Bookmark mark;
  final Book book;

  void _open(BuildContext context) {
    if (!book.isReady || book.fileMissing) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kitabın dosyası yok. Kitaplıktan yeniden ekleyin.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReaderScreen(bookId: mark.bookId, initialCfiOverride: mark.cfi),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final note = await showNoteSheet(
      context,
      title: 'Notu düzenle',
      initial: mark.note ?? '',
    );
    if (note == null) return;
    await ref
        .read(bookmarksProvider.notifier)
        .put(mark.copyWith(note: note.isEmpty ? null : note));
  }

  void _delete(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(bookmarksProvider.notifier);
    notifier.deleteBookmark(mark.id);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('İşaret silindi'),
          persist: false,
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () => notifier.put(mark),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final note = mark.note?.trim() ?? '';
    final excerpt = mark.excerpt?.trim() ?? '';
    final place = [
      if (mark.chapterTitle?.trim().isNotEmpty ?? false) mark.chapterTitle!,
      _date(mark.createdAt),
    ].join(', ');
    return Dismissible(
      key: ValueKey(mark.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => _delete(context, ref),
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (note.isNotEmpty)
                      Text(note, style: theme.textTheme.titleMedium),
                    if (excerpt.isNotEmpty)
                      Text(
                        excerpt,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge!.copyWith(
                          fontFamily: 'Literata',
                        ),
                      )
                    else if (note.isEmpty)
                      Text(
                        'İşaretli sayfa',
                        style: theme.textTheme.titleMedium,
                      ),
                    const SizedBox(height: 4),
                    Text(place, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              PopupMenuButton<bool>(
                tooltip: 'İşaret seçenekleri',
                onSelected: (edit) =>
                    edit ? _edit(context, ref) : _delete(context, ref),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: true, child: Text('Notu düzenle')),
                  PopupMenuItem(value: false, child: Text('İşareti sil')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _months = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static String _date(DateTime at) {
    final year = at.year == DateTime.now().year ? '' : ' ${at.year}';
    return '${at.day} ${_months[at.month - 1]}$year';
  }
}
