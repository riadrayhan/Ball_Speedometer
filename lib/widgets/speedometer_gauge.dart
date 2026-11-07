import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/units.dart';

/// Animated speedometer: 240° dial with gradient progress arc, ticks labelled
/// in the display [unit], a glowing needle and a hero readout.
///
/// * A new [valueKmh] sweeps the needle past the value (+4 %) and settles in
///   ~900 ms while the number counts up in sync (it never shows more than the
///   value). Null shows `--` and returns the needle to zero.
/// * [armed]: a slow pulsing ring (ready to measure).
/// * [tracking]: a subtle shimmer running along the arc (ball in flight).
///
/// [armed] / [tracking] animate continuously: in widget tests use
/// `pump(duration)` instead of `pumpAndSettle()` while either is true.
class SpeedometerGauge extends StatefulWidget {
  const SpeedometerGauge({
    super.key,
    this.valueKmh,
    required this.maxKmh,
    this.unit = SpeedUnit.kmh,
    this.armed = false,
    this.tracking = false,
    this.size = 280,
    this.caption,
    this.accent,
  });

  final double? valueKmh;

  /// Full scale in km/h (e.g. `Sport.gaugeMaxKmh`).
  final double maxKmh;
  final SpeedUnit unit;
  final bool armed;
  final bool tracking;

  /// Width and height.
  final double size;

  /// Small label under the unit (e.g. "RELEASE", "READY").
  final String? caption;

  /// Needle / ring colour; defaults to the gauge gradient colour at the value.
  final Color? accent;

  /// Start of the dial (radians, clockwise from +x): 150°.
  static const double startAngle = 5 * math.pi / 6;

  /// Dial span: 240°.
  static const double sweepAngle = 4 * math.pi / 3;

  /// Overshoot past the new value before settling.
  static const double overshoot = 0.04;

  @override
  State<SpeedometerGauge> createState() => _SpeedometerGaugeState();
}

