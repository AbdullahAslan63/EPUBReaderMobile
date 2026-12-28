import 'package:flutter/material.dart';

/// Kurdele ayraç: boyu okunan kısım kadardır.
class RibbonProgress extends StatelessWidget {
  const RibbonProgress({
    super.key,
    required this.percent,
    required this.color,
    this.width = 7,
  });

  /// 0–1.
  final double percent;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: CustomPaint(
        size: Size.infinite,
        painter: _RibbonPainter(percent.clamp(0.0, 1.0), color),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter(this.percent, this.color);

  final double percent;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (percent <= 0) return;
    final notch = size.width * 0.6;
    // Az okunmuş kitapta da ayraç seçilebilsin.
    final length = (size.height * percent).clamp(notch * 2.5, size.height);
    canvas.drawPath(
      Path()
        ..lineTo(size.width, 0)
        ..lineTo(size.width, length)
        ..lineTo(size.width / 2, length - notch)
        ..lineTo(0, length)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_RibbonPainter old) =>
      old.percent != percent || old.color != color;
}
