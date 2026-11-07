import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'field_painting.dart';

/// Labels drawn on the [SpeedProfileChart].
@immutable
class SpeedProfileLabels {
  const SpeedProfileLabels({
    required this.release,
    required this.average,
    required this.bounce,
    required this.distance,
    required this.speed,
  });

  final String release;
  final String average;
  final String bounce;
  final String distance;
  final String speed;

  @override
  bool operator ==(Object other) =>
      other is SpeedProfileLabels &&
      other.release == release &&
      other.average == average &&
      other.bounce == bounce &&
      other.distance == distance &&
      other.speed == speed;

  @override
  int get hashCode => Object.hash(release, average, bounce, distance, speed);
}

/// Speed along the pitch for a typical delivery: highest at release, slowly
/// falling with air drag, a step down at the bounce, and the average speed
/// over the pre-bounce flight as a dashed line below the release speed.
class SpeedProfileChart extends StatelessWidget {
  const SpeedProfileChart({super.key, required this.labels});

  final SpeedProfileLabels labels;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.75,
      child: CustomPaint(painter: _SpeedProfilePainter(labels: labels, textScaler: FieldPaint.diagramScaler(context))),
    );
  }
}

class _SpeedProfilePainter extends CustomPainter {
  _SpeedProfilePainter({required this.labels, required this.textScaler});

  final SpeedProfileLabels labels;
  final TextScaler textScaler;

  /// Drag constant of a cricket ball (1/m), from rho·Cd·A / 2m.
  static const double _k = 0.0069;
  static const double _bounceM = 15.5;
  static const double _lengthM = 20;

  /// Share of the speed kept through the bounce.
  static const double _bounceKeep = 0.86;
  static const double _minV = 0.70;
  static const double _maxV = 1.04;

  static double _speed(double s) {
    if (s <= _bounceM) return math.exp(-_k * s);
    return math.exp(-_k * _bounceM) * _bounceKeep * math.exp(-_k * (s - _bounceM));
  }

  /// Distance / time over the pre-bounce segment, relative to release.
  static double get _average {
    const double ks = _k * _bounceM;
    return ks / (math.exp(ks) - 1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final TextStyle small = FieldPaint.labelStyle.copyWith(fontSize: 11, color: AppColors.textMuted);
    final Rect plot = Rect.fromLTRB(10, 22, size.width - 10, size.height - 26);
    Offset at(double s, double v) => Offset(
          plot.left + plot.width * (s / _lengthM),
          plot.bottom - plot.height * ((v - _minV) / (_maxV - _minV)),
        );

    // Axes.
    final Paint axis = Paint()
      ..strokeWidth = 1
      ..color = AppColors.outline;
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, axis);
    canvas.drawLine(plot.bottomLeft, plot.topLeft, axis);
    FieldPaint.label(canvas, labels.speed, Offset(plot.left + 4, plot.top - 12), align: const Alignment(-1, 0), style: small, textScaler: textScaler);
    FieldPaint.label(canvas, labels.distance, Offset(plot.center.dx, plot.bottom + 14), style: small, textScaler: textScaler);

    // Bounce marker.
    final Offset bounceTop = at(_bounceM, _maxV);
    FieldPaint.dashedLine(
      canvas,
      Offset(bounceTop.dx, plot.top),
      Offset(bounceTop.dx, plot.bottom),
      Paint()
        ..strokeWidth = 1
        ..color = AppColors.textFaint,
      dash: 3,
      gap: 3,
    );
    FieldPaint.label(canvas, labels.bounce, Offset(bounceTop.dx, plot.top - 12), style: small, textScaler: textScaler);

    // The speed curve with a soft fill underneath.
    final Path before = Path();
    final Path fill = Path()..moveTo(plot.left, plot.bottom);
    const int steps = 40;
    for (int i = 0; i <= steps; i++) {
      final double s = _bounceM * i / steps;
      final Offset pt = at(s, _speed(s));
      if (i == 0) {
        before.moveTo(pt.dx, pt.dy);
      } else {
        before.lineTo(pt.dx, pt.dy);
      }
      fill.lineTo(pt.dx, pt.dy);
    }
    final Path after = Path();
    for (int i = 0; i <= 10; i++) {
      final double s = _bounceM + (_lengthM - _bounceM) * i / 10;
      final Offset pt = at(s, _speed(s + (i == 0 ? 1e-9 : 0)));
      if (i == 0) {
        after.moveTo(pt.dx, pt.dy);
      } else {
        after.lineTo(pt.dx, pt.dy);
      }
      fill.lineTo(pt.dx, pt.dy);
    }
    fill
      ..lineTo(plot.right, plot.bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = ui.Gradient.linear(
          plot.topCenter,
          plot.bottomCenter,
          <Color>[AppColors.accent.withValues(alpha: 0.18), AppColors.accent.withValues(alpha: 0)],
        ),
    );
    canvas.drawPath(
      before,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = AppColors.accent,
    );
    // The drop at the bounce.
    final Offset drop1 = at(_bounceM, _speed(_bounceM));
    final Offset drop2 = at(_bounceM, _speed(_bounceM + 1e-9));
    FieldPaint.dashedLine(
      canvas,
      drop1,
      drop2,
      Paint()
        ..strokeWidth = 2
        ..color = AppColors.accent.withValues(alpha: 0.6),
      dash: 3,
      gap: 3,
    );
    canvas.drawPath(
      after,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.accent.withValues(alpha: 0.55),
    );

    // Average over the pre-bounce flight.
    final double avg = _average;
    final Offset a0 = at(0, avg);
    final Offset a1 = at(_bounceM, avg);
    FieldPaint.dashedLine(
      canvas,
      a0,
      a1,
      Paint()
        ..strokeWidth = 2
        ..color = AppColors.accentCyan,
      dash: 6,
      gap: 4,
    );
    FieldPaint.label(
      canvas,
      labels.average,
      Offset(a1.dx - 6, a1.dy + 12),
      align: const Alignment(1, 0),
      style: FieldPaint.labelStyle.copyWith(fontSize: 12, color: AppColors.accentCyan),
      background: AppColors.surface.withValues(alpha: 0.85),
      textScaler: textScaler,
    );

    // Release point.
    final Offset release = at(0, 1);
    canvas.drawCircle(release, 9, Paint()..color = AppColors.accent.withValues(alpha: 0.25));
    canvas.drawCircle(release, 5, Paint()..color = AppColors.accent);
    FieldPaint.label(
      canvas,
      labels.release,
      release + const Offset(12, -2),
      align: const Alignment(-1, 0),
      style: FieldPaint.labelStyle.copyWith(fontSize: 12, color: AppColors.onAccent),
      background: AppColors.accent,
      textScaler: textScaler,
    );
  }

  @override
  bool shouldRepaint(_SpeedProfilePainter oldDelegate) =>
      oldDelegate.labels != labels || oldDelegate.textScaler != textScaler;
}
