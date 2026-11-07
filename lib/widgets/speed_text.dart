import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/units.dart';

/// A speed in the display font with Latin, tabular digits and a smaller unit
/// suffix on the same baseline: **132** km/h. Null shows `--`.
class SpeedText extends StatelessWidget {
  const SpeedText(
    this.kmh, {
    super.key,
    this.unit = SpeedUnit.kmh,
    this.style = AppText.stat,
    this.unitStyle,
    this.decimals,
    this.showUnit = true,
    this.color,
    this.textAlign,
  });

  final double? kmh;
  final SpeedUnit unit;
  final TextStyle style;

  /// Defaults to [style] at 45 % size in `textMuted`.
  final TextStyle? unitStyle;
  final int? decimals;
  final bool showUnit;

  /// Overrides the number colour.
  final Color? color;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final TextStyle numberStyle = color == null ? style : style.copyWith(color: color);
    final double size = style.fontSize ?? 28;
    final TextStyle suffixStyle = unitStyle ??
        AppText.numberSmall.copyWith(fontSize: (size * 0.45).clamp(11, 40).toDouble(), color: AppColors.textMuted);
    final String value = formatSpeedValue(kmh, unit, decimals: decimals);
    return Semantics(
      label: '$value ${unit.symbol}',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: value, style: numberStyle),
            if (showUnit) TextSpan(text: ' ${unit.symbol}', style: suffixStyle),
          ],
        ),
        textAlign: textAlign,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
      ),
    );
  }
}
