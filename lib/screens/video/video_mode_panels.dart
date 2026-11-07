import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/sport.dart';
import '../../models/video_info.dart';
import '../../state/video_analysis_controller.dart';
import '../../widgets/primary_button.dart';
import 'video_panel_widgets.dart';
import 'video_strings.dart';

String _seconds(double s, L10n l10n) => formatDurationMs(s * 1000, l10n);

/// Auto mode: 1. ground marks + distance, 2. optional frame range, 3. analyse.
class AutoModePanel extends StatelessWidget {
  const AutoModePanel({super.key, required this.controller});

  final VideoAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final DistancePreset preset = c.autoPreset;
    final bool marksDone = c.marks.length == 2;
    final bool busy = c.isAnalyzing;
    final String hint = c.marksLocked
        ? l10n.videoAutoMarksLocked
        : switch (c.marks.length) {
            0 => preset.firstPointHint(l10n),
            1 => preset.secondPointHint(l10n),
            _ => l10n.videoAutoMarksDone,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VideoStepCard(
          number: 1,
          title: l10n.videoAutoMarksTitle,
          done: marksDone,
          active: !marksDone,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(l10n.videoMarksDistanceLabel, style: AppText.caption.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: AppSpacing.sm),
              DistancePresetPicker(
                presets: c.autoPresets,
                selected: preset,
                distanceM: c.autoDistanceM,
                onSelect: c.setAutoPreset,
                onCustom: c.setAutoCustomDistance,
                minM: VideoAnalysisController.minDistanceM,
                maxM: VideoAnalysisController.maxDistanceM,
                enabled: !busy,
              ),
              const SizedBox(height: 12),
              if (c.marks.isEmpty && !c.marksLocked) ...<Widget>[
                Text(l10n.videoAutoMarksIntro, style: AppText.bodyMuted),
                const SizedBox(height: AppSpacing.sm),
              ],
              _HintLine(
                icon: c.marksLocked ? Icons.lock_outline_rounded : Icons.touch_app_outlined,
                text: hint,
                highlight: !c.marksLocked && !marksDone,
              ),
              if (c.calibrationErrorCode != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                VideoNotice(
                  icon: Icons.error_outline_rounded,
                  color: AppColors.danger,
                  text: l10n.videoAnalysisError(c.autoErrorCode!),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                children: <Widget>[
                  if (c.marksLocked && !busy)
                    TextButton.icon(
                      onPressed: c.editMarks,
                      icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                      label: Text(l10n.videoEditMarks),
                    )
                  else ...<Widget>[
                    TextButton.icon(
                      onPressed: c.marks.isEmpty || busy ? null : c.undoMark,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: Text(l10n.undo),
                    ),
                    TextButton.icon(
                      onPressed: c.marks.isEmpty || busy ? null : c.clearMarks,
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      label: Text(l10n.videoClearMarks),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        VideoStepCard(
          number: 2,
          title: l10n.videoRangeTitle,
          optional: true,
          done: c.hasCustomRange,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.videoRangeSummary(
                  c.rangeStart,
                  c.rangeEnd,
                  _seconds(c.realSecondsBetween(c.rangeStart, c.rangeEnd), l10n),
                ),
                style: AppText.bodyStrong,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.videoRangeTip, style: AppText.caption),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => c.setRangeStart(c.frameIndex),
                    icon: const Icon(Icons.first_page_rounded, size: 18),
                    label: Text(l10n.videoRangeStartHere),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => c.setRangeEnd(c.frameIndex),
                    icon: const Icon(Icons.last_page_rounded, size: 18),
                    label: Text(l10n.videoRangeEndHere),
                  ),
                  if (c.hasCustomRange)
                    TextButton(onPressed: busy ? null : c.resetRange, child: Text(l10n.videoRangeWhole)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        VideoStepCard(
          number: 3,
          title: l10n.videoAnalyzeTitle,
          done: c.autoState == AutoAnalysisState.done,
          active: c.isAnalyzing || (c.canAnalyze && c.autoState != AutoAnalysisState.done),
          child: _AnalyzeSection(controller: c),
        ),
      ],
    );
  }
}

class _AnalyzeSection extends StatelessWidget {
  const _AnalyzeSection({required this.controller});

  final VideoAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    if (c.isAnalyzing) {
      final bool cancelling = c.autoState == AutoAnalysisState.cancelling;
      final String label =
          cancelling ? l10n.videoCancelling : l10n.videoAnalyzing(formatPercent(c.progress, l10n));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            liveRegion: true,
            child: Text(label, style: AppText.bodyStrong),
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: AppRadii.pillRadius,
            child: LinearProgressIndicator(value: c.progress, minHeight: 8),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: cancelling ? null : c.cancelAnalysis,
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: Text(l10n.cancel),
            ),
          ),
        ],
      );
    }
    final List<AnalyzeBlocker> blockers = c.analyzeBlockers;
    final String? code = c.autoErrorCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (c.autoState == AutoAnalysisState.failed && code != null && c.calibrationErrorCode == null) ...<Widget>[
          VideoNotice(
            icon: Icons.search_off_rounded,
            color: AppColors.danger,
            text: '${l10n.videoAnalysisFailedTitle}. ${l10n.videoAnalysisError(code)}',
            child: code == VideoAnalysisErrors.noBallFound ? _Tips(controller: c) : null,
          ),
          const SizedBox(height: 12),
        ],
        if (c.lastAnalysisCancelled) ...<Widget>[
          VideoNotice(
            icon: Icons.info_outline_rounded,
            color: AppColors.textMuted,
            text: VideoAnalysisErrors.message(VideoAnalysisErrors.cancelled, l10n),
          ),
          const SizedBox(height: 12),
        ],
        PrimaryButton(
          label: c.autoState == AutoAnalysisState.done ? l10n.videoAnalyzeAgain : l10n.videoAnalyzeButton,
          icon: Icons.auto_awesome,
          onPressed: c.canAnalyze ? c.analyze : null,
        ),
        if (blockers.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.videoAnalyzeBlocker(blockers.first), style: AppText.caption, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}

class _Tips extends StatelessWidget {
  const _Tips({required this.controller});

