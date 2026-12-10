import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/camera_info.dart';
import '../../models/measurement.dart';
import '../../services/settings_store.dart';
import '../../state/history_controller.dart';
import '../../state/live_session_controller.dart';
import '../../state/settings_controller.dart';
import '../../widgets/confidence_badge.dart';
import 'live_hud.dart';
import 'live_strings.dart';

/// The choice made in [showLivePlayerPicker]; [name] null means "no player".
@immutable
class PlayerPick {
  const PlayerPick(this.name);

  final String? name;
}

BoxConstraints _sheetConstraints(BuildContext context) =>
    BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92, maxWidth: 640);

/// Lets the user pick (or add) a player. Returns null when dismissed.
Future<PlayerPick?> showLivePlayerPicker(BuildContext context, {required String? selected, required String title}) {
  return showModalBottomSheet<PlayerPick>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: _sheetConstraints(context),
    builder: (BuildContext context) => _PlayerPickerSheet(selected: selected, title: title),
  );
}

class _PlayerPickerSheet extends StatefulWidget {
  const _PlayerPickerSheet({required this.selected, required this.title});

  final String? selected;
  final String title;

  @override
  State<_PlayerPickerSheet> createState() => _PlayerPickerSheetState();
}

class _PlayerPickerSheetState extends State<_PlayerPickerSheet> {
  final TextEditingController _name = TextEditingController();
  String? _error;
  bool _adding = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.read<SettingsController>();
    final String? name = SettingsController.normalizePlayerName(_name.text);
    if (name == null) return;
    if (settings.hasPlayer(name)) {
      setState(() => _error = l10n.livePlayerExists);
      return;
    }
    setState(() => _adding = true);
    final bool added = await settings.addPlayer(name);
    if (!mounted) return;
    if (!added) {
      setState(() {
        _adding = false;
        _error = l10n.livePlayerExists;
      });
      return;
    }
    Navigator.of(context).pop(PlayerPick(name));
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final List<String> players = context.select<SettingsController, List<String>>((SettingsController s) => s.players);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
            child: Text(widget.title, style: AppText.title),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              children: <Widget>[
                _PlayerTile(
                  label: l10n.noPlayer,
                  icon: Icons.person_off_outlined,
                  selected: widget.selected == null,
                  onTap: () => Navigator.of(context).pop(const PlayerPick(null)),
                ),
                for (final String p in players)
                  _PlayerTile(
                    label: p,
                    icon: Icons.person_rounded,
                    selected: widget.selected == p,
                    onTap: () => Navigator.of(context).pop(PlayerPick(p)),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _name,
                    maxLength: SettingsController.maxPlayerNameLength,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => unawaited(_add()),
                    decoration: InputDecoration(
                      hintText: l10n.livePlayerNameHint,
                      errorText: _error,
                      counterText: '',
                      prefixIcon: const Icon(Icons.person_add_alt_1_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _name,
                  builder: (BuildContext context, TextEditingValue value, Widget? _) => FilledButton(
                    onPressed: _adding || SettingsController.normalizePlayerName(value.text) == null
                        ? null
                        : () => unawaited(_add()),
                    style: FilledButton.styleFrom(minimumSize: const Size(64, 52)),
                    child: Text(l10n.add),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      selected: selected,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.chipRadius),
      leading: Icon(icon, color: selected ? AppColors.accent : AppColors.textMuted),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: selected ? const Icon(Icons.check_rounded, color: AppColors.accent) : null,
    );
  }
}

/// Camera options while measuring: frame rate, resolution, light,
/// motion-freeze shutter, sensitivity, track overlay and re-metering.
Future<void> showLiveCameraOptions(BuildContext context, {required LiveSessionController controller}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: _sheetConstraints(context),
    builder: (BuildContext context) => _CameraOptionsSheet(controller: controller),
  );
}

class _CameraOptionsSheet extends StatelessWidget {
  const _CameraOptionsSheet({required this.controller});

