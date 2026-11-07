import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../guide/field_painting.dart';

/// Plays a one-shot illustration animation each time [active] becomes true
/// (the page is on screen). Pages that are only peeking in during a swipe
/// stay at the start frame. Reduced-motion settings jump to the end frame.
class OnboardingArtAnimator extends StatefulWidget {
  const OnboardingArtAnimator({
    super.key,
    required this.active,
    required this.duration,
    required this.builder,
  });

  final bool active;
  final Duration duration;
  final Widget Function(BuildContext context, Animation<double> progress) builder;

  @override
  State<OnboardingArtAnimator> createState() => _OnboardingArtAnimatorState();
}

class _OnboardingArtAnimatorState extends State<OnboardingArtAnimator> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: widget.duration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && widget.active) _play();
  }

  @override
  void didUpdateWidget(OnboardingArtAnimator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _play();
  }

  void _play() {
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

/// Page 1: a phone on a tripod, side-on to a cricket pitch, its field of view
/// covering the whole pitch while a delivery is tracked from release to the stumps.
class TripodScenePainter extends CustomPainter {
  TripodScenePainter({required this.progress, required this.distanceLabel, required this.textScaler})
      : super(repaint: progress);

  final Animation<double> progress;
  final String distanceLabel;
  final TextScaler textScaler;

  static double _farX(double f) => 0.19 + 0.62 * f;
  static double _nearX(double f) => 0.15 + 0.70 * f;
  static double _midX(double f) => 0.17 + 0.66 * f;

  /// Ball position (normalized) at flight progress [u]: arc down to the bounce, then up.
  static Offset _ball(double u) {
    const double bounceU = 0.72;
    final double x = _midX(0.06 + 0.91 * u);
    final double y;
    if (u <= bounceU) {
      final double k = u / bounceU;
      y = 0.25 + (0.418 - 0.25) * k * k;
    } else {
      final double k = (u - bounceU) / (1 - bounceU);
      y = 0.418 - 0.06 * k * (2 - k);
    }
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Rect r = FieldPaint.fit(size, 1.22);
    Offset p(double x, double y) => Offset(r.left + r.width * x, r.top + r.height * y);
    Offset pp(Offset n) => p(n.dx, n.dy);
    final double t = progress.value;

    // Field.
    final Rect fieldRect = Rect.fromLTRB(r.left, r.top + r.height * 0.10, r.right, r.top + r.height * 0.95);
    final Path field = Path()..addOval(fieldRect);
    FieldPaint.grassField(canvas, field, fieldRect, stripes: 13);
    canvas.save();
    canvas.clipPath(field);
    FieldPaint.floodlights(canvas, fieldRect);
    canvas.restore();
    canvas.drawOval(
      fieldRect.deflate(r.width * 0.03),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.10),
    );

    // Pitch, creases and stumps.
    FieldPaint.pitch(canvas, <Offset>[p(_farX(0), 0.36), p(_farX(1), 0.36), p(_nearX(1), 0.475), p(_nearX(0), 0.475)]);
    for (final double f in <double>[0.10, 0.90]) {
      FieldPaint.chalkLine(canvas, p(_farX(f), 0.36), p(_nearX(f), 0.475));
    }
    final double stumpHeight = r.height * 0.085;
    FieldPaint.stumpsSide(canvas, p(_midX(0.03), 0.418), stumpHeight);
    FieldPaint.stumpsSide(canvas, p(_midX(0.97), 0.418), stumpHeight);

    // Field of view.
    final double cone = FieldPaint.interval(t, 0.0, 0.3, Curves.easeOut);
    final Offset lens = p(0.5, 0.735);
    FieldPaint.fovCone(canvas, lens, p(0.02, 0.26), p(0.98, 0.26), opacity: math.max(0.25, cone));

    // Ball flight with the tracked points left behind.
    final double u = FieldPaint.interval(t, 0.28, 0.86);
    if (u > 0) {
      final Paint dot = Paint()..color = AppColors.accent.withValues(alpha: 0.75);
      for (double s = 0; s <= u; s += 0.055) {
        canvas.drawCircle(pp(_ball(s)), math.max(1.4, r.width * 0.0055), dot);
      }
      final List<Offset> trail = <Offset>[
        for (int k = 7; k >= 0; k--) pp(_ball(math.max(0, u - k * 0.03))),
      ];
      FieldPaint.ballWithTrail(canvas, trail, math.max(2.5, r.width * 0.014), AppColors.cricket);
    }

    // Phone on the tripod and the distance to the pitch.
    FieldPaint.tripod(canvas, p(0.5, 0.80), r.height * 0.15);
    FieldPaint.phone(canvas, p(0.5, 0.775), r.width * 0.21);
    final double dim = FieldPaint.interval(t, 0.12, 0.38, Curves.easeOut);
    if (dim > 0) {
      final Offset a = p(0.5, 0.715);
      final Offset b = Offset.lerp(a, p(0.5, 0.49), dim)!;
      FieldPaint.dimension(canvas, a, b, opacity: dim);
      FieldPaint.label(
        canvas,
        distanceLabel,
        p(0.5, 0.60),
        background: AppColors.bg.withValues(alpha: 0.85),
        border: AppColors.outline,
        textScaler: textScaler,
        opacity: dim,
      );
    }
  }

  @override
  bool shouldRepaint(TripodScenePainter oldDelegate) =>
      oldDelegate.distanceLabel != distanceLabel || oldDelegate.textScaler != textScaler;
}