  final VideoAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.videoTipsTitle, style: AppText.bodyStrong),
          const SizedBox(height: AppSpacing.xs),
          for (final String tip in l10n.videoNoBallTips)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 8),
                    child: SizedBox.square(
                      dimension: 5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: AppColors.textMuted, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                  Expanded(child: Text(tip, style: AppText.bodyMuted)),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: () => controller.setMode(VideoAnalysisMode.manual),
            icon: const Icon(Icons.touch_app_outlined, size: 18),
            label: Text(l10n.videoTryManual),
          ),
        ],
      ),
    );
  }
}

/// Manual mode: 1. distance between two moments, 2. first frame, 3. arrival frame.
class ManualModePanel extends StatelessWidget {
  const ManualModePanel({super.key, required this.controller});

  final VideoAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final DistancePreset preset = c.manualPreset;
    final ManualIssue? issue = c.manualIssue;
    final int? span = c.manualFrameSpan;
    final bool showIssue = issue == ManualIssue.arrivalBeforeRelease ||
        issue == ManualIssue.tooFewFrames ||
        (issue == ManualIssue.fpsNotConfirmed && c.releaseFrame != null && c.arrivalFrame != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VideoStepCard(
          number: 1,
          title: l10n.videoManualDistanceTitle,
          done: VideoAnalysisController.isValidDistance(c.manualDistanceM),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DistancePresetPicker(
                presets: c.manualPresets,
                selected: preset,
                distanceM: c.manualDistanceM,
                onSelect: c.setManualPreset,
                onCustom: c.setManualCustomDistance,
                minM: VideoAnalysisController.minDistanceM,
                maxM: VideoAnalysisController.maxDistanceM,
              ),
              const SizedBox(height: 12),
              _EventLine(label: l10n.videoManualFrom, text: _capitalize(l10n.videoManualFirstEvent(preset), l10n)),
              const SizedBox(height: AppSpacing.xs),
              _EventLine(label: l10n.videoManualTo, text: _capitalize(l10n.videoManualSecondEvent(preset), l10n)),
              if (c.sport == Sport.cricketBowling && preset.id != DistancePreset.creasesId) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.videoManualCreasesTip, style: AppText.caption),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _FrameMarkStep(
          number: 2,
          title: l10n.videoManualStartTitle(preset),
          instruction: l10n.videoManualStepTo(l10n.videoManualFirstEvent(preset)),
          marked: c.releaseFrame,
          controller: c,
          onMark: c.markRelease,
          active: c.releaseFrame == null,
        ),
        const SizedBox(height: 12),
        _FrameMarkStep(
          number: 3,
          title: l10n.videoManualArrivalTitle,
          instruction: l10n.videoManualStepTo(l10n.videoManualSecondEvent(preset)),
          marked: c.arrivalFrame,
          controller: c,
          onMark: c.markArrival,
          active: c.releaseFrame != null && c.arrivalFrame == null,
        ),
        const SizedBox(height: 12),
        if (showIssue) ...<Widget>[
          VideoNotice(icon: Icons.warning_amber_rounded, text: l10n.videoManualIssue(issue!)),
          const SizedBox(height: AppSpacing.sm),
        ],
        Row(
          children: <Widget>[
            const Icon(Icons.zoom_in_rounded, size: 18, color: AppColors.textMuted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                span != null && span > 0
                    ? l10n.videoManualSpan(span, _seconds(c.realSecondsBetween(0, span), l10n))
                    : l10n.videoManualTip,
                style: AppText.caption,
              ),
            ),
            if (c.releaseFrame != null || c.arrivalFrame != null)
              TextButton(onPressed: c.clearManualMarks, child: Text(l10n.videoClearFrames)),
          ],
        ),
      ],
    );
  }

  static String _capitalize(String s, L10n l10n) =>
      l10n.isBn || s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

