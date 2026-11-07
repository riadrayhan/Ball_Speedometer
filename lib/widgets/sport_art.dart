import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/sport.dart';

/// A red leather cricket ball with a stitched seam.
class CricketBallArt extends StatelessWidget {
  const CricketBallArt({super.key, this.size = 64, this.rotation = -0.45});

  final double size;

  /// Seam angle in radians.
  final double rotation;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _CricketBallPainter(rotation)),
      );
}

/// A classic black-and-white panelled football.
class FootballArt extends StatelessWidget {
  const FootballArt({super.key, this.size = 64, this.rotation = 0});

  final double size;
  final double rotation;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _FootballPainter(rotation)),
      );
}

/// A neutral ball (custom sport): a tinted sphere with a single curved seam.
class GenericBallArt extends StatelessWidget {
  const GenericBallArt({super.key, this.size = 64, this.color = AppColors.accentCyan});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _GenericBallPainter(color)),
      );
}

/// The ball art that represents [sport].
class SportArt extends StatelessWidget {
  const SportArt({super.key, required this.sport, this.size = 64});

  final Sport sport;
  final double size;

  @override
  Widget build(BuildContext context) => switch (sport) {
        Sport.cricketBowling => CricketBallArt(size: size),
        Sport.cricketThrow => CricketBallArt(size: size, rotation: 0.6),
        Sport.footballKick => FootballArt(size: size),
        Sport.custom => GenericBallArt(size: size),
      };
}

/// Round, tinted badge with the sport's ball art (lists, chips, headers).
class SportBadge extends StatelessWidget {
  const SportBadge({super.key, required this.sport, this.size = 48});

  final Sport sport;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Color tint = sport.tint;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: <Color>[tint.withValues(alpha: 0.30), tint.withValues(alpha: 0.08)],
        ),
        border: Border.all(color: tint.withValues(alpha: 0.45)),
      ),
      alignment: Alignment.center,
      child: SportArt(sport: sport, size: size * 0.62),
    );
  }
}

void _paintBallShadow(Canvas canvas, Offset c, double r) {
  canvas.drawCircle(
    c + Offset(0, r * 0.06),
    r,
    Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12),
  );
}

void _paintSpecular(Canvas canvas, Offset c, double r) {
  final Rect rect = Rect.fromCircle(center: c, radius: r);
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.45, -0.5),
        radius: 0.55,
        colors: <Color>[Colors.white.withValues(alpha: 0.42), Colors.white.withValues(alpha: 0)],
      ).createShader(rect),
  );
  // Rim darkening for volume.
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: <Color>[Colors.transparent, Colors.black.withValues(alpha: 0.28)],
        stops: const <double>[0.72, 1],
      ).createShader(rect),
  );
}

class _CricketBallPainter extends CustomPainter {
  const _CricketBallPainter(this.rotation);

  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    final double r = size.shortestSide / 2 * 0.94;
    final Offset c = size.center(Offset.zero);
    final Rect rect = Rect.fromCircle(center: c, radius: r);
    _paintBallShadow(canvas, c, r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          radius: 0.95,
          colors: <Color>[Color(0xFFFF7D70), AppColors.cricket, Color(0xFF9A231D), Color(0xFF3E0C0A)],
          stops: <double>[0, 0.35, 0.78, 1],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    final double gap = r * 0.07;
    final Paint seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, r * 0.035)
      ..color = const Color(0xFFF6E7CF).withValues(alpha: 0.92);
    final Paint stitch = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(0.7, r * 0.03)
      ..color = const Color(0xFFFFF4E2).withValues(alpha: 0.85);
    // The seam seen slightly from the side: a gentle curve across the ball.
    for (final double side in <double>[-1, 1]) {
      final Path path = Path()
        ..moveTo(-r * 1.1, side * gap + r * 0.18)
        ..quadraticBezierTo(0, side * gap - r * 0.32, r * 1.1, side * gap + r * 0.18);
      canvas.drawPath(path, seam);
    }
    const int stitches = 11;
    for (int i = 1; i < stitches; i++) {
      final double t = i / stitches;
      final double x = -r * 1.1 + t * r * 2.2;
      // Point on the centre curve and its local normal.
      final double y = _quad(r * 0.18, -r * 0.32, r * 0.18, t);
      final double dy = 2 * (1 - t) * (-r * 0.32 - r * 0.18) + 2 * t * (r * 0.18 + r * 0.32);
      final Offset tangent = Offset(r * 2.2, dy);
      final Offset normal = Offset(-tangent.dy, tangent.dx) / tangent.distance;
      for (final double side in <double>[-1, 1]) {
        final Offset base = Offset(x, y) + normal * (side * gap * 1.9);
        canvas.drawLine(base - normal * (gap * 0.55), base + normal * (gap * 0.55), stitch);
      }
    }
    canvas.restore();
    _paintSpecular(canvas, c, r);
  }

  static double _quad(double p0, double p1, double p2, double t) =>
      (1 - t) * (1 - t) * p0 + 2 * (1 - t) * t * p1 + t * t * p2;

  @override
  bool shouldRepaint(_CricketBallPainter oldDelegate) => oldDelegate.rotation != rotation;
}

