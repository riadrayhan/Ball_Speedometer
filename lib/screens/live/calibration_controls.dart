import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/calibration.dart';
import '../../models/sport.dart';
import '../../state/live_session_controller.dart';
import '../../widgets/glass_panel.dart';
import '../../widgets/primary_button.dart';
import 'live_strings.dart';

/// Green used by the level bubble when the phone is level.
const Color _levelGood = AppColors.football;

/// Colour of a [BallSizeVerdict].
Color verdictColor(BallSizeVerdict verdict) => switch (verdict) {
      BallSizeVerdict.poor => AppColors.danger,
      BallSizeVerdict.fair => AppColors.warning,
      BallSizeVerdict.good => AppColors.accent,
    };

/// `20.12 m` / `২০.১২ মি` with trailing zero decimals removed.
String formatMarkDistance(double meters, L10n l10n) {
  final bool whole = (meters - meters.roundToDouble()).abs() < 0.005;
  return formatDistance(meters, l10n, decimals: whole ? 0 : 2);
}

/// Guided step at the top of the calibration view: step counter, the
/// preset's hint for the next mark (or the error in plain language) and a
/// link to the setup guide.
class CalibrationStepBanner extends StatelessWidget {
  const CalibrationStepBanner({
    super.key,
    required this.step,
    required this.total,
    required this.hint,
    required this.secondary,
    required this.errorTitle,
    required this.errorDetail,
    required this.onTips,
  });

  /// Marks placed so far (0..total).
  final int step;
  final int total;
  final String hint;

  /// Optional second line (a tip or a notice).
  final String? secondary;
  final String? errorTitle;
  final String? errorDetail;
  final VoidCallback onTips;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final bool done = step >= total;
    final bool error = errorTitle != null;
    final String overline = done ? l10n.liveStepCheck : l10n.liveStepOf(step + 1, total);
    final Color accent = error ? AppColors.danger : (done ? AppColors.accent : AppColors.accentCyan);
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      borderColor: error ? AppColors.danger.withValues(alpha: 0.6) : AppColors.outline,
      child: Row(
        children: <Widget>[
          _StepBadge(step: step, total: total, color: accent, error: error),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: AppMotion.medium,
                switchInCurve: AppMotion.standard,
                layoutBuilder: (Widget? current, List<Widget> previous) =>
                    Stack(alignment: Alignment.centerLeft, children: <Widget>[...previous, ?current]),
                child: Column(
                  key: ValueKey<String>('$overline|$hint|$errorTitle|$secondary'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.isBn ? overline : overline.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.overline.copyWith(fontSize: 12, color: accent),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      errorTitle ?? hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyStrong.copyWith(fontSize: 15),
                    ),
                    if ((error ? errorDetail : secondary) case final String line) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: onTips,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
            label: Text(l10n.liveSetupTips, maxLines: 1),
          ),
        ],
      ),
    );
  }
}

class _StepBadge extends StatelessWidget {
  const _StepBadge({required this.step, required this.total, required this.color, required this.error});

  final int step;
  final int total;
  final Color color;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final bool done = step >= total;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: AppMotion.medium,
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.16),
          border: Border.all(color: color, width: 1.5),
        ),
        alignment: Alignment.center,
        child: error
            ? Icon(Icons.priority_high_rounded, size: 20, color: color)
            : done
                ? Icon(Icons.check_rounded, size: 20, color: color)
                : Text(
                    L10n.of(context).digits('${step + 1}'),
                    style: AppText.numberSmall.copyWith(fontSize: 18, color: color, fontWeight: FontWeight.w700),
                  ),
      ),
    );
  }
}

/// Vertical zoom slider (calibration only) with the zoom ratio and the level bubble.
class ZoomRail extends StatelessWidget {
  const ZoomRail({
    super.key,
    required this.zoomLinear,
    required this.zoomRatio,
    required this.onZoom,
    required this.rollDeg,
    required this.pitchDeg,
    this.enabled = true,
  });

