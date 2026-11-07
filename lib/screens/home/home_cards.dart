import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../widgets/app_card.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/speed_text.dart';
import '../../widgets/sport_art.dart';
import '../shell/shell_widgets.dart';
import 'home_strings.dart';

/// A large, tinted card that starts live measurement for [sport]. Fills the
/// height it is given (place pairs in an `IntrinsicHeight` row).
class SportLaunchCard extends StatelessWidget {
  const SportLaunchCard({
    super.key,
    required this.sport,
    required this.overline,
    required this.title,
    required this.subtitle,
    required this.calibrated,
    required this.onTap,
  });

  final Sport sport;
  final String overline;
  final String title;
  final String subtitle;

  /// A calibration is saved for this sport.
  final bool calibrated;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Color tint = sport.tint;
    return AppCard(
      padding: EdgeInsets.zero,
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[tint.withValues(alpha: 0.30), tint.withValues(alpha: 0.08), tint.withValues(alpha: 0)],
        stops: const <double>[0, 0.5, 1],
      ),
      borderColor: tint.withValues(alpha: 0.4),
      glowColor: tint,
      onTap: onTap,
      semanticLabel: l10n.homeSportCardSemantics(title, subtitle, calibrated),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 204),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned(right: -20, top: -16, child: _BallBurst(sport: sport, size: 108)),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    if (calibrated)
                      PillBadge(label: l10n.homeCalibrated, color: AppColors.accent, filled: false, icon: Icons.check_rounded)
                    else
                      const SizedBox(height: 22),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const SizedBox(height: 64),
                        Text(
                          overlineText(l10n, overline),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: scriptSafe(AppText.overline.copyWith(color: tint, fontSize: 12), l10n),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: scriptSafe(AppText.title.copyWith(fontSize: 22), l10n),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.caption),
                        const SizedBox(height: 14),
                        _LivePill(color: tint, label: l10n.homeLive),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.play_arrow_rounded, size: 18, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// The sport's ball with motion streaks and a soft tinted glow.
class _BallBurst extends StatelessWidget {
  const _BallBurst({required this.sport, required this.size});

  final Sport sport;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(child: CustomPaint(painter: _BurstPainter(sport.tint))),
          SportArt(sport: sport, size: size * 0.62),
        ],
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  const _BurstPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    // Streaks trailing down-left, as if the ball flew in from there.
    const double angle = 2.45;
    final Offset dir = Offset(math.cos(angle), math.sin(angle));
    final Offset normal = Offset(-dir.dy, dir.dx);
    for (final (double side, double length, double width) in <(double, double, double)>[
      (-0.18, 0.95, 2.6),
      (0.0, 1.25, 3.4),
      (0.18, 0.85, 2.6),
    ]) {
      final Offset a = c + dir * (r * 0.42) + normal * (r * side);
      final Offset b = a + dir * (r * length);
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(colors: <Color>[color.withValues(alpha: 0.75), color.withValues(alpha: 0)])
              .createShader(Rect.fromPoints(a, b)),
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter oldDelegate) => oldDelegate.color != color;
}

/// A compact card for the less common sports.
class CompactSportCard extends StatelessWidget {
  const CompactSportCard({
    super.key,
    required this.sport,
    required this.title,
    required this.subtitle,
    required this.calibrated,
    required this.onTap,
  });

  final Sport sport;
  final String title;
  final String subtitle;
  final bool calibrated;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 14),
      borderColor: sport.tint.withValues(alpha: 0.22),
      onTap: onTap,
      semanticLabel: l10n.homeSportCardSemantics(title, subtitle, calibrated),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                SportBadge(sport: sport, size: 38),
                const Spacer(),
                if (calibrated) ...<Widget>[
                  const Icon(Icons.check_circle_rounded, size: 16, color: AppColors.accent),
                  const SizedBox(width: AppSpacing.xs),
                ],
                const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textFaint),
              ],
            ),
            const SizedBox(height: 10),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong.copyWith(fontSize: 15)),
            const SizedBox(height: 2),
            Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
          ],
        ),
      ),
    );
  }
}

/// "Pro accuracy": opens slow-motion video analysis.
class ProAccuracyCard extends StatelessWidget {
  const ProAccuracyCard({super.key, required this.onTap});

