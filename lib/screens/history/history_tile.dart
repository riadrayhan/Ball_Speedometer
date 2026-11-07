import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../widgets/app_card.dart';
import '../../widgets/speed_text.dart';
import '../../widgets/sport_art.dart';
import 'history_strings.dart';
import 'history_view_data.dart';

/// Icon for where a result came from.
IconData historySourceIcon(MeasurementSource source) => switch (source) {
  MeasurementSource.live => Icons.videocam_outlined,
  MeasurementSource.video => Icons.slow_motion_video,
  MeasurementSource.manual => Icons.edit_note,
};

/// Header above one day's results: `Today` + `3 results · best 138 km/h`.
class HistoryDayHeader extends StatelessWidget {
  const HistoryDayHeader({super.key, required this.row, required this.unit, this.first = false});

  final HistoryDayRow row;
  final SpeedUnit unit;

  /// The first header of the list (less space above it).
  final bool first;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String day = formatRelativeDay(row.day, l10n);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.gutter + AppSpacing.xs,
        first ? AppSpacing.sm : AppSpacing.lg,
        AppSpacing.gutter,
        AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                l10n.isBn ? day : day.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.overline.copyWith(color: AppColors.text),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              l10n.historyDaySummary(row.count, formatSpeed(row.bestKmh, unit, l10n)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppText.caption,
            ),
          ),
        ],
      ),
    );
  }
}

/// One result in the history list. Swipe left (or use the accessibility
/// "Delete" action) to delete; tap to open; long-press for more actions.
class HistoryTile extends StatelessWidget {
  const HistoryTile({
    super.key,
    required this.measurement,
    required this.headline,
    required this.unit,
    required this.personalBest,
    required this.onOpen,
    required this.onDelete,
    required this.onMore,
  });

  final Measurement measurement;
  final HeadlineSpeed headline;
  final SpeedUnit unit;
  final bool personalBest;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback onMore;

  /// Key of the [Dismissible] wrapping the tile of [measurementId].
  static Key dismissKey(String measurementId) => ValueKey<String>('history-$measurementId');

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement m = measurement;
    final double speed = m.headlineKmh(headline);
    final bool manual = m.source == MeasurementSource.manual;
    final ConfidenceLevel level = m.confidenceLevel;
    final String time = formatTime(m.timestamp, l10n, use24h: MediaQuery.alwaysUse24HourFormatOf(context));
    final String? margin = !manual && m.errorMarginKmh > 0 ? formatSpeedMargin(m.errorMarginKmh, unit, l10n) : null;
    final String detailLine = <String>[time, ?m.playerName].join(' · ');
    final String semantics = <String>[
      m.sport.title(l10n),
      formatSpeed(speed, unit, l10n),
      ?margin,
      if (manual) l10n.manual else l10n.historyConfidenceShort(level.label(l10n)),
      ?m.playerName,
      m.source.label(l10n),
      time,
      if (personalBest) l10n.personalBest,
    ].join(', ');

    final Widget card = AppCard(
      onTap: onOpen,
      onLongPress: onMore,
      semanticLabel: semantics,
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            SportBadge(sport: m.sport, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          m.sport.title(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong,
                        ),
                      ),
                      if (personalBest) ...<Widget>[
                        const SizedBox(width: 6),
                        _PersonalBestTag(label: l10n.historyPersonalBestTag),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: <Widget>[
                      Icon(historySourceIcon(m.source), size: 14, color: AppColors.textMuted),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(detailLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: SpeedText(speed, unit: unit, style: AppText.headline.copyWith(fontSize: 30, height: 1.0)),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (!manual) ...<Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: level.color,
                            shape: BoxShape.circle,
                            boxShadow: <BoxShadow>[
                              BoxShadow(color: level.color.withValues(alpha: 0.55), blurRadius: 6),
                            ],
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          margin ?? (manual ? l10n.manual : level.label(l10n)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption.copyWith(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Dismissible(
      key: dismissKey(m.id),
      direction: DismissDirection.endToStart,
      background: _DeleteBackground(label: l10n.delete),
      onDismissed: (DismissDirection _) => onDelete(),
      child: Semantics(
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          CustomSemanticsAction(label: l10n.delete): onDelete,
        },
        child: card,
      ),
    );
  }
}

class _PersonalBestTag extends StatelessWidget {
  const _PersonalBestTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.14),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.emoji_events, size: 11, color: AppColors.accent),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(fontSize: 10, height: 1.2, fontWeight: FontWeight.w800, color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadii.cardRadius,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[AppColors.danger.withValues(alpha: 0.04), AppColors.danger.withValues(alpha: 0.32)],
        ),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.5)),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: AppSpacing.lg),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(color: AppColors.danger),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(Icons.delete_outline, color: AppColors.danger),
            ],
          ),
        ),
      ),
    );
  }
}
