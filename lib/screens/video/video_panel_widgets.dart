import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/sport.dart';
import '../../widgets/app_card.dart';
import 'video_strings.dart';

/// Parses a number typed with Latin or Bangla digits and `.` or `,` as the
/// decimal separator. Null when it is not a finite number.
double? parseLocalizedNumber(String input) {
  const String bangla = '০১২৩৪৫৬৭৮৯';
  final StringBuffer out = StringBuffer();
  for (final String ch in input.trim().split('')) {
    final int digit = bangla.indexOf(ch);
    out.write(digit >= 0 ? '$digit' : (ch == ',' ? '.' : ch));
  }
  final double? value = double.tryParse(out.toString());
  return value != null && value.isFinite ? value : null;
}

/// Asks for a number in a dialog; returns it when it lies in [min]..[max],
/// null when cancelled.
Future<double?> showNumberInputDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String suffix,
  required String errorText,
  required double min,
  required double max,
  double? initial,
}) {
  return showDialog<double>(
    context: context,
    builder: (BuildContext context) => _NumberInputDialog(
      title: title,
      hint: hint,
      suffix: suffix,
      errorText: errorText,
      min: min,
      max: max,
      initial: initial,
    ),
  );
}

class _NumberInputDialog extends StatefulWidget {
  const _NumberInputDialog({
    required this.title,
    required this.hint,
    required this.suffix,
    required this.errorText,
    required this.min,
    required this.max,
    this.initial,
  });

  final String title;
  final String hint;
  final String suffix;
  final String errorText;
  final double min;
  final double max;
  final double? initial;

  @override
  State<_NumberInputDialog> createState() => _NumberInputDialogState();
}

class _NumberInputDialogState extends State<_NumberInputDialog> {
  late final TextEditingController _text = TextEditingController(text: _initialText());
  bool _showError = false;

  String _initialText() {
    final double? v = widget.initial;
    if (v == null) return '';
    final String fixed = v.toStringAsFixed(2);
    return fixed.endsWith('.00') ? fixed.substring(0, fixed.length - 3) : fixed;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  double? get _value {
    final double? v = parseLocalizedNumber(_text.text);
    return v != null && v >= widget.min && v <= widget.max ? v : null;
  }

  void _submit() {
    final double? v = _value;
    if (v == null) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯.,]'))],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_showError) setState(() => _showError = false);
        },
        style: AppText.bodyLarge,
        decoration: InputDecoration(
          hintText: widget.hint,
          suffixText: widget.suffix,
          errorText: _showError ? widget.errorText : null,
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel)),
        TextButton(onPressed: _submit, child: Text(l10n.ok)),
      ],
    );
  }
}

/// A numbered step of the guided flow.
class VideoStepCard extends StatelessWidget {
  const VideoStepCard({
    super.key,
    required this.number,
    required this.title,
    required this.child,
    this.done = false,
    this.active = false,
    this.optional = false,
  });

  final int number;
  final String title;
  final Widget child;

  /// Completed: a volt check badge.
  final bool done;

  /// The step the user should act on now: highlighted outline.
  final bool active;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      borderColor: active ? AppColors.accent.withValues(alpha: 0.45) : AppColors.outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _StepBadge(number: number, done: done, active: active),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: AppText.bodyStrong.copyWith(fontSize: 16)),
                ),
              ),
              if (optional) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: AppRadii.pillRadius,
                  ),
                  child: Text(l10n.optional, style: AppText.caption),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _StepBadge extends StatelessWidget {
  const _StepBadge({required this.number, required this.done, required this.active});

  final int number;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Color ring = done || active ? AppColors.accent : AppColors.outline;
    return AnimatedContainer(
      duration: AppMotion.medium,
      curve: AppMotion.standard,
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? AppColors.accent : Colors.transparent,
        border: Border.all(color: ring, width: 1.5),
      ),
      child: done
          ? const Icon(Icons.check_rounded, size: 18, color: AppColors.onAccent)
          : Text(
              l10n.digits('$number'),
              // Body font: Bangla digits are not in the display font.
              style: AppText.bodyStrong.copyWith(
                fontSize: 13,
                height: 1,
                color: active ? AppColors.accent : AppColors.textMuted,
              ),
            ),
    );
  }
}

/// Distance preset chips plus a custom distance (edited in a dialog).
class DistancePresetPicker extends StatelessWidget {
  const DistancePresetPicker({
    super.key,
    required this.presets,
    required this.selected,
    required this.distanceM,
    required this.onSelect,
    required this.onCustom,
    required this.minM,
    required this.maxM,
    this.enabled = true,
  });

  final List<DistancePreset> presets;
  final DistancePreset selected;

  /// Effective distance of the selection (the custom value when custom).
  final double distanceM;
  final ValueChanged<String> onSelect;
  final ValueChanged<double> onCustom;
  final double minM;
  final double maxM;
  final bool enabled;

  Future<void> _editCustom(BuildContext context) async {
    final L10n l10n = L10n.of(context);
    final DistancePreset custom = presets.firstWhere((DistancePreset p) => p.isCustom, orElse: () => selected);
    final double? meters = await showNumberInputDialog(
      context,
      title: l10n.videoDistanceTitle,
      hint: l10n.videoDistanceHint,
      suffix: l10n.meters,
      errorText: l10n.videoDistanceError,
      min: minM,
      max: maxM,
      initial: selected.isCustom ? distanceM : custom.meters,
    );
    if (meters != null) onCustom(meters);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final DistancePreset p in presets)
              ChoiceChip(
                label: Text(
                  p.isCustom && !(selected.isCustom)
                      ? p.title(l10n)
                      : l10n.videoDistanceChip(
                          p.title(l10n),
                          formatDistance(p.isCustom ? distanceM : p.meters, l10n),
                        ),
                ),
                avatar: p.isCustom ? const Icon(Icons.edit_outlined, size: 16) : null,
                selected: p.id == selected.id,
                onSelected: enabled
                    ? (_) {
                        if (p.isCustom) {
                          unawaited(_editCustom(context));
                        } else {
                          onSelect(p.id);
                        }
                      }
                    : null,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(selected.description(l10n), style: AppText.caption),
      ],
    );
  }
}

/// A rounded notice: icon + text, tinted by [color].
class VideoNotice extends StatelessWidget {
  const VideoNotice({super.key, required this.icon, required this.text, this.color = AppColors.warning, this.child});

  final IconData icon;
  final String text;
  final Color color;

  /// Extra content under the text (e.g. tips, an action).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: AppRadii.chipRadius,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(text, style: AppText.body),
                ?child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
