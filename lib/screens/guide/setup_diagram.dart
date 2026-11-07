import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/sport.dart';
import 'field_painting.dart';

/// Where the phone stands relative to the ball's path.
enum CameraPlacement {
  /// Square to the path, at the side: the most accurate.
  sideOn,

  /// Behind and to the side of the start (indoor nets, little room).
  confined,
}

/// Localized text drawn on the diagram.
@immutable
class SetupDiagramLabels {
  const SetupDiagramLabels({
    required this.startMark,
    required this.endMark,
    required this.startName,
    required this.endName,
    required this.distance,
    required this.phone,
    required this.net,
  });

  /// Distance labels of the two calibration marks (`0 m`, `20.12 m`).
  final String startMark;
  final String endMark;

  /// What stands at each end (`Bowler`, `Batter`).
  final String startName;
  final String endName;

  /// Recommended camera distance (`15–25 m`).
  final String distance;
  final String phone;
  final String net;

  List<String> get _all => <String>[startMark, endMark, startName, endName, distance, phone, net];

  @override
  bool operator ==(Object other) {
    if (other is! SetupDiagramLabels) return false;
    final List<String> a = _all;
    final List<String> b = other._all;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_all);
}

/// A top-down diagram of the setup for [sport]: the field, the two
/// calibration marks, the ball's path and the phone with its field of view
/// covering both marks.
class SetupDiagram extends StatelessWidget {
  const SetupDiagram({super.key, required this.sport, required this.placement, required this.labels});

  static const double aspectRatio = 1.45;

  final Sport sport;
  final CameraPlacement placement;
  final SetupDiagramLabels labels;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: CustomPaint(
        painter: SetupDiagramPainter(
          sport: sport,
          placement: placement,
          labels: labels,
          textScaler: FieldPaint.diagramScaler(context),
        ),
      ),
    );
  }
}

/// Positions (in the diagram's unit square) the field painters report back.
typedef _FieldLayout = ({Offset start, Offset end, Offset startName, Offset endName, Color path, double cameraX});

class SetupDiagramPainter extends CustomPainter {
  SetupDiagramPainter({
    required this.sport,
    required this.placement,
    required this.labels,
    required this.textScaler,
  });

  final Sport sport;
  final CameraPlacement placement;
  final SetupDiagramLabels labels;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect r = Offset.zero & size;
    final RRect shape = RRect.fromRectAndRadius(r.deflate(0.5), const Radius.circular(AppRadii.card));
    Offset p(double x, double y) => Offset(r.left + r.width * x, r.top + r.height * y);

    canvas.save();
    canvas.clipRRect(shape);
    FieldPaint.grassField(canvas, Path()..addRRect(shape), r, stripes: 12);

    final _FieldLayout field = switch (sport) {
      Sport.cricketBowling => _cricketPitch(canvas, p, r),
      Sport.footballKick => _footballArea(canvas, p, r),
      Sport.cricketThrow => _openField(canvas, p, r, stumpsAtEnd: true),
      Sport.custom => _openField(canvas, p, r, stumpsAtEnd: false),
    };
    final Offset m1 = p(field.start.dx, field.start.dy);
    final Offset m2 = p(field.end.dx, field.end.dy);
    final bool sideOn = placement == CameraPlacement.sideOn;

    if (!sideOn && sport.isCricket) {
      final Rect net = Rect.fromLTRB(r.width * 0.07, r.height * 0.22, r.width * 0.93, r.height * 0.53);
      FieldPaint.dashedPath(
        canvas,
        Path()..addRRect(RRect.fromRectAndRadius(net, const Radius.circular(8))),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = AppColors.text.withValues(alpha: 0.55),
        dash: 4,
        gap: 3,
      );
      FieldPaint.label(
        canvas,
        labels.net,
        Offset(net.right - 6, net.top),
        align: const Alignment(1, 0),
        style: FieldPaint.labelStyle.copyWith(fontSize: 11, color: AppColors.textMuted),
        background: AppColors.bg.withValues(alpha: 0.75),
        textScaler: textScaler,
      );
    }

