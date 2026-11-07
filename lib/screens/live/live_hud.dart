import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/camera_info.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../state/history_controller.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/glass_panel.dart';
import '../../widgets/speedometer_gauge.dart';
import 'live_strings.dart';

/// Severity colours used across the HUD.
enum HudTone {
  neutral,
  good,
  warning,
  danger;

  Color get color => switch (this) {
        HudTone.neutral => AppColors.textMuted,
        HudTone.good => AppColors.accent,
        HudTone.warning => AppColors.warning,
        HudTone.danger => AppColors.danger,
      };
}

/// Upper-cases English labels for overline / caption styles; Bangla has no case.
String hudCaps(L10n l10n, String text) => l10n.isBn ? text : text.toUpperCase();

/// Translucent surface for small HUD elements (pills, chips, buttons).
/// Unlike `GlassPanel` it does not blur what is behind it: many small
/// backdrop blurs over a 60 fps camera preview are expensive on mid-range
/// GPUs, so blur is kept for the large panels only. With [onTap] it shows an
/// ink ripple.
class HudSurface extends StatelessWidget {
  const HudSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderColor = AppColors.outline,
    this.borderRadius = AppRadii.pillRadius,
    this.onTap,
  });

  /// `surface` at 78 %.
  static const Color fill = Color(0xC710151C);

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final BorderRadius borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(padding: padding, child: child);
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(borderRadius: borderRadius, side: BorderSide(color: borderColor)),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Round 48 dp glass icon button.
class HudIconButton extends StatelessWidget {
  const HudIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Highlighted (e.g. the flash is on).
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: active,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 22),
        style: IconButton.styleFrom(
          fixedSize: const Size(48, 48),
          backgroundColor: active ? AppColors.accent.withValues(alpha: 0.22) : AppColors.glassFill,
          foregroundColor: active ? AppColors.accent : AppColors.text,
          side: BorderSide(color: active ? AppColors.accent.withValues(alpha: 0.7) : AppColors.outline),
        ),
      ),
    );
  }
}

/// Top bar over the camera: back, sport, player, demo badge, camera status and options.
class LiveTopBar extends StatelessWidget {
  const LiveTopBar({
    super.key,
    required this.sport,
    required this.playerName,
    required this.demo,
    required this.stats,
    required this.lighting,
    required this.onBack,
    required this.onPlayer,
    required this.onOptions,
    this.torchOn = false,
    this.onTorch,
  });

  final Sport sport;
  final String? playerName;
  final bool demo;

  /// Null hides the status pill (camera not running).
  final CameraStats? stats;
  final String lighting;
  final VoidCallback onBack;

  /// Null hides the player chip.
  final VoidCallback? onPlayer;

  /// Null hides the options button.
  final VoidCallback? onOptions;

  final bool torchOn;

  /// Null hides the flash button (no flash, or camera not running).
  final VoidCallback? onTorch;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final CameraStats? s = stats;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      // Icon-only status below this width, so the sport name keeps room next to the flash button.
      final bool compact = constraints.maxWidth < 780;
      return Row(
        children: <Widget>[
          HudIconButton(icon: Icons.arrow_back_rounded, tooltip: l10n.back, onPressed: onBack),
          const SizedBox(width: 8),
          Expanded(
            child: _ChipsRow(
              sport: _HudChip(
                icon: sport.icon,
                iconColor: sport.tint,
                label: sport.title(l10n),
                semanticsLabel: sport.title(l10n),
              ),
              player: onPlayer == null
                  ? null
                  : _HudChip(
                      icon: playerName == null ? Icons.person_outline_rounded : Icons.person_rounded,
                      iconColor: playerName == null ? AppColors.textMuted : AppColors.accentCyan,
                      // "Player" reads as a prompt; the semantics say there is none.
                      label: playerName ?? l10n.player,
                      labelColor: playerName == null ? AppColors.textMuted : AppColors.text,
                      trailing: Icons.expand_more_rounded,
                      semanticsLabel: l10n.livePlayerChipSemantics(playerName ?? l10n.noPlayer),
                      onTap: onPlayer,
                    ),
              demo: demo ? const _DemoBadge() : null,
            ),
          ),
          if (s != null) ...<Widget>[
            const SizedBox(width: 8),
            // Scales down rather than overflowing on narrow screens / large text.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: LiveStatusPill(stats: s, lighting: lighting, compact: compact),
              ),
            ),
          ],
          if (onTorch != null) ...<Widget>[
            const SizedBox(width: 8),
            HudIconButton(
              icon: torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              tooltip: torchOn ? l10n.liveTorchOff : l10n.liveTorchOn,
              active: torchOn,
              onPressed: onTorch,
            ),
          ],
          if (onOptions != null) ...<Widget>[
            const SizedBox(width: 8),
            HudIconButton(icon: Icons.tune_rounded, tooltip: l10n.liveCameraOptions, onPressed: onOptions),
          ],
        ],
      );
    });
  }
}