/// Page 2: the phone's view of the pitch with the two calibration marks tapped
/// on the base of the stumps, the calibrated path and the known distance.
class CalibrationPainter extends CustomPainter {
  CalibrationPainter({
    required this.progress,
    required this.startLabel,
    required this.endLabel,
    required this.textScaler,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final String startLabel;
  final String endLabel;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect r = FieldPaint.fit(size, 1.6);
    final double t = progress.value;

    // Phone frame (landscape).
    final Rect frame = Rect.fromLTWH(r.left + r.width * 0.02, r.top + r.height * 0.04, r.width * 0.96, r.height * 0.70);
    final RRect body = RRect.fromRectAndRadius(frame, Radius.circular(frame.height * 0.14));
    canvas.drawRRect(
      body.shift(Offset(0, frame.height * 0.04)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, frame.height * 0.06),
    );
    canvas.drawRRect(body, Paint()..color = FieldPaint.phoneBody);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = FieldPaint.phoneEdge,
    );
    final double bezel = frame.height * 0.06;
    final Rect screen = Rect.fromLTRB(frame.left + bezel * 1.6, frame.top + bezel, frame.right - bezel, frame.bottom - bezel);
    canvas.drawCircle(Offset(frame.left + bezel * 0.85, frame.center.dy), bezel * 0.28, Paint()..color = FieldPaint.phoneEdge);
    final RRect screenShape = RRect.fromRectAndRadius(screen, Radius.circular(frame.height * 0.07));
    Offset s(double x, double y) => Offset(screen.left + screen.width * x, screen.top + screen.height * y);

    canvas.save();
    canvas.clipRRect(screenShape);
    canvas.drawRect(
      screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF0A121B), Color(0xFF122231)],
        ).createShader(screen),
    );
    final Rect grassRect = Rect.fromLTRB(screen.left, s(0, 0.46).dy, screen.right, screen.bottom);
    FieldPaint.grassField(canvas, Path()..addRect(grassRect), grassRect, stripes: 15);
    FieldPaint.floodlights(canvas, screen, strength: 0.8);
    FieldPaint.pitch(canvas, <Offset>[s(0.08, 0.58), s(0.92, 0.58), s(0.97, 0.74), s(0.03, 0.74)]);
    FieldPaint.chalkLine(canvas, s(0.17, 0.58), s(0.13, 0.74));
    FieldPaint.chalkLine(canvas, s(0.83, 0.58), s(0.87, 0.74));
    final Offset m1 = s(0.12, 0.66);
    final Offset m2 = s(0.88, 0.66);
    final double stumpHeight = screen.height * 0.22;
    FieldPaint.stumpsSide(canvas, m1, stumpHeight);
    FieldPaint.stumpsSide(canvas, m2, stumpHeight);

    // Detection band above the calibrated path, as the live screen shows it.
    final double band = FieldPaint.interval(t, 0.78, 1.0, Curves.easeOut);
    if (band > 0) {
      final Path roi = Path()..addPolygon(<Offset>[m1, m2, s(0.88, 0.16), s(0.12, 0.16)], true);
      canvas.drawPath(roi, Paint()..color = AppColors.accent.withValues(alpha: 0.07 * band));
      FieldPaint.dashedPath(
        canvas,
        roi,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.accent.withValues(alpha: 0.35 * band),
        dash: 4,
        gap: 4,
      );
    }

    // The calibrated path between the marks.
    final double path = FieldPaint.interval(t, 0.55, 0.8, Curves.easeInOut);
    if (path > 0) {
      canvas.drawLine(
        m1,
        Offset.lerp(m1, m2, path)!,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = AppColors.accent.withValues(alpha: 0.9),
      );
    }
    final double markR = math.max(4.0, screen.height * 0.045);
    final double a1 = FieldPaint.interval(t, 0.08, 0.3, Curves.elasticOut);
    final double a2 = FieldPaint.interval(t, 0.32, 0.54, Curves.elasticOut);
    FieldPaint.ripple(canvas, m1, markR * 5, FieldPaint.interval(t, 0.06, 0.4));
    FieldPaint.ripple(canvas, m2, markR * 5, FieldPaint.interval(t, 0.30, 0.64));
    if (a1 > 0) FieldPaint.marker(canvas, m1, markR * a1.clamp(0.0, 1.3), opacity: a1.clamp(0.0, 1.0));
    if (a2 > 0) FieldPaint.marker(canvas, m2, markR * a2.clamp(0.0, 1.3), opacity: a2.clamp(0.0, 1.0));
    final TextStyle markLabel = FieldPaint.labelStyle.copyWith(color: AppColors.onAccent, fontSize: 12);
    FieldPaint.label(
      canvas,
      startLabel,
      s(0.12, 0.30),
      style: markLabel,
      background: AppColors.accent,
      textScaler: textScaler,
      opacity: FieldPaint.interval(t, 0.15, 0.3),
    );
    FieldPaint.label(
      canvas,
      endLabel,
      s(0.88, 0.30),
      style: markLabel,
      background: AppColors.accent,
      textScaler: textScaler,
      opacity: FieldPaint.interval(t, 0.4, 0.55),
    );
    canvas.restore();

    // The known distance, annotated under the phone.
    final double dim = FieldPaint.interval(t, 0.6, 0.85, Curves.easeOut);
    if (dim > 0) {
      final double y = r.top + r.height * 0.87;
      final Paint guide = Paint()
        ..strokeWidth = 1
        ..color = AppColors.textFaint.withValues(alpha: dim);
      FieldPaint.dashedLine(canvas, Offset(m1.dx, frame.bottom + 4), Offset(m1.dx, y + 6), guide, dash: 3, gap: 3);
      FieldPaint.dashedLine(canvas, Offset(m2.dx, frame.bottom + 4), Offset(m2.dx, y + 6), guide, dash: 3, gap: 3);
      FieldPaint.dimension(canvas, Offset(m1.dx, y), Offset(m2.dx, y), opacity: dim);
      FieldPaint.label(
        canvas,
        endLabel,
        Offset((m1.dx + m2.dx) / 2, y),
        background: AppColors.bg,
        border: AppColors.outline,
        textScaler: textScaler,
        opacity: dim,
      );
    }
  }

  @override
  bool shouldRepaint(CalibrationPainter oldDelegate) =>
      oldDelegate.startLabel != startLabel || oldDelegate.endLabel != endLabel || oldDelegate.textScaler != textScaler;
}