class _FootballPainter extends CustomPainter {
  const _FootballPainter(this.rotation);

  final double rotation;

  static const Color _panel = Color(0xFF151B23);

  @override
  void paint(Canvas canvas, Size size) {
    final double r = size.shortestSide / 2 * 0.94;
    final Offset c = size.center(Offset.zero);
    final Rect rect = Rect.fromCircle(center: c, radius: r);
    _paintBallShadow(canvas, c, r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.35),
          radius: 1.0,
          colors: <Color>[Color(0xFFFFFFFF), Color(0xFFE9EEF3), Color(0xFFAEB9C5)],
          stops: <double>[0, 0.55, 1],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    final Paint fill = Paint()..color = _panel;
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, r * 0.035)
      ..color = _panel.withValues(alpha: 0.75);

    final double inner = r * 0.30;
    final List<Offset> centre = _pentagon(Offset.zero, inner, -math.pi / 2);
    canvas.drawPath(Path()..addPolygon(centre, true), fill);
    final List<List<Offset>> outer = <List<Offset>>[];
    for (int i = 0; i < 5; i++) {
      final double a = -math.pi / 2 + i * 2 * math.pi / 5;
      final Offset dir = Offset(math.cos(a), math.sin(a));
      final Offset centreOuter = dir * (r * 0.92);
      final List<Offset> pent = _pentagon(centreOuter, r * 0.30, a + math.pi);
      outer.add(pent);
      canvas.drawPath(Path()..addPolygon(pent, true), fill);
      // Seam from the centre pentagon's vertex to the outer pentagon's inner vertex.
      canvas.drawLine(centre[i], pent[0], line);
    }
    // Hexagon edges between neighbouring outer pentagons.
    for (int i = 0; i < 5; i++) {
      final List<Offset> a = outer[i];
      final List<Offset> b = outer[(i + 1) % 5];
      canvas.drawLine(a[4], b[1], line);
    }
    canvas.restore();
    _paintSpecular(canvas, c, r);
  }

  static List<Offset> _pentagon(Offset centre, double radius, double startAngle) => <Offset>[
        for (int k = 0; k < 5; k++)
          centre +
              Offset(math.cos(startAngle + k * 2 * math.pi / 5), math.sin(startAngle + k * 2 * math.pi / 5)) * radius,
      ];

  @override
  bool shouldRepaint(_FootballPainter oldDelegate) => oldDelegate.rotation != rotation;
}

class _GenericBallPainter extends CustomPainter {
  const _GenericBallPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double r = size.shortestSide / 2 * 0.94;
    final Offset c = size.center(Offset.zero);
    final Rect rect = Rect.fromCircle(center: c, radius: r);
    _paintBallShadow(canvas, c, r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          colors: <Color>[Color.lerp(color, Colors.white, 0.45)!, color, Color.lerp(color, Colors.black, 0.6)!],
          stops: const <double>[0, 0.45, 1],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    final Paint seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, r * 0.07)
      ..color = Colors.white.withValues(alpha: 0.8);
    canvas.drawArc(Rect.fromCircle(center: c + Offset(-r * 1.25, 0), radius: r * 0.95), -0.9, 1.8, false, seam);
    canvas.drawArc(Rect.fromCircle(center: c + Offset(r * 1.25, 0), radius: r * 0.95), math.pi - 0.9, 1.8, false, seam);
    canvas.restore();
    _paintSpecular(canvas, c, r);
  }

  @override
  bool shouldRepaint(_GenericBallPainter oldDelegate) => oldDelegate.color != color;
}
