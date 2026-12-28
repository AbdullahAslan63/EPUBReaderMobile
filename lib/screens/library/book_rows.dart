import 'package:flutter/material.dart';

import '../../models/book.dart';
import '../../services/pdf_conversion_service.dart';
import '../../widgets/book_cover.dart';
import 'book_shelf.dart';

/// Kitabın durumunu tek satırda anlatır.
({String text, bool isError}) bookStatus(
  Book book,
  ConversionProgress? progress,
) {
  switch (book.conversionStatus) {
    case ConversionStatus.converting:
      return (text: progress?.label ?? 'Dönüştürülüyor', isError: false);
    case ConversionStatus.failed:
      return (text: book.conversionError ?? 'Dönüştürülemedi', isError: true);
    case ConversionStatus.ready:
      if (book.fileMissing) return (text: 'Dosya bulunamadı', isError: true);
      final percent = (book.progressPercent * 100).round();
      return (
        text: percent > 0 ? '%$percent okundu' : 'Okunmadı',
        isError: false,
      );
  }
}

class BookGrid extends StatelessWidget {
  const BookGrid({
    super.key,
    required this.books,
    required this.progress,
    required this.onOpen,
    required this.onDetails,
  });

  final List<Book> books;
  final Map<String, ConversionProgress> progress;
  final BookTap onOpen;
  final ValueChanged<Book> onDetails;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          const gap = 16.0;
          final target = scale > 1.4 ? 150.0 : 104.0;
          final columns = ((constraints.crossAxisExtent + gap) / (target + gap))
              .floor()
              .clamp(2, 12);
          final tile =
              (constraints.crossAxisExtent - gap * (columns - 1)) / columns;
          final cover = tile * 1.46;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 20,
              crossAxisSpacing: gap,
              mainAxisExtent: cover + 10 + 60 * scale,
            ),
            itemCount: books.length,
            itemBuilder: (context, index) {
              final book = books[index];
              final status = bookStatus(book, progress[book.id]);
              return Semantics(
                button: true,
                label: bookSemanticsLabel(book, progress[book.id]),
                excludeSemantics: true,
                onTap: () => onOpen(book, null),
                onLongPress: () => onDetails(book),
                child: InkWell(
                  onTap: () => onOpen(book, null),
                  onLongPress: () => onDetails(book),
                  onSecondaryTap: () => onDetails(book),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Opacity(
                        opacity: book.isReady && !book.fileMissing ? 1 : 0.5,
                        child: BookCover(
                          book: book,
                          width: tile,
                          height: cover,
                          ribbon: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                      if (!book.isReady || book.fileMissing)
                        Text(
                          status.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall!.copyWith(
                            color: status.isError
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class BookList extends StatelessWidget {
  const BookList({
    super.key,
    required this.books,
    required this.progress,
    required this.onOpen,
    required this.onDetails,
  });

  final List<Book> books;
  final Map<String, ConversionProgress> progress;
  final BookTap onOpen;
  final ValueChanged<Book> onDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverPadding(
      padding: const EdgeInsets.only(top: 8, bottom: 32),
      sliver: SliverList.builder(
        itemCount: books.length,
        itemBuilder: (context, index) {
          final book = books[index];
          final status = bookStatus(book, progress[book.id]);
          return InkWell(
            onTap: () => onOpen(book, null),
            onLongPress: () => onDetails(book),
            onSecondaryTap: () => onDetails(book),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
              child: Row(
                children: [
                  BookCover(book: book, width: 46, height: 66, ribbon: true),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        if (book.isReady && book.author != 'Bilinmeyen')
                          Text(
                            book.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        Text(
                          status.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: status.isError
                                ? theme.colorScheme.error
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '${book.title}: bilgiler',
                    onPressed: () => onDetails(book),
                    icon: const Icon(Icons.more_vert),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