/// Lays out the sport chip, player chip and demo badge without overflow:
/// each gets its natural width when everything fits; otherwise the badge
/// keeps its width, the player chip comes next and the sport chip takes what
/// is left (chips shrink to an icon, then disappear, when space runs out).
class _ChipsRow extends StatelessWidget {
  const _ChipsRow({required this.sport, required this.player, required this.demo});

  final _HudChip sport;
  final _HudChip? player;
  final Widget? demo;

  static const double _gap = 8;
  static const double _badgeWidth = 64;

  @override
  Widget build(BuildContext context) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextStyle base = DefaultTextStyle.of(context).style;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final double available = constraints.maxWidth;
      final _HudChip? p = player;
      final double badge = demo == null ? 0 : math.min(_badgeWidth, math.max(0, available - _gap));
      double room = available - (demo == null ? 0 : badge + _gap) - (p == null ? 0 : _gap);
      final double sportNeed = sport.naturalWidth(scaler, base);
      final double playerNeed = p?.naturalWidth(scaler, base) ?? 0;
      double sportWidth = sportNeed;
      double playerWidth = playerNeed;
      room = math.max(0, room);
      if (sportNeed + playerNeed > room) {
        // The player chip is interactive and its name matters: it keeps its
        // width first; the sport label (also shown by its icon) shrinks.
        playerWidth = math.min(playerNeed, math.max(0, room - _HudChip._iconOnlyWidth));
        sportWidth = math.max(0, room - playerWidth);
      }
      return Row(
        children: <Widget>[
          SizedBox(width: sportWidth, child: sport),
          if (p != null) ...<Widget>[
            const SizedBox(width: _gap),
            SizedBox(width: playerWidth, child: Align(alignment: Alignment.centerLeft, child: p)),
          ],
          if (demo != null) ...<Widget>[
            const SizedBox(width: _gap),
            SizedBox(width: badge, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: demo)),
          ],
        ],
      );
    });
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child, this.horizontalPadding = 12, this.onTap});

  final Widget child;
  final double horizontalPadding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return HudSurface(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }
}

/// Icon + label pill for the top bar. Shrinks to its icon when space is short
/// (and disappears below that) instead of overflowing. Tappable when [onTap]
/// is set, with a 48 dp target.
class _HudChip extends StatelessWidget {
  const _HudChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.semanticsLabel,
    this.labelColor = AppColors.text,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String semanticsLabel;
  final Color labelColor;
  final IconData? trailing;
  final VoidCallback? onTap;

  static const double _iconOnlyWidth = 18 + 2 * 11;

