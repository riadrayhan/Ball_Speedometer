import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../services/share_service.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sport_art.dart';
import '../../widgets/stat_tile.dart';
import 'history_strings.dart';
import 'history_tile.dart';
import 'history_trend_chart.dart';
import 'history_undo.dart';
import 'history_view_data.dart';

/// History tab: sport / player filters, Best / Average / Count of the filtered
/// results, a trend of the last 20 speeds and the results grouped by day.
/// Swipe a result left to delete it (with Undo); tap it for the detail page.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _exporting = false;

  void _open(Measurement m) => unawaited(AppRoutes.openMeasurement(context, m.id));

  void _delete(HistoryController history, Measurement m) {
    final L10n l10n = L10n.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool persist = MediaQuery.accessibleNavigationOf(context);
    // remove() updates the list synchronously, which a dismissed Dismissible needs.
    unawaited(history.remove(m.id));
    HistoryUndoSnackBar.show(messenger, history: history, l10n: l10n, message: l10n.historyDeleted, persist: persist);
  }

  Future<void> _showMore(HistoryController history, Measurement m) async {
    final L10n l10n = L10n.of(context);
    final _TileAction? action = await showModalBottomSheet<_TileAction>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.open_in_full),
                title: Text(l10n.historyOpenDetails),
                onTap: () => Navigator.of(context).pop(_TileAction.open),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.danger),
                title: Text(l10n.historyDeleteResult, style: const TextStyle(color: AppColors.danger)),
                onTap: () => Navigator.of(context).pop(_TileAction.delete),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _TileAction.open:
        _open(m);
      case _TileAction.delete:
        if (history.byId(m.id) != null) _delete(history, m);
    }
  }

  Future<void> _export(HistoryController history, SpeedUnit unit) async {
    final List<Measurement> items = history.filteredItems;
    if (items.isEmpty || _exporting) return;
    final L10n l10n = L10n.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    final bool ok = await ShareService.shareCsv(
      history.exportCsv(items: items, unit: unit),
      subject: l10n.historyExportSubject,
    );
    if (!mounted) return;
    setState(() => _exporting = false);
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(l10n.historyExportFailed)));
  }

  Future<void> _pickPlayer(HistoryController history) async {
    final L10n l10n = L10n.of(context);
    final Map<String?, int> counts = <String?, int>{};
    for (final Measurement m in history.items) {
      counts[m.playerName] = (counts[m.playerName] ?? 0) + 1;
    }
    final List<_PlayerOption> options = <_PlayerOption>[
      _PlayerOption(value: null, label: l10n.allPlayers, count: history.length),
      for (final String p in history.playersInHistory) _PlayerOption(value: p, label: p, count: counts[p] ?? 0),
      if ((counts[null] ?? 0) > 0)
        _PlayerOption(value: HistoryController.noPlayerFilter, label: l10n.noPlayer, count: counts[null]!),
    ];
    final String? current = history.playerFilter;
    if (current != null && !options.any((_PlayerOption o) => o.value == current)) {
      options.add(_PlayerOption(value: current, label: current, count: 0));
    }
    final _PlayerOption? picked = await showModalBottomSheet<_PlayerOption>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => _PlayerFilterSheet(options: options, current: current),
    );
    if (!mounted || picked == null) return;
    history.setPlayerFilter(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final HistoryController history = context.watch<HistoryController>();
    final SpeedUnit unit = context.select<SettingsController, SpeedUnit>((SettingsController s) => s.unit);
    final HeadlineSpeed headline = context.select<SettingsController, HeadlineSpeed>(
      (SettingsController s) => s.headlineSpeed,
    );

    if (history.isEmpty) {
      if (history.hasFilters) {
        // Filters are meaningless without results; start fresh next time.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && history.isEmpty) history.clearFilters();
        });
      }
      return Scaffold(
        appBar: AppBar(title: Text(l10n.history)),
        body: EmptyState(
          art: const _EmptyArt(),
          title: l10n.historyEmptyTitle,
          message: l10n.historyEmptyMessage,
          actionLabel: l10n.historyEmptyAction,
          actionIcon: Icons.speed,
          onAction: () => unawaited(AppRoutes.openLive(context, context.read<SettingsController>().settings.lastSport)),
        ),
      );
    }

    final HistoryViewData data = HistoryViewData.build(
      all: history.items,
      filtered: history.filteredItems,
      headline: headline,
    );
    final bool showPlayerFilter = history.playersInHistory.isNotEmpty || history.playerFilter != null;
    final double chipBarHeight = 60 + math.max(0, MediaQuery.textScalerOf(context).scale(13) - 13) * 1.4;

    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          SliverAppBar(
            pinned: true,
            title: Text(l10n.history),
            actions: <Widget>[
              if (showPlayerFilter) _PlayerFilterButton(history: history, onPressed: () => _pickPlayer(history)),
              IconButton(
                tooltip: l10n.historyExportCsv,
                onPressed: data.isEmpty || _exporting ? null : () => _export(history, unit),
                icon: _exporting
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.ios_share),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            bottom: _SportFilterBar(
              height: chipBarHeight,
              selected: history.sportFilter,
              onSelected: history.setSportFilter,
            ),
          ),
          if (data.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.filter_alt_off_outlined,
                accent: AppColors.accentCyan,
                title: l10n.historyNoMatchesTitle,
                message: l10n.historyNoMatchesMessage,
                actionLabel: l10n.historyClearFilters,
                actionIcon: Icons.clear_all,
                onAction: history.clearFilters,
              ),
            )
          else ...<Widget>[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, 0),
              sliver: SliverToBoxAdapter(
                child: _StatsRow(data: data, unit: unit, onOpen: _open),
              ),
            ),
            if (data.trend.length >= 2)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.md, AppSpacing.gutter, 0),
                sliver: SliverToBoxAdapter(
                  child: HistoryTrendCard(items: data.trend, headline: headline, unit: unit, onOpen: _open),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.only(
                top: AppSpacing.sm,
                bottom: AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.builder(
                itemCount: data.rows.length,
                findChildIndexCallback: (Key key) => switch (key) {
                  ValueKey<String>(:final String value) => data.rowIndexById[value],
                  ValueKey<DateTime>(:final DateTime value) => data.rowIndexByDay[value],
                  _ => null,
                },
                itemBuilder: (BuildContext context, int index) => switch (data.rows[index]) {
                  final HistoryDayRow row => HistoryDayHeader(
                    key: ValueKey<DateTime>(row.day),
                    row: row,
                    unit: unit,
                    first: index == 0,
                  ),
                  final HistoryItemRow row => Padding(
                    key: ValueKey<String>(row.measurement.id),
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.gutter,
                      0,
                      AppSpacing.gutter,
                      row.lastOfDay ? 0 : AppSpacing.sm,
                    ),
                    child: HistoryTile(
                      measurement: row.measurement,
                      headline: headline,
                      unit: unit,
                      personalBest: row.personalBest,
                      onOpen: () => _open(row.measurement),
                      onDelete: () => _delete(history, row.measurement),
                      onMore: () => unawaited(_showMore(history, row.measurement)),
                    ),
                  ),
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _TileAction { open, delete }

class _EmptyArt extends StatelessWidget {
  const _EmptyArt();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 148,
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[AppColors.accent.withValues(alpha: 0.16), AppColors.accent.withValues(alpha: 0)],
              ),
            ),
          ),
          const Positioned(left: 4, bottom: 10, child: SportBadge(sport: Sport.footballKick, size: 44)),
          const Positioned(right: 4, bottom: 10, child: SportBadge(sport: Sport.cricketThrow, size: 44)),
          const SportBadge(sport: Sport.cricketBowling, size: 64),
        ],
      ),
    );
  }
}

