import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/measurement.dart';
import '../../widgets/app_card.dart';
import 'history_strings.dart';

/// Paints a ball track (view-normalized points, 0..1, x right, y down) on a
/// dark 16:9 canvas: a faint grid, a glowing cyan-to-volt trail that thickens
/// towards the end, an optional bounce ring and start / end labels.
class TrajectoryPainter extends CustomPainter {
  TrajectoryPainter({
    required this.points,
    this.bounceIndex,
    this.startLabel,
    this.endLabel,
    this.bounceLabel,
    this.progress = 1,
    this.labelScale = 1,
    this.showGrid = true,
  });

  final List<Offset> points;
  final int? bounceIndex;
  final String? startLabel;
  final String? endLabel;
  final String? bounceLabel;

  /// 0..1: how much of the trail is drawn (draw-in animation).
  final double progress;
  final double labelScale;
  final bool showGrid;

  Offset _px(Offset p, Size size) => Offset(p.dx.clamp(0.0, 1.0) * size.width, p.dy.clamp(0.0, 1.0) * size.height);

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, const <Color>[
          Color(0xFF0D141D),
          AppColors.bg,
        ]),
    );
    // Floodlight haze at the top.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.radial(Offset(size.width * 0.5, -size.height * 0.2), size.width * 0.7, <Color>[
          AppColors.accentCyan.withValues(alpha: 0.10),
          AppColors.accentCyan.withValues(alpha: 0),
        ]),
    );
    if (showGrid) {
      final Paint grid = Paint()
        ..color = AppColors.outline.withValues(alpha: 0.45)
        ..strokeWidth = 1;
      for (int i = 1; i < 8; i++) {
        final double x = size.width * i / 8;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
      }
      for (int i = 1; i < 4; i++) {
        final double y = size.height * i / 4.5;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
      }
    }
    if (points.length < 2) return;

    final List<Offset> px = <Offset>[for (final Offset p in points) _px(p, size)];
    final double unit = math.max(1, size.shortestSide / 200);
    final int segments = px.length - 1;
    final double drawn = (segments * progress.clamp(0.0, 1.0));
    final int full = drawn.floor();

    // Soft glow under the whole drawn trail.
    final Path glowPath = Path()..moveTo(px.first.dx, px.first.dy);
    for (int i = 1; i <= full; i++) {
      glowPath.lineTo(px[i].dx, px[i].dy);
    }
    Offset? head;
    if (full < segments) {
      head = Offset.lerp(px[full], px[full + 1], drawn - full);
      glowPath.lineTo(head!.dx, head.dy);
    }
    canvas.drawPath(
      glowPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9 * unit
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.accent.withValues(alpha: 0.16)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * unit),
    );

    // Gradient trail: cyan at the start, volt at the end, thickening.
    for (int i = 0; i < segments && i < drawn; i++) {
      final double t = segments == 1 ? 1 : i / (segments - 1);
      final Offset a = px[i];
      final Offset b = i + 1 <= full ? px[i + 1] : head ?? px[i + 1];
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = (1.6 + 2.4 * t) * unit
          ..strokeCap = StrokeCap.round
          ..color = Color.lerp(AppColors.accentCyan, AppColors.accent, t)!,
      );
    }
    final int visiblePoints = math.min(px.length, full + 1);
    final Paint dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    for (int i = 0; i < visiblePoints; i++) {
      canvas.drawCircle(px[i], (0.9 + 0.9 * i / segments) * unit, dotPaint);
    }

    // Start marker.
    _ring(canvas, px.first, 5 * unit, AppColors.accentCyan, unit);
    if (startLabel != null) _label(canvas, size, px.first, startLabel!, AppColors.accentCyan, unit);

    final int? bounce = bounceIndex;
    if (bounce != null && bounce > 0 && bounce < px.length && bounce <= full) {
      final Offset b = px[bounce];
      _ring(canvas, b, 8 * unit, AppColors.warning, unit);
      canvas.drawCircle(b, 2.5 * unit, Paint()..color = AppColors.warning);
      if (bounceLabel != null) _label(canvas, size, b, bounceLabel!, AppColors.warning, unit, below: true);
    }

    if (progress >= 1) {
      final Offset end = px.last;
      canvas.drawCircle(end, 7 * unit, Paint()..color = AppColors.bg);
      canvas.drawCircle(
        end,
        5.5 * unit,
        Paint()
          ..color = AppColors.accent
          ..maskFilter = MaskFilter.blur(BlurStyle.solid, 3 * unit),
      );
      if (endLabel != null) _label(canvas, size, end, endLabel!, AppColors.accent, unit);
    } else if (head != null) {
      canvas.drawCircle(head, 4.5 * unit, Paint()..color = AppColors.accent);
    }
  }

  void _ring(Canvas canvas, Offset c, double r, Color color, double unit) {
    canvas.drawCircle(c, r + 2 * unit, Paint()..color = AppColors.bg.withValues(alpha: 0.8));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * unit
        ..color = color,
    );
  }

  /// Small pill label above (or [below]) [anchor], kept inside the canvas.
  void _label(Canvas canvas, Size size, Offset anchor, String text, Color color, double unit, {bool below = false}) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 10.5 * labelScale * math.min(unit, 1.6),
          fontWeight: FontWeight.w700,
          height: 1.1,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: size.width * 0.4);
    const double hPad = 6;
    const double vPad = 3;
    final double w = tp.width + hPad * 2;
    final double h = tp.height + vPad * 2;
    final double gap = 12 * unit;
    double top = below ? anchor.dy + gap : anchor.dy - gap - h;
    if (top < 2) top = anchor.dy + gap;
    if (top + h > size.height - 2) top = anchor.dy - gap - h;
    top = top.clamp(2, math.max(2, size.height - h - 2));
    final double left = (anchor.dx - w / 2).clamp(2, math.max(2, size.width - w - 2));
    final RRect pill = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, h), Radius.circular(h / 2));
    canvas.drawRRect(pill, Paint()..color = AppColors.surface.withValues(alpha: 0.88));
    canvas.drawRRect(
      pill,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color.withValues(alpha: 0.55),
    );
    tp.paint(canvas, Offset(left + hPad, top + vPad));
  }

  @override
  bool shouldRepaint(TrajectoryPainter old) =>
      old.progress != progress ||
      old.bounceIndex != bounceIndex ||
      old.startLabel != startLabel ||
      old.endLabel != endLabel ||
      old.bounceLabel != bounceLabel ||
      old.labelScale != labelScale ||
      old.showGrid != showGrid ||
      !identical(old.points, points);
}