  static const Key cardKey = ValueKey<String>('home.proAccuracy');

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      key: cardKey,
      padding: const EdgeInsets.all(AppSpacing.md),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          AppColors.accent.withValues(alpha: 0.13),
          AppColors.accentCyan.withValues(alpha: 0.05),
          AppColors.accentCyan.withValues(alpha: 0),
        ],
      ),
      borderColor: AppColors.accent.withValues(alpha: 0.35),
      glowColor: AppColors.accent,
      onTap: onTap,
      semanticLabel: l10n.homeProSemantics,
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            const _SlowMotionIcon(size: 58),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        overlineText(l10n, l10n.homeProOverline),
                        style: scriptSafe(AppText.overline.copyWith(color: AppColors.accent, fontSize: 12), l10n),
                      ),
                      PillBadge(label: overlineText(l10n, l10n.homeProBadge), icon: Icons.verified_rounded),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(l10n.homeProTitle, style: scriptSafe(AppText.title.copyWith(fontSize: 22), l10n)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(l10n.homeProBody, style: AppText.bodyMuted),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// A rounded tile with a film strip whose frames show a ball advancing.
class _SlowMotionIcon extends StatelessWidget {
  const _SlowMotionIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(dimension: size, child: const CustomPaint(painter: _SlowMotionIconPainter()));
  }
}

class _SlowMotionIconPainter extends CustomPainter {
  const _SlowMotionIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Offset.zero & size;
    final RRect tile = RRect.fromRectAndRadius(box, Radius.circular(size.width * 0.28));
    canvas.drawRRect(tile, Paint()..color = AppColors.accent.withValues(alpha: 0.12));
    canvas.drawRRect(
      tile,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.accent.withValues(alpha: 0.35),
    );
    final Rect strip = Rect.fromCenter(center: box.center, width: size.width * 0.74, height: size.height * 0.5);
    canvas.drawRRect(RRect.fromRectAndRadius(strip, const Radius.circular(4)), Paint()..color = AppColors.bg);
    final Paint hole = Paint()..color = AppColors.accent.withValues(alpha: 0.55);
    final double holeW = strip.width / 11;
    for (int i = 0; i < 5; i++) {
      final double x = strip.left + holeW * (1 + i * 2);
      canvas.drawRect(Rect.fromLTWH(x, strip.top + strip.height * 0.08, holeW, strip.height * 0.12), hole);
      canvas.drawRect(Rect.fromLTWH(x, strip.bottom - strip.height * 0.20, holeW, strip.height * 0.12), hole);
    }
    final double frameW = strip.width / 3;
    final Paint divider = Paint()
      ..strokeWidth = 1
      ..color = AppColors.accent.withValues(alpha: 0.4);
    for (int i = 1; i < 3; i++) {
      final double x = strip.left + frameW * i;
      canvas.drawLine(Offset(x, strip.top + strip.height * 0.26), Offset(x, strip.bottom - strip.height * 0.26), divider);
    }
    for (int i = 0; i < 3; i++) {
      final Offset ball = Offset(strip.left + frameW * (i + 0.3 + i * 0.2), strip.center.dy + (i - 1) * strip.height * 0.06);
      canvas.drawCircle(ball, size.width * 0.05, Paint()..color = AppColors.accent.withValues(alpha: 0.45 + 0.27 * i));
    }
  }

  @override
  bool shouldRepaint(_SlowMotionIconPainter oldDelegate) => false;
}

/// One recent measurement: sport, when, who, speed and confidence.
class RecentMeasurementTile extends StatelessWidget {
  const RecentMeasurementTile({
    super.key,
    required this.measurement,
    required this.unit,
    required this.headline,
    required this.onTap,
  });

  final Measurement measurement;
  final SpeedUnit unit;
  final HeadlineSpeed headline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement m = measurement;
    final double kmh = m.headlineKmh(headline);
    final String when = formatDateTime(m.timestamp, l10n, use24h: MediaQuery.alwaysUse24HourFormatOf(context));
    final String? player = m.playerName;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      onTap: onTap,
      semanticLabel: l10n.homeRecentSemantics(
        m.sport.title(l10n),
        formatSpeed(kmh, unit, l10n),
        when,
        player,
        m.confidenceLevel.label(l10n),
      ),
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            SportBadge(sport: m.sport, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(m.sport.title(l10n), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong),
                  const SizedBox(height: 2),
                  Text(
                    player == null ? when : '$when · $player',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                SpeedText(kmh, unit: unit, style: AppText.stat.copyWith(fontSize: 24)),
                const SizedBox(height: AppSpacing.xs),
                ConfidenceBadge(confidence: m.confidence, compact: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A rotating accuracy tip that links to the setup guide.
class AccuracyTipCard extends StatelessWidget {
  const AccuracyTipCard({super.key, required this.tip, required this.onTap});

  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: onTap,
      semanticLabel: '${l10n.homeTipOverline}: $tip ${l10n.homeTipAction}.',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const TintIcon(icon: Icons.tips_and_updates_outlined, color: AppColors.accentCyan),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    overlineText(l10n, l10n.homeTipOverline),
                    style: scriptSafe(AppText.overline.copyWith(color: AppColors.accentCyan, fontSize: 12), l10n),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(tip, style: AppText.body),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          l10n.homeTipAction,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.accent),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.accent),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