  /// Width with the full label (for [_ChipsRow]).
  double naturalWidth(TextScaler scaler, TextStyle base) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: label, style: base.merge(AppText.bodyStrong)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final double width = 2 * 12 + 18 + 8 + painter.width.ceilToDouble() + (trailing == null ? 0 : 18) + 1;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final double max = constraints.maxWidth;
      if (max < _iconOnlyWidth) return const SizedBox.shrink();
      final bool withText = max >= _iconOnlyWidth + 8 + 32 + (trailing == null ? 0 : 18);
      final Widget pill = _GlassPill(
        horizontalPadding: withText ? 12 : 11,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 18, color: iconColor),
            if (withText) ...<Widget>[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(color: labelColor),
                ),
              ),
              if (trailing != null) Icon(trailing, size: 18, color: AppColors.textMuted),
            ],
          ],
        ),
      );
      final VoidCallback? tap = onTap;
      if (tap == null) {
        return Semantics(label: semanticsLabel, excludeSemantics: true, child: pill);
      }
      return Semantics(
        button: true,
        label: semanticsLabel,
        excludeSemantics: true,
        // The pill is 40 dp tall; the surrounding margin keeps a 48 dp target.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(widthFactor: 1, child: pill),
          ),
        ),
      );
    });
  }
}

class _DemoBadge extends StatelessWidget {
  const _DemoBadge();

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Semantics(
      label: l10n.liveDemoSemantics,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.accentCyan.withValues(alpha: 0.14),
          borderRadius: AppRadii.pillRadius,
          border: Border.all(color: AppColors.accentCyan.withValues(alpha: 0.6)),
        ),
        child: Text(
          l10n.liveDemoBadge,
          style: AppText.overline.copyWith(fontSize: 12, color: AppColors.accentCyan, letterSpacing: 1.2),
        ),
      ),
    );
  }
}

/// `Light · Steady` in plain words with a coloured dot per item. The exact frame rate and shutter
/// are in the camera options sheet, not on the camera view.
class LiveStatusPill extends StatelessWidget {
  const LiveStatusPill({super.key, required this.stats, required this.lighting, this.compact = false});

  final CameraStats stats;
  final String lighting;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final CameraStats s = stats;
    final (HudTone lightTone, String light, IconData lightIcon) = s.tooDarkForFastBalls
        ? (HudTone.danger, l10n.liveLightTooDark, Icons.nights_stay_rounded)
        : (s.lowLight || s.tooDark)
            ? (HudTone.warning, l10n.liveLightLow, Icons.wb_twilight_rounded)
            : (HudTone.good, l10n.liveLightGood, Icons.wb_sunny_rounded);
    final HudTone steadyTone = s.shake ? HudTone.danger : HudTone.good;
    final String steady = s.shake ? l10n.liveShaking : l10n.liveSteady;
    return Semantics(
      label: l10n.liveStatusSemantics(light, steady),
      excludeSemantics: true,
      child: _GlassPill(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (compact)
              _Segment(tone: lightTone, icon: lightIcon)
            else
              _Segment(tone: lightTone, text: light, icon: lightIcon),
            const _Divider(),
            if (compact)
              Icon(s.shake ? Icons.vibration_rounded : Icons.check_circle_outline_rounded, size: 16, color: steadyTone.color)
            else
              _Segment(tone: steadyTone, text: steady),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.tone, this.text, this.icon});

  final HudTone tone;
  final String? text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedContainer(
          duration: AppMotion.medium,
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: tone.color,
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[BoxShadow(color: tone.color.withValues(alpha: 0.6), blurRadius: 6)],
          ),
        ),
        const SizedBox(width: 6),
        if (icon != null) Icon(icon, size: 15, color: AppColors.textMuted),
        if (icon != null && text != null) const SizedBox(width: 3),
        if (text != null)
          Text(text!, maxLines: 1, style: AppText.numberSmall.copyWith(color: AppColors.text, fontSize: 15)),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 16,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        color: AppColors.outline,
      );
}

/// One-line status at the bottom-left: an icon, a message, a tone.
class LiveStatusLine extends StatelessWidget {
  const LiveStatusLine({super.key, required this.icon, required this.text, this.tone = HudTone.neutral, this.busy = false});