/// Page 4: a slow-motion film strip stepping frame by frame through the
/// delivery, with the analysis range marked on a scrubber below.
class SlowMotionPainter extends CustomPainter {
  SlowMotionPainter({required this.progress, required this.fpsLabel, required this.textScaler})
      : super(repaint: progress);

  final Animation<double> progress;
  final String fpsLabel;
  final TextScaler textScaler;

  static const int _frames = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect r = FieldPaint.fit(size, 1.45);
    final double t = progress.value;
    final double enter = FieldPaint.interval(t, 0, 0.32, AppMotion.standard);
    final double step = FieldPaint.interval(t, 0.32, 0.92);
    final int current = math.min(_frames - 1, (step * _frames).floor());

    // Film strip, tilted slightly and sliding in.
    final Rect strip = Rect.fromLTWH(r.left + r.width * 0.01, r.top + r.height * 0.12, r.width * 0.98, r.height * 0.50);
    canvas.save();
    canvas.translate(strip.center.dx + (1 - enter) * r.width * 0.25, strip.center.dy);
    canvas.rotate(-0.05);
    canvas.translate(-strip.center.dx, -strip.center.dy);
    final Paint fade = Paint()..color = Colors.white.withValues(alpha: enter);
    canvas.saveLayer(strip.inflate(30), fade);
    final RRect stripShape = RRect.fromRectAndRadius(strip, const Radius.circular(10));
    canvas.drawRRect(
      stripShape.shift(const Offset(0, 6)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawRRect(stripShape, Paint()..color = const Color(0xFF080B10));
    final double holeH = strip.height * 0.07;
    final double holeW = holeH * 1.4;
    final Paint hole = Paint()..color = const Color(0xFF1E2733);
    for (double x = strip.left + holeW; x < strip.right - holeW; x += holeW * 2.1) {
      for (final double y in <double>[strip.top + holeH * 0.75, strip.bottom - holeH * 1.75]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, holeW, holeH), Radius.circular(holeH * 0.3)), hole);
      }
    }
    final double gap = strip.width * 0.018;
    final double frameW = (strip.width - gap * (_frames + 1)) / _frames;
    final Rect inner = Rect.fromLTRB(strip.left, strip.top + holeH * 2.4, strip.right, strip.bottom - holeH * 2.4);
    for (int k = 0; k < _frames; k++) {
      final Rect f = Rect.fromLTWH(strip.left + gap + k * (frameW + gap), inner.top, frameW, inner.height);
      _paintFrame(canvas, f, k);
      if (k == current && step > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(f.inflate(2.5), const Radius.circular(5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..color = AppColors.accent,
        );
      }
    }
    canvas.restore();
    canvas.restore();

    FieldPaint.label(
      canvas,
      fpsLabel,
      Offset(r.left + r.width * 0.84, r.top + r.height * 0.07),
      style: FieldPaint.labelStyle.copyWith(color: AppColors.onAccent, fontSize: 14),
      background: AppColors.accent,
      textScaler: textScaler,
      opacity: enter,
    );

    // Scrubber with the marked analysis range and the moving playhead.
    final double y = r.top + r.height * 0.84;
    final double left = r.left + r.width * 0.06;
    final double right = r.right - r.width * 0.06;
    final double from = left + (right - left) * 0.22;
    final double to = left + (right - left) * 0.78;
    canvas.drawLine(
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.outline,
    );
    final Paint tick = Paint()
      ..strokeWidth = 1
      ..color = AppColors.textFaint;
    for (double x = left; x <= right + 0.5; x += (right - left) / 32) {
      canvas.drawLine(Offset(x, y + 7), Offset(x, y + 11), tick);
    }
    canvas.drawLine(
      Offset(from, y),
      Offset(to, y),
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.accent.withValues(alpha: 0.85),
    );
    for (final double x in <double>[from, to]) {
      canvas.drawCircle(Offset(x, y), 7, Paint()..color = AppColors.accent);
      canvas.drawCircle(Offset(x, y), 2.6, Paint()..color = AppColors.onAccent);
    }
    final double head = from + (to - from) * step;
    canvas.drawLine(
      Offset(head, y - 12),
      Offset(head, y + 12),
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = AppColors.text,
    );
  }

  /// One frame of the clip: the pitch with the ball at frame [k], plus faint
  /// ghosts of the earlier frames.
  void _paintFrame(Canvas canvas, Rect f, int k) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(f, const Radius.circular(4)));
    canvas.drawRect(
      f,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF0C1620), Color(0xFF123224)],
          stops: <double>[0.45, 0.46],
        ).createShader(f),
    );
    Offset q(double x, double y) => Offset(f.left + f.width * x, f.top + f.height * y);
    // A fixed camera: the stumps stay put while the ball advances frame by frame.
    FieldPaint.pitch(canvas, <Offset>[q(-0.1, 0.62), q(1.1, 0.62), q(1.1, 0.78), q(-0.1, 0.78)]);
    FieldPaint.stumpsSide(canvas, q(0.10, 0.70), f.height * 0.24);
    FieldPaint.stumpsSide(canvas, q(0.90, 0.70), f.height * 0.24);
    double ballX(int i) => 0.20 + 0.2 * i;
    double ballY(int i) => 0.30 + 0.075 * i;
    final double radius = math.max(1.8, f.height * 0.045);
    for (int g = 0; g < k; g++) {
      canvas.drawCircle(
        q(ballX(g), ballY(g)),
        radius * 0.8,
        Paint()..color = AppColors.cricket.withValues(alpha: 0.18 + 0.1 * g),
      );
    }
    FieldPaint.ballWithTrail(canvas, <Offset>[q(ballX(k), ballY(k))], radius, AppColors.cricket);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SlowMotionPainter oldDelegate) =>
      oldDelegate.fpsLabel != fpsLabel || oldDelegate.textScaler != textScaler;
}
