import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The main call to action: a volt-gradient pill with optional icon and a
/// loading state (spinner, taps ignored). Disabled when [onPressed] is null.
/// For secondary actions use the themed `OutlinedButton` / `TextButton`.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  /// Fill the available width.
  final bool expand;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !loading;
    final Widget content = AnimatedSwitcher(
      duration: AppMotion.fast,
      child: loading
          ? const SizedBox(
              key: ValueKey<String>('loading'),
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.6, color: AppColors.onAccent),
            )
          : Row(
              key: const ValueKey<String>('label'),
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Icon(icon, size: 22, color: enabled ? AppColors.onAccent : AppColors.textFaint),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.button.copyWith(
                      fontSize: 16,
                      color: enabled ? AppColors.onAccent : AppColors.textFaint,
                    ),
                  ),
                ),
              ],
            ),
    );

    final Widget button = Semantics(
      button: true,
      enabled: enabled,
      label: loading ? label : null,
      child: AnimatedOpacity(
        duration: AppMotion.fast,
        opacity: onPressed == null ? 0.7 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: onPressed == null ? null : voltGradient,
            color: onPressed == null ? AppColors.surfaceHigh : null,
            borderRadius: AppRadii.pillRadius,
            boxShadow: enabled
                ? <BoxShadow>[
                    BoxShadow(color: AppColors.accent.withValues(alpha: 0.28), blurRadius: 24, spreadRadius: -8),
                  ]
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              customBorder: const StadiumBorder(),
              splashColor: AppColors.onAccent.withValues(alpha: 0.12),
              highlightColor: AppColors.onAccent.withValues(alpha: 0.06),
              child: SizedBox(
                height: height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  child: Center(widthFactor: 1, child: content),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
