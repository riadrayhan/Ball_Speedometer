import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../state/video_analysis_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/speedometer_gauge.dart';
import '../../widgets/stat_tile.dart';
import 'video_panel_widgets.dart';
import 'video_strings.dart';

/// The measured speed: gauge, ± margin and confidence, pace band, details,
/// honest caveats, jumps to the tracked frames (auto) and save / share.
class VideoResultCard extends StatelessWidget {
  const VideoResultCard({
    super.key,
    required this.measurement,
    required this.mode,
    required this.unit,
    required this.headline,
    required this.saved,
    required this.onSave,
    required this.onShare,
    this.frames,
    this.firstFrame,
    this.lastFrame,
    this.onJump,
    this.implausible = false,
    this.playerName,
  });

  final Measurement measurement;
  final VideoAnalysisMode mode;
  final SpeedUnit unit;
  final HeadlineSpeed headline;
  final bool saved;
  final VoidCallback onSave;
  final VoidCallback onShare;

  /// Manual: frames between the two marks.
  final int? frames;

  /// Auto: first / last tracked frame.
  final int? firstFrame;
  final int? lastFrame;
  final ValueChanged<int>? onJump;
  final bool implausible;
  final String? playerName;

  bool get _manual => mode == VideoAnalysisMode.manual;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement m = measurement;
    final Sport sport = m.sport;
    final double kmh = _manual ? m.averageSpeedKmh : m.headlineKmh(headline);
    final PaceCategory pace = sport.paceCategory(kmh);
    final String caption = _manual ? l10n.averageSpeed : headline.label(l10n);
    return AppCard(
      glowColor: pace.color,
      borderColor: pace.color.withValues(alpha: 0.4),
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.lg),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double width = constraints.maxWidth;
          final double tileWidth = (width - AppSpacing.sm) / 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.isBn ? l10n.videoResultTitle : l10n.videoResultTitle.toUpperCase(),
                      style: AppText.overline,
                    ),
                  ),
                  _Pill(
                    icon: _manual ? Icons.touch_app_outlined : Icons.auto_awesome,
                    text: _manual ? l10n.videoResultManual : l10n.videoResultAuto,
                  ),
                  // The badge does not wrap its text; scale it down rather than overflow.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: width),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: ConfidenceBadge(confidence: m.confidence, errorMarginKmh: m.errorMarginKmh, unit: unit),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: SpeedometerGauge(
                  valueKmh: kmh,
                  maxKmh: sport.gaugeMaxKmh,
                  unit: unit,
                  size: math.min(250, width * 0.82),
                  caption: l10n.isBn ? caption : caption.toUpperCase(),
                  accent: pace.color,
                ),
              ),
              Text(
                formatSpeedWithMargin(kmh, m.errorMarginKmh, unit, l10n),
                textAlign: TextAlign.center,
                // Running text with localized digits: the display font has no Bangla digits.
                style: l10n.isBn ? AppText.bodyLarge.copyWith(fontSize: 19, fontWeight: FontWeight.w700) : AppText.title,
              ),
              const SizedBox(height: AppSpacing.sm),
              Center(child: _Pill(text: pace.label(l10n), color: pace.color)),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final _Stat s in _stats(l10n)) SizedBox(width: tileWidth, child: s.build()),
                ],
              ),
              for (final String code in m.warnings) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                VideoNotice(icon: Icons.info_outline_rounded, text: MeasurementWarnings.message(code, l10n)),
              ],
              if (implausible) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                VideoNotice(icon: Icons.warning_amber_rounded, text: l10n.videoImplausible),
              ],
              const SizedBox(height: 12),
              Text(_manual ? l10n.videoManualHonesty : l10n.videoAutoHonesty, style: AppText.caption),
              if (!_manual && onJump != null && firstFrame != null && lastFrame != null) ...<Widget>[
                const SizedBox(height: 12),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: () => onJump!(firstFrame!),
                      icon: const Icon(Icons.first_page_rounded, size: 18),
                      label: Text('${l10n.videoFirstTracked} · ${l10n.digits('${firstFrame!}')}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => onJump!(lastFrame!),
                      icon: const Icon(Icons.last_page_rounded, size: 18),
                      label: Text('${l10n.videoLastTracked} · ${l10n.digits('${lastFrame!}')}'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: PrimaryButton(
                      label: saved ? l10n.videoSaved : l10n.save,
                      icon: saved ? Icons.check_rounded : Icons.bookmark_add_outlined,
                      onPressed: saved ? null : onSave,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: onShare,
                      icon: const Icon(Icons.share_outlined, size: 20),
                      label: Text(l10n.share),
                    ),
                  ),
                ],
              ),
              if (playerName case final String player when !saved) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.videoSavingFor(player), textAlign: TextAlign.center, style: AppText.caption),
              ],
            ],
          );
        },
      ),
    );
  }

  List<_Stat> _stats(L10n l10n) {
    final Measurement m = measurement;
    final String symbol = unit.symbol;
    String speed(double kmh) => formatSpeedValue(kmh, unit);
    final double ms = m.flightTimeMs;
    final (String timeValue, String timeUnit) =
        ms < 999.5 ? (L10n.formatLatinNumber(ms), l10n.milliseconds) : (L10n.formatLatinNumber(ms / 1000, decimals: 2), l10n.seconds);
    final double fps = m.fps;
    final String fpsValue = L10n.formatLatinNumber(fps, decimals: fps == fps.roundToDouble() ? 0 : 1);
    return <_Stat>[
      if (!_manual) ...<_Stat>[
        _Stat(l10n.releaseSpeed, speed(m.releaseSpeedKmh), symbol, Icons.bolt_rounded),
        _Stat(l10n.averageSpeed, speed(m.averageSpeedKmh), symbol, Icons.speed_rounded),
        if (m.endSpeedKmh case final double end) _Stat(l10n.endSpeed, speed(end), symbol, Icons.trending_down_rounded),
        if (m.postBounceSpeedKmh case final double post)
          _Stat(l10n.afterBounce, speed(post), symbol, Icons.call_split_rounded),
      ],
      _Stat(_manual ? l10n.videoTime : l10n.flightTime, timeValue, timeUnit, Icons.timer_outlined),
      _Stat(l10n.distance, L10n.formatLatinNumber(m.distanceM, decimals: 2), l10n.meters, Icons.straighten_rounded),
      if (_manual && frames != null)
        _Stat(l10n.videoFrames, L10n.formatLatinNumber(frames!), null, Icons.view_week_outlined)
      else if (!_manual)
        _Stat(l10n.trackPoints, L10n.formatLatinNumber(m.pointsUsed), null, Icons.scatter_plot_outlined),
      _Stat(l10n.frameRate, fpsValue, l10n.fps, Icons.slow_motion_video_rounded),
    ];
  }
}

class _Stat {
  const _Stat(this.label, this.value, this.unit, this.icon);

  final String label;
  final String value;
  final String? unit;
  final IconData icon;

  Widget build() => StatTile(label: label, value: value, unit: unit, icon: icon, dense: true);
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.icon, this.color = AppColors.textMuted});

  final String text;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 14, color: color == AppColors.textMuted ? AppColors.text : color),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}