/// Best / Average / Count of the filtered results.
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.data, required this.unit, required this.onOpen});

  final HistoryViewData data;
  final SpeedUnit unit;
  final ValueChanged<Measurement> onOpen;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement? best = data.stats.best;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: _StatCell(
            label: l10n.best,
            value: formatSpeedValue(data.stats.bestKmh, unit),
            unit: unit.symbol,
            icon: Icons.emoji_events_outlined,
            accent: AppColors.accent,
            dense: true,
            onTap: best == null ? null : () => onOpen(best),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _StatCell(
            label: l10n.average,
            value: formatSpeedValue(data.stats.averageKmh, unit),
            unit: unit.symbol,
            icon: Icons.show_chart,
            dense: true,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _StatCell(label: l10n.count, value: l10n.number(data.stats.count), icon: Icons.tag, dense: true),
        ),
      ],
    );
  }
}

/// A [StatTile] that is always its own accessibility node.
class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.label,
    required this.value,
    this.unit,
    this.icon,
    this.accent,
    this.onTap,
    this.dense = false,
  });

  final String label;
  final String value;
  final String? unit;
  final IconData? icon;
  final Color? accent;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: StatTile(label: label, value: value, unit: unit, icon: icon, accent: accent, onTap: onTap, dense: dense),
  );
}