  final double zoomLinear;
  final double zoomRatio;
  final ValueChanged<double> onZoom;
  final double? rollDeg;
  final double? pitchDeg;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String ratio = '${l10n.number(zoomRatio, decimals: 1)}×';
    return GlassPanel(
      padding: const EdgeInsets.symmetric(vertical: 8),
      borderRadius: const BorderRadius.all(Radius.circular(28)),
      child: SizedBox(
        width: 56,
        child: LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
          final double roll = rollDeg ?? double.nan;
          final bool showLevel = roll.isFinite && constraints.maxHeight >= 190;
          return Column(
            children: <Widget>[
              const Icon(Icons.zoom_in_rounded, size: 20, color: AppColors.textMuted),
              Expanded(
                child: RotatedBox(
                  quarterTurns: 3,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
                    ),
                    child: Slider(
                      value: zoomLinear.clamp(0.0, 1.0),
                      onChanged: enabled ? onZoom : null,
                      semanticFormatterCallback: (double _) => '${l10n.liveZoom} $ratio',
                    ),
                  ),
                ),
              ),
              Text(
                ratio,
                maxLines: 1,
                style: AppText.numberSmall.copyWith(color: AppColors.text, fontSize: 14),
              ),
              if (showLevel) ...<Widget>[
                const SizedBox(height: 8),
                LevelIndicator(rollDeg: roll, pitchDeg: pitchDeg),
              ],
            ],
          );
        }),
      ),
    );
  }
}

/// Bubble level from the gravity sensor: green when |roll| < 1.5°.
class LevelIndicator extends StatelessWidget {
  const LevelIndicator({super.key, required this.rollDeg, this.pitchDeg, this.size = 40});

  static const double levelToleranceDeg = 1.5;

  final double rollDeg;
  final double? pitchDeg;
  final double size;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final double abs = rollDeg.abs();
    final bool level = abs < levelToleranceDeg;
    final Color color = level ? _levelGood : (abs < 4 ? AppColors.warning : AppColors.danger);
    final String text = '${l10n.number(abs, decimals: 1)}°';
    return Semantics(
      label: l10n.liveLevelSemantics(text, level),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox.square(
            dimension: size,
            child: CustomPaint(painter: _LevelPainter(rollDeg: rollDeg, pitchDeg: pitchDeg ?? 0, color: color)),
          ),
          const SizedBox(height: 2),
          Text(text, maxLines: 1, style: AppText.numberSmall.copyWith(fontSize: 12, color: color)),
        ],
      ),
    );
  }
}

class _LevelPainter extends CustomPainter {
  const _LevelPainter({required this.rollDeg, required this.pitchDeg, required this.color});

  final double rollDeg;
  final double pitchDeg;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2 - 1;
    canvas
      ..drawCircle(c, r, Paint()..color = Colors.black.withValues(alpha: 0.25))
      ..drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = AppColors.outline,
      );
    final Paint guide = Paint()
      ..strokeWidth = 1
      ..color = AppColors.textFaint;
    canvas
      ..drawLine(c + Offset(-r, 0), c + Offset(-r * 0.62, 0), guide)
      ..drawLine(c + Offset(r * 0.62, 0), c + Offset(r, 0), guide);
    // Horizon line tilted by the roll.
    final double a = -rollDeg * math.pi / 180;
    final Offset d = Offset(math.cos(a), math.sin(a)) * (r * 0.78);
    canvas.drawLine(
      c - d,
      c + d,
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    // Bubble: 10° to the edge.
    final double k = (r - 6) / 10;
    Offset bubble = Offset(rollDeg * k, -pitchDeg * k);
    if (bubble.distance > r - 6) bubble = bubble / bubble.distance * (r - 6);
    canvas.drawCircle(c + bubble, 4.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LevelPainter old) => old.rollDeg != rollDeg || old.pitchDeg != pitchDeg || old.color != color;
}

/// Bottom bar of the calibration view: distance preset, custom distance,
/// "Use last setup", remove last mark, keep previous setup and Confirm.
class CalibrationBar extends StatelessWidget {
  const CalibrationBar({
    super.key,
    required this.controller,
    required this.onEditDistance,
  });

