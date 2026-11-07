import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../widgets/app_card.dart';
import '../shell/shell_widgets.dart';

/// Intro block at the top of an information page.
class GuideHero extends StatelessWidget {
  const GuideHero({super.key, required this.icon, required this.title, required this.lead, this.color = AppColors.accent});

  final IconData icon;
  final String title;
  final String lead;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TintIcon(icon: icon, color: color, size: 52),
          const SizedBox(height: AppSpacing.md),
          Semantics(header: true, child: Text(title, style: scriptSafe(AppText.headline, l10n))),
          const SizedBox(height: AppSpacing.sm),
          Text(lead, style: AppText.bodyLarge.copyWith(color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

/// A card with an icon, a heading and text, plus optional extra content.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.color = AppColors.accent,
    this.trailing,
    this.children = const <Widget>[],
  });

  final IconData icon;
  final String title;
  final String body;
  final Color color;

  /// Small widget to the right of the title (e.g. an impact badge).
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TintIcon(icon: icon, color: color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: Text(title, style: AppText.bodyStrong.copyWith(fontSize: 15))),
                    if (trailing != null) ...<Widget>[const SizedBox(width: AppSpacing.sm), trailing!],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(body, style: AppText.bodyMuted),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One numbered step.
@immutable
class GuideStep {
  const GuideStep(this.title, [this.body]);

  final String title;
  final String? body;
}

/// Numbered steps joined by a thin line.
class NumberedSteps extends StatelessWidget {
  const NumberedSteps({super.key, required this.steps, this.color = AppColors.accent});

  final List<GuideStep> steps;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  width: 30,
                  child: Column(
                    children: <Widget>[
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.withValues(alpha: 0.14),
                          border: Border.all(color: color.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          l10n.digits('${i + 1}'),
                          style: AppText.numberSmall.copyWith(color: color, fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 1.5,
                            margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                            color: color.withValues(alpha: 0.25),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 4, bottom: i < steps.length - 1 ? AppSpacing.md : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(steps[i].title, style: AppText.bodyStrong.copyWith(fontSize: 15)),
                        if (steps[i].body != null) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(steps[i].body!, style: AppText.bodyMuted),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A bullet line with a small icon.
class BulletLine extends StatelessWidget {
  const BulletLine({super.key, required this.text, this.icon = Icons.check_rounded, this.color = AppColors.accent});

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ExcludeSemantics(child: Icon(icon, size: 16, color: color)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppText.body)),
        ],
      ),
    );
  }
}

/// A compact table on a card: a header row and text rows. [highlight] tints one row.
class InfoTable extends StatelessWidget {
  const InfoTable({super.key, required this.columns, required this.rows, this.highlight, this.flex});

  final List<String> columns;
  final List<List<String>> rows;
  final int? highlight;

  /// Relative column widths (default: first column 1.4, others 1).
  final List<double>? flex;

  @override
  Widget build(BuildContext context) {
    final List<double> widths =
        flex ?? <double>[for (int i = 0; i < columns.length; i++) i == 0 ? 1.4 : 1.0];
    return AppCard(
      padding: EdgeInsets.zero,
      child: Table(
        columnWidths: <int, TableColumnWidth>{
          for (int i = 0; i < columns.length; i++) i: FlexColumnWidth(widths[i]),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          TableRow(
            decoration: const BoxDecoration(
              color: AppColors.surfaceHigh,
              border: Border(bottom: BorderSide(color: AppColors.outline)),
            ),
            children: <Widget>[
              for (final String c in columns)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Text(c, style: AppText.caption.copyWith(fontWeight: FontWeight.w700, color: AppColors.textMuted)),
                ),
            ],
          ),
          for (int r = 0; r < rows.length; r++)
            TableRow(
              decoration: BoxDecoration(
                color: r == highlight ? AppColors.accent.withValues(alpha: 0.07) : null,
                border: r == rows.length - 1 ? null : const Border(bottom: BorderSide(color: AppColors.outline)),
              ),
              children: <Widget>[
                for (int c = 0; c < rows[r].length; c++)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                    child: Text(
                      rows[r][c],
                      style: c == 0
                          ? AppText.bodyStrong.copyWith(fontSize: 13)
                          : AppText.numberSmall.copyWith(
                              fontSize: 15,
                              color: r == highlight ? AppColors.accent : AppColors.text,
                            ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
