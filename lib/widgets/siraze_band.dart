import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Şiraze: ciltte sayfa bloğunun başını tutan iki renkli dikiş.
/// Arayüzde yalnızca "buradasın" anlamında kullanılır.
class SirazeBand extends StatelessWidget {
  const SirazeBand({
    super.key,
    this.thickness = 4,
    this.axis = Axis.horizontal,
    this.color,
    this.thread,
  });

  final double thickness;
  final Axis axis;
  final Color? color;
  final Color? thread;

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfTheme.of(context);
    return SizedBox(
      width: axis == Axis.vertical ? thickness : null,
      height: axis == Axis.horizontal ? thickness : null,
      child: CustomPaint(
        size: Size.infinite,
        painter: SirazePainter(
          first: color ?? shelf.accent,
          second: thread ?? shelf.thread,
          axis: axis,
        ),
      ),
    );
  }
}

class SirazePainter extends CustomPainter {
  const SirazePainter({
    required this.first,
    required this.second,
    this.axis = Axis.horizontal,
  });

  final Color first;
  final Color second;
  final Axis axis;

  static const stitch = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final horizontal = axis == Axis.horizontal;
    final length = horizontal ? size.width : size.height;
    final thick = horizontal ? size.height : size.width;
    final slant = thick * 0.6;
    final paints = [Paint()..color = first, Paint()..color = second];
    var index = 0;
    for (var at = -slant; at < length; at += stitch, index++) {
      final points = [
        Offset(at + slant, 0),
        Offset(at + slant + stitch, 0),
        Offset(at + stitch, thick),
        Offset(at, thick),
      ];
      final path = Path()
        ..addPolygon([
          for (final point in points)
            horizontal ? point : Offset(point.dy, point.dx),
        ], true);
      canvas.drawPath(path, paints[index % 2]);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SirazePainter old) =>
      old.first != first || old.second != second || old.axis != axis;
}