  final LiveSessionController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    final AppSettings s = settings.settings;
    final bool outdoor = s.lighting == CameraConfig.lightingOutdoor;
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? _) {
        final CameraStartResult? info = controller.cameraInfo;
        final int maxFps = _maxFps(info);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(l10n.liveCameraOptions, style: AppText.title),
              if (info != null) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${l10n.liveActualCamera}: ${formatFps((controller.runningFps ?? info.fps).toDouble(), l10n)} · '
                  '${l10n.digits(info.resolution.replaceAll('x', '×'))} · '
                  '${info.manualExposureSupported ? l10n.liveManualExposure : l10n.liveAutoExposure}',
                  style: AppText.bodyMuted,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _OptionLabel(l10n.frameRate),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: <ButtonSegment<int>>[
                  for (final int fps in CameraConfig.fpsOptions)
                    ButtonSegment<int>(
                      value: fps,
                      enabled: fps == 0 || maxFps == 0 || fps <= maxFps,
                      label: Text(fps == 0 ? l10n.auto : l10n.digits('$fps')),
                    ),
                ],
                selected: <int>{s.targetFps},
                onSelectionChanged: (Set<int> v) => unawaited(settings.setTargetFps(v.first)),
              ),
              const SizedBox(height: AppSpacing.md),
              _OptionLabel(l10n.liveResolution),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: CameraConfig.resolution720p, label: Text('720p')),
                  ButtonSegment<String>(value: CameraConfig.resolution1080p, label: Text('1080p')),
                ],
                selected: <String>{s.resolution},
                onSelectionChanged: (Set<String> v) => unawaited(settings.setResolution(v.first)),
              ),
              const SizedBox(height: AppSpacing.md),
              _OptionLabel(l10n.liveLighting),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: CameraConfig.lightingOutdoor,
                    icon: const Icon(Icons.wb_sunny_outlined),
                    label: Text(l10n.liveOutdoor),
                  ),
                  ButtonSegment<String>(
                    value: CameraConfig.lightingIndoor,
                    icon: const Icon(Icons.lightbulb_outline_rounded),
                    label: Text(l10n.liveIndoor),
                  ),
                ],
                selected: <String>{s.lighting},
                onSelectionChanged: (Set<String> v) => unawaited(settings.setLighting(v.first)),
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: s.motionFreeze && outdoor,
                onChanged: outdoor ? (bool v) => unawaited(settings.setMotionFreeze(v)) : null,
                title: Text(l10n.liveMotionFreeze),
                subtitle: Text(outdoor ? l10n.liveMotionFreezeHelp : l10n.liveMotionFreezeIndoor),
              ),
              const SizedBox(height: AppSpacing.sm),
              _OptionLabel(l10n.liveSensitivity),
              Slider(
                value: s.sensitivity,
                divisions: 10,
                label: l10n.number(s.sensitivity * 100),
                onChanged: (double v) => unawaited(settings.setSensitivity(v)),
                semanticFormatterCallback: (double v) => '${l10n.liveSensitivity} ${formatPercent(v, l10n)}',
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Row(
                  children: <Widget>[
                    Text(l10n.liveSensitivityLow, style: AppText.caption),
                    const Spacer(),
                    Text(l10n.liveSensitivityHigh, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.liveSensitivityHelp, style: AppText.caption),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: s.showTrackOverlay,
                onChanged: (bool v) => unawaited(settings.setShowTrackOverlay(v)),
                title: Text(l10n.liveShowTrack),
              ),
              if (controller.torchAvailable)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: controller.torchOn,
                  onChanged: (bool _) => unawaited(controller.toggleTorch()),
                  secondary: Icon(controller.torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded),
                  title: Text(l10n.liveTorch),
                ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: controller.cameraActive ? () => unawaited(controller.remeter()) : null,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.exposure_rounded),
                  label: Text(l10n.liveRemeter),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(l10n.liveRestartNote, style: AppText.caption),
            ],
          ),
        );
      },
    );
  }

  /// Highest frame rate any reported range reaches (0 = unknown).
  static int _maxFps(CameraStartResult? info) {
    if (info == null) return 0;
    int best = 0;
    for (final FpsRange r in info.fpsRanges) {
      best = math.max(best, r.max);
    }
    return best;
  }
}

class _OptionLabel extends StatelessWidget {
  const _OptionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(hudCaps(l10n, text), style: AppText.overline.copyWith(fontSize: 12)),
    );
  }
}

