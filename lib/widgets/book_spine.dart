import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/book.dart';
import '../services/pdf_conversion_service.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/cloth_palette.dart';
import '../utils/fit_text.dart';
import 'ribbon_progress.dart';

/// Rafta duran kitap: kalınlığı metnin uzunluğundan, rengi kapağından gelir.
class BookSpine extends StatelessWidget {
  const BookSpine({
    super.key,
    required this.book,
    required this.width,
    required this.height,
    this.progress,
  });

  static const minWidth = 48.0;
  static const maxWidth = 76.0;

  final Book book;
  final double width;
  final double height;
  final ConversionProgress? progress;

  /// ~120 KB ince bir kitap, ~1,6 MB kalın bir cilt.
  static double widthFor(Book book, {double textScale = 1}) {
    final length = book.textLength;
    final fraction = length == null || length <= 0
        ? 0.35
        : ((math.log(length / 120000) / math.log(1600000 / 120000)).clamp(
            0.0,
            1.0,
          ));
    final base = minWidth + (maxWidth - minWidth) * fraction;
    return base * textScale.clamp(1.0, 1.4);
  }

  /// Raf boyunun %84–100'ü; her kitapta sabit.
  static double heightFor(Book book, double shelfHeight) {
    final step = ClothPalette.stableHash('${book.id}boy') % 5;
    return shelfHeight * (0.84 + step * 0.04);
  }

  @override
  Widget build(BuildContext context) {
    if (!book.isReady && book.conversionStatus != ConversionStatus.ready) {
      return _UnboundBook(
        book: book,
        width: width,
        height: height,
        progress: progress,
      );
    }
    final cloth = ClothPalette.of(id: book.id, index: book.clothIndex);
    final hinge = Color.lerp(cloth.color, Colors.black, 0.22)!;
    return Opacity(
      opacity: book.fileMissing ? 0.45 : 1,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: cloth.color,
            borderRadius: BorderRadius.circular(AppTokens.radius),
            border: Border.symmetric(
              vertical: BorderSide(color: hinge, width: 2),
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                left: 4,
                right: book.progressPercent > 0 ? 14 : 4,
                child: SpineText(
                  title: book.title,
                  author: book.fileMissing ? 'Dosya bulunamadı' : book.author,
                  color: cloth.foil,
                  width: width,
                ),
              ),
              if (book.progressPercent > 0)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 5,
                  child: RibbonProgress(
                    percent: book.progressPercent,
                    color: cloth.thread,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sırt yazısı; Türkiye'deki yaygın düzende aşağıdan yukarı okunur.
class SpineText extends StatelessWidget {
  const SpineText({
    super.key,
    required this.title,
    required this.author,
    required this.color,
    required this.width,
  });

  final String title;
  final String author;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final base = weighted(680, family: AppTokens.spineFont);
    final showAuthor = author.isNotEmpty && author != 'Bilinmeyen';
    return RotatedBox(
      quarterTurns: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) => Text(
                  title,
                  maxLines: showAuthor || width < 60 ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  textScaler: scale,
                  style: base.copyWith(
                    color: color,
                    height: 1.05,
                    fontSize: fitFontSize(
                      title,
                      style: base,
                      maxWidth: constraints.maxWidth / (scale.scale(18) / 18),
                      max: 18,
                      min: 14,
                    ),
                  ),
                ),
              ),
            ),
            if (showAuthor)
              Text(
                author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: scale,
                style: weighted(
                  480,
                  family: AppTokens.spineFont,
                ).copyWith(color: color, fontSize: 13, height: 1.15),
              ),
          ],
        ),
      ),
    );
  }
}

/// Henüz ciltlenmemiş forma: dönüştükçe alttan dolar.
class _UnboundBook extends StatelessWidget {
  const _UnboundBook({
    required this.book,
    required this.width,
    required this.height,
    this.progress,
  });

  final Book book;
  final double width;
  final double height;
  final ConversionProgress? progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shelf = ShelfTheme.of(context);
    final failed = book.isFailed;
    final line = failed ? scheme.error : scheme.onSurfaceVariant;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SignaturePainter(
          paper: shelf.raised,
          fill: shelf.shelf,
          line: line,
          fraction: failed ? 0 : progress?.fraction ?? 0,
        ),
        child: SpineText(
          title: book.title,
          author: failed
              ? 'Dönüştürülemedi'
              : progress?.label ?? 'Dönüştürülüyor',
          color: failed ? scheme.error : scheme.onSurface,
          width: width,
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter({
    required this.paper,
    required this.fill,
    required this.line,
    required this.fraction,
  });

  final Color paper;
  final Color fill;
  final Color line;
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = paper);
    if (fraction > 0) {
      canvas.drawRect(
        Rect.fromLTRB(0, size.height * (1 - fraction), size.width, size.height),
        Paint()..color = fill,
      );
    }
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    // Dikiş delikleri gibi kesikli kenar.
    for (final x in [0.6, size.width - 0.6]) {
      for (var y = 0.0; y < size.height; y += 9) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 5, size.height)),
          stroke,
        );
      }
    }
    canvas.drawLine(const Offset(0, 0.6), Offset(size.width, 0.6), stroke);
  }

  @override
  bool shouldRepaint(_SignaturePainter old) =>
      old.fraction != fraction ||
      old.line != line ||
      old.paper != paper ||
      old.fill != fill;
}
