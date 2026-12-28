import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/book.dart';
import '../../theme/app_tokens.dart';
import '../../theme/cloth_palette.dart';
import '../../widgets/book_cover.dart';
import '../../widgets/book_spine.dart';

/// Okuyucunun yüklenme perdesindeki kapağın yeri. Açılış hareketi burada
/// biter; perde aynı yerde aynı kapağı gösterdiği için geçiş fark edilmez.
Rect openedCoverRect(Size screen) {
  final height = math.min(screen.height * 0.46, 420.0);
  return Rect.fromCenter(
    center: screen.center(Offset.zero),
    width: height * 0.66,
    height: height,
  );
}

/// Sırt raftan çekilir, döner ve kapağını gösterir.
Route<void> bookOpenRoute(
  BuildContext context, {
  required Book book,
  required Widget child,
  Rect? origin,
}) {
  final still = AppTokens.reduceMotion(context) || origin == null;
  return PageRouteBuilder<void>(
    transitionDuration: still
        ? const Duration(milliseconds: 160)
        : AppTokens.openAnim,
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => child,
    transitionsBuilder: (context, animation, _, page) {
      if (still || animation.status == AnimationStatus.reverse) {
        return FadeTransition(opacity: animation, child: page);
      }
      return AnimatedBuilder(
        animation: animation,
        child: page,
        builder: (context, page) {
          if (animation.isCompleted) return page!;
          return Stack(
            children: [
              FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: const Interval(0.45, 0.95),
                ),
                child: page,
              ),
              _PulledBook(book: book, origin: origin, t: animation.value),
            ],
          );
        },
      );
    },
  );
}

class _PulledBook extends StatelessWidget {
  const _PulledBook({
    required this.book,
    required this.origin,
    required this.t,
  });

  final Book book;
  final Rect origin;
  final double t;

  @override
  Widget build(BuildContext context) {
    final target = openedCoverRect(MediaQuery.sizeOf(context));
    // Kapağı öne dönük kitap yalnızca büyür.
    if (origin.width > origin.height * 0.5) {
      final rect = Rect.lerp(
        origin,
        target,
        Curves.easeInOutCubic.transform(t),
      )!;
      return Positioned.fromRect(
        rect: rect,
        child: BookCover(book: book, width: rect.width, height: rect.height),
      );
    }

    final pull = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
    final turn = Curves.easeInOutCubic.transform(
      ((t - 0.15) / 0.85).clamp(0.0, 1.0),
    );
    final height = origin.height + (target.height - origin.height) * turn;
    final spineWidth = origin.width * height / origin.height;
    final coverWidth = height * 0.66;
    final angle = turn * math.pi / 2;
    // Sırt ile kapak aynı köşede birleşen iki yüz: biri daralırken öteki açılır.
    final spineSeen = spineWidth * math.cos(angle);
    final coverSeen = coverWidth * math.sin(angle);
    final center = Offset.lerp(
      origin.center.translate(0, -18 * pull),
      target.center,
      turn,
    )!;
    final box = Rect.fromCenter(
      center: center,
      width: math.max(1, spineSeen + coverSeen),
      height: height,
    );
    final shade = ClothPalette.of(id: book.id, index: book.clothIndex).color;
    return Positioned.fromRect(
      rect: box,
      child: Row(
        children: [
          if (spineSeen > 0.5)
            SizedBox(
              width: spineSeen,
              child: FittedBox(
                fit: BoxFit.fill,
                child: BookSpine(
                  book: book,
                  width: origin.width,
                  height: origin.height,
                ),
              ),
            ),
          if (coverSeen > 0.5)
            SizedBox(
              width: math.min(coverSeen, box.width - math.max(0, spineSeen)),
              child: ColoredBox(
                color: shade,
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: BookCover(book: book, width: 200, height: 303),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
