import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Vector primitives shared by the setup diagrams and the onboarding
/// illustrations: grass, pitch, stumps, markers, the phone, the camera's field
/// of view, dashed dimension lines and text labels.
abstract final class FieldPaint {
  static const Color grassDark = Color(0xFF0B2117);
  static const Color grass = Color(0xFF113524);
  static const Color grassLight = Color(0xFF164530);
  static const Color pitchLight = Color(0xFFC8B27E);
  static const Color pitchDark = Color(0xFF8E7A4F);
  static const Color chalk = Color(0xFFEDEADC);
  static const Color stump = Color(0xFFF3E4C0);
  static const Color phoneBody = Color(0xFF0B0F14);
  static const Color phoneEdge = Color(0xFF34404F);

  /// The largest rect of [aspect] (width / height) centred in [size].
  static Rect fit(Size size, double aspect) {
    double w = size.width;
    double h = w / aspect;
    if (h > size.height) {
      h = size.height;
      w = h * aspect;
    }
    return Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h);
  }

  /// A grass field with mowing stripes, clipped to [shape].
  static void grassField(Canvas canvas, Path shape, Rect bounds, {bool verticalStripes = true, int stripes = 9}) {
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.2),
          radius: 0.9,
          colors: <Color>[grassLight, grass, grassDark],
          stops: <double>[0, 0.55, 1],
        ).createShader(bounds),
    );
    final Paint stripe = Paint()..color = Colors.white.withValues(alpha: 0.025);
    for (int i = 0; i < stripes; i += 2) {
      if (verticalStripes) {
        final double w = bounds.width / stripes;
        canvas.drawRect(Rect.fromLTWH(bounds.left + i * w, bounds.top, w, bounds.height), stripe);
      } else {
        final double h = bounds.height / stripes;
        canvas.drawRect(Rect.fromLTWH(bounds.left, bounds.top + i * h, bounds.width, h), stripe);
      }
    }
    canvas.restore();
  }

  /// Two soft floodlight glows in the top corners of [bounds].
  static void floodlights(Canvas canvas, Rect bounds, {double strength = 1}) {
    for (final double x in <double>[0.08, 0.92]) {
      final Offset c = Offset(bounds.left + bounds.width * x, bounds.top + bounds.height * 0.02);
      final double r = bounds.width * 0.45;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              Colors.white.withValues(alpha: 0.10 * strength),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }
  }

  /// A pitch strip given by its four corners (perspective allowed).
  static void pitch(Canvas canvas, List<Offset> corners) {
    final Path path = Path()..addPolygon(corners, true);
    final Rect bounds = path.getBounds();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[pitchDark, pitchLight, pitchDark],
          stops: <double>[0, 0.5, 1],
        ).createShader(bounds),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withValues(alpha: 0.25),
    );
  }

  /// A chalk line.
  static void chalkLine(Canvas canvas, Offset a, Offset b, {double width = 1.4, double opacity = 0.85}) {
    canvas.drawLine(
      a,
      b,
      Paint()
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = chalk.withValues(alpha: opacity),
    );
  }

  /// Three stumps seen side-on, standing on [base], [height] tall.
  static void stumpsSide(Canvas canvas, Offset base, double height) {
    final double gap = height * 0.12;
    final Paint shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, height * 0.06);
    canvas.drawOval(Rect.fromCenter(center: base, width: height * 0.7, height: height * 0.12), shadow);
    final Paint wood = Paint()
      ..strokeWidth = math.max(1.2, height * 0.07)
      ..strokeCap = StrokeCap.round
      ..color = stump;
    for (final double dx in <double>[-gap, 0, gap]) {
      canvas.drawLine(base + Offset(dx, 0), base + Offset(dx, -height), wood);
    }
    final Paint bail = Paint()
      ..strokeWidth = math.max(1.0, height * 0.05)
      ..strokeCap = StrokeCap.round
      ..color = stump;
    canvas.drawLine(base + Offset(-gap, -height - 1), base + Offset(gap, -height - 1), bail);
  }

  /// Three stumps seen from above: three dots across the pitch at [centre].
  static void stumpsTop(Canvas canvas, Offset centre, double spacing) {
    final Paint p = Paint()..color = stump;
    for (final double dy in <double>[-spacing, 0, spacing]) {
      canvas.drawCircle(centre + Offset(0, dy), math.max(1.2, spacing * 0.42), p);
    }
  }

  /// A glowing calibration marker: halo, ring and centre dot.
  static void marker(Canvas canvas, Offset c, double r, {Color color = AppColors.accent, double opacity = 1}) {
    if (opacity <= 0) return;
    canvas.drawCircle(
      c,
      r * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[color.withValues(alpha: 0.38 * opacity), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: r * 2.4)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, r * 0.28)
        ..color = color.withValues(alpha: opacity),
    );
    canvas.drawCircle(c, math.max(1.2, r * 0.32), Paint()..color = color.withValues(alpha: opacity));
  }

  /// An expanding tap ripple (progress 0..1).
  static void ripple(Canvas canvas, Offset c, double maxRadius, double progress, {Color color = AppColors.accent}) {
    if (progress <= 0 || progress >= 1) return;
    canvas.drawCircle(
      c,
      maxRadius * progress,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: (1 - progress) * 0.8),
    );
  }

  /// A dashed straight line.
  static void dashedLine(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 6, double gap = 5}) {
    final double length = (b - a).distance;
    if (length <= 0) return;
    final Offset dir = (b - a) / length;
    double d = 0;
    while (d < length) {
      final double end = math.min(d + dash, length);
      canvas.drawLine(a + dir * d, a + dir * end, paint);
      d = end + gap;
    }
  }

  /// A dashed outline of [path].
  static void dashedPath(Canvas canvas, Path path, Paint paint, {double dash = 6, double gap = 5}) {
    for (final ui.PathMetric metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final double end = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d = end + gap;
      }
    }
  }

  /// A filled arrow head at [tip] pointing along [direction].
  static void arrowHead(Canvas canvas, Offset tip, Offset direction, double size, Color color) {
    final double len = direction.distance;
    if (len == 0) return;
    final Offset d = direction / len;
    final Offset n = Offset(-d.dy, d.dx);
    final Path head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx - d.dx * size + n.dx * size * 0.55, tip.dy - d.dy * size + n.dy * size * 0.55)
      ..lineTo(tip.dx - d.dx * size - n.dx * size * 0.55, tip.dy - d.dy * size - n.dy * size * 0.55)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  /// A dimension line from [a] to [b] with arrow heads and end ticks.
  static void dimension(Canvas canvas, Offset a, Offset b, {Color color = AppColors.text, double opacity = 1}) {
    if (opacity <= 0) return;
    final Color c = color.withValues(alpha: 0.85 * opacity);
    final Paint line = Paint()
      ..strokeWidth = 1.3
      ..color = c;
    final Offset dir = b - a;
    final double len = dir.distance;
    if (len == 0) return;
    final Offset n = Offset(-dir.dy, dir.dx) / len;
    canvas.drawLine(a, b, line);
    canvas.drawLine(a - n * 5, a + n * 5, line);
    canvas.drawLine(b - n * 5, b + n * 5, line);
    arrowHead(canvas, b, dir, 7, c);
    arrowHead(canvas, a, -dir, 7, c);
  }

  /// The camera's field of view: a translucent volt cone from [apex] to the
  /// far edge [left]–[right], with dashed edges.
  static void fovCone(Canvas canvas, Offset apex, Offset left, Offset right, {double opacity = 1}) {
    if (opacity <= 0) return;
    final Path cone = Path()
      ..moveTo(apex.dx, apex.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    final Offset far = Offset.lerp(left, right, 0.5)!;
    canvas.drawPath(
      cone,
      Paint()
        ..shader = ui.Gradient.linear(
          apex,
          far,
          <Color>[
            AppColors.accent.withValues(alpha: 0.34 * opacity),
            AppColors.accent.withValues(alpha: 0.05 * opacity),
          ],
        ),
    );
    final Paint edge = Paint()
      ..strokeWidth = 1.2
      ..color = AppColors.accent.withValues(alpha: 0.7 * opacity);
    dashedLine(canvas, apex, left, edge, dash: 5, gap: 4);
    dashedLine(canvas, apex, right, edge, dash: 5, gap: 4);
  }

  /// A phone in landscape seen from above or behind: body, screen, lens.
  /// [angle] rotates it about [centre]; the lens side points along -y before rotation.
  static void phone(Canvas canvas, Offset centre, double width, {double angle = 0, bool showScreen = true}) {
    final double height = width * 0.5;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(angle);
    final RRect body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      Radius.circular(height * 0.22),
    );
    canvas.drawRRect(
      body.shift(Offset(0, height * 0.12)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, height * 0.18),
    );
    canvas.drawRRect(body, Paint()..color = phoneBody);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, width * 0.025)
        ..color = phoneEdge,
    );
    if (showScreen) {
      final RRect screen = body.deflate(width * 0.05);
      canvas.drawRRect(
        screen,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF13202B), Color(0xFF0E2A1C)],
          ).createShader(screen.outerRect),
      );
      // A tiny live view: the pitch line and a tracked ball.
      final Rect s = screen.outerRect;
      canvas.drawLine(
        Offset(s.left + s.width * 0.12, s.top + s.height * 0.66),
        Offset(s.right - s.width * 0.12, s.top + s.height * 0.66),
        Paint()
          ..strokeWidth = math.max(1, s.height * 0.12)
          ..strokeCap = StrokeCap.round
          ..color = pitchLight.withValues(alpha: 0.75),
      );
      canvas.drawCircle(
        Offset(s.left + s.width * 0.58, s.top + s.height * 0.42),
        math.max(1, s.height * 0.09),
        Paint()..color = AppColors.accent,
      );
    }
    // Lens on the top edge, a volt dot that "sees" the field.
    final Offset lens = Offset(-width * 0.32, -height * 0.5);
    canvas.drawCircle(lens, height * 0.13, Paint()..color = phoneEdge);
    canvas.drawCircle(lens, height * 0.07, Paint()..color = AppColors.accent);
    canvas.restore();
  }

  /// A tripod below [head]: three legs spreading to [height] below.
  static void tripod(Canvas canvas, Offset head, double height) {
    final Paint leg = Paint()
      ..strokeWidth = math.max(1.6, height * 0.05)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF5E6B7A);
    final Offset foot = head + Offset(0, height);
    canvas.drawLine(head, foot + Offset(-height * 0.42, 0), leg);
    canvas.drawLine(head, foot + Offset(height * 0.42, 0), leg);
    canvas.drawLine(head, foot + Offset(0, height * 0.06), leg..color = const Color(0xFF7A8796));
    canvas.drawCircle(head, math.max(2, height * 0.07), Paint()..color = const Color(0xFF9AA7B6));
  }

  /// A ball with a fading trail through [trail] (oldest first).
  static void ballWithTrail(Canvas canvas, List<Offset> trail, double radius, Color color, {double opacity = 1}) {
    if (trail.isEmpty || opacity <= 0) return;
    for (int i = 0; i < trail.length - 1; i++) {
      final double t = (i + 1) / trail.length;
      canvas.drawCircle(trail[i], radius * (0.45 + 0.4 * t), Paint()..color = color.withValues(alpha: 0.28 * t * opacity));
    }
    final Offset head = trail.last;
    canvas.drawCircle(
      head,
      radius * 2.6,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[color.withValues(alpha: 0.35 * opacity), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: head, radius: radius * 2.6)),
    );
    canvas.drawCircle(head, radius, Paint()..color = color.withValues(alpha: opacity));
    canvas.drawCircle(
      head - Offset(radius * 0.3, radius * 0.3),
      radius * 0.35,
      Paint()..color = Colors.white.withValues(alpha: 0.5 * opacity),
    );
  }

  /// Draws [text] centred on [anchor] (shifted by [align]), optionally on a pill.
  static Size label(
    Canvas canvas,
    String text,
    Offset anchor, {
    TextStyle? style,
    Alignment align = Alignment.center,
    Color? background,
    Color? border,
    TextScaler textScaler = TextScaler.noScaling,
    double opacity = 1,
    double maxWidth = 220,
  }) {
    if (opacity <= 0 || text.isEmpty) return Size.zero;
    final TextStyle base = (style ?? labelStyle).copyWith(
      color: (style?.color ?? AppColors.text).withValues(alpha: (style?.color?.a ?? 1) * opacity),
    );
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: base),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      textScaler: textScaler,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    const EdgeInsets pad = EdgeInsets.symmetric(horizontal: 7, vertical: 3);
    final Size box = background == null
        ? painter.size
        : Size(painter.width + pad.horizontal, painter.height + pad.vertical);
    final Offset topLeft = anchor - Offset(box.width * (align.x + 1) / 2, box.height * (align.y + 1) / 2);
    if (background != null) {
      final RRect pill = RRect.fromRectAndRadius(topLeft & box, Radius.circular(box.height / 2));
      canvas.drawRRect(pill, Paint()..color = background.withValues(alpha: background.a * opacity));
      if (border != null) {
        canvas.drawRRect(
          pill,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = border.withValues(alpha: border.a * opacity),
        );
      }
      painter.paint(canvas, topLeft + Offset(pad.left, pad.top));
    } else {
      painter.paint(canvas, topLeft);
    }
    painter.dispose();
    return box;
  }

  /// Default label style: small, bold, display font for digits.
  static const TextStyle labelStyle = TextStyle(
    fontFamily: AppText.displayFamily,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
    color: AppColors.text,
    fontFeatures: AppText.tabular,
  );

  /// Clamps the label scaling so diagram text grows a little with the user's
  /// text size without colliding with the drawing.
  static TextScaler diagramScaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(minScaleFactor: 1, maxScaleFactor: 1.2);

  /// Linear interpolation of the sub-interval [start]..[end] of [t] (0..1, clamped).
  static double interval(double t, double start, double end, [Curve curve = Curves.linear]) {
    if (end <= start) return t >= end ? 1 : 0;
    return curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
  }
}