  final LiveSessionController controller;
  final VoidCallback onEditDistance;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final LiveSessionController c = controller;
    final bool busy = c.isSubmittingCalibration;
    return GlassPanel(
      padding: const EdgeInsets.all(8),
      borderRadius: const BorderRadius.all(Radius.circular(32)),
      child: LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 640;
        return Row(
          children: <Widget>[
            Expanded(
              child: Row(
                children: <Widget>[
                  Flexible(child: _PresetSelector(controller: c, enabled: !busy, onCustom: onEditDistance)),
                  if (c.preset.isCustom) ...<Widget>[
                    const SizedBox(width: 6),
                    _BarButton(
                      icon: Icons.edit_rounded,
                      label: formatMarkDistance(c.customMeters, l10n),
                      tooltip: l10n.liveEditDistance,
                      onPressed: busy ? null : onEditDistance,
                    ),
                  ],
                  if (c.savedCalibration != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _BarButton(
                      icon: Icons.history_rounded,
                      label: compact ? null : l10n.liveUseLastSetup,
                      tooltip: l10n.liveUseLastSetup,
                      onPressed: busy ? null : () => c.useLastSetup(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            _BarButton(
              icon: Icons.undo_rounded,
              tooltip: l10n.liveUndoMark,
              onPressed: busy || c.points.isEmpty ? null : c.removeLast,
            ),
            if (c.isRecalibrating) ...<Widget>[
              const SizedBox(width: 6),
              _BarButton(
                icon: Icons.close_rounded,
                label: compact ? null : l10n.liveCancelRecalibration,
                tooltip: l10n.liveCancelRecalibration,
                onPressed: busy ? null : () => c.cancelRecalibration(),
              ),
            ],
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: math.max(120, constraints.maxWidth * 0.34)),
              child: PrimaryButton(
                label: l10n.confirm,
                icon: Icons.check_rounded,
                height: 48,
                expand: false,
                loading: busy,
                onPressed: c.canSubmitCalibration ? () => c.submitCalibration() : null,
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _PresetSelector extends StatelessWidget {
  const _PresetSelector({required this.controller, required this.enabled, required this.onCustom});

  final LiveSessionController controller;
  final bool enabled;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final DistancePreset selected = controller.preset;
    final List<DistancePreset> presets = controller.presets;
    final String label = selected.isCustom
        ? selected.title(l10n)
        : '${selected.title(l10n)} · ${formatMarkDistance(selected.meters, l10n)}';
    final Widget chip = _ChipFace(
      icon: Icons.straighten_rounded,
      label: label,
      trailing: presets.length > 1 ? Icons.expand_more_rounded : null,
    );
    if (presets.length <= 1) {
      return Semantics(label: '${l10n.liveCalibrationPreset}: $label', excludeSemantics: true, child: chip);
    }
    return PopupMenuButton<DistancePreset>(
      enabled: enabled,
      tooltip: l10n.liveCalibrationPreset,
      position: PopupMenuPosition.over,
      initialValue: selected,
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 380),
      onSelected: (DistancePreset p) {
        controller.setPreset(p);
        if (p.isCustom) onCustom();
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<DistancePreset>>[
        for (final DistancePreset p in presets)
          PopupMenuItem<DistancePreset>(
            value: p,
            child: Row(
              children: <Widget>[
                Icon(
                  p == selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: p == selected ? AppColors.accent : AppColors.textMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(p.title(l10n), style: AppText.bodyStrong),
                      Text(p.description(l10n), maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
                    ],
                  ),
                ),
                if (!p.isCustom) ...<Widget>[
                  const SizedBox(width: 12),
                  Text(formatMarkDistance(p.meters, l10n), style: AppText.numberSmall.copyWith(color: AppColors.text)),
                ],
              ],
            ),
          ),
      ],
      child: chip,
    );
  }
}

class _ChipFace extends StatelessWidget {
  const _ChipFace({required this.icon, required this.label, this.trailing});

  final IconData icon;
  final String label;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 18, color: AppColors.accentCyan),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 4),
              Icon(trailing, size: 20, color: AppColors.textMuted),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact outlined pill button (icon, optional label), 48 dp tall.
class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, this.label, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String? label;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final String? text = label;
    if (text == null) {
      return IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: AppColors.outline),
        ),
      );
    }
    return Tooltip(
      message: tooltip,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        icon: Icon(icon, size: 18),
        label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// Asks for the custom distance between the marks; returns metres or null.
Future<double?> showCalibrationDistanceDialog(BuildContext context, {required double initialMeters}) {
  return showDialog<double>(
    context: context,
    builder: (BuildContext context) => _DistanceDialog(initialMeters: initialMeters),
  );
}

class _DistanceDialog extends StatefulWidget {
  const _DistanceDialog({required this.initialMeters});

  final double initialMeters;

  @override
  State<_DistanceDialog> createState() => _DistanceDialogState();
}

class _DistanceDialogState extends State<_DistanceDialog> {
  late final TextEditingController _text = TextEditingController(text: _initialText(widget.initialMeters));
  String? _error;

  static String _initialText(double m) {
    final String fixed = m.toStringAsFixed(2);
    if (fixed.endsWith('.00')) return fixed.substring(0, fixed.length - 3);
    return fixed.endsWith('0') ? fixed.substring(0, fixed.length - 1) : fixed;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Accepts Bangla digits and a comma decimal separator.
  static double? parse(String raw) {
    final StringBuffer ascii = StringBuffer();
    for (final int unit in raw.trim().codeUnits) {
      if (unit >= 0x09E6 && unit <= 0x09EF) {
        ascii.writeCharCode(0x30 + unit - 0x09E6);
      } else {
        ascii.writeCharCode(unit == 0x2C ? 0x2E : unit);
      }
    }
    return double.tryParse(ascii.toString());
  }

  void _save() {
    final double? m = parse(_text.text);
    if (m == null ||
        !m.isFinite ||
        m < LiveSessionController.minCustomMeters ||
        m > LiveSessionController.maxCustomMeters) {
      setState(() => _error = L10n.of(context).liveDistanceInvalid);
      return;
    }
    Navigator.of(context).pop(m);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.liveDistanceTitle),
      scrollable: true,
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯.,]')),
          LengthLimitingTextInputFormatter(7),
        ],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        style: AppText.title,
        decoration: InputDecoration(
          suffixText: l10n.meters,
          helperText: l10n.liveDistanceHelp(
            l10n.number(LiveSessionController.minCustomMeters),
            l10n.number(LiveSessionController.maxCustomMeters),
          ),
          helperMaxLines: 2,
          errorText: _error,
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel)),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}

/// Shown once after a successful calibration: ball size with a verdict,
/// path tilt and any warnings with what to do about them.
class CalibrationSummaryCard extends StatelessWidget {
  const CalibrationSummaryCard({super.key, required this.result, required this.onDismiss});

  final CalibrationResult result;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final BallSizeVerdict verdict = BallSizeVerdict.fromPixels(result.ballSizePx);
    final Color color = verdictColor(verdict);
    final String px = l10n.number(result.ballSizePx, decimals: 1);
    final String tilt = '${l10n.number(result.axisAngleDeg.abs(), decimals: 0)}°';
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(12, 4, 2, 4),
      borderColor: AppColors.accent.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(l10n.liveCalibrated, style: AppText.bodyStrong),
                    _Fact(dot: color, text: '${l10n.liveBallSize(px)} · ${l10n.liveVerdict(verdict)}'),
                    _Fact(text: l10n.livePathTilt(tilt)),
                  ],
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                tooltip: l10n.liveDismiss,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          for (final String code in result.warnings)
            Padding(
              padding: const EdgeInsets.only(right: 10, bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.liveCalibrationWarning(code),
                      style: AppText.caption.copyWith(color: AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.text, this.dot});

  final String text;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.8),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: (dot ?? AppColors.outline).withValues(alpha: dot == null ? 1 : 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dot != null) ...<Widget>[
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(text, style: AppText.caption.copyWith(color: AppColors.text, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// Sport-specific instruction for the next mark.
String calibrationHint(L10n l10n, DistancePreset preset, int placed, int total) {
  if (placed < total) return preset.pointHint(l10n, placed);
  return l10n.liveFineTuneHint;
}