/// Horizontally scrolling sport chips under the app bar title.
class _SportFilterBar extends StatelessWidget implements PreferredSizeWidget {
  const _SportFilterBar({required this.height, required this.selected, required this.onSelected});

  final double height;
  final Sport? selected;
  final ValueChanged<Sport?> onSelected;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    Widget chip({required Sport? sport, required String label, required IconData icon, required Color tint}) {
      final bool isSelected = selected == sport;
      return Padding(
        padding: const EdgeInsets.only(right: AppSpacing.sm),
        child: ChoiceChip(
          selected: isSelected,
          onSelected: (bool _) => onSelected(sport),
          avatar: Icon(icon, size: 18, color: isSelected ? tint : AppColors.textMuted),
          label: Text(label),
          labelStyle: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.text : AppColors.textMuted,
          ),
          side: BorderSide(color: isSelected ? tint.withValues(alpha: 0.7) : AppColors.outline),
          selectedColor: tint.withValues(alpha: 0.16),
        ),
      );
    }

    return Semantics(
      container: true,
      label: l10n.historySportFilterSemantics,
      child: SizedBox(
        height: height,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter, vertical: AppSpacing.xs),
          children: <Widget>[
            Center(
              child: chip(sport: null, label: l10n.historyFilterAll, icon: Icons.apps, tint: AppColors.accent),
            ),
            for (final Sport sport in Sport.values)
              Center(
                child: chip(
                  sport: sport,
                  label: l10n.historySportFilterLabel(sport),
                  icon: sport.icon,
                  tint: sport.tint,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerFilterButton extends StatelessWidget {
  const _PlayerFilterButton({required this.history, required this.onPressed});

  final HistoryController history;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String? filter = history.playerFilter;
    final String label = switch (filter) {
      null => l10n.allPlayers,
      HistoryController.noPlayerFilter => l10n.noPlayer,
      _ => filter,
    };
    final bool active = filter != null;
    final double maxWidth = MediaQuery.sizeOf(context).width * 0.42;
    return Semantics(
      button: true,
      label: l10n.historyPlayerFilterSemantics(label),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            foregroundColor: active ? AppColors.accent : AppColors.text,
            backgroundColor: active ? AppColors.accent.withValues(alpha: 0.10) : null,
            side: BorderSide(color: active ? AppColors.accent.withValues(alpha: 0.6) : AppColors.outline),
            // The theme's body family, like the other chips (the bare style left it to the platform).
            textStyle: TextStyle(
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.person_outline, size: 18),
                const SizedBox(width: 6),
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const Icon(Icons.arrow_drop_down, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerOption {
  const _PlayerOption({required this.value, required this.label, required this.count});

  /// Filter value: null = all, [HistoryController.noPlayerFilter] = none.
  final String? value;
  final String label;
  final int count;
}

class _PlayerFilterSheet extends StatelessWidget {
  const _PlayerFilterSheet({required this.options, required this.current});

  final List<_PlayerOption> options;
  final String? current;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.7;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
              child: Semantics(header: true, child: Text(l10n.historyPlayerFilterTitle, style: AppText.title)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, AppSpacing.md),
                children: <Widget>[
                  for (final _PlayerOption o in options)
                    ListTile(
                      selected: o.value == current,
                      leading: Icon(
                        o.value == current ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: o.value == current ? AppColors.accent : AppColors.textMuted,
                      ),
                      title: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Text(l10n.number(o.count), style: AppText.numberSmall),
                      onTap: () => Navigator.of(context).pop(o),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
