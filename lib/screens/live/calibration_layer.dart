import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Interactive ground marks over the preview box. It must fill the preview
/// box exactly: [points] are view-normalized (0..1) relative to it.
///
/// * Tapping empty space adds the next mark ([onAdd]) while fewer than
///   [maxPoints] are placed.
/// * Each mark has a drag handle offset below (or above, near the bottom
///   edge) so the finger never covers the point; dragging the handle or the
///   ring moves the mark 1:1 ([onMove]). While dragging, a large crosshair
///   and a spotlight show exactly where the mark sits.
class CalibrationLayer extends StatefulWidget {
  const CalibrationLayer({
    super.key,
    required this.points,
    required this.markerSemantics,
    required this.distanceLabel,
    required this.tapSemantics,
    required this.onAdd,
    required this.onMove,
    this.maxPoints = 2,
    this.enabled = true,
    this.onDragChanged,
    this.handleBounds,
  });

  final List<Offset> points;

  /// Screen-reader label per mark (same length as [points]).
  final List<String> markerSemantics;

  /// Shown at the middle of the line between the first and last mark.
  final String distanceLabel;
  final String tapSemantics;
  final ValueChanged<Offset> onAdd;
  final void Function(int index, Offset position) onMove;
  final int maxPoints;
  final bool enabled;

  /// True while a mark is being dragged.
  final ValueChanged<bool>? onDragChanged;

  /// Area (in this widget's coordinates) not covered by other controls;
  /// handles are placed inside it when possible. Null = the whole layer.
  final Rect? handleBounds;

  /// Distance from a mark to the centre of its handle (logical px).
  static const double handleOffset = 64;
  static const double handleTarget = 48;

  @override
  State<CalibrationLayer> createState() => _CalibrationLayerState();
}

class _CalibrationLayerState extends State<CalibrationLayer> {
  int? _dragIndex;
  Offset _dragStartPx = Offset.zero;
  Offset _dragStartGlobal = Offset.zero;

  /// Handle direction frozen for the mark being dragged, so it does not jump under the finger.
  Offset _dragDirection = _directions.first;

  /// Preferred handle directions: below, above, right, left of the mark.
  static const List<Offset> _directions = <Offset>[Offset(0, 1), Offset(0, -1), Offset(1, 0), Offset(-1, 0)];

  @override
  void didUpdateWidget(CalibrationLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final int? drag = _dragIndex;
    if (drag != null && (drag >= widget.points.length || !widget.enabled)) _endDrag();
  }

  /// The first direction whose handle fits inside the free area, else the
  /// one that sticks out least.
  Offset _handleDirection(int index, Offset px, Size size) {
    if (_dragIndex == index) return _dragDirection;
    final Rect layer = Offset.zero & size;
    final Rect bounds = (widget.handleBounds ?? layer).intersect(layer);
    const double r = CalibrationLayer.handleTarget / 2;
    Offset best = _directions.first;
    double bestRoom = double.negativeInfinity;
    for (final Offset d in _directions) {
      final Offset c = px + d * CalibrationLayer.handleOffset;
      final double room = math.min(
        math.min(c.dx - bounds.left, bounds.right - c.dx),
        math.min(c.dy - bounds.top, bounds.bottom - c.dy),
      );
      if (room >= r) return d;
      if (room > bestRoom) {
        bestRoom = room;
        best = d;
      }
    }
    return best;
  }

  Offset _handleCenter(int index, Offset px, Size size) =>
      px + _handleDirection(index, px, size) * CalibrationLayer.handleOffset;

  void _startDrag(int index, Offset globalPosition, Size size) {
    if (!widget.enabled || index >= widget.points.length) return;
    final Offset px = _toPx(widget.points[index], size);
    setState(() {
      _dragDirection = _handleDirection(index, px, size);
      _dragIndex = index;
      _dragStartPx = px;
      _dragStartGlobal = globalPosition;
    });
    widget.onDragChanged?.call(true);
  }

