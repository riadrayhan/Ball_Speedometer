import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../state/settings_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/section_header.dart';
import '../shell/shell_widgets.dart';
import 'accuracy_figures.dart';
import 'accuracy_strings.dart';
import 'guide_widgets.dart';
import 'speed_profile_chart.dart';

/// How the speed is measured, release vs average speed, what affects the
/// accuracy, realistic error ranges, confidence, and how to check the app
/// against a radar. Never claims certainty.
class AccuracyInfoScreen extends StatelessWidget {
  const AccuracyInfoScreen({super.key});

  static const Key rangesKey = ValueKey<String>('accuracy.ranges');
  static const Key chartKey = ValueKey<String>('accuracy.chart');

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SpeedUnit unit = context.select<SettingsController, SpeedUnit>((SettingsController s) => s.unit);
    const double example = AccuracyFigures.exampleKmh;
    const SizedBox gap = SizedBox(height: 10);

    InfoCard factor(IconData icon, String title, String body, {required bool big}) => InfoCard(
          icon: icon,
          color: big ? AppColors.warning : AppColors.accentCyan,
          title: title,
          body: body,
          trailing: PillBadge(
            label: big ? l10n.accuracyBigEffect : l10n.accuracySomeEffect,
            color: big ? AppColors.warning : AppColors.accentCyan,
            filled: false,
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.accuracyTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, AppSpacing.xl),
        children: <Widget>[
          GuideHero(icon: Icons.verified_outlined, title: l10n.accuracyHeadline, lead: l10n.accuracyLead),
          SectionHeader(title: l10n.accuracyHowTitle, padding: _sectionPadding),
          AppCard(
            child: NumberedSteps(
              steps: <GuideStep>[
                GuideStep(l10n.accuracyHowCalibrate, l10n.accuracyHowCalibrateBody),
                GuideStep(l10n.accuracyHowDetect, l10n.accuracyHowDetectBody),
                GuideStep(l10n.accuracyHowTime, l10n.accuracyHowTimeBody),
                GuideStep(l10n.accuracyHowFit, l10n.accuracyHowFitBody),
                GuideStep(l10n.accuracyHowCheck, l10n.accuracyHowCheckBody),
              ],
            ),
          ),
          SectionHeader(title: l10n.accuracySpeedsTitle, padding: _sectionPadding),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Semantics(
                  key: chartKey,
                  image: true,
                  label: l10n.accuracyChartSemantics,
                  child: ExcludeSemantics(
                    child: SpeedProfileChart(
                      labels: SpeedProfileLabels(
                        release: l10n.accuracyChartRelease,
                        average: l10n.accuracyChartAverage,
                        bounce: l10n.accuracyChartBounce,
                        distance: l10n.accuracyChartDistance,
                        speed: l10n.accuracyChartSpeed,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(l10n.accuracyChartCaption, style: AppText.caption),
                const SizedBox(height: 14),
                Text(l10n.accuracyReleaseBody, style: AppText.body),
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.accuracyAverageBody(AccuracyFigures.averageBelowRelease.span(l10n)), style: AppText.body),
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.accuracyHeadlineSetting, style: AppText.bodyMuted),
              ],
            ),
          ),
          SectionHeader(title: l10n.accuracyFactorsTitle, padding: _sectionPadding),
          factor(Icons.vibration_rounded, l10n.accuracyFactorMovement, l10n.accuracyFactorMovementBody, big: true),
          gap,
          factor(Icons.touch_app_outlined, l10n.accuracyFactorTaps, l10n.accuracyFactorTapsBody, big: true),
          gap,
          factor(Icons.swap_vert_rounded, l10n.accuracyFactorOffset, l10n.accuracyFactorOffsetBody, big: true),
          gap,
          factor(Icons.screen_rotation_alt_rounded, l10n.accuracyFactorAngle, l10n.accuracyFactorAngleBody, big: false),
          gap,
          factor(Icons.slow_motion_video_rounded, l10n.accuracyFactorFps, l10n.accuracyFactorFpsBody, big: false),
          gap,
          factor(Icons.light_mode_outlined, l10n.accuracyFactorLight, l10n.accuracyFactorLightBody, big: false),
          gap,
          factor(Icons.zoom_in_rounded, l10n.accuracyFactorSize, l10n.accuracyFactorSizeBody, big: false),
          SectionHeader(title: l10n.accuracyRangesTitle, padding: _sectionPadding),
          InfoTable(
            key: rangesKey,
            columns: <String>[
              l10n.accuracyRangesSetup,
              l10n.accuracyRangesExpected,
              l10n.accuracyRangesAt(formatSpeed(example, unit, l10n)),
            ],
            highlight: 0,
            rows: <List<String>>[
              <String>[
                l10n.accuracyRowSlowMotion,
                AccuracyFigures.slowMotion240.percent(l10n),
                AccuracyFigures.slowMotion240.speedsAt(example, unit, l10n),
              ],
              <String>[
                l10n.accuracyRowLive60,
                AccuracyFigures.live60.percent(l10n),
                AccuracyFigures.live60.speedsAt(example, unit, l10n),
              ],
              <String>[
                l10n.accuracyRowLive30,
                AccuracyFigures.live30.percent(l10n),
                AccuracyFigures.live30.speedsAt(example, unit, l10n),
              ],
              <String>[l10n.accuracyRowHandHeld, l10n.accuracyUnreliable, l10n.notAvailable],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.accuracyRangesNote, style: AppText.caption),
          SectionHeader(title: l10n.accuracyConfidenceTitle, padding: _sectionPadding),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(l10n.accuracyConfidenceBody, style: AppText.body),
                for (final (double confidence, double margin, String meaning) in <(double, double, String)>[
                  (0.9, 3.2, l10n.accuracyConfidenceHigh),
                  (0.6, 6.5, l10n.accuracyConfidenceMedium),
                  (0.3, 11, l10n.accuracyConfidenceLow),
                ]) ...<Widget>[
                  const SizedBox(height: 14),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: ConfidenceBadge(confidence: confidence, errorMarginKmh: margin, unit: unit),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(meaning, style: AppText.bodyMuted),
                ],
                const SizedBox(height: 14),
                Text(l10n.accuracyWarnings, style: AppText.bodyMuted),
              ],
            ),
          ),
          SectionHeader(title: l10n.accuracyRadarTitle, padding: _sectionPadding),
          AppCard(
            child: NumberedSteps(
              color: AppColors.accentCyan,
              steps: <GuideStep>[
                GuideStep(l10n.accuracyRadarStep1, l10n.accuracyRadarStep1Body),
                GuideStep(l10n.accuracyRadarStep2, l10n.accuracyRadarStep2Body),
                GuideStep(l10n.accuracyRadarStep3, l10n.accuracyRadarStep3Body),
                GuideStep(l10n.accuracyRadarStep4, l10n.accuracyRadarStep4Body),
                GuideStep(l10n.accuracyRadarStep5, l10n.accuracyRadarStep5Body),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            color: AppColors.surfaceHigh,
            borderColor: AppColors.warning.withValues(alpha: 0.35),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const TintIcon(icon: Icons.info_outline_rounded, color: AppColors.warning),
                const SizedBox(width: 14),
                Expanded(child: Text(l10n.accuracyHonesty, style: AppText.body)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const EdgeInsets _sectionPadding = EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, 0, 10);
