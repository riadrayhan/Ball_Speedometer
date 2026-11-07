import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../widgets/app_card.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/speed_text.dart';
import '../../widgets/sport_art.dart';
import '../shell/shell_widgets.dart';
import 'home_strings.dart';

/// The home hero: the fastest result of the selected sport (for the current
/// player when one is set), its pace band, confidence and ± margin. With no
/// results it invites the first delivery instead.
class PersonalBestCard extends StatelessWidget {
  const PersonalBestCard({
    super.key,
    required this.bests,
    required this.sport,
    required this.onSportChanged,
    required this.unit,
    required this.headline,
    required this.player,
    required this.reveal,
  });

  static const Key cardKey = ValueKey<String>('home.personalBest');
  static const Key emptyKey = ValueKey<String>('home.personalBest.empty');

  /// Fastest measurement per sport; empty shows the invitation.
  final Map<Sport, Measurement> bests;

  /// Sport to show; must be a key of [bests] when [bests] is not empty.
  final Sport? sport;
  final ValueChanged<Sport> onSportChanged;
  final SpeedUnit unit;
  final HeadlineSpeed headline;

  /// Current player (the bests are theirs), or null for everyone's results.
  final String? player;

  /// Entrance progress (0..1) that fills the pace bar.
  final Animation<double> reveal;

  @override
  Widget build(BuildContext context) {
    final Sport? selected = sport;
    final Measurement? best = selected == null ? null : bests[selected];
    if (selected == null || best == null) return _EmptyPersonalBest(player: player);

    final L10n l10n = L10n.of(context);
    final double kmh = best.headlineKmh(headline);
    final Color tint = selected.tint;
    final PaceCategory pace = selected.paceCategory(kmh);
    final bool use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    final String? who = player;
    return AppCard(
      key: cardKey,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      gradient: RadialGradient(
        center: const Alignment(1, -1),
        radius: 1.35,
        colors: <Color>[tint.withValues(alpha: 0.30), tint.withValues(alpha: 0.07), tint.withValues(alpha: 0)],
        stops: const <double>[0, 0.45, 1],
      ),
      borderColor: tint.withValues(alpha: 0.38),
      glowColor: tint,
      onTap: () => AppRoutes.openMeasurement(context, best.id),
      semanticLabel: l10n.homePersonalBestSemantics(
        selected.title(l10n),
        formatSpeed(kmh, unit, l10n),
        formatSpeedMargin(best.errorMarginKmh, unit, l10n),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: Row(
              children: <Widget>[
                const Icon(Icons.emoji_events_rounded, size: 18, color: AppColors.warning),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    overlineText(l10n, who == null ? l10n.homePersonalBest : l10n.homePersonalBestOf(who)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: scriptSafe(AppText.overline, l10n),
                  ),
                ),
              ],
            ),
          ),
          if (bests.length > 1) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            _SportSwitcher(
              sports: <Sport>[
                for (final Sport s in Sport.values)
                  if (bests.containsKey(s)) s,
              ],
              selected: selected,
              onSelected: onSportChanged,
            ),
          ],
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          AnimatedSwitcher(
                            duration: AppMotion.medium,
                            child: SpeedText(
                              kmh,
                              key: ValueKey<String>('${best.id}/${unit.key}/${headline.key}'),
                              unit: unit,
                              style: AppText.display.copyWith(fontSize: 64),
                              unitStyle: AppText.numberSmall.copyWith(fontSize: 20, color: AppColors.textMuted),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            selected.title(l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.bodyStrong.copyWith(color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: <BoxShadow>[BoxShadow(color: tint.withValues(alpha: 0.35), blurRadius: 30)],
                      ),
                      child: AnimatedSwitcher(
                        duration: AppMotion.medium,
                        child: SportArt(key: ValueKey<Sport>(selected), sport: selected, size: 72),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    PillBadge(label: pace.label(l10n), color: pace.color, filled: false, icon: Icons.bolt_rounded),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ConfidenceBadge(confidence: best.confidence, errorMarginKmh: best.errorMarginKmh, unit: unit),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                _PaceBar(sport: selected, kmh: kmh, reveal: reveal),
                const SizedBox(height: 10),
                Text(
                  '${formatDateTime(best.timestamp, l10n, use24h: use24h)} · ${best.source.label(l10n)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SportSwitcher extends StatelessWidget {
  const _SportSwitcher({required this.sports, required this.selected, required this.onSelected});

  final List<Sport> sports;
  final Sport selected;
  final ValueChanged<Sport> onSelected;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Wrap(
      spacing: AppSpacing.sm,
      children: <Widget>[
        for (final Sport s in sports)
          ChoiceChip(
            key: ValueKey<String>('home.personalBest.sport.${s.key}'),
            avatar: SportArt(sport: s, size: 18),
            label: Text(l10n.homeSportShort(s)),
            tooltip: l10n.homeSportBestSemantics(s.title(l10n)),
            selected: s == selected,
            selectedColor: s.tint.withValues(alpha: 0.22),
            side: BorderSide(color: s == selected ? s.tint.withValues(alpha: 0.6) : AppColors.outline),
            onSelected: (_) => onSelected(s),
          ),
      ],
    );
  }
}

/// The sport's pace bands as a segmented bar, filled up to [kmh].
class _PaceBar extends StatelessWidget {
  const _PaceBar({required this.sport, required this.kmh, required this.reveal});

  final Sport sport;
  final double kmh;
  final Animation<double> reveal;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      width: double.infinity,
      child: CustomPaint(painter: _PaceBarPainter(sport: sport, kmh: kmh, reveal: reveal)),
    );
  }
}

class _PaceBarPainter extends CustomPainter {
  _PaceBarPainter({required this.sport, required this.kmh, required this.reveal}) : super(repaint: reveal);

  final Sport sport;
  final double kmh;
  final Animation<double> reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final double maxKmh = sport.gaugeMaxKmh;
    final double y = size.height / 2;
    const double h = 6;
    const double gap = 2;
    final List<PaceCategory> bands = sport.paceBands;
    for (int i = 0; i < bands.length; i++) {
      final double from = bands[i].lowerKmh / maxKmh;
      final double to = i + 1 < bands.length ? bands[i + 1].lowerKmh / maxKmh : 1.0;
      if (from >= 1) break;
      final Rect seg = Rect.fromLTRB(
        size.width * from + (i == 0 ? 0 : gap / 2),
        y - h / 2,
        size.width * math.min(1.0, to) - (to >= 1 ? 0 : gap / 2),
        y + h / 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(seg, const Radius.circular(3)),
        Paint()..color = bands[i].color.withValues(alpha: 0.18),
      );
    }
    final double fraction = (kmh / maxKmh).clamp(0.0, 1.0) * AppMotion.standard.transform(reveal.value);
    if (fraction <= 0) return;
    final Rect full = Rect.fromLTWH(0, y - h / 2, size.width, h);
    final Rect filled = Rect.fromLTWH(0, y - h / 2, size.width * fraction, h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(filled, const Radius.circular(3)),
      Paint()..shader = gaugeGradient.createShader(full),
    );
    final Offset knob = Offset(filled.right, y);
    final Color color = gaugeColorAt(fraction);
    canvas.drawCircle(knob, 9, Paint()..color = color.withValues(alpha: 0.25));
    canvas.drawCircle(knob, 5.5, Paint()..color = color);
    canvas.drawCircle(
      knob,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.bg,
    );
  }

  @override
  bool shouldRepaint(_PaceBarPainter oldDelegate) => oldDelegate.sport != sport || oldDelegate.kmh != kmh;
}

class _EmptyPersonalBest extends StatelessWidget {
  const _EmptyPersonalBest({required this.player});