  void _updateDrag(Offset globalPosition, Size size) {
    final int? index = _dragIndex;
    if (index == null || size.isEmpty) return;
    final Offset px = _dragStartPx + (globalPosition - _dragStartGlobal);
    widget.onMove(index, Offset(px.dx / size.width, px.dy / size.height));
  }

  void _endDrag() {
    if (_dragIndex == null) return;
    setState(() => _dragIndex = null);
    widget.onDragChanged?.call(false);
  }

  static Offset _toPx(Offset normalized, Size size) =>
      Offset(normalized.dx * size.width, normalized.dy * size.height);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final Size size = constraints.biggest;
      final List<Offset> px = <Offset>[for (final Offset p in widget.points) _toPx(p, size)];
      final List<Offset> handles = <Offset>[for (int i = 0; i < px.length; i++) _handleCenter(i, px[i], size)];
      final bool canAdd = widget.enabled && widget.points.length < widget.maxPoints;
      return Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            child: Semantics(
              label: widget.tapSemantics,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: canAdd
                    ? (TapUpDetails d) => widget.onAdd(Offset(d.localPosition.dx / size.width, d.localPosition.dy / size.height))
                    : null,
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _MarksPainter(
                  points: px,
                  handles: handles,
                  dragIndex: _dragIndex,
                  distanceLabel: widget.distanceLabel,
                  labelStyle: AppText.numberSmall.copyWith(
                    color: AppColors.text,
                    fontSize: 15 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3),
                  ),
                ),
              ),
            ),
          ),
          for (int i = 0; i < px.length; i++) ...<Widget>[
            // The ring itself is draggable too (without adding a new mark on top of it).
            _dragTarget(
              index: i,
              center: px[i],
              size: size,
              semantics: null,
              child: const SizedBox.expand(),
            ),
            _dragTarget(
              index: i,
              center: handles[i],
              size: size,
              semantics: i < widget.markerSemantics.length ? widget.markerSemantics[i] : null,
              child: _Handle(index: i, active: _dragIndex == i),
            ),
          ],
        ],
      );
    });
  }

  Widget _dragTarget({
    required int index,
    required Offset center,
    required Size size,
    required String? semantics,
    required Widget child,
  }) {
    const double s = CalibrationLayer.handleTarget;
    final Widget detector = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: widget.enabled ? (DragStartDetails d) => _startDrag(index, d.globalPosition, size) : null,
      onPanUpdate: widget.enabled ? (DragUpdateDetails d) => _updateDrag(d.globalPosition, size) : null,
      onPanEnd: widget.enabled ? (DragEndDetails _) => _endDrag() : null,
      onPanCancel: widget.enabled ? _endDrag : null,
      child: child,
    );
    return Positioned(
      left: center.dx - s / 2,
      top: center.dy - s / 2,
      width: s,
      height: s,
      child: semantics == null ? detector : Semantics(label: semantics, child: detector),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle({required this.index, required this.active});

  final int index;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Color ring = active ? AppColors.accent : AppColors.accentCyan;
    return Center(
      child: AnimatedContainer(
        duration: AppMotion.fast,
        width: active ? 42 : 38,
        height: active ? 42 : 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.surface.withValues(alpha: 0.88),
          border: Border.all(color: ring, width: 2),
          boxShadow: <BoxShadow>[
            BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 10),
            if (active) BoxShadow(color: ring.withValues(alpha: 0.45), blurRadius: 16),
          ],
        ),
        child: Icon(Icons.open_with_rounded, size: 20, color: active ? AppColors.accent : AppColors.text),
      ),
    );
  }
}

class _MarksPainter extends CustomPainter {
  const _MarksPainter({
    required this.points,
    required this.handles,
    required this.dragIndex,
    required this.distanceLabel,
    required this.labelStyle,
  });

  final List<Offset> points;
  final List<Offset> handles;
  final int? dragIndex;
  final String distanceLabel;
  final TextStyle labelStyle;