  final IconData icon;
  final String text;
  final HudTone tone;

  /// Shows a spinner instead of the icon.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final Color color = tone == HudTone.neutral ? AppColors.text : tone.color;
    return Semantics(
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: HudSurface(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        borderColor: tone == HudTone.neutral ? AppColors.outline : color.withValues(alpha: 0.5),
        child: AnimatedSwitcher(
          duration: AppMotion.medium,
          switchInCurve: AppMotion.standard,
          transitionBuilder: (Widget child, Animation<double> a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
              child: child,
            ),
          ),
          layoutBuilder: (Widget? current, List<Widget> previous) =>
              Stack(alignment: Alignment.centerLeft, children: <Widget>[...previous, ?current]),
          child: Row(
            key: ValueKey<String>('$text|${tone.name}|$busy'),
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (busy)
                const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Icon(icon, size: 18, color: tone == HudTone.neutral ? AppColors.accent : color),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The right-hand panel: gauge, margin and confidence, session stats and the
/// last results. Adapts to a row layout when it is wider than tall.
class LiveGaugePanel extends StatelessWidget {
  const LiveGaugePanel({
    super.key,
    required this.sport,
    required this.unit,
    required this.headline,
    required this.result,
    required this.armed,
    required this.tracking,
    required this.personalBest,
    required this.stats,
    required this.recent,
    required this.onCollapse,
    required this.onOpenSession,
  });

  final Sport sport;
  final SpeedUnit unit;
  final HeadlineSpeed headline;

  /// Value shown by the gauge (the newest result), or null.
  final Measurement? result;
  final bool armed;
  final bool tracking;

  /// Glow for a new personal best.
  final bool personalBest;
  final HistoryStats stats;
  final List<Measurement> recent;
  final VoidCallback onCollapse;
  final VoidCallback? onOpenSession;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement? m = result;
    final double? value = m?.headlineKmh(headline);
    final String caption = tracking
        ? l10n.liveGaugeTracking
        : value != null
            ? hudCaps(l10n, sport.paceCategory(value).label(l10n))
            : (armed ? l10n.liveGaugeReady : l10n.liveGaugeCalibrate);
    return AnimatedContainer(
      duration: AppMotion.slow,
      decoration: BoxDecoration(
        borderRadius: AppRadii.cardRadius,
        boxShadow: personalBest
            ? <BoxShadow>[BoxShadow(color: AppColors.accent.withValues(alpha: 0.35), blurRadius: 28, spreadRadius: -2)]
            : const <BoxShadow>[],
      ),
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        borderColor: personalBest ? AppColors.accent.withValues(alpha: 0.7) : AppColors.outline,
        child: LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
          final bool row = constraints.maxWidth > constraints.maxHeight * 1.35;
          final Widget gauge = _GaugeArea(
            sport: sport,
            unit: unit,
            headline: headline,
            value: value,
            caption: caption,
            armed: armed,
            tracking: tracking,
            onCollapse: onCollapse,
          );
          final Widget details = Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _MarginRow(result: m, unit: unit),
              const SizedBox(height: 8),
              _SessionSummary(sport: sport, unit: unit, headline: headline, stats: stats, recent: recent, onTap: onOpenSession),
            ],
          );
          if (row) {
            return Row(
              children: <Widget>[
                Expanded(child: gauge),
                const SizedBox(width: 12),
                Expanded(child: Center(child: SingleChildScrollView(child: details))),
              ],
            );
          }
          return Column(
            children: <Widget>[
              Expanded(child: gauge),
              const SizedBox(height: 6),
              details,
            ],
          );
        }),
      ),
    );
  }
}

class _GaugeArea extends StatelessWidget {
  const _GaugeArea({
    required this.sport,
    required this.unit,
    required this.headline,
    required this.value,
    required this.caption,
    required this.armed,
    required this.tracking,
    required this.onCollapse,
  });