    // The phone and its field of view through both marks.
    final Offset camera = sideOn
        ? p(field.cameraX, 0.885)
        : p(math.max(0.06, field.start.dx - 0.16), 0.86);
    final Offset towards = Offset.lerp(m1, m2, 0.5)! - camera;
    final double heading = math.atan2(towards.dy, towards.dx);
    final double a1 = math.atan2(m1.dy - camera.dy, m1.dx - camera.dx);
    final double a2 = math.atan2(m2.dy - camera.dy, m2.dx - camera.dx);
    final double lo = math.min(a1, a2) - 0.17;
    final double hi = math.max(a1, a2) + 0.17;
    final double reach = math.max((m1 - camera).distance, (m2 - camera).distance) * 1.45;
    final Offset apex = camera + Offset(math.cos(heading), math.sin(heading)) * (r.width * 0.035);
    FieldPaint.fovCone(
      canvas,
      apex,
      apex + Offset(math.cos(lo), math.sin(lo)) * reach,
      apex + Offset(math.cos(hi), math.sin(hi)) * reach,
      opacity: 0.85,
    );

    // The ball's path and the calibration marks.
    final Offset dir = m2 - m1;
    final Offset unit = dir / dir.distance;
    final Offset pathFrom = m1 + unit * (r.width * 0.035);
    final Offset pathTo = m2 - unit * (r.width * 0.045);
    final Paint pathPaint = Paint()
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = field.path;
    FieldPaint.dashedLine(canvas, pathFrom, pathTo, pathPaint, dash: 7, gap: 5);
    FieldPaint.arrowHead(canvas, pathTo + unit * 6, dir, 9, field.path);
    final double markR = math.max(5.0, r.width * 0.017);
    FieldPaint.marker(canvas, m1, markR);
    FieldPaint.marker(canvas, m2, markR);
    final TextStyle markStyle = FieldPaint.labelStyle.copyWith(color: AppColors.onAccent, fontSize: 12);
    FieldPaint.label(canvas, labels.startMark, m1 + Offset(0, r.height * 0.125), style: markStyle, background: AppColors.accent, textScaler: textScaler);
    FieldPaint.label(canvas, labels.endMark, m2 + Offset(0, r.height * 0.125), style: markStyle, background: AppColors.accent, textScaler: textScaler);
    final TextStyle nameStyle = FieldPaint.labelStyle.copyWith(fontSize: 12, color: AppColors.text);
    final Color nameFill = AppColors.bg.withValues(alpha: 0.6);
    FieldPaint.label(canvas, labels.startName, p(field.startName.dx, field.startName.dy), style: nameStyle, background: nameFill, textScaler: textScaler);
    FieldPaint.label(canvas, labels.endName, p(field.endName.dx, field.endName.dy), style: nameStyle, background: nameFill, textScaler: textScaler);

    // Distance to the path, square to it.
    if (sideOn) {
      final double pathY = m1.dy + r.height * 0.065;
      final Offset foot = Offset(camera.dx, pathY);
      final Offset base = camera - Offset(0, r.height * 0.075);
      FieldPaint.dimension(canvas, base, foot);
      final Paint square = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.text.withValues(alpha: 0.8);
      const double q = 8;
      canvas.drawPath(
        Path()
          ..moveTo(foot.dx, foot.dy + q)
          ..lineTo(foot.dx + q, foot.dy + q)
          ..lineTo(foot.dx + q, foot.dy),
        square,
      );
      FieldPaint.label(
        canvas,
        labels.distance,
        Offset.lerp(base, foot, 0.5)!,
        background: AppColors.bg.withValues(alpha: 0.9),
        border: AppColors.outline,
        textScaler: textScaler,
      );
    }

