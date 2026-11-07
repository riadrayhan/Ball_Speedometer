import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../state/video_analysis_controller.dart';
import 'video_strings.dart';

/// A highlighted span on the scrubber track (inclusive frame indices).
@immutable
class ScrubBand {
  const ScrubBand(this.start, this.end, this.color);

  final int start;
  final int end;
  final Color color;
}

/// A tick on the scrubber track.
@immutable
class ScrubTick {
  const ScrubTick(this.index, this.color);

  final int index;
  final Color color;
}

/// Frame position readout (frame number + real time), a custom scrub bar
/// with range / mark indicators, and the transport row: -10, -1 (hold),
/// slow play / pause, +1 (hold), +10 and the preview speed.
class VideoScrubber extends StatelessWidget {
  const VideoScrubber({
    super.key,
    required this.controller,
    this.bands = const <ScrubBand>[],
    this.ticks = const <ScrubTick>[],
  });

  final VideoAnalysisController controller;
  final List<ScrubBand> bands;
  final List<ScrubTick> ticks;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final int index = c.frameIndex;
    final int last = c.lastFrameIndex;
    final bool enabled = c.isReady;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Flexible(
                child: Text(
                  l10n.videoFrameOf(index, last),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(fontFeatures: AppText.tabular),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  '${l10n.videoRealTime} ${formatClock(c.realTimeAt(index), l10n: l10n)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppText.caption.copyWith(fontFeatures: AppText.tabular),
                ),
              ),
            ],
          ),
        ),
        _ScrubBar(
          index: index,
          last: last,
          enabled: enabled,
          bands: bands,
          ticks: ticks,
          label: l10n.videoScrubberLabel,
          valueLabelFor: (int i) => l10n.videoFrameOf(i, last),
          onScrubStart: c.pause,
          onSeek: c.seek,
        ),
        // Six equal slots: each stays >= 48 dp wide down to 320 dp screens.
        Row(
          children: <Widget>[
            Expanded(
              child: _StepButton(
                icon: Icons.keyboard_double_arrow_left_rounded,
                tooltip: l10n.videoBack10,
                onStep: enabled ? () => _step(c, -10) : null,
              ),
            ),
            Expanded(
              child: _StepButton(
                icon: Icons.chevron_left_rounded,
                tooltip: l10n.videoPreviousFrame,
                repeat: true,
                onStep: enabled ? () => _step(c, -1) : null,
              ),
            ),
            Expanded(
              child: Center(
                child: IconButton.filled(
                  tooltip: c.isPlaying ? l10n.videoPausePreview : l10n.videoPlaySlowly,
                  onPressed: enabled ? c.togglePlay : null,
                  icon: Icon(c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.onAccent,
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _StepButton(
                icon: Icons.chevron_right_rounded,
                tooltip: l10n.videoNextFrame,
                repeat: true,
                onStep: enabled ? () => _step(c, 1) : null,
              ),
            ),
            Expanded(
              child: _StepButton(
                icon: Icons.keyboard_double_arrow_right_rounded,
                tooltip: l10n.videoForward10,
                onStep: enabled ? () => _step(c, 10) : null,
              ),
            ),
            Expanded(
              child: Tooltip(
                message: l10n.videoPlaybackRate(l10n.videoRateLabel(c.playbackRate)),
                child: TextButton(
                  onPressed: enabled ? c.cyclePlaybackRate : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    foregroundColor: AppColors.textMuted,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      l10n.videoRateLabel(c.playbackRate),
                      maxLines: 1,
                      style: AppText.bodyStrong.copyWith(fontFeatures: AppText.tabular),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static void _step(VideoAnalysisController c, int delta) {
    c.pause();
    c.step(delta);
  }
}

/// Icon button that steps once on tap and keeps stepping while held.
class _StepButton extends StatefulWidget {
  const _StepButton({required this.icon, required this.tooltip, required this.onStep, this.repeat = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onStep;
  final bool repeat;

  @override
  State<_StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<_StepButton> {
  static const Duration _repeatInterval = Duration(milliseconds: 90);
  Timer? _timer;

  void _startRepeat() {
    final VoidCallback? step = widget.onStep;
    if (step == null) return;
    unawaited(HapticFeedback.selectionClick());
    step();
    _timer?.cancel();
    _timer = Timer.periodic(_repeatInterval, (_) {
      final VoidCallback? current = widget.onStep;
      if (current == null || !mounted) {
        _stopRepeat();
        return;
      }
      current();
    });
  }

  void _stopRepeat() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didUpdateWidget(_StepButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onStep == null) _stopRepeat();
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget button = IconButton(
      tooltip: widget.tooltip,
      onPressed: widget.onStep,
      icon: Icon(widget.icon, size: 28),
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    );
    if (!widget.repeat || widget.onStep == null) return button;
    return GestureDetector(
      onLongPressStart: (_) => _startRepeat(),
      onLongPressEnd: (_) => _stopRepeat(),
      onLongPressCancel: _stopRepeat,
      child: button,
    );
  }
}

/// Custom scrub bar: tap or drag to seek; ranges as bands, marks as ticks.
class _ScrubBar extends StatelessWidget {
  const _ScrubBar({
    required this.index,
    required this.last,
    required this.enabled,
    required this.bands,
    required this.ticks,
    required this.label,
    required this.valueLabelFor,
    required this.onScrubStart,
    required this.onSeek,
  });

  static const double _inset = 14;
  static const double _height = 44;

  final int index;
  final int last;
  final bool enabled;
  final List<ScrubBand> bands;
  final List<ScrubTick> ticks;
  final String label;
  final String Function(int index) valueLabelFor;
  final VoidCallback onScrubStart;
  final ValueChanged<int> onSeek;

  int _indexAt(double dx, double width) {
    final double usable = width - 2 * _inset;
    if (usable <= 0 || last <= 0) return 0;
    final double t = ((dx - _inset) / usable).clamp(0.0, 1.0);
    return (t * last).round();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        void seekAt(Offset local) => onSeek(_indexAt(local.dx, width));
        return Semantics(
          slider: true,
          label: label,
          value: valueLabelFor(index),
          increasedValue: valueLabelFor((index + 1).clamp(0, last)),
          decreasedValue: valueLabelFor((index - 1).clamp(0, last)),
          enabled: enabled,
          onIncrease: enabled && index < last ? () => onSeek(index + 1) : null,
          onDecrease: enabled && index > 0 ? () => onSeek(index - 1) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: enabled
                ? (TapDownDetails d) {
                    onScrubStart();
                    seekAt(d.localPosition);
                  }
                : null,
            onHorizontalDragStart: enabled
                ? (DragStartDetails d) {
                    onScrubStart();
                    seekAt(d.localPosition);
                  }
                : null,
            onHorizontalDragUpdate: enabled ? (DragUpdateDetails d) => seekAt(d.localPosition) : null,
            child: CustomPaint(
              size: Size(width, _height),
              painter: _ScrubPainter(
                index: index,
                last: last,
                enabled: enabled,
                bands: bands,
                ticks: ticks,
                inset: _inset,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScrubPainter extends CustomPainter {
  const _ScrubPainter({
    required this.index,
    required this.last,
    required this.enabled,
    required this.bands,
    required this.ticks,
    required this.inset,
  });

  final int index;
  final int last;
  final bool enabled;
  final List<ScrubBand> bands;
  final List<ScrubTick> ticks;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final double left = inset;
    final double right = size.width - inset;
    if (right <= left) return;
    final double cy = size.height / 2;
    double xOf(int i) => last <= 0 ? left : left + (right - left) * (i.clamp(0, last) / last);

    final RRect track = RRect.fromLTRBR(left, cy - 3, right, cy + 3, const Radius.circular(3));
    canvas.drawRRect(track, Paint()..color = AppColors.surfaceHigh);
    canvas.drawRRect(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = AppColors.outline,
    );
    for (final ScrubBand band in bands) {
      final double a = xOf(band.start);
      final double b = xOf(band.end);
      canvas.drawRRect(
        RRect.fromLTRBR(a, cy - 3, b < a + 2 ? a + 2 : b, cy + 3, const Radius.circular(3)),
        Paint()..color = band.color,
      );
    }
    for (final ScrubTick tick in ticks) {
      final double x = xOf(tick.index);
      canvas.drawRRect(
        RRect.fromLTRBR(x - 1.5, cy - 11, x + 1.5, cy + 11, const Radius.circular(1.5)),
        Paint()..color = tick.color,
      );
    }
    final double x = xOf(index);
    final Color thumb = enabled ? AppColors.accent : AppColors.textFaint;
    canvas.drawCircle(Offset(x, cy), 13, Paint()..color = thumb.withValues(alpha: 0.18));
    canvas.drawCircle(Offset(x, cy), 8, Paint()..color = thumb);
    canvas.drawCircle(Offset(x, cy), 3, Paint()..color = AppColors.onAccent);
  }

  @override
  bool shouldRepaint(_ScrubPainter old) =>
      old.index != index ||
      old.last != last ||
      old.enabled != enabled ||
      !_sameBands(old.bands, bands) ||
      !_sameTicks(old.ticks, ticks);

  static bool _sameBands(List<ScrubBand> a, List<ScrubBand> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].start != b[i].start || a[i].end != b[i].end || a[i].color != b[i].color) return false;
    }
    return true;
  }

  static bool _sameTicks(List<ScrubTick> a, List<ScrubTick> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].index != b[i].index || a[i].color != b[i].color) return false;
    }
    return true;
  }
}
