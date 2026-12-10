import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/camera_info.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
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

/// Round 48 dp glass icon button, with an optional status [dot] in its corner.
class HudIconButton extends StatelessWidget {
  const HudIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.dot,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Small coloured dot (e.g. a calibration that is only just usable).
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final Widget button = IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        backgroundColor: AppColors.glassFill,
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.outline),
      ),
    );
    final Color? d = dot;
    if (d == null) return button;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        button,
        Positioned(
          top: 2,
          right: 2,
          child: IgnorePointer(
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: d,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.bg, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Top bar over the camera: back, the sport (while setting up), demo badge,
/// camera status (while setting up) and the camera options.
class LiveTopBar extends StatelessWidget {
  const LiveTopBar({
    super.key,
    required this.sport,
    required this.demo,
    required this.stats,
    required this.onBack,
    required this.onOptions,
    this.showSport = true,
  });

  final Sport sport;
  final bool demo;

  /// Null hides the status pill.
  final CameraStats? stats;
  final VoidCallback onBack;

  /// Null hides the options button.
  final VoidCallback? onOptions;

  /// The measuring view keeps only the meter and the ball track, so it hides the sport chip.
  final bool showSport;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final CameraStats? s = stats;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      // Icon-only status below this width, so the sport name keeps room.
      final bool compact = constraints.maxWidth < 780;
      return Row(
        children: <Widget>[
          HudIconButton(icon: Icons.arrow_back_rounded, tooltip: l10n.back, onPressed: onBack),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: <Widget>[
                if (showSport)
                  Flexible(
                    child: _HudChip(icon: sport.icon, iconColor: sport.tint, label: sport.title(l10n)),
                  ),
                if (demo) ...<Widget>[
                  if (showSport) const SizedBox(width: 8),
                  const _DemoBadge(),
                ],
              ],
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
                child: LiveStatusPill(stats: s, compact: compact),
              ),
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

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child, this.horizontalPadding = 12});

  final Widget child;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return HudSurface(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }
}

/// Icon + label pill for the top bar. Shrinks to its icon when space is short
/// (and disappears below that) instead of overflowing.
class _HudChip extends StatelessWidget {
  const _HudChip({required this.icon, required this.iconColor, required this.label});

  final IconData icon;
  final Color iconColor;
  final String label;

  static const double _iconOnlyWidth = 18 + 2 * 11;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final double max = constraints.maxWidth;
      if (max < _iconOnlyWidth) return const SizedBox.shrink();
      final bool withText = max >= _iconOnlyWidth + 8 + 32;
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: _GlassPill(
          horizontalPadding: withText ? 12 : 11,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18, color: iconColor),
              if (withText) ...<Widget>[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong),
                ),
              ],
            ],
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

/// `Light · Steady` in plain words with a coloured dot per item (setup view). The exact frame
/// rate and shutter are in the camera options sheet, not on the camera view.
class LiveStatusPill extends StatelessWidget {
  const LiveStatusPill({super.key, required this.stats, this.compact = false});

  final CameraStats stats;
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

/// What the camera is doing wrong right now, if anything, for the measuring view: the phone
/// shakes (frames are skipped) or the scene is too dark. A slow camera is not listed: on phones
/// limited to 30 fps it would stay on for good and the user cannot change it.
(IconData, String, HudTone)? liveCondition(CameraStats? stats, L10n l10n) {
  final CameraStats? s = stats;
  if (s == null) return null;
  if (s.shake) return (Icons.vibration_rounded, l10n.liveHoldStill, HudTone.danger);
  if (s.tooDarkForFastBalls) return (Icons.nights_stay_rounded, l10n.liveTooDark, HudTone.danger);
  if (s.tooDark) return (Icons.wb_twilight_rounded, l10n.liveTooDark, HudTone.warning);
  return null;
}

/// Icon-only warning next to the recalibrate button: nothing while the camera is fine, a red
/// or amber icon (with the reason as tooltip and for screen readers) when it is not.
class LiveConditionBadge extends StatelessWidget {
  const LiveConditionBadge({super.key, required this.stats});

  final CameraStats? stats;

  @override
  Widget build(BuildContext context) {
    final (IconData, String, HudTone)? condition = liveCondition(stats, L10n.of(context));
    return AnimatedSwitcher(
      duration: AppMotion.medium,
      transitionBuilder: (Widget child, Animation<double> a) => ScaleTransition(scale: a, child: child),
      child: condition == null
          ? const SizedBox.shrink(key: ValueKey<String>('none'))
          : _ConditionIcon(
              key: ValueKey<String>(condition.$2),
              icon: condition.$1,
              message: condition.$2,
              color: condition.$3.color,
            ),
    );
  }
}

class _ConditionIcon extends StatelessWidget {
  const _ConditionIcon({super.key, required this.icon, required this.message, required this.color});

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: message,
      excludeSemantics: true,
      child: Tooltip(
        message: message,
        triggerMode: TooltipTriggerMode.tap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.2),
            border: Border.all(color: color.withValues(alpha: 0.8), width: 1.5),
          ),
          child: Icon(icon, size: 22, color: color),
        ),
      ),
    );
  }
}

/// The speed meter of the measuring view: the gauge and, after a result, its ± margin. Tapping
/// it opens the session's results.
class LiveGaugePanel extends StatelessWidget {
  const LiveGaugePanel({
    super.key,
    required this.sport,
    required this.unit,
    required this.headline,
    required this.result,
    required this.caption,
    required this.tracking,
    required this.personalBest,
    this.onTap,
  });

  final Sport sport;
  final SpeedUnit unit;
  final HeadlineSpeed headline;

  /// Value shown by the gauge (the newest result), or null.
  final Measurement? result;

  /// One or two words under the number: ready, tracking, the pace of the result.
  final String caption;
  final bool tracking;

  /// Glow for a new personal best.
  final bool personalBest;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement? m = result;
    return AnimatedContainer(
      duration: AppMotion.slow,
      decoration: BoxDecoration(
        borderRadius: AppRadii.cardRadius,
        boxShadow: personalBest
            ? <BoxShadow>[BoxShadow(color: AppColors.accent.withValues(alpha: 0.35), blurRadius: 28, spreadRadius: -2)]
            : const <BoxShadow>[],
      ),
      child: GlassPanel(
        padding: EdgeInsets.zero,
        borderColor: personalBest ? AppColors.accent.withValues(alpha: 0.7) : AppColors.outline,
        child: Semantics(
          button: onTap != null,
          hint: onTap != null ? l10n.liveOpenSession : null,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                child: LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
                  const double marginHeight = 30;
                  final double gaugeHeight = math.max(0, constraints.maxHeight - (m == null ? 0 : marginHeight));
                  final double size = math.max(0, math.min(constraints.maxWidth, gaugeHeight));
                  return Column(
                    children: <Widget>[
                      Expanded(
                        child: Center(
                          child: SpeedometerGauge(
                            valueKmh: m?.headlineKmh(headline),
                            maxKmh: sport.gaugeMaxKmh,
                            unit: unit,
                            armed: !tracking,
                            tracking: tracking,
                            size: size,
                            caption: caption,
                          ),
                        ),
                      ),
                      if (m != null)
                        SizedBox(
                          height: marginHeight,
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: AppMotion.medium,
                              child: FittedBox(
                                key: ValueKey<String>(m.id),
                                fit: BoxFit.scaleDown,
                                child: ConfidenceBadge(confidence: m.confidence, errorMarginKmh: m.errorMarginKmh, unit: unit),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
