import 'package:flutter/widgets.dart';

/// [text]'in [maxWidth] içine sığan en büyük punto; [min]'in altına inmez.
/// [byWord] ise yalnızca en uzun kelimenin sığması yeter (satır kırılabilir).
double fitFontSize(
  String text, {
  required TextStyle style,
  required double maxWidth,
  required double max,
  required double min,
  bool byWord = false,
}) {
  final parts = byWord ? text.split(RegExp(r'\s+')) : [text];
  var widest = 0.0;
  for (final part in parts) {
    final painter = TextPainter(
      text: TextSpan(
        text: part,
        style: style.copyWith(fontSize: max),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  if (widest <= maxWidth || widest == 0) return max;
  // Yuvarlama yüzünden son harf alta düşmesin diye küçük pay bırakılır.
  return (max * maxWidth / widest * 0.98).clamp(min, max);
}
