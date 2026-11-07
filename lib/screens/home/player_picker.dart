import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../settings/player_dialogs.dart';
import '../settings/players_strings.dart';
import '../shell/shell_widgets.dart';
import 'home_strings.dart';

/// Asks for a new player's name and adds them. Returns whether a player was added.
Future<bool> promptAddPlayer(BuildContext context, {required bool makeCurrent}) async {
  final SettingsController settings = context.read<SettingsController>();
  final L10n l10n = L10n.of(context);
  final String? name = await showPlayerNameDialog(context, title: l10n.playersAdd, confirmLabel: l10n.add);
  if (name == null) return false;
  return settings.addPlayer(name, makeCurrent: makeCurrent);
}

/// Opens the player picker, or the add-player dialog when there are no players yet.
Future<void> openPlayerPicker(BuildContext context) async {
  final SettingsController settings = context.read<SettingsController>();
  if (settings.players.isEmpty) {
    await promptAddPlayer(context, makeCurrent: true);
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) => _PlayerPickerSheet(hostContext: context),
  );
}

/// The current player as a pill; tap to switch or add a player.
class PlayerChip extends StatelessWidget {
  const PlayerChip({super.key});

  static const Key chipKey = ValueKey<String>('home.playerChip');

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    final String? current = settings.currentPlayer;
    final bool noPlayers = settings.players.isEmpty;
    final String label = current ?? (noPlayers ? l10n.homeAddPlayer : l10n.noPlayer);
    final Color border = current == null ? AppColors.outline : PlayerAvatar.colorFor(current).withValues(alpha: 0.45);
    return Semantics(
      button: true,
      label: l10n.homePlayerChipSemantics(current),
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        shape: StadiumBorder(side: BorderSide(color: border)),
        child: InkWell(
          key: chipKey,
          customBorder: const StadiumBorder(),
          onTap: () => unawaited(openPlayerPicker(context)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (current == null)
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.surfaceHigh),
                      child: Icon(
                        noPlayers ? Icons.person_add_alt_1_rounded : Icons.person_outline_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    )
                  else
                    PlayerAvatar(name: current, size: 34),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(noPlayers ? Icons.add_rounded : Icons.expand_more_rounded, size: 20, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerPickerSheet extends StatelessWidget {
  const _PlayerPickerSheet({required this.hostContext});

  /// Context that outlives the sheet (to push the players screen after closing).
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    final HistoryController history = context.watch<HistoryController>();
    final SpeedUnit unit = settings.unit;
    final String? current = settings.currentPlayer;

    Future<void> choose(String? name) async {
      final NavigatorState navigator = Navigator.of(context);
      await settings.setCurrentPlayer(name);
      if (navigator.mounted) navigator.pop();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(header: true, child: Text(l10n.homeChoosePlayer, style: scriptSafe(AppText.title, l10n))),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.homeChoosePlayerHint, style: AppText.bodyMuted),
          const SizedBox(height: AppSpacing.sm),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                _PlayerOption(
                  name: null,
                  title: l10n.noPlayer,
                  subtitle: l10n.homeNoPlayerHint,
                  selected: current == null,
                  onTap: () => unawaited(choose(null)),
                ),
                for (final String player in settings.players)
                  _PlayerOption(
                    name: player,
                    title: player,
                    subtitle: _statsLine(history, player, settings, unit, l10n),
                    selected: current == player,
                    onTap: () => unawaited(choose(player)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    unawaited(AppRoutes.openPlayers(hostContext));
                  },
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(l10n.homeManagePlayers),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    final NavigatorState navigator = Navigator.of(context);
                    final bool added = await promptAddPlayer(context, makeCurrent: true);
                    if (added && navigator.mounted) navigator.pop();
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: Text(l10n.homeAddPlayer),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _statsLine(HistoryController history, String player, SettingsController settings, SpeedUnit unit, L10n l10n) {
    final HistoryStats stats = history.stats(player: player, headline: settings.headlineSpeed);
    final double? best = stats.bestKmh;
    return l10n.playersStats(stats.count, best == null ? null : formatSpeed(best, unit, l10n));
  }
}

class _PlayerOption extends StatelessWidget {
  const _PlayerOption({
    required this.name,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String? name;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String? player = name;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      selected: selected,
      onTap: onTap,
      leading: player == null
          ? Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceHigh,
                border: Border.all(color: AppColors.outline),
              ),
              child: const Icon(Icons.person_off_outlined, size: 20, color: AppColors.textMuted),
            )
          : PlayerAvatar(name: player),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: AnimatedSwitcher(
        duration: AppMotion.fast,
        child: Icon(
          selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          key: ValueKey<bool>(selected),
          color: selected ? AppColors.accent : AppColors.textFaint,
        ),
      ),
    );
  }
}
