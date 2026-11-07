import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/empty_state.dart';
import '../shell/shell_widgets.dart';
import 'player_dialogs.dart';
import 'players_strings.dart';

enum _PlayerAction { makeCurrent, rename, delete }

/// Manage players: add, rename, remove, reorder and pick the current one.
class PlayersScreen extends StatelessWidget {
  const PlayersScreen({super.key});

  static const Key addKey = ValueKey<String>('players.add');
  static const Key noneKey = ValueKey<String>('players.none');

  /// Key of the row of [name].
  static Key rowKey(String name) => ValueKey<String>('players.row.$name');

  /// Key of the options menu of [name].
  static Key menuKey(String name) => ValueKey<String>('players.menu.$name');

  Future<void> _add(BuildContext context) async {
    final SettingsController settings = context.read<SettingsController>();
    final L10n l10n = L10n.of(context);
    final String? name = await showPlayerNameDialog(context, title: l10n.playersAdd, confirmLabel: l10n.add);
    if (name == null) return;
    await settings.addPlayer(name, makeCurrent: settings.currentPlayer == null);
  }

  Future<void> _rename(BuildContext context, String name) async {
    final SettingsController settings = context.read<SettingsController>();
    final HistoryController history = context.read<HistoryController>();
    final L10n l10n = L10n.of(context);
    final String? next = await showPlayerNameDialog(
      context,
      title: l10n.playersRenameTitle,
      confirmLabel: l10n.save,
      initial: name,
    );
    if (next == null || next == name) return;
    if (!await settings.renamePlayer(name, next)) return;
    await history.renamePlayer(name, next);
    if (context.mounted) showAppSnack(context, l10n.playersRenamed(next));
  }

  Future<void> _delete(BuildContext context, String name) async {
    final SettingsController settings = context.read<SettingsController>();
    final HistoryController history = context.read<HistoryController>();
    final L10n l10n = L10n.of(context);
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.playersDeleteTitle(name),
      message: l10n.playersDeleteMessage(history.query(player: name).length),
      confirmLabel: l10n.remove,
      destructive: true,
    );
    if (!confirmed) return;
    final int index = settings.players.indexOf(name);
    final bool wasCurrent = settings.currentPlayer == name;
    await settings.removePlayer(name);
    if (!context.mounted) return;
    showAppSnack(
      context,
      l10n.playersRemoved(name),
      actionLabel: l10n.undo,
      onAction: () => unawaited(_restore(settings, name, index, wasCurrent)),
    );
  }

  /// Puts a removed player back where they were.
  static Future<void> _restore(SettingsController settings, String name, int index, bool wasCurrent) async {
    if (!await settings.addPlayer(name, makeCurrent: wasCurrent)) return;
    if (index >= 0) await settings.reorderPlayer(settings.players.length - 1, index);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    final HistoryController history = context.watch<HistoryController>();
    final List<String> players = settings.players;
    final String? current = settings.currentPlayer;
    final SpeedUnit unit = settings.unit;

    String statsOf(String name) {
      final HistoryStats stats = history.stats(player: name, headline: settings.headlineSpeed);
      final double? best = stats.bestKmh;
      return l10n.playersStats(stats.count, best == null ? null : formatSpeed(best, unit, l10n));
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.players)),
      floatingActionButton: players.isEmpty
          ? null
          : FloatingActionButton.extended(
              key: addKey,
              onPressed: () => unawaited(_add(context)),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(l10n.playersAdd),
            ),
      body: players.isEmpty
          ? EmptyState(
              icon: Icons.groups_outlined,
              accent: AppColors.accentCyan,
              title: l10n.playersEmptyTitle,
              message: l10n.playersEmptyMessage,
              actionLabel: l10n.playersAdd,
              actionIcon: Icons.person_add_alt_1_rounded,
              onAction: () => unawaited(_add(context)),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, 104),
              buildDefaultDragHandles: false,
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(l10n.playersIntro, style: AppText.bodyMuted),
                  const SizedBox(height: AppSpacing.md),
                  _NoPlayerRow(
                    selected: current == null,
                    onTap: () => unawaited(settings.setCurrentPlayer(null)),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
              itemCount: players.length,
              onReorder: (int from, int to) => unawaited(settings.reorderPlayer(from, to)),
              proxyDecorator: (Widget child, int index, Animation<double> animation) => AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (BuildContext context, Widget? child) => Transform.scale(
                  scale: 1 + 0.03 * Curves.easeOut.transform(animation.value),
                  child: Material(type: MaterialType.transparency, child: child),
                ),
              ),
              itemBuilder: (BuildContext context, int index) {
                final String name = players[index];
                return Padding(
                  key: rowKey(name),
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _PlayerRow(
                    index: index,
                    name: name,
                    current: name == current,
                    stats: statsOf(name),
                    onTap: () => unawaited(settings.setCurrentPlayer(name)),
                    onAction: (_PlayerAction action) {
                      switch (action) {
                        case _PlayerAction.makeCurrent:
                          unawaited(settings.setCurrentPlayer(name));
                        case _PlayerAction.rename:
                          unawaited(_rename(context, name));
                        case _PlayerAction.delete:
                          unawaited(_delete(context, name));
                      }
                    },
                  ),
                );
              },
            ),
    );
  }
}

