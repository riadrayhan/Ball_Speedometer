import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/calibration.dart';

/// Draws a ball track (and optionally the detection band and calibration
/// marks) over a camera preview, video frame or result card. All inputs are
/// view-normalized (0..1, x right, y down) and are scaled to this widget's
/// size, so place it in a `Stack` exactly over the preview it annotates.
/// Ignores pointer events.
class TrackOverlay extends StatelessWidget {
  const TrackOverlay({
    super.key,
    this.points = const <Offset>[],
    this.confirmed = true,
    this.bounceIndex,
    this.roi = const <Offset>[],
    this.marks = const <CalibrationPoint>[],
    this.showMarkLabels = true,
    this.color,
  });

  /// Ball positions, chronological.
  final List<Offset> points;

  /// Confirmed tracks are drawn in [color] (volt); unconfirmed ones muted.
  final bool confirmed;

  /// Index into [points] to mark as the bounce.
  final int? bounceIndex;

  /// Detection band polygon (`CalibrationResult.roi`).
  final List<Offset> roi;

  /// Calibration marks with their distances.
  final List<CalibrationPoint> marks;
  final bool showMarkLabels;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _TrackPainter(
            points: points,
            confirmed: confirmed,
            bounceIndex: bounceIndex,
            roi: roi,
            marks: marks,
            showMarkLabels: showMarkLabels,
            color: color ?? AppColors.accent,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter({
    required this.points,
    required this.confirmed,
    required this.bounceIndex,
    required this.roi,
    required this.marks,
    required this.showMarkLabels,
    required this.color,
  });

  final List<Offset> points;
  final bool confirmed;
  final int? bounceIndex;
  final List<Offset> roi;
  final List<CalibrationPoint> marks;
  final bool showMarkLabels;
  final Color color;

  Offset _px(Offset p, Size size) => Offset(p.dx * size.width, p.dy * size.height);

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = math.max(1, size.shortestSide / 360);
    if (roi.length >= 3) {
      final Path band = Path()..addPolygon(<Offset>[for (final Offset p in roi) _px(p, size)], true);
      canvas.drawPath(band, Paint()..color = AppColors.accentCyan.withValues(alpha: 0.07));
      canvas.drawPath(
        band,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.accentCyan.withValues(alpha: 0.45),
      );
    }

    if (marks.length >= 2) {
      final List<CalibrationPoint> sorted = List<CalibrationPoint>.of(marks)
        ..sort((CalibrationPoint a, CalibrationPoint b) => a.meters.compareTo(b.meters));
      canvas.drawLine(
        _px(sorted.first.position, size),
        _px(sorted.last.position, size),
        Paint()
          ..strokeWidth = 1.5 * unit
          ..color = AppColors.text.withValues(alpha: 0.35),
      );
    }
    for (final CalibrationPoint mark in marks) {
      final Offset c = _px(mark.position, size);
      canvas.drawCircle(
        c,
        9 * unit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * unit
          ..color = AppColors.accentCyan,
      );
      canvas.drawCircle(c, 2.5 * unit, Paint()..color = AppColors.text);
      if (showMarkLabels) {
        final TextPainter label = TextPainter(
          text: TextSpan(
            text: '${_meters(mark.meters)} m',
            style: AppText.numberSmall.copyWith(
              fontSize: 13 * unit,
              color: AppColors.text,
              shadows: const <Shadow>[Shadow(blurRadius: 4)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(canvas, c + Offset(-label.width / 2, 12 * unit));
      }
    }

    if (points.isEmpty) return;
    final Color trackColor = confirmed ? color : AppColors.textMuted;
    final List<Offset> px = <Offset>[for (final Offset p in points) _px(p, size)];
    if (px.length >= 2) {
      final Path path = Path()..moveTo(px.first.dx, px.first.dy);
      for (final Offset p in px.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7 * unit
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = trackColor.withValues(alpha: 0.25)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * unit),
      );
      // Trail that fades towards the oldest point.
      for (int i = 1; i < px.length; i++) {
        final double t = i / (px.length - 1);
        canvas.drawLine(
          px[i - 1],
          px[i],
          Paint()
            ..strokeWidth = (1.2 + 1.8 * t) * unit
            ..strokeCap = StrokeCap.round
            ..color = trackColor.withValues(alpha: 0.3 + 0.7 * t),
        );
      }
    }
    canvas.drawPoints(
      PointMode.points,
      px,
      Paint()
        ..strokeWidth = 3.2 * unit
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.85),
    );

    final int? b = bounceIndex;
    if (b != null && b >= 0 && b < px.length) {
      canvas.drawCircle(
        px[b],
        7 * unit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * unit
          ..color = AppColors.warning,
      );
    }

    final Offset head = px.last;
    canvas.drawCircle(
      head,
      9 * unit,
      Paint()
        ..color = trackColor.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * unit),
    );
    canvas.drawCircle(head, 4 * unit, Paint()..color = Colors.white);
  }

  static String _meters(double m) {
    final String fixed = m.toStringAsFixed(2);
    return fixed.endsWith('.00') ? fixed.substring(0, fixed.length - 3) : fixed;
  }

  @override
  bool shouldRepaint(_TrackPainter oldDelegate) =>
      !identical(oldDelegate.points, points) ||
      oldDelegate.confirmed != confirmed ||
      oldDelegate.bounceIndex != bounceIndex ||
      !identical(oldDelegate.roi, roi) ||
      !identical(oldDelegate.marks, marks) ||
      oldDelegate.showMarkLabels != showMarkLabels ||
      oldDelegate.color != color;
}