class _SpeedometerGaugeState extends State<SpeedometerGauge> with TickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(vsync: this, duration: AppMotion.gaugeSweep);
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final AnimationController _shimmer =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  double _from = 0;
  double _to = 0;
  double _peak = 0;

  @override
  void initState() {
    super.initState();
    final double? v = _sanitize(widget.valueKmh);
    if (v != null) _startSweep(from: 0, to: v);
    _syncLoops();
  }

  @override
  void didUpdateWidget(SpeedometerGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    final double? v = _sanitize(widget.valueKmh);
    if (v != _sanitize(oldWidget.valueKmh)) {
      _startSweep(from: _needleKmh, to: v ?? 0);
    }
    if (oldWidget.armed != widget.armed || oldWidget.tracking != widget.tracking) _syncLoops();
  }

  static double? _sanitize(double? v) => v == null || !v.isFinite ? null : math.max(0, v);

  void _startSweep({required double from, required double to}) {
    _from = from;
    _to = to;
    final bool rising = to > from;
    _peak = rising ? math.min(to * (1 + SpeedometerGauge.overshoot), widget.maxKmh * 1.03) : to;
    if (_peak < to) _peak = to;
    _sweep.duration = rising ? AppMotion.gaugeSweep : const Duration(milliseconds: 520);
    _sweep.forward(from: 0);
  }

  void _syncLoops() {
    if (widget.armed) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
    if (widget.tracking) {
      if (!_shimmer.isAnimating) _shimmer.repeat();
    } else {
      _shimmer
        ..stop()
        ..value = 0;
    }
  }

  /// Current needle position (km/h), including the overshoot.
  double get _needleKmh {
    final double t = _sweep.value;
    if (!_sweep.isAnimating && t >= 1) return _to;
    if (_peak == _to) return _from + (_to - _from) * Curves.easeOutCubic.transform(t);
    const double split = 0.58;
    if (t <= split) {
      return _from + (_peak - _from) * Curves.easeOutCubic.transform(t / split);
    }
    return _peak + (_to - _peak) * Curves.easeInOutSine.transform((t - split) / (1 - split));
  }

  /// The number shown: follows the needle but never passes the target.
  double get _readoutKmh {
    final double n = _needleKmh;
    return _to >= _from ? math.min(n, _to) : math.max(n, _to);
  }

  @override
  void dispose() {
    _sweep.dispose();
    _pulse.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double size = widget.size;
    final double? value = _sanitize(widget.valueKmh);
    final L10n l10n = L10n.of(context);
    final String semantics = value == null
        ? '${l10n.speed}: ${l10n.t('no reading', 'কোনো রিডিং নেই')}'
        : '${l10n.speed}: ${l10n.digits(formatSpeedValue(value, widget.unit))} ${widget.unit.symbol}';
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _GaugePainter(
              maxKmh: widget.maxKmh,
              unit: widget.unit,
              needleKmh: () => _needleKmh,
              hasValue: value != null,
              accent: widget.accent,
              pulse: _pulse,
              shimmer: _shimmer,
              armed: widget.armed,
              tracking: widget.tracking,
              repaint: Listenable.merge(<Listenable>[_sweep, _pulse, _shimmer]),
            ),
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(top: size * 0.04),
                child: _Readout(
                  sweep: _sweep,
                  readoutKmh: () => _readoutKmh,
                  hasValue: value != null,
                  unit: widget.unit,
                  size: size,
                  caption: widget.caption,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({
    required this.sweep,
    required this.readoutKmh,
    required this.hasValue,
    required this.unit,
    required this.size,
    required this.caption,
  });

  final Animation<double> sweep;
  final double Function() readoutKmh;
  final bool hasValue;
  final SpeedUnit unit;
  final double size;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 0.56,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedBuilder(
              animation: sweep,
              builder: (BuildContext context, Widget? child) => Text(
                // Two spaced en dashes: "--" in the condensed display font merges into one bar.
                hasValue ? formatSpeedValue(readoutKmh(), unit) : '– –',
                maxLines: 1,
                style: AppText.hero.copyWith(
                  fontSize: hasValue ? size * 0.25 : size * 0.2,
                  color: hasValue ? AppColors.text : AppColors.textFaint,
                ),
              ),
            ),
          ),
          SizedBox(height: size * 0.012),
          Text(
            unit.symbol,
            style: AppText.numberSmall.copyWith(fontSize: size * 0.062, color: AppColors.textMuted),
          ),
          if (caption != null) ...<Widget>[
            SizedBox(height: size * 0.02),
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.overline.copyWith(fontSize: math.max(10, size * 0.042), color: AppColors.textFaint),
            ),
          ],
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.maxKmh,
    required this.unit,
    required this.needleKmh,
    required this.hasValue,
    required this.accent,
    required this.pulse,
    required this.shimmer,
    required this.armed,
    required this.tracking,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final double maxKmh;
  final SpeedUnit unit;
  final double Function() needleKmh;
  final bool hasValue;
  final Color? accent;
  final Animation<double> pulse;
  final Animation<double> shimmer;
  final bool armed;
  final bool tracking;

  static const double _start = SpeedometerGauge.startAngle;
  static const double _sweep = SpeedometerGauge.sweepAngle;

  List<TextPainter>? _labels;
  List<double>? _labelFractions;
  double _labelFontSize = 0;

  double get _dialMax => math.max(1e-6, unit.fromKmh(maxKmh));

  /// Tick step in display units giving at most 9 major intervals.
  static double tickStep(double dialMax) {
    for (final double step in <double>[1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500]) {
      if (dialMax / step <= 9) return step;
    }
    return 1000;
  }

  static int minorDivisions(double step) => switch (step) { 2 || 20 || 200 => 4, _ => 5 };

  Offset _polar(Offset c, double radius, double angle) => c + Offset(math.cos(angle), math.sin(angle)) * radius;

  void _buildLabels(double fontSize) {
    if (_labels != null && _labelFontSize == fontSize) return;
    final double step = tickStep(_dialMax);
    final List<TextPainter> painters = <TextPainter>[];
    final List<double> fractions = <double>[];
    for (double v = 0; v <= _dialMax + 1e-9; v += step) {
      painters.add(TextPainter(
        text: TextSpan(
          text: v.round().toString(),
          style: AppText.numberSmall.copyWith(fontSize: fontSize, color: AppColors.textMuted),
        ),
        textDirection: TextDirection.ltr,
      )..layout());
      fractions.add(v / _dialMax);
    }
    _labels = painters;
    _labelFractions = fractions;
    _labelFontSize = fontSize;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final Offset c = size.center(Offset.zero);
    final double radius = s / 2 * 0.86;
    final double trackR = radius * 0.92;
    final double stroke = radius * 0.075;
    final double fraction = (needleKmh() / maxKmh).clamp(0.0, 1.03);
    final Color needleColor = accent ?? gaugeColorAt(fraction);

    // Dial face.
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[AppColors.surfaceHigh, AppColors.surface, AppColors.bg],
          stops: <double>[0, 0.7, 1],
        ).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.outline,
    );

    // Armed: slow breathing ring + expanding ripple.
    if (armed) {
      final double p = pulse.value;
      final Color ring = accent ?? AppColors.accent;
      final double breathe = 0.5 - 0.5 * math.cos(2 * math.pi * p);
      canvas.drawCircle(
        c,
        radius * 1.045,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ring.withValues(alpha: 0.18 + 0.32 * breathe),
      );
      canvas.drawCircle(
        c,
        radius * (1.0 + 0.1 * p),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = ring.withValues(alpha: 0.35 * (1 - p)),
      );
    }

    final Rect arcRect = Rect.fromCircle(center: c, radius: trackR);
    // Track.
    canvas.drawArc(
      arcRect,
      _start,
      _sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = AppColors.outline,
    );

    // Progress arc with glow.
    final double progress = fraction.clamp(0.0, 1.0);
    if (progress > 0.001) {
      final Shader shader = gaugeSweepGradient(startAngle: _start, sweepAngle: _sweep).createShader(arcRect);
      final Shader glow =
          gaugeSweepGradient(startAngle: _start, sweepAngle: _sweep, opacity: 0.45).createShader(arcRect);
      canvas.drawArc(
        arcRect,
        _start,
        _sweep * progress,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = stroke * 1.6
          ..shader = glow
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.9),
      );
      canvas.drawArc(
        arcRect,
        _start,
        _sweep * progress,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = stroke
          ..shader = shader,
      );
    }

    // Tracking shimmer: a soft highlight travelling along the track.
    if (tracking) {
      final double head = shimmer.value * 1.3 - 0.15;
      const int segments = 8;
      const double width = 0.16;
      for (int i = 0; i < segments; i++) {
        final double f0 = head - width / 2 + width * i / segments;
        final double f1 = f0 + width / segments;
        if (f1 <= 0 || f0 >= 1) continue;
        final double a0 = f0.clamp(0.0, 1.0);
        final double a1 = f1.clamp(0.0, 1.0);
        final double intensity = math.sin(math.pi * (i + 0.5) / segments);
        canvas.drawArc(
          arcRect,
          _start + _sweep * a0,
          _sweep * (a1 - a0),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..color = Colors.white.withValues(alpha: 0.22 * intensity),
        );
      }
    }

    // Ticks.
    final double step = tickStep(_dialMax);
    final int minors = minorDivisions(step);
    final double minorStep = step / minors;
    final double tickOuter = trackR - stroke * 0.95;
    final Paint majorPaint = Paint()
      ..strokeWidth = math.max(1.5, s * 0.007)
      ..strokeCap = StrokeCap.round;
    final Paint minorPaint = Paint()
      ..strokeWidth = math.max(1, s * 0.0035)
      ..strokeCap = StrokeCap.round;
    final int minorCount = (_dialMax / minorStep + 1e-9).floor();
    for (int i = 0; i <= minorCount; i++) {
      final double v = i * minorStep;
      final double f = v / _dialMax;
      final double angle = _start + _sweep * f;
      final bool major = i % minors == 0;
      final bool lit = hasValue && f <= progress + 1e-6;
      final double len = major ? radius * 0.085 : radius * 0.04;
      final Paint paint = major ? majorPaint : minorPaint;
      paint.color = lit
          ? AppColors.text.withValues(alpha: major ? 0.95 : 0.7)
          : (major ? AppColors.textMuted : AppColors.textFaint).withValues(alpha: major ? 0.8 : 0.6);
      canvas.drawLine(_polar(c, tickOuter, angle), _polar(c, tickOuter - len, angle), paint);
    }

    // Labels.
    _buildLabels(math.max(9, s * 0.046));
    final List<TextPainter> labels = _labels!;
    final List<double> fractions = _labelFractions!;
    final double labelR = tickOuter - radius * 0.085 - s * 0.05;
    for (int i = 0; i < labels.length; i++) {
      final Offset p = _polar(c, labelR, _start + _sweep * fractions[i]);
      final TextPainter tp = labels[i];
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }

    // Needle: tapered pointer from the readout edge across the track, with glow.
    final double angle = _start + _sweep * fraction;
    final Offset dir = Offset(math.cos(angle), math.sin(angle));
    final Offset normal = Offset(-dir.dy, dir.dx);
    final double base = radius * 0.50;
    final double tip = trackR + stroke * 0.6;
    final double halfBase = radius * 0.028;
    final Path needle = Path()
      ..moveTo((c + dir * base + normal * halfBase).dx, (c + dir * base + normal * halfBase).dy)
      ..lineTo((c + dir * tip + normal * 1.2).dx, (c + dir * tip + normal * 1.2).dy)
      ..lineTo((c + dir * tip - normal * 1.2).dx, (c + dir * tip - normal * 1.2).dy)
      ..lineTo((c + dir * base - normal * halfBase).dx, (c + dir * base - normal * halfBase).dy)
      ..close();
    final double needleAlpha = hasValue ? 1 : 0.45;
    canvas.drawPath(
      needle,
      Paint()
        ..color = needleColor.withValues(alpha: 0.75 * needleAlpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.022),
    );
    canvas.drawPath(needle, Paint()..color = Color.lerp(needleColor, Colors.white, 0.25)!.withValues(alpha: needleAlpha));
    final Offset tipPoint = c + dir * trackR;
    canvas.drawCircle(
      tipPoint,
      stroke * 0.9,
      Paint()
        ..color = needleColor.withValues(alpha: 0.55 * needleAlpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.8),
    );
    canvas.drawCircle(tipPoint, stroke * 0.32, Paint()..color = Colors.white.withValues(alpha: needleAlpha));
  }

  @override
  bool shouldRepaint(_GaugePainter oldDelegate) =>
      oldDelegate.maxKmh != maxKmh ||
      oldDelegate.unit != unit ||
      oldDelegate.hasValue != hasValue ||
      oldDelegate.accent != accent ||
      oldDelegate.armed != armed ||
      oldDelegate.tracking != tracking;
}