class _EventLine extends StatelessWidget {
  const _EventLine({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48),
          child: Text(label, style: AppText.caption.copyWith(fontWeight: FontWeight.w700, color: AppColors.accentCyan)),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: AppText.body)),
      ],
    );
  }
}

class _FrameMarkStep extends StatelessWidget {
  const _FrameMarkStep({
    required this.number,
    required this.title,
    required this.instruction,
    required this.marked,
    required this.controller,
    required this.onMark,
    required this.active,
  });

  final int number;
  final String title;
  final String instruction;
  final int? marked;
  final VideoAnalysisController controller;
  final VoidCallback onMark;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final int? frame = marked;
    final bool onMarked = frame != null && frame == c.frameIndex;
    return VideoStepCard(
      number: number,
      title: title,
      done: frame != null,
      active: active,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(instruction, style: AppText.bodyMuted),
          const SizedBox(height: 12),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              PrimaryButton(
                label: onMarked ? l10n.videoMarkedThisFrame : l10n.videoMarkThisFrame,
                icon: onMarked ? Icons.check_rounded : Icons.flag_outlined,
                onPressed: onMarked || !c.isReady ? null : onMark,
                expand: false,
                height: 48,
              ),
              if (frame != null)
                Tooltip(
                  message: l10n.videoGoToFrame(frame),
                  child: ActionChip(
                    avatar: const Icon(Icons.my_location_rounded, size: 16),
                    label: Text(l10n.videoMarkedAt(frame, formatClock(c.realTimeAt(frame), l10n: l10n))),
                    onPressed: () {
                      c.pause();
                      c.seek(frame);
                    },
                  ),
                )
              else
                Text(l10n.videoNotMarkedYet, style: AppText.caption),
            ],
          ),
        ],
      ),
    );
  }
}

class _HintLine extends StatelessWidget {
  const _HintLine({required this.icon, required this.text, required this.highlight});

  final IconData icon;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final Color color = highlight ? AppColors.accent : AppColors.textMuted;
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: AppMotion.medium,
        child: Row(
          key: ValueKey<String>(text),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, size: 20, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text, style: AppText.bodyStrong.copyWith(color: highlight ? AppColors.text : color))),
          ],
        ),
      ),
    );
  }
}
