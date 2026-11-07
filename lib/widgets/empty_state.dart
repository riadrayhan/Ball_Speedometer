import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'primary_button.dart';

/// Centered empty / error state: art or icon, title, message, optional CTA.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon = Icons.speed,
    this.art,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.accent = AppColors.accent,
  });

  final IconData icon;

  /// Replaces the icon bubble (e.g. a `SportArt`).
  final Widget? art;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              art ??
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.10),
                      border: Border.all(color: accent.withValues(alpha: 0.30)),
                    ),
                    child: Icon(icon, size: 38, color: accent),
                  ),
              const SizedBox(height: AppSpacing.lg),
              Text(title, textAlign: TextAlign.center, style: AppText.title),
              if (message != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(message!, textAlign: TextAlign.center, style: AppText.bodyMuted),
              ],
              if (actionLabel != null && onAction != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(label: actionLabel!, icon: actionIcon, onPressed: onAction, expand: false),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