  final Sport sport;
  final SpeedUnit unit;
  final HeadlineSpeed headline;
  final double? value;
  final String caption;
  final bool armed;
  final bool tracking;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final double size = math.max(0, math.min(constraints.maxWidth, constraints.maxHeight));
      return Stack(
        children: <Widget>[
          Center(
            child: SpeedometerGauge(
              valueKmh: value,
              maxKmh: sport.gaugeMaxKmh,
              unit: unit,
              armed: armed && !tracking,
              tracking: tracking,
              size: size,
              caption: caption,
            ),
          ),
          Positioned(
            left: 0,
            top: 2,
            right: 44,
            child: Text(
              hudCaps(l10n, headline.label(l10n)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.overline.copyWith(fontSize: 11, color: AppColors.textFaint),
            ),
          ),
          Positioned(
            right: -8,
            top: -8,
            child: IconButton(
              onPressed: onCollapse,
              tooltip: l10n.liveCollapsePanel,
              icon: const Icon(Icons.close_fullscreen_rounded, size: 18, color: AppColors.textMuted),
            ),
          ),
        ],
      );
    });
  }
}

class _MarginRow extends StatelessWidget {
  const _MarginRow({required this.result, required this.unit});

  final Measurement? result;
  final SpeedUnit unit;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement? m = result;
    return SizedBox(
      height: 28,
      child: Center(
        child: AnimatedSwitcher(
          duration: AppMotion.medium,
          child: m == null
              ? Text(
                  l10n.liveMarginPlaceholder,
                  key: const ValueKey<String>('placeholder'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(color: AppColors.textFaint),
                )
              : FittedBox(
                  key: ValueKey<String>(m.id),
                  fit: BoxFit.scaleDown,
                  child: ConfidenceBadge(confidence: m.confidence, errorMarginKmh: m.errorMarginKmh, unit: unit),
                ),
        ),
      ),
    );
  }
}

class _SessionSummary extends StatelessWidget {
  const _SessionSummary({
    required this.sport,
    required this.unit,
    required this.headline,
    required this.stats,
    required this.recent,
    required this.onTap,
  });

  final Sport sport;
  final SpeedUnit unit;
  final HeadlineSpeed headline;
  final HistoryStats stats;
  final List<Measurement> recent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _MiniStat(label: l10n.best, value: formatSpeedValue(stats.bestKmh, unit), accent: AppColors.accent)),
              Expanded(child: _MiniStat(label: l10n.average, value: formatSpeedValue(stats.averageKmh, unit))),
              Expanded(child: _MiniStat(label: l10n.liveCountLabel(sport), value: '${stats.count}')),
            ],
          ),
          const SizedBox(height: 6),
          _RecentStrip(sport: sport, unit: unit, headline: headline, recent: recent),
        ],
      ),
    );
    final String semantics = '${l10n.liveSession}: ${l10n.best} ${formatSpeed(stats.bestKmh, unit, l10n)}, '
        '${l10n.average} ${formatSpeed(stats.averageKmh, unit, l10n)}, '
        '${l10n.liveCountLabel(sport)} ${l10n.digits('${stats.count}')}';
    return Semantics(
      button: onTap != null,
      label: semantics,
      hint: onTap != null ? l10n.liveOpenSession : null,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadii.smallRadius,
          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: content),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          hudCaps(l10n, label),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.overline.copyWith(fontSize: 10, letterSpacing: 1, color: AppColors.textFaint),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, maxLines: 1, style: AppText.stat.copyWith(fontSize: 20, color: accent ?? AppColors.text)),
        ),
      ],
    );
  }
}

class _RecentStrip extends StatelessWidget {
  const _RecentStrip({required this.sport, required this.unit, required this.headline, required this.recent});