  final String? player;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String? who = player;
    return AppCard(
      key: PersonalBestCard.emptyKey,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[AppColors.cricket.withValues(alpha: 0.22), AppColors.cricket.withValues(alpha: 0)],
      ),
      borderColor: AppColors.cricket.withValues(alpha: 0.3),
      glowColor: AppColors.cricket,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const ExcludeSemantics(child: _FlyingBall()),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(l10n.homeEmptyTitle, style: scriptSafe(AppText.title, l10n)),
          ),
          const SizedBox(height: 6),
          Text(
            who == null ? l10n.homeEmptyMessage : l10n.homeEmptyPlayerMessage(who),
            style: AppText.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              PrimaryButton(
                label: l10n.homeStartBowling,
                icon: Icons.play_arrow_rounded,
                expand: false,
                height: 48,
                onPressed: () => AppRoutes.openLive(context, Sport.cricketBowling),
              ),
              TextButton(
                onPressed: () => AppRoutes.openSetupGuide(context, sport: Sport.cricketBowling),
                child: Text(l10n.homeHowToSetUp),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A cricket ball with speed lines behind it.
class _FlyingBall extends StatelessWidget {
  const _FlyingBall();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 132,
      height: 56,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: CustomPaint(painter: _SpeedLinesPainter(color: AppColors.cricket))),
          Positioned(right: 0, top: 2, child: CricketBallArt(size: 52)),
        ],
      ),
    );
  }
}

/// Three horizontal speed lines fading towards the left.
class _SpeedLinesPainter extends CustomPainter {
  const _SpeedLinesPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final List<(double, double, double)> lines = <(double, double, double)>[
      (0.30, 0.10, 3.0),
      (0.52, 0.0, 4.0),
      (0.74, 0.18, 3.0),
    ];
    for (final (double y, double start, double width) in lines) {
      final Offset a = Offset(size.width * start, size.height * y);
      final Offset b = Offset(size.width - size.height * 0.62, size.height * y);
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(colors: <Color>[color.withValues(alpha: 0), color.withValues(alpha: 0.7)])
              .createShader(Rect.fromPoints(a, b + const Offset(0, 1))),
      );
    }
  }

  @override
  bool shouldRepaint(_SpeedLinesPainter oldDelegate) => oldDelegate.color != color;
}
