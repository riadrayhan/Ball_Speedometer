import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/app_card.dart';
import '../../widgets/section_header.dart';
import '../shell/shell_widgets.dart';

const ShapeBorder _rowShape = RoundedRectangleBorder();
const TextStyle _rowTitle = TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w500, color: AppColors.text);
const TextStyle _rowHint = TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted);

/// A titled group of settings rows on one card, separated by inset dividers.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionHeader(title: title, padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, AppSpacing.xs, 10)),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (int i = 0; i < children.length; i++) ...<Widget>[
                if (i > 0) const Divider(height: 1, indent: 68, endIndent: AppSpacing.md),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// An on/off setting; the whole row toggles. Null [onChanged] disables it.
class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.color = AppColors.accent,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onChanged != null;
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      shape: _rowShape,
      contentPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 6, 12, 6),
      secondary: Opacity(opacity: enabled ? 1 : 0.5, child: TintIcon(icon: icon, color: color, size: 36)),
      title: Text(title, style: _rowTitle.copyWith(color: enabled ? AppColors.text : AppColors.textMuted)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: _rowHint),
    );
  }
}

/// A row that opens something (or just shows [value]). Null [onTap] with
/// [enabled] false greys it out.
class SettingsLinkTile extends StatelessWidget {
  const SettingsLinkTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.enabled = true,
    this.color = AppColors.accent,
    this.destructive = false,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Short trailing value (e.g. the version).
  final String? value;
  final VoidCallback? onTap;
  final bool enabled;
  final Color color;

  /// Shows the title in the danger colour.
  final bool destructive;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final String? trailingValue = value;
    final Color titleColor = !enabled
        ? AppColors.textFaint
        : destructive
            ? AppColors.danger
            : AppColors.text;
    return ListTile(
      enabled: enabled,
      onTap: onTap,
      shape: _rowShape,
      contentPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 4, 12, 4),
      leading: Opacity(opacity: enabled ? 1 : 0.45, child: TintIcon(icon: icon, color: color, size: 36)),
      title: Text(title, style: _rowTitle.copyWith(color: titleColor)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: _rowHint),
      trailing: trailingValue == null && !(showChevron && onTap != null)
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (trailingValue != null)
                  Text(trailingValue, style: AppText.numberSmall.copyWith(fontSize: 15, color: AppColors.textMuted)),
                if (showChevron && onTap != null)
                  Icon(Icons.chevron_right_rounded, color: enabled ? AppColors.textMuted : AppColors.textFaint),
              ],
            ),
    );
  }
}

/// One choice of a [SettingsChoiceTile].
@immutable
class SettingsOption<T> {
  const SettingsOption(this.value, this.label, {this.tooltip});

  final T value;
  final String label;
  final String? tooltip;
}

/// A setting with a few exclusive choices shown as a full-width segmented
/// control, with a short explanation of the selected choice underneath.
class SettingsChoiceTile<T> extends StatelessWidget {
  const SettingsChoiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.options,
    required this.value,
    required this.onChanged,
    this.hint,
    this.color = AppColors.accent,
  });

  final IconData icon;
  final String title;
  final List<SettingsOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// Explanation of the current [value].
  final String? hint;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final String? text = hint;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 14, AppSpacing.md, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              TintIcon(icon: icon, color: color, size: 36),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Semantics(header: true, child: Text(title, style: _rowTitle))),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<T>(
            segments: <ButtonSegment<T>>[
              for (final SettingsOption<T> o in options)
                ButtonSegment<T>(
                  value: o.value,
                  tooltip: o.tooltip,
                  label: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ],
            selected: <T>{value},
            onSelectionChanged: (Set<T> selection) {
              if (selection.isNotEmpty && selection.first != value) onChanged(selection.first);
            },
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
          ),
          if (text != null) ...<Widget>[
            const SizedBox(height: 10),
            FadeSwitcher(child: Text(text, key: ValueKey<String>(text), style: _rowHint)),
          ],
        ],
      ),
    );
  }
}

/// A 0..1 slider setting with end labels, a live value label and a hint.
class SettingsSliderTile extends StatelessWidget {
  const SettingsSliderTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.valueLabel,
    required this.minLabel,
    required this.maxLabel,
    required this.onChanged,
    required this.onChangeEnd,
    this.hint,
    this.color = AppColors.accent,
    this.divisions = 10,
  });

  final IconData icon;
  final String title;
  final double value;
  final String valueLabel;
  final String minLabel;
  final String maxLabel;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final String? hint;
  final Color color;
  final int divisions;

  @override
  Widget build(BuildContext context) {
    final String? text = hint;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 14, AppSpacing.md, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              TintIcon(icon: icon, color: color, size: 36),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(title, style: _rowTitle)),
              const SizedBox(width: AppSpacing.sm),
              PillBadge(label: valueLabel, color: color, filled: false),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Slider(
            value: value.clamp(0.0, 1.0),
            divisions: divisions,
            label: valueLabel,
            semanticFormatterCallback: (double v) => valueLabel,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(minLabel, style: AppText.caption)),
                Expanded(child: Text(maxLabel, textAlign: TextAlign.end, style: AppText.caption)),
              ],
            ),
          ),
          if (text != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(text, style: _rowHint),
          ],
        ],
      ),
    );
  }
}

/// Cross-fades between children of different keys, aligned to the top left
/// (the default switcher centres, which jumps for multi-line text).
class FadeSwitcher extends StatelessWidget {
  const FadeSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: AppMotion.medium,
      curve: AppMotion.standard,
      alignment: Alignment.topLeft,
      child: AnimatedSwitcher(
        duration: AppMotion.medium,
        layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
          alignment: Alignment.topLeft,
          children: <Widget>[...previous, ?current],
        ),
        child: child,
      ),
    );
  }
}
