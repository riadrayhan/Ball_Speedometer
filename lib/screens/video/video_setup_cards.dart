import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/sport.dart';
import '../../models/video_info.dart';
import '../../state/video_analysis_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/sport_art.dart';
import 'video_panel_widgets.dart';
import 'video_strings.dart';

/// Asks the user to confirm (or choose) the rate the clip was recorded at.
class CaptureFpsCard extends StatelessWidget {
  const CaptureFpsCard({super.key, required this.controller});

  final VideoAnalysisController controller;

  static bool _same(double? a, double b) => a != null && (a - b).abs() < 0.5;

  Future<void> _custom(BuildContext context) async {
    final L10n l10n = L10n.of(context);
    final double? fps = await showNumberInputDialog(
      context,
      title: l10n.videoFpsTitle,
      hint: l10n.videoFpsCustomHint,
      suffix: l10n.fps,
      errorText: l10n.videoFpsCustomError,
      min: VideoAnalysisController.minCaptureFps,
      max: VideoAnalysisController.maxCaptureFps,
      initial: controller.selectedFps,
    );
    if (fps != null) controller.selectFps(fps);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final VideoInfo? info = c.info;
    if (info == null) return const SizedBox.shrink();
    final double? selected = c.selectedFps;
    final double? detected = info.captureFps;
    final bool customSelected =
        selected != null && !VideoInfo.commonCaptureRates.any((double r) => _same(selected, r));
    final String fileFps = formatFps(info.fileFps, l10n);
    final List<CaptureFpsWarning> warnings =
        c.fpsWarnings.where((CaptureFpsWarning w) => w != CaptureFpsWarning.noMetadata).toList();
    return AppCard(
      borderColor: AppColors.accent.withValues(alpha: 0.45),
      glowColor: AppColors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.slow_motion_video_rounded, color: AppColors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l10n.videoFpsTitle, style: AppText.bodyStrong.copyWith(fontSize: 16)),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            detected != null ? l10n.videoFpsFound(formatFps(detected, l10n), info.captureFpsSource) : l10n.videoFpsNotFound,
            style: AppText.body,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.videoFileInfo(info.frameCount, fileFps), style: AppText.caption),
          const SizedBox(height: 12),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final double rate in VideoInfo.commonCaptureRates)
                ChoiceChip(
                  label: Text(formatFps(rate, l10n)),
                  avatar: _same(detected, rate) ? const Icon(Icons.auto_awesome, size: 16) : null,
                  tooltip: _same(detected, rate) ? l10n.videoFpsDetected : null,
                  selected: _same(selected, rate),
                  onSelected: (_) => c.selectFps(rate),
                ),
              ChoiceChip(
                label: Text(customSelected ? formatFps(selected, l10n) : l10n.videoFpsOther),
                avatar: const Icon(Icons.edit_outlined, size: 16),
                selected: customSelected,
                onSelected: (_) => unawaited(_custom(context)),
              ),
            ],
          ),
          for (final CaptureFpsWarning w in warnings) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            VideoNotice(icon: Icons.warning_amber_rounded, text: l10n.videoFpsWarning(w, fileFps)),
          ],
          const SizedBox(height: 12),
          Text(l10n.videoFpsWhy, style: AppText.caption),
          const SizedBox(height: 12),
          PrimaryButton(
            label: selected == null ? l10n.videoFpsChoose : l10n.videoFpsUse(formatFps(selected, l10n)),
            icon: Icons.check_rounded,
            onPressed: selected == null ? null : c.confirmFps,
          ),
        ],
      ),
    );
  }
}

/// Sport and confirmed frame rate, each with a "Change" action.
class VideoSessionCard extends StatelessWidget {
  const VideoSessionCard({super.key, required this.controller});

  final VideoAnalysisController controller;

  Future<void> _chooseSport(BuildContext context) async {
    final L10n l10n = L10n.of(context);
    final Sport? sport = await showModalBottomSheet<Sport>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, 0, AppSpacing.gutter, AppSpacing.sm),
                child: Text(l10n.videoChooseSport, style: AppText.title),
              ),
              for (final Sport s in Sport.values)
                ListTile(
                  leading: SportBadge(sport: s, size: 40),
                  title: Text(s.title(l10n)),
                  subtitle: Text(s.subtitle(l10n)),
                  selected: s == controller.sport,
                  trailing: s == controller.sport ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.of(context).pop(s),
                ),
            ],
          ),
        ),
      ),
    );
    if (sport != null) controller.setSport(sport);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final double? fps = c.captureFps;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 12, AppSpacing.sm, 12),
      child: Column(
        children: <Widget>[
          _SessionRow(
            leading: SportBadge(sport: c.sport, size: 40),
            label: l10n.videoSportLabel,
            value: c.sport.title(l10n),
            actionLabel: l10n.videoChange,
            actionHint: l10n.videoChooseSport,
            onAction: c.isAnalyzing ? null : () => unawaited(_chooseSport(context)),
          ),
          if (fps != null) ...<Widget>[
            const Padding(padding: EdgeInsets.symmetric(vertical: AppSpacing.sm), child: Divider()),
            _SessionRow(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent.withValues(alpha: 0.10),
                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
                ),
                child: const Icon(Icons.slow_motion_video_rounded, size: 20, color: AppColors.accent),
              ),
              label: l10n.frameRate,
              value: '${formatFps(fps, l10n)} · ${c.fpsFromMetadata ? l10n.videoFpsFromVideo : l10n.videoFpsSetByYou}',
              actionLabel: l10n.videoChange,
              actionHint: l10n.videoFpsTitle,
              onAction: c.isAnalyzing ? null : c.editFps,
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.leading,
    required this.label,
    required this.value,
    required this.actionLabel,
    required this.actionHint,
    required this.onAction,
  });

  final Widget leading;
  final String label;
  final String value;
  final String actionLabel;
  final String actionHint;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Row(
      children: <Widget>[
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(l10n.isBn ? label : label.toUpperCase(), style: AppText.overline.copyWith(fontSize: 12)),
              const SizedBox(height: 2),
              Text(value, style: AppText.bodyStrong),
            ],
          ),
        ),
        Semantics(
          hint: actionHint,
          child: TextButton(onPressed: onAction, child: Text(actionLabel)),
        ),
      ],
    );
  }
}
