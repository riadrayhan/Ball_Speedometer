import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The standard surface card: `surface` fill, 1 px outline, radius 20,
/// optional tap ripple, gradient and soft glow (e.g. a sport tint).
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.card,
    this.onTap,
    this.onLongPress,
    this.color = AppColors.surface,
    this.gradient,
    this.borderColor = AppColors.outline,
    this.glowColor,
    this.borderRadius = AppRadii.cardRadius,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color color;

  /// Painted over [color] (keep it translucent to retain the surface look).
  final Gradient? gradient;
  final Color borderColor;

  /// Soft outer glow; null for none.
  final Color? glowColor;
  final BorderRadius borderRadius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final Color? glow = glowColor;
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null || onLongPress != null) {
      content = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: borderRadius,
        child: content,
      );
    }
    final Widget card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: glow == null
            ? null
            : <BoxShadow>[BoxShadow(color: glow.withValues(alpha: 0.22), blurRadius: 28, spreadRadius: -6)],
      ),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(borderRadius: borderRadius, side: BorderSide(color: borderColor)),
        clipBehavior: Clip.antiAlias,
        child: gradient == null
            ? content
            : DecoratedBox(decoration: BoxDecoration(gradient: gradient), child: content),
      ),
    );
    if (semanticLabel == null) return card;
    return Semantics(label: semanticLabel, button: onTap != null, child: card);
  }
}
