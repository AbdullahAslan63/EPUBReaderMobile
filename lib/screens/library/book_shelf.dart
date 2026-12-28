import 'package:flutter/material.dart';

import '../../models/book.dart';
import '../../services/pdf_conversion_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/pack_shelves.dart';
import '../../widgets/book_cover.dart';
import '../../widgets/book_spine.dart';

typedef BookTap = void Function(Book book, Rect? origin);

/// Kitaplar raflarda sırtlarıyla durur; son okunan kapağı öne dönüktür.
class BookShelf extends StatelessWidget {
  const BookShelf({
    super.key,
    required this.books,
    required this.progress,
    required this.onOpen,
    required this.onDetails,
    this.faceOut,
  });

  final List<Book> books;
  final Map<String, ConversionProgress> progress;
  final BookTap onOpen;
  final ValueChanged<Book> onDetails;

  /// Kapağı öne dönük duracak kitabın kimliği.
  final String? faceOut;

  static const _side = 20.0;
  static const _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent - _side * 2;
        final height = (width > 640 ? 264.0 : 224.0) * scale.clamp(1.0, 1.25);
        final widths = [
          for (final book in books)
            book.id == faceOut
                ? height * 0.66
                : BookSpine.widthFor(book, textScale: scale),
        ];
        final shelves = packShelves(widths, maxWidth: width, gap: _gap);
        return SliverPadding(
          padding: const EdgeInsets.only(top: 12, bottom: 32),
          sliver: SliverList.builder(
            itemCount: shelves.length,
            itemBuilder: (context, row) => _Shelf(
              height: height,
              children: [
                for (final index in shelves[row]) ...[
                  if (index != shelves[row].first) const SizedBox(width: _gap),
                  _ShelvedBook(
                    key: ValueKey(books[index].id),
                    book: books[index],
                    width: widths[index],
                    shelfHeight: height,
                    faceOut: books[index].id == faceOut,
                    progress: progress[books[index].id],
                    onOpen: onOpen,
                    onDetails: onDetails,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({required this.height, required this.children});

  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: BookShelf._side),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: children,
              ),
            ),
          ),
          // Raf tahtası.
          Container(
            height: 11,
            decoration: BoxDecoration(
              color: shelf.shelf,
              border: Border(
                bottom: BorderSide(color: shelf.shelfEdge, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShelvedBook extends StatefulWidget {
  const _ShelvedBook({
    super.key,
    required this.book,
    required this.width,
    required this.shelfHeight,
    required this.faceOut,
    required this.onOpen,
    required this.onDetails,
    this.progress,
  });

  final Book book;
  final double width;
  final double shelfHeight;
  final bool faceOut;
  final ConversionProgress? progress;
  final BookTap onOpen;
  final ValueChanged<Book> onDetails;

  @override
  State<_ShelvedBook> createState() => _ShelvedBookState();
}

class _ShelvedBookState extends State<_ShelvedBook> {
  var _pressed = false;

  void _open() {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    widget.onOpen(widget.book, origin);
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final Widget body;
    if (widget.faceOut) {
      body = BookCover(
        book: book,
        width: widget.width,
        height: widget.shelfHeight,
        ribbon: true,
      );
    } else {
      body = BookSpine(
        book: book,
        width: widget.width,
        height: BookSpine.heightFor(book, widget.shelfHeight),
        progress: widget.progress,
      );
    }
    return Semantics(
      button: true,
      label: bookSemanticsLabel(book, widget.progress),
      onTap: _open,
      onLongPress: () => widget.onDetails(book),
      onLongPressHint: 'Kitap bilgileri',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _open,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onLongPress: () => widget.onDetails(book),
        onSecondaryTap: () => widget.onDetails(book),
        child: AnimatedSlide(
          // Parmağın altındaki kitap raftan biraz çekilir.
          offset: Offset(0, _pressed ? -0.035 : 0),
          duration: const Duration(milliseconds: 110),
          child: body,
        ),
      ),
    );
  }
}

String bookSemanticsLabel(Book book, ConversionProgress? progress) {
  final state = switch (book.conversionStatus) {
    ConversionStatus.converting => progress?.label ?? 'Dönüştürülüyor',
    ConversionStatus.failed => 'Dönüştürülemedi',
    ConversionStatus.ready =>
      book.fileMissing
          ? 'Dosya bulunamadı'
          : book.progressPercent > 0
          ? 'Yüzde ${(book.progressPercent * 100).round()} okundu'
          : 'Henüz okunmadı',
  };
  return [
    book.title,
    if (book.author != 'Bilinmeyen') book.author,
    state,
  ].join(', ');
}