    FieldPaint.phone(canvas, camera, r.width * 0.115, angle: heading + math.pi / 2, showScreen: false);
    FieldPaint.label(
      canvas,
      labels.phone,
      camera + Offset(r.width * 0.075, sideOn ? 0 : r.height * 0.06),
      align: const Alignment(-1, 0),
      style: FieldPaint.labelStyle.copyWith(fontSize: 12, color: AppColors.accent),
      background: AppColors.bg.withValues(alpha: 0.75),
      textScaler: textScaler,
    );
    canvas.restore();

    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.outline,
    );
  }

  /// A cricket pitch across the diagram, bowler's end on the left.
  _FieldLayout _cricketPitch(Canvas canvas, Offset Function(double, double) p, Rect r) {
    const double y = 0.37;
    final Rect pitch = Rect.fromLTRB(r.width * 0.12, r.height * 0.315, r.width * 0.88, r.height * 0.425);
    FieldPaint.pitch(canvas, <Offset>[pitch.topLeft, pitch.topRight, pitch.bottomRight, pitch.bottomLeft]);
    for (final double x in <double>[0.19, 0.81]) {
      FieldPaint.chalkLine(canvas, p(x, 0.29), p(x, 0.45));
    }
    for (final double x in <double>[0.228, 0.772]) {
      FieldPaint.chalkLine(canvas, p(x, 0.275), p(x, 0.465));
    }
    final double spacing = r.height * 0.012;
    FieldPaint.stumpsTop(canvas, p(0.19, y), spacing);
    FieldPaint.stumpsTop(canvas, p(0.81, y), spacing);
    return (
      start: const Offset(0.19, y),
      end: const Offset(0.81, y),
      startName: const Offset(0.19, 0.2),
      endName: const Offset(0.81, 0.2),
      path: AppColors.cricket,
      cameraX: 0.5,
    );
  }

  /// The penalty area and goal, goal on the right; the marks are the spot
  /// and the goal line straight ahead (11 m).
  _FieldLayout _footballArea(Canvas canvas, Offset Function(double, double) p, Rect r) {
    const double y = 0.37;
    const double goalX = 0.85;
    const double metre = 0.40 / 11; // diagram width per metre
    final double aspect = r.width / r.height;
    double dy(double metres) => metres * metre * aspect;
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = FieldPaint.chalk.withValues(alpha: 0.8);

    canvas.drawLine(p(goalX, 0), p(goalX, 1), line);
    // Goal area (5.5 m) and penalty area (16.5 m).
    const double goalAreaX = goalX - 5.5 * metre;
    final double goalAreaBottom = y + dy(9.16);
    canvas.drawLine(p(goalAreaX, 0), p(goalAreaX, goalAreaBottom), line);
    canvas.drawLine(p(goalAreaX, goalAreaBottom), p(goalX, goalAreaBottom), line);
    const double penaltyX = goalX - 16.5 * metre;
    canvas.drawLine(p(penaltyX, 0), p(penaltyX, 1), line);
    const double spotX = goalX - 11 * metre;
    // The "D": the part of the 9.15 m circle round the spot outside the area.
    final double radius = 9.15 * metre * r.width;
    final double cut = math.acos(((penaltyX - spotX) * r.width / radius).clamp(-1.0, 1.0));
    canvas.drawArc(Rect.fromCircle(center: p(spotX, y), radius: radius), cut, 2 * (math.pi - cut), false, line);
    canvas.drawCircle(p(spotX, y), 2.5, Paint()..color = FieldPaint.chalk);

    // The goal: frame and net.
    final double half = dy(3.66);
    final Rect net = Rect.fromLTRB(p(goalX, 0).dx, p(0, y - half).dy, p(goalX + 0.055, 0).dx, p(0, y + half).dy);
    canvas.drawRect(net, Paint()..color = Colors.white.withValues(alpha: 0.06));
    final Paint mesh = Paint()
      ..strokeWidth = 0.6
      ..color = Colors.white.withValues(alpha: 0.22);
    for (double x = net.left; x <= net.right; x += net.width / 4) {
      canvas.drawLine(Offset(x, net.top), Offset(x, net.bottom), mesh);
    }
    for (double yy = net.top; yy <= net.bottom; yy += net.height / 8) {
      canvas.drawLine(Offset(net.left, yy), Offset(net.right, yy), mesh);
    }
    canvas.drawRect(
      net,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.5),
    );
    canvas.drawLine(
      net.topLeft,
      net.bottomLeft,
      Paint()
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
    return (
      start: const Offset(spotX, y),
      end: const Offset(goalX, y),
      startName: const Offset(spotX, 0.2),
      endName: Offset(goalX - 0.02, math.max(0.08, y - half - 0.07)),
      path: AppColors.text,
      cameraX: (spotX + goalX) / 2,
    );
  }

  /// Open ground with two marks; a throw ends at the stumps.
  _FieldLayout _openField(Canvas canvas, Offset Function(double, double) p, Rect r, {required bool stumpsAtEnd}) {
    const double y = 0.40;
    for (final double x in <double>[0.2, 0.8]) {
      canvas.drawOval(
        Rect.fromCenter(center: p(x, y), width: r.width * 0.07, height: r.height * 0.045),
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      );
    }
    if (stumpsAtEnd) FieldPaint.stumpsTop(canvas, p(0.8, y), r.height * 0.012);
    return (
      start: const Offset(0.2, y),
      end: const Offset(0.8, y),
      startName: const Offset(0.2, 0.22),
      endName: const Offset(0.8, 0.22),
      path: stumpsAtEnd ? AppColors.cricket : AppColors.accentCyan,
      cameraX: 0.5,
    );
  }

  @override
  bool shouldRepaint(SetupDiagramPainter oldDelegate) =>
      oldDelegate.sport != sport ||
      oldDelegate.placement != placement ||
      oldDelegate.labels != labels ||
      oldDelegate.textScaler != textScaler;
}
