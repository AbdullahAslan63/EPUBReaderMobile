import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/book.dart';
import '../../providers/library_provider.dart';
import '../../services/book_share_service.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/book_cover.dart';
import 'book_rows.dart';

enum BookAction { open, share, edit, delete }

Future<BookAction?> showBookDetails(BuildContext context, Book book) =>
    showAppSheet<BookAction>(
      context,
      builder: (context) => _BookDetails(book: book),
    );

class _BookDetails extends ConsumerWidget {
  const _BookDetails({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final progress = ref.watch(conversionProgressProvider)[book.id];
    final status = bookStatus(book, progress);
    void choose(BookAction action) => Navigator.pop(context, action);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookCover(book: book, width: 88, height: 128, ribbon: true),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(book.title, style: text.titleLarge),
                    if (book.author != 'Bilinmeyen') ...[
                      const SizedBox(height: 4),
                      Text(book.author, style: text.bodyLarge),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      status.text,
                      style: text.bodySmall!.copyWith(
                        color: status.isError ? theme.colorScheme.error : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (book.reviewPages > 0) ...[
            const SizedBox(height: 16),
            Text(
              '${book.reviewPages} sayfada tarama net değildi; bu sayfalarda '
              'yazım hataları olabilir.',
              style: text.bodyMedium,
            ),
          ],
          const SizedBox(height: 16),
          if (!book.isConverting)
            FilledButton(
              onPressed: () => choose(BookAction.open),
              child: Text(
                book.isFailed
                    ? 'Yeniden dönüştür'
                    : book.progressPercent > 0
                    ? 'Okumayı sürdür'
                    : 'Oku',
              ),
            ),
          if (book.isReady && !book.fileMissing && BookShareService.supported)
            TextButton(
              onPressed: () => choose(BookAction.share),
              child: const Text('Kitabı paylaş'),
            ),
          TextButton(
            onPressed: () => choose(BookAction.edit),
            child: const Text('Başlığı ve yazarı düzenle'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            onPressed: () => choose(BookAction.delete),
            child: Text(
              book.isConverting ? 'Dönüşümü durdur ve sil' : 'Kitabı sil',
            ),
          ),
        ],
      ),
    );
  }
}