class _NoPlayerRow extends StatelessWidget {
  const _NoPlayerRow({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      key: PlayersScreen.noneKey,
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 10, 12, 10),
      color: selected ? Color.alphaBlend(AppColors.accent.withValues(alpha: 0.06), AppColors.surface) : AppColors.surface,
      borderColor: selected ? AppColors.accent.withValues(alpha: 0.5) : AppColors.outline,
      onTap: onTap,
      semanticLabel: l10n.playersRowSemantics(l10n.noPlayer, selected, l10n.playersNoneHint),
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceHigh,
                border: Border.all(color: AppColors.outline),
              ),
              child: const Icon(Icons.person_off_outlined, size: 20, color: AppColors.textMuted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(l10n.noPlayer, style: AppText.bodyLarge.copyWith(fontWeight: FontWeight.w600)),
                  Text(l10n.playersNoneHint, style: AppText.caption),
                ],
              ),
            ),
            if (selected) PillBadge(label: l10n.playersCurrent, icon: Icons.check_rounded),
          ],
        ),
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.index,
    required this.name,
    required this.current,
    required this.stats,
    required this.onTap,
    required this.onAction,
  });

  final int index;
  final String name;
  final bool current;
  final String stats;
  final VoidCallback onTap;
  final ValueChanged<_PlayerAction> onAction;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(0, 6, 4, 6),
      color: current ? Color.alphaBlend(AppColors.accent.withValues(alpha: 0.06), AppColors.surface) : AppColors.surface,
      borderColor: current ? AppColors.accent.withValues(alpha: 0.5) : AppColors.outline,
      onTap: onTap,
      semanticLabel: l10n.playersRowSemantics(name, current, stats),
      child: Row(
        children: <Widget>[
          ReorderableDragStartListener(
            index: index,
            child: Tooltip(
              message: l10n.playersReorder,
              child: const SizedBox(
                width: 48,
                height: 52,
                child: Icon(Icons.drag_indicator_rounded, color: AppColors.textFaint),
              ),
            ),
          ),
          PlayerAvatar(name: name),
          const SizedBox(width: 12),
          Expanded(
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyLarge.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (current) ...<Widget>[
                        const SizedBox(width: AppSpacing.sm),
                        PillBadge(label: l10n.playersCurrent, icon: Icons.check_rounded),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(stats, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
                ],
              ),
            ),
          ),
          PopupMenuButton<_PlayerAction>(
            key: PlayersScreen.menuKey(name),
            tooltip: l10n.playersMoreFor(name),
            icon: const Icon(Icons.more_vert_rounded, color: AppColors.textMuted),
            onSelected: onAction,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<_PlayerAction>>[
              if (!current)
                PopupMenuItem<_PlayerAction>(
                  value: _PlayerAction.makeCurrent,
                  child: _MenuRow(icon: Icons.check_circle_outline_rounded, label: l10n.playersMakeCurrent),
                ),
              PopupMenuItem<_PlayerAction>(
                value: _PlayerAction.rename,
                child: _MenuRow(icon: Icons.edit_outlined, label: l10n.rename),
              ),
              PopupMenuItem<_PlayerAction>(
                value: _PlayerAction.delete,
                child: _MenuRow(icon: Icons.delete_outline_rounded, label: l10n.remove, color: AppColors.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color = AppColors.text});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Flexible(child: Text(label, style: TextStyle(color: color))),
      ],
    );
  }
}