  static const double _ring = 13;

  @override
  void paint(Canvas canvas, Size size) {
    final int? drag = dragIndex;
    if (drag != null && drag < points.length) _paintSpotlight(canvas, size, points[drag]);

    if (points.length >= 2) _paintBaseline(canvas, points.first, points.last);

    for (int i = 0; i < points.length; i++) {
      final Offset p = points[i];
      final bool active = drag == i;
      final Color color = active ? AppColors.accent : AppColors.accentCyan;
      if (i < handles.length) {
        final Offset h = handles[i];
        final Offset dir = (h - p) / math.max(1, (h - p).distance);
        canvas.drawLine(
          p + dir * (_ring + 2),
          h - dir * 20,
          Paint()
            ..strokeWidth = 1.5
            ..color = AppColors.text.withValues(alpha: 0.65),
        );
      }
      canvas.drawCircle(
        p,
        _ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = Colors.black.withValues(alpha: 0.35),
      );
      canvas.drawCircle(
        p,
        _ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
      final Paint tick = Paint()
        ..strokeWidth = 1.5
        ..color = color;
      for (final Offset d in const <Offset>[Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
        canvas.drawLine(p + d * 5, p + d * (_ring - 3), tick);
      }
      canvas.drawCircle(p, 1.8, Paint()..color = Colors.white);
      _paintIndexBadge(canvas, p + const Offset(-_ring - 6, -_ring - 6), i + 1, color);
    }
  }

  void _paintSpotlight(Canvas canvas, Size size, Offset p) {
    final Path scrim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: p, radius: 92));
    canvas.drawPath(scrim, Paint()..color = Colors.black.withValues(alpha: 0.38));
    final Paint cross = Paint()
      ..strokeWidth = 1.5
      ..color = AppColors.accent.withValues(alpha: 0.9);
    const double gap = 16;
    const double reach = 84;
    canvas
      ..drawLine(p + const Offset(gap, 0), p + const Offset(reach, 0), cross)
      ..drawLine(p - const Offset(gap, 0), p - const Offset(reach, 0), cross)
      ..drawLine(p + const Offset(0, gap), p + const Offset(0, reach), cross)
      ..drawLine(p - const Offset(0, gap), p - const Offset(0, reach), cross)
      ..drawCircle(
        p,
        42,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.accent.withValues(alpha: 0.55),
      );
  }

  void _paintBaseline(Canvas canvas, Offset a, Offset b) {
    canvas
      ..drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withValues(alpha: 0.35),
      )
      ..drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = AppColors.text.withValues(alpha: 0.85),
      );
    final TextPainter label = TextPainter(
      text: TextSpan(text: distanceLabel, style: labelStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final Offset mid = Offset.lerp(a, b, 0.5)!;
    final Rect pill = Rect.fromCenter(
      center: mid - Offset(0, label.height / 2 + 14),
      width: label.width + 20,
      height: label.height + 10,
    );
    final RRect r = RRect.fromRectAndRadius(pill, const Radius.circular(AppRadii.pill));
    canvas
      ..drawRRect(r, Paint()..color = AppColors.surface.withValues(alpha: 0.88))
      ..drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.outline,
      );
    label.paint(canvas, Offset(pill.left + 10, pill.top + 5));
  }

  void _paintIndexBadge(Canvas canvas, Offset center, int number, Color color) {
    canvas.drawCircle(center, 9, Paint()..color = color);
    final TextPainter text = TextPainter(
      text: TextSpan(
        text: '$number',
        style: AppText.numberSmall.copyWith(fontSize: 12, color: AppColors.onAccent, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }

  @override
  bool shouldRepaint(_MarksPainter old) =>
      old.dragIndex != dragIndex ||
      old.distanceLabel != distanceLabel ||
      old.labelStyle != labelStyle ||
      !_same(old.points, points) ||
      !_same(old.handles, handles);

  static bool _same(List<Offset> a, List<Offset> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
