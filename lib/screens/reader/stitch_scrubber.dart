import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../utils/chapter_index.dart';
import '../../widgets/siraze_band.dart';

/// Konum çubuğu: okunan kısım şiraze gibi örülür, bölüm başları düğümdür.
class StitchScrubber extends StatefulWidget {
  const StitchScrubber({
    super.key,
    required this.value,
    required this.stops,
    required this.onSeek,
  });

  /// 0–1.
  final double value;
  final List<ChapterStop> stops;

  /// `null` ise konumlar henüz hazırlanıyordur.
  final ValueChanged<double>? onSeek;

  @override
  State<StitchScrubber> createState() => _StitchScrubberState();
}

class _StitchScrubberState extends State<StitchScrubber> {
  double? _dragging;

  double _at(double dx, double width) => (dx / width).clamp(0.0, 1.0);

  void _seek(double value) {
    setState(() => _dragging = null);
    widget.onSeek?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shelf = ShelfTheme.of(context);
    final enabled = widget.onSeek != null;
    final value = _dragging ?? widget.value;
    final chapter = ChapterIndex.stopAt(
      widget.stops,
      value,
    )?.chapter.title.trim();
    final percent = '%${(value * 100).round()}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                enabled ? chapter ?? '' : 'Sayfa konumları hazırlanıyor',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _dragging == null
                    ? theme.textTheme.bodySmall!.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      )
                    : theme.textTheme.titleSmall,
              ),
            ),
            const SizedBox(width: 12),
            Text(percent, style: theme.textTheme.titleSmall),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Semantics(
              slider: true,
              label: 'Kitaptaki yer',
              value: [percent, ?chapter].join(', '),
              increasedValue: '%${((value + 0.05).clamp(0, 1) * 100).round()}',
              decreasedValue: '%${((value - 0.05).clamp(0, 1) * 100).round()}',
              onIncrease: enabled
                  ? () => _seek((value + 0.05).clamp(0.0, 1.0))
                  : null,
              onDecrease: enabled
                  ? () => _seek((value - 0.05).clamp(0.0, 1.0))
                  : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: enabled
                    ? (details) => _seek(_at(details.localPosition.dx, width))
                    : null,
                onHorizontalDragStart: enabled
                    ? (details) => setState(
                        () => _dragging = _at(details.localPosition.dx, width),
                      )
                    : null,
                onHorizontalDragUpdate: enabled
                    ? (details) => setState(
                        () => _dragging = _at(details.localPosition.dx, width),
                      )
                    : null,
                onHorizontalDragEnd: enabled
                    ? (_) => _seek(_dragging ?? widget.value)
                    : null,
                onHorizontalDragCancel: () => setState(() => _dragging = null),
                child: SizedBox(
                  height: 44,
                  child: CustomPaint(
                    painter: _ScrubberPainter(
                      value: value,
                      stops: [for (final stop in widget.stops) stop.position],
                      stitch: SirazePainter(
                        first: shelf.accent,
                        second: shelf.thread,
                      ),
                      track: theme.colorScheme.outline,
                      ink: theme.colorScheme.onSurface,
                      active: _dragging != null,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ScrubberPainter extends CustomPainter {
  const _ScrubberPainter({
    required this.value,
    required this.stops,
    required this.stitch,
    required this.track,
    required this.ink,
    required this.active,
  });

  final double value;
  final List<double> stops;
  final SirazePainter stitch;
  final Color track;
  final Color ink;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    const band = 6.0;
    final x = size.width * value;
    canvas.drawRect(
      Rect.fromLTRB(x, middle - 1, size.width, middle + 1),
      Paint()..color = track,
    );
    canvas.save();
    canvas.translate(0, middle - band / 2);
    stitch.paint(canvas, Size(x, band));
    canvas.restore();
    // Çok bölümlü kitapta düğümler birbirine girmesin.
    final knot = Paint()..color = track;
    var last = -double.infinity;
    for (final stop in stops) {
      final at = size.width * stop;
      if (at - last < 6 || at < x) continue;
      canvas.drawRect(Rect.fromLTWH(at - 1, middle - 5, 2, 10), knot);
      last = at;
    }
    final half = active ? 13.0 : 10.0;
    canvas.drawRect(
      Rect.fromLTRB(x - 2, middle - half, x + 2, middle + half),
      Paint()..color = ink,
    );
  }

  @override
  bool shouldRepaint(_ScrubberPainter old) =>
      old.value != value ||
      old.active != active ||
      old.stops.length != stops.length ||
      old.track != track ||
      old.stitch.shouldRepaint(stitch);
}
