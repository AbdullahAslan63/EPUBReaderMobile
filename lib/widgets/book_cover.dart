import 'dart:io';

import 'package:flutter/material.dart';

import '../models/book.dart';
import '../theme/app_tokens.dart';
import '../theme/cloth_palette.dart';
import '../utils/fit_text.dart';
import 'ribbon_progress.dart';

/// Kitabın ön yüzü. Kapak görseli yoksa bez kapak üzerine başlık basılır.
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.book,
    this.width = 72,
    this.height = 104,
    this.ribbon = false,
  });

  final Book book;
  final double width;
  final double height;
  final bool ribbon;

  @override
  Widget build(BuildContext context) {
    final cloth = ClothPalette.of(id: book.id, index: book.clothIndex);
    final path = book.coverImagePath;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final fallback = _ClothFace(book: book, cloth: cloth, width: width);
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTokens.radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (path == null)
              fallback
            else
              Image.file(
                File(path),
                fit: BoxFit.cover,
                cacheWidth: (width * ratio).ceil(),
                gaplessPlayback: true,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => fallback,
              ),
            if (ribbon && book.isReady && book.progressPercent > 0)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.only(right: width * 0.08),
                  child: RibbonProgress(
                    percent: book.progressPercent,
                    color: cloth.thread,
                    width: (width * 0.07).clamp(5, 9),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ClothFace extends StatelessWidget {
  const _ClothFace({
    required this.book,
    required this.cloth,
    required this.width,
  });

  final Book book;
  final Cloth cloth;
  final double width;

  @override
  Widget build(BuildContext context) {
    // Küçük boyda yazı okunmaz; yalnızca bez kalır.
    if (width < 64) return ColoredBox(color: cloth.color);
    final style = weighted(
      700,
      family: AppTokens.spineFont,
    ).copyWith(color: cloth.foil, height: 1.08);
    final size = fitFontSize(
      book.title,
      style: style,
      maxWidth: width * 0.7,
      max: (width * 0.15).clamp(11, 30),
      min: 8,
      byWord: true,
    );
    return ColoredBox(
      color: cloth.color,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          width * 0.1,
          width * 0.14,
          width * 0.2,
          width * 0.1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                book.title,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: style.copyWith(fontSize: size),
              ),
            ),
            if (width >= 100 && book.author != 'Bilinmeyen')
              Text(
                book.author,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: weighted(500, family: AppTokens.spineFont).copyWith(
                  color: cloth.foil,
                  fontSize: (width * 0.09).clamp(10, 18),
                  height: 1.1,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