/// The session behind the speed meter: the current player, best / average / count, and every
/// result with Tag player / Discard per row.
Future<void> showLiveSessionSheet(
  BuildContext context, {
  required LiveSessionController controller,
  required SpeedUnit unit,
  required HeadlineSpeed headline,
  required VoidCallback onPickPlayer,
  required ValueChanged<Measurement> onTag,
  required ValueChanged<Measurement> onDiscard,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: _sheetConstraints(context),
    builder: (BuildContext context) => ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? _) {
        final L10n l10n = L10n.of(context);
        final List<Measurement> session = controller.session;
        final Measurement? discarded = controller.discarded;
        final String? player = context.select<SettingsController, String?>((SettingsController s) => s.currentPlayer);
        final HistoryStats stats = controller.sessionStats;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xs),
              child: Text(l10n.liveSession, style: AppText.title),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: ListTile(
                onTap: onPickPlayer,
                shape: const RoundedRectangleBorder(borderRadius: AppRadii.chipRadius),
                leading: Icon(
                  player == null ? Icons.person_outline_rounded : Icons.person_rounded,
                  color: player == null ? AppColors.textMuted : AppColors.accentCyan,
                ),
                title: Text(l10n.player),
                subtitle: Text(player ?? l10n.noPlayer, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.expand_more_rounded),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.sm),
              child: Row(
                children: <Widget>[
                  Expanded(child: _MiniStat(label: l10n.best, value: formatSpeedValue(stats.bestKmh, unit), accent: AppColors.accent)),
                  Expanded(child: _MiniStat(label: l10n.average, value: formatSpeedValue(stats.averageKmh, unit))),
                  Expanded(child: _MiniStat(label: l10n.liveCountLabel(controller.sport), value: l10n.digits('${stats.count}'))),
                ],
              ),
            ),
            const Divider(height: 1),
            if (discarded != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.textMuted),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(l10n.liveDiscarded, style: AppText.bodyMuted)),
                    TextButton(onPressed: () => unawaited(controller.undoDiscard()), child: Text(l10n.undo)),
                  ],
                ),
              ),
            if (session.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(l10n.liveNoResultsYet, textAlign: TextAlign.center, style: AppText.bodyMuted),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                  itemCount: session.length,
                  separatorBuilder: (BuildContext context, int index) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) => _SessionRow(
                    measurement: session[index],
                    unit: unit,
                    headline: headline,
                    onTag: () => onTag(session[index]),
                    onDiscard: () => onDiscard(session[index]),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            hudCaps(l10n, label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.overline.copyWith(fontSize: 10, letterSpacing: 1, color: AppColors.textFaint),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, maxLines: 1, style: AppText.stat.copyWith(fontSize: 22, color: accent ?? AppColors.text)),
          ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.measurement,
    required this.unit,
    required this.headline,
    required this.onTag,
    required this.onDiscard,
  });

  final Measurement measurement;
  final SpeedUnit unit;
  final HeadlineSpeed headline;
  final VoidCallback onTag;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement m = measurement;
    final double kmh = m.headlineKmh(headline);
    final String time = formatTime(m.timestamp, l10n, use24h: MediaQuery.alwaysUse24HourFormatOf(context));
    final String who = m.playerName ?? l10n.noPlayer;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Semantics(
              label: formatSpeedWithMargin(kmh, m.errorMarginKmh, unit, l10n),
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: formatSpeedValue(kmh, unit), style: AppText.headline),
                      TextSpan(text: ' ${unit.symbol}', style: AppText.numberSmall),
                    ],
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  m.sport.paceCategory(kmh).label(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(color: m.sport.paceCategory(kmh).color),
                ),
                Text('$time · $who', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                const SizedBox(height: 4),
                ConfidenceBadge(confidence: m.confidence, errorMarginKmh: m.errorMarginKmh, unit: unit),
              ],
            ),
          ),
          IconButton(
            onPressed: onTag,
            tooltip: l10n.liveTagPlayer,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          IconButton(
            onPressed: onDiscard,
            tooltip: l10n.liveDiscard,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}
