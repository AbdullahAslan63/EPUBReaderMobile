import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/font_size_limits.dart';

/// Sayfa üstündeki dokunuşlar: kenar sayfa çevirir, orta denetimleri açar,
/// iki parmak yazıyı büyütür.
///
/// Web görünümü dokunuşları kendisi tükettiği için hareket algılayıcıları
/// değil ham işaretçi olayları dinlenir.
class PageGestures extends StatefulWidget {
  const PageGestures({
    super.key,
    required this.page,
    required this.fontSize,
    required this.turnsPages,
    required this.touchesLink,
    required this.onTurn,
    required this.onToggleChrome,
    required this.onPinch,
    required this.onPinchEnd,
    required this.child,
  });

  /// Sayfanın ekran kenarlarına uzaklığı.
  final EdgeInsets page;
  final double fontSize;
  final bool turnsPages;
  final Future<bool> Function(double x, double y) touchesLink;
  final ValueChanged<bool> onTurn;
  final VoidCallback onToggleChrome;
  final ValueChanged<double> onPinch;
  final ValueChanged<double> onPinchEnd;
  final Widget child;

  /// Kenar bölgesinin ekrana oranı.
  static const edge = 0.22;

  @override
  State<PageGestures> createState() => _PageGesturesState();
}

class _PageGesturesState extends State<PageGestures> {
  static const _slop = 14.0;
  static const _tapTime = Duration(milliseconds: 260);

  final _points = <int, Offset>{};
  Offset? _start;
  Duration? _startedAt;
  Future<bool>? _onLink;
  var _isTap = false;
  double? _pinchStart;
  double? _pinchSize;

  double get _spread {
    final points = _points.values.take(2).toList();
    return (points[0] - points[1]).distance;
  }

  void _down(PointerDownEvent event) {
    _points[event.pointer] = event.localPosition;
    if (_points.length == 1) {
      _isTap = true;
      _start = event.localPosition;
      _startedAt = event.timeStamp;
      final size = context.size!;
      final page = widget.page;
      // Dokunuş bitmeden sorulur: bağlantı izlenince sayfa değişmiş olur.
      _onLink = widget.touchesLink(
        (event.localPosition.dx - page.left) / (size.width - page.horizontal),
        (event.localPosition.dy - page.top) / (size.height - page.vertical),
      );
    } else {
      _isTap = false;
      if (_points.length == 2) _pinchStart = _spread;
    }
  }

  void _move(PointerMoveEvent event) {
    if (!_points.containsKey(event.pointer)) return;
    _points[event.pointer] = event.localPosition;
    if (_isTap && (event.localPosition - _start!).distance > _slop) {
      _isTap = false;
    }
    final from = _pinchStart;
    if (_points.length != 2 || from == null || from < 1) return;
    final spread = _spread;
    if (_pinchSize == null && (spread - from).abs() < _slop * 1.5) return;
    final size = FontSizeLimits.clamp(
      (widget.fontSize * spread / from).roundToDouble(),
    );
    if (size == _pinchSize) return;
    _pinchSize = size;
    widget.onPinch(size);
  }

  void _up(PointerEvent event, {bool cancelled = false}) {
    _points.remove(event.pointer);
    final size = _pinchSize;
    if (_points.length < 2) {
      _pinchStart = null;
      _pinchSize = null;
      if (size != null) widget.onPinchEnd(size);
    }
    if (_points.isNotEmpty || cancelled || !_isTap) return;
    _isTap = false;
    if (event.timeStamp - _startedAt! > _tapTime) return;
    unawaited(_tap(_start!.dx / context.size!.width, _onLink));
  }

  Future<void> _tap(double x, Future<bool>? onLink) async {
    if (await (onLink ?? Future.value(false)) || !mounted) return;
    if (widget.turnsPages && x < PageGestures.edge) {
      widget.onTurn(false);
    } else if (widget.turnsPages && x > 1 - PageGestures.edge) {
      widget.onTurn(true);
    } else {
      widget.onToggleChrome();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (event) => _up(event, cancelled: true),
      child: widget.child,
    );
  }
}
