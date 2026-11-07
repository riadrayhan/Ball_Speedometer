import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';

/// Overline section title with an optional trailing action ("See all").
/// English titles are upper-cased; Bangla is left as is.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.lg, AppSpacing.sm, AppSpacing.sm),
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Custom trailing widget (replaces the action button).
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Widget? action = trailing ??
        (actionLabel != null && onAction != null
            ? TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  minimumSize: const Size(40, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                child: Text(actionLabel!),
              )
            : null);
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                l10n.isBn ? title : title.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // Wide tracking pulls Bangla conjuncts and vowel signs apart.
                style: l10n.isBn ? AppText.overline.copyWith(letterSpacing: 0.2) : AppText.overline,
              ),
            ),
          ),
          // Callers may already pass a Flexible/Expanded; never nest two flex wrappers.
          if (action != null) action is Flexible ? action : Flexible(child: action),
        ],
      ),
    );
  }
}
