import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../models/measurement.dart';

/// Confidence pill: coloured dot + level (High / Medium / Low), optionally
/// followed by the ± error margin.
class ConfidenceBadge extends StatelessWidget {
  const ConfidenceBadge({
    super.key,
    required this.confidence,
    this.errorMarginKmh,
    this.unit = SpeedUnit.kmh,
    this.compact = false,
  });

  /// 0..1.
  final double confidence;
  final double? errorMarginKmh;
  final SpeedUnit unit;

  /// Dot + level only, smaller.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final ConfidenceLevel level = ConfidenceLevel.fromConfidence(confidence);
    final Color color = level.color;
    final double? margin = errorMarginKmh;
    final String text = margin != null && !compact
        ? '${level.label(l10n)} · ${formatSpeedMargin(margin, unit, l10n)}'
        : level.label(l10n);
    return Semantics(
      label: '${l10n.confidence}: $text',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: AppRadii.pillRadius,
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: compact ? 6 : 7,
              height: compact ? 6 : 7,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: <BoxShadow>[BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6)],
              ),
            ),
            SizedBox(width: compact ? 5 : 7),
            // Shrinks with an ellipsis instead of overflowing (long Bangla labels, large text).
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
