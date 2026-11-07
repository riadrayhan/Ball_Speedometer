import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'app_card.dart';

/// A compact stat: small label, big display-font value, optional unit,
/// icon and footnote. Use inside a `Row`/`Wrap`/`GridView`.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.icon,
    this.accent,
    this.footnote,
    this.onTap,
    this.dense = false,
  });

  final String label;

  /// Already formatted (use Latin digits for the display font, e.g. `formatSpeedValue`).
  final String value;
  final String? unit;
  final IconData? icon;

  /// Colour of the icon and value (default text colour).
  final Color? accent;
  final String? footnote;
  final VoidCallback? onTap;

  /// Smaller paddings and value size.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final TextStyle valueStyle = (dense ? AppText.stat.copyWith(fontSize: 24) : AppText.stat)
        .copyWith(color: accent ?? AppColors.text);
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.all(dense ? 12 : AppSpacing.md),
      semanticLabel: '$label: $value${unit == null ? '' : ' $unit'}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Icon(icon, size: 16, color: accent ?? AppColors.textMuted),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            SizedBox(height: dense ? 4 : 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(text: value, style: valueStyle),
                    if (unit != null)
                      TextSpan(
                        text: ' $unit',
                        style: AppText.numberSmall.copyWith(fontSize: dense ? 13 : 14),
                      ),
                  ],
                ),
                maxLines: 1,
              ),
            ),
            if (footnote != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(footnote!, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
            ],
          ],
        ),
      ),
    );
  }
}