/// The detail page's ball-track card. Draws the trail in once (respecting
/// reduced motion) and explains when no track exists.
class TrajectoryCard extends StatelessWidget {
  const TrajectoryCard({super.key, required this.measurement});

  final Measurement measurement;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final List<Offset> track = measurement.track;
    final bool hasTrack = track.length >= 2;
    final bool bounce = hasTrack && measurement.bounceIndex != null;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final double labelScale = MediaQuery.textScalerOf(context).scale(10.5) / 10.5;

    Widget canvas(double progress) => CustomPaint(
      painter: TrajectoryPainter(
        points: track,
        bounceIndex: measurement.bounceIndex,
        startLabel: l10n.historyTrackStart,
        endLabel: l10n.historyTrackEnd,
        bounceLabel: l10n.historyTrackBounce,
        progress: progress,
        labelScale: labelScale,
      ),
      child: const SizedBox.expand(),
    );

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            container: true,
            label: hasTrack ? l10n.historyTrackSemantics(track.length, bounce: bounce) : l10n.historyTrackEmpty,
            excludeSemantics: true,
            child: ClipRRect(
              borderRadius: AppRadii.chipRadius,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: !hasTrack
                    ? Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          CustomPaint(painter: TrajectoryPainter(points: const <Offset>[])),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(Icons.timeline, color: AppColors.textFaint, size: 28),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    l10n.historyTrackEmpty,
                                    textAlign: TextAlign.center,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.caption,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : reduceMotion
                    ? canvas(1)
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: AppMotion.gaugeSweep,
                        curve: Curves.easeInOutCubic,
                        builder: (BuildContext context, double t, Widget? _) => canvas(t),
                      ),
              ),
            ),
          ),
          if (hasTrack) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.historyTrackCaption(track.length),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption,
            ),
          ],
        ],
      ),
    );
  }
}