  final Sport sport;
  final SpeedUnit unit;
  final HeadlineSpeed headline;
  final List<Measurement> recent;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return SizedBox(
      height: 22,
      child: Row(
        children: <Widget>[
          Text(
            l10n.liveLast5,
            style: AppText.overline.copyWith(fontSize: 10, letterSpacing: 1, color: AppColors.textFaint),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: recent.isEmpty
                ? Text(
                    l10n.notAvailable,
                    style: AppText.numberSmall.copyWith(color: AppColors.textFaint),
                  )
                : ClipRect(
                    child: Row(
                      children: <Widget>[
                        for (int i = 0; i < recent.length; i++)
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: _RecentChip(
                                text: formatSpeedValue(recent[i].headlineKmh(headline), unit),
                                color: sport.paceCategory(recent[i].headlineKmh(headline)).color,
                                newest: i == 0,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecentChip extends StatelessWidget {
  const _RecentChip({required this.text, required this.color, required this.newest});

  final String text;
  final Color color;
  final bool newest;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: newest ? 0.22 : 0.10),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: color.withValues(alpha: newest ? 0.8 : 0.35)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1, style: AppText.numberSmall.copyWith(color: AppColors.text, fontSize: 14)),
      ),
    );
  }
}

/// The panel folded into a pill: newest value + expand.
class CollapsedSpeedChip extends StatelessWidget {
  const CollapsedSpeedChip({super.key, required this.valueKmh, required this.unit, required this.onExpand});

  final double? valueKmh;
  final SpeedUnit unit;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Semantics(
      button: true,
      label: '${l10n.speed}: ${formatSpeed(valueKmh, unit, l10n)}. ${l10n.liveExpandPanel}',
      excludeSemantics: true,
      child: HudSurface(
        onTap: onExpand,
        padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(formatSpeedValue(valueKmh, unit), style: AppText.headline.copyWith(fontSize: 28)),
              const SizedBox(width: 4),
              Text(unit.symbol, style: AppText.numberSmall),
              const SizedBox(width: 8),
              const Icon(Icons.open_in_full_rounded, size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Glass pill button used under the status line (Recalibrate, Tag player, Discard).
class HudActionButton extends StatelessWidget {
  const HudActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.dot,
    this.color = AppColors.text,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Optional status dot (e.g. calibration quality).
  final Color? dot;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: HudSurface(
        onTap: onPressed,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong.copyWith(color: color)),
              ),
              if (dot != null) ...<Widget>[
                const SizedBox(width: 8),
                Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The result moment over the camera: the number pops in with its pace
/// category, and a personal best adds a burst of confetti. Plays once per
/// [serial], then fades away.
class ResultBurst extends StatefulWidget {
  const ResultBurst({
    super.key,
    required this.serial,
    required this.valueKmh,
    required this.unit,
    required this.category,
    required this.categoryColor,
    required this.personalBest,
  });

  final int serial;
  final double valueKmh;
  final SpeedUnit unit;
  final String category;
  final Color categoryColor;
  final bool personalBest;

  static const Duration duration = Duration(milliseconds: 2200);

  @override
  State<ResultBurst> createState() => _ResultBurstState();
}

class _ResultBurstState extends State<ResultBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: ResultBurst.duration);
  late List<_Particle> _particles = _makeParticles(widget.serial);

  static final Animatable<double> _scale = TweenSequence<double>(<TweenSequenceItem<double>>[
    TweenSequenceItem<double>(tween: Tween<double>(begin: 0.6, end: 1.08).chain(CurveTween(curve: Curves.easeOutCubic)), weight: 18),
    TweenSequenceItem<double>(tween: Tween<double>(begin: 1.08, end: 1).chain(CurveTween(curve: Curves.easeInOutSine)), weight: 12),
    TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: 70),
  ]);

  static final Animatable<double> _opacity = TweenSequence<double>(<TweenSequenceItem<double>>[
    TweenSequenceItem<double>(tween: Tween<double>(begin: 0, end: 1), weight: 10),
    TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: 62),
    TweenSequenceItem<double>(tween: Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: Curves.easeIn)), weight: 28),
  ]);

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(ResultBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serial != widget.serial) {
      _particles = _makeParticles(widget.serial);
      _controller.forward(from: 0);
    }
  }

  static List<_Particle> _makeParticles(int seed) {
    final math.Random random = math.Random(seed * 7919 + 17);
    const List<Color> colors = <Color>[AppColors.accent, AppColors.accentCyan, Colors.white, AppColors.warning];
    return <_Particle>[
      for (int i = 0; i < 46; i++)
        _Particle(
          angle: -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 1.5,
          speed: 0.45 + random.nextDouble() * 0.65,
          spin: (random.nextDouble() - 0.5) * 10,
          size: 3 + random.nextDouble() * 4,
          color: colors[i % colors.length],
          wide: random.nextBool(),
        ),
    ];
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return IgnorePointer(
      child: LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
        final double fontSize = (math.min(constraints.maxWidth * 0.32, constraints.maxHeight * 0.42)).clamp(40.0, 120.0);
        return AnimatedBuilder(
          animation: _controller,
          builder: (BuildContext context, Widget? child) {
            final double t = _controller.value;
            return Stack(
              alignment: Alignment.center,
              children: <Widget>[
                if (widget.personalBest)
                  Positioned.fill(child: CustomPaint(painter: _ConfettiPainter(_particles, t))),
                Opacity(
                  opacity: _opacity.transform(t),
                  child: Transform.scale(scale: _scale.transform(t), child: child),
                ),
              ],
            );
          },
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (widget.personalBest)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: AppRadii.pillRadius,
                      boxShadow: <BoxShadow>[BoxShadow(color: AppColors.accent.withValues(alpha: 0.5), blurRadius: 18)],
                    ),
                    child: Text(
                      l10n.newPersonalBest,
                      style: AppText.button.copyWith(color: AppColors.onAccent),
                    ),
                  ),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: formatSpeedValue(widget.valueKmh, widget.unit)),
                      TextSpan(
                        text: ' ${widget.unit.symbol}',
                        style: AppText.numberSmall.copyWith(fontSize: fontSize * 0.26, color: AppColors.text),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  style: AppText.hero.copyWith(
                    fontSize: fontSize,
                    shadows: <Shadow>[
                      Shadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 24),
                      Shadow(color: widget.categoryColor.withValues(alpha: 0.45), blurRadius: 32),
                    ],
                  ),
                ),
                Text(
                  hudCaps(l10n, widget.category),
                  maxLines: 1,
                  style: AppText.overline.copyWith(
                    fontSize: 16,
                    color: widget.categoryColor,
                    shadows: <Shadow>[Shadow(color: Colors.black.withValues(alpha: 0.7), blurRadius: 10)],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _Particle {
  const _Particle({
    required this.angle,
    required this.speed,
    required this.spin,
    required this.size,
    required this.color,
    required this.wide,
  });

  final double angle;
  final double speed;
  final double spin;
  final double size;
  final Color color;
  final bool wide;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter(this.particles, this.t);

  final List<_Particle> particles;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final Offset origin = size.center(Offset.zero);
    final double reach = size.shortestSide * 0.9;
    final double fade = t < 0.7 ? 1 : (1 - (t - 0.7) / 0.3);
    final Paint paint = Paint();
    for (final _Particle p in particles) {
      // Ballistic: launched outwards, pulled down by "gravity".
      final double d = p.speed * reach * Curves.easeOutCubic.transform(math.min(1, t * 1.6));
      final Offset pos = origin +
          Offset(math.cos(p.angle) * d, math.sin(p.angle) * d) +
          Offset(0, reach * 0.55 * t * t);
      paint.color = p.color.withValues(alpha: fade.clamp(0.0, 1.0));
      canvas
        ..save()
        ..translate(pos.dx, pos.dy)
        ..rotate(p.spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.wide ? p.size * 1.8 : p.size, height: p.size),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t || !identical(old.particles, particles);
}
