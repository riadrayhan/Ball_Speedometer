import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/camera_info.dart';
import '../../models/measurement.dart';
import '../../services/app_info.dart';
import '../../services/settings_store.dart';
import '../../services/share_service.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../shell/shell_widgets.dart';
import 'settings_strings.dart';
import 'settings_tiles.dart';

/// Settings tab: general, camera, display, players, data and about.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static const Key listKey = ValueKey<String>('settings.list');
  static const Key languageKey = ValueKey<String>('settings.language');
  static const Key unitKey = ValueKey<String>('settings.unit');
  static const Key voiceKey = ValueKey<String>('settings.voice');
  static const Key hapticsKey = ValueKey<String>('settings.haptics');
  static const Key frameRateKey = ValueKey<String>('settings.frameRate');
  static const Key resolutionKey = ValueKey<String>('settings.resolution');
  static const Key motionFreezeKey = ValueKey<String>('settings.motionFreeze');
  static const Key lightingKey = ValueKey<String>('settings.lighting');
  static const Key sensitivityKey = ValueKey<String>('settings.sensitivity');
  static const Key trackKey = ValueKey<String>('settings.track');
  static const Key headlineKey = ValueKey<String>('settings.headline');
  static const Key playersKey = ValueKey<String>('settings.players');
  static const Key exportKey = ValueKey<String>('settings.export');
  static const Key clearKey = ValueKey<String>('settings.clear');
  static const Key resetKey = ValueKey<String>('settings.reset');
  static const Key versionKey = ValueKey<String>('settings.version');
  static const Key accuracyKey = ValueKey<String>('settings.accuracy');
  static const Key guideKey = ValueKey<String>('settings.guide');
  static const Key privacyKey = ValueKey<String>('settings.privacy');
  static const Key licencesKey = ValueKey<String>('settings.licences');
  static const Key termsKey = ValueKey<String>('settings.terms');
  static const Key demoKey = ValueKey<String>('settings.demo');

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppInfo? _info;

  /// Slider position while dragging; persisted on release only.
  double? _sensitivityDraft;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInfo());
  }

  Future<void> _loadInfo() async {
    final AppInfo info = await AppInfo.load();
    if (mounted) setState(() => _info = info);
  }

  String _sensitivityLabel(double v, L10n l10n) {
    if (v < 0.34) return l10n.settingsSensitivityStrict;
    if (v < 0.67) return l10n.settingsSensitivityBalanced;
    return l10n.settingsSensitivitySensitive;
  }

  Future<void> _export() async {
    final HistoryController history = context.read<HistoryController>();
    final SettingsController settings = context.read<SettingsController>();
    final L10n l10n = L10n.of(context);
    final String date = DateTime.now().toIso8601String().substring(0, 10);
    final bool shared = await ShareService.shareCsv(
      history.exportCsv(unit: settings.unit),
      fileName: 'ball_speedometer_$date.csv',
      subject: l10n.settingsExportSubject,
    );
    if (!mounted) return;
    if (!shared) showAppSnack(context, l10n.settingsExportFailed);
  }

  Future<void> _clearHistory() async {
    final HistoryController history = context.read<HistoryController>();
    final L10n l10n = L10n.of(context);
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.settingsClearTitle(history.length),
      message: l10n.settingsClearMessage,
      confirmLabel: l10n.settingsClearConfirm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await history.clear();
    if (!mounted) return;
    showAppSnack(context, l10n.settingsCleared, actionLabel: l10n.undo, onAction: () => unawaited(history.undo()));
  }

  Future<void> _resetPreferences() async {
    final SettingsController settings = context.read<SettingsController>();
    final L10n l10n = L10n.of(context);
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.settingsResetTitle,
      message: l10n.settingsResetHint,
      confirmLabel: l10n.settingsResetConfirm,
    );
    if (!confirmed || !mounted) return;
    await settings.resetPreferences();
    if (!mounted) return;
    showAppSnack(context, l10n.settingsResetDone);
  }

  Future<void> _setDemoMode(bool value) async {
    final SettingsController settings = context.read<SettingsController>();
    final L10n l10n = L10n.of(context);
    await settings.setDemoMode(value);
    if (!mounted) return;
    showAppSnack(context, value ? l10n.settingsDemoOn : l10n.settingsDemoOff);
  }

  void _showLicences() {
    final L10n l10n = L10n.of(context);
    final String version = _info?.versionLabel ?? '';
    showLicensePage(
      context: context,
      applicationName: l10n.appName,
      applicationVersion: version.isEmpty ? null : version,
      applicationIcon: const Padding(padding: EdgeInsets.all(AppSpacing.md), child: LogoMark(size: 56)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController controller = context.watch<SettingsController>();
    final HistoryController history = context.watch<HistoryController>();
    final AppSettings s = controller.settings;
    final bool indoor = s.lighting == CameraConfig.lightingIndoor;
    final double sensitivity = _sensitivityDraft ?? s.sensitivity;
    final AppInfo? info = _info;
    final String version = info == null
        ? '…'
        : info.versionLabel.isEmpty
            ? l10n.notAvailable
            : info.versionLabel;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        key: SettingsScreen.listKey,
        padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, 0, AppSpacing.gutter, AppSpacing.xl),
        children: <Widget>[
          SettingsGroup(
            title: l10n.settingsGeneral,
            children: <Widget>[
              SettingsChoiceTile<AppLanguage>(
                key: SettingsScreen.languageKey,
                icon: Icons.translate_rounded,
                color: AppColors.accentCyan,
                title: l10n.settingsLanguage,
                options: <SettingsOption<AppLanguage>>[
                  for (final AppLanguage language in AppLanguage.values)
                    SettingsOption<AppLanguage>(language, language.nativeName),
                ],
                value: s.language,
                onChanged: (AppLanguage v) => unawaited(controller.setLanguage(v)),
              ),
              SettingsChoiceTile<SpeedUnit>(
                key: SettingsScreen.unitKey,
                icon: Icons.speed_rounded,
                title: l10n.settingsUnits,
                options: <SettingsOption<SpeedUnit>>[
                  for (final SpeedUnit unit in SpeedUnit.values)
                    SettingsOption<SpeedUnit>(unit, unit.symbol, tooltip: unit.longName(l10n)),
                ],
                value: s.unit,
                hint: s.unit.longName(l10n),
                onChanged: (SpeedUnit v) => unawaited(controller.setUnit(v)),
              ),
              SettingsSwitchTile(
                key: SettingsScreen.voiceKey,
                icon: Icons.record_voice_over_outlined,
                title: l10n.settingsVoice,
                subtitle: l10n.settingsVoiceHint,
                value: s.voiceEnabled,
                onChanged: (bool v) => unawaited(controller.setVoiceEnabled(v)),
              ),
              SettingsSwitchTile(
                key: SettingsScreen.hapticsKey,
                icon: Icons.vibration_rounded,
                title: l10n.settingsHaptics,
                subtitle: l10n.settingsHapticsHint,
                value: s.hapticsEnabled,
                onChanged: (bool v) => unawaited(controller.setHapticsEnabled(v)),
              ),
            ],
          ),
          SettingsGroup(
            title: l10n.settingsCamera,
            children: <Widget>[
              SettingsChoiceTile<int>(
                key: SettingsScreen.frameRateKey,
                icon: Icons.slow_motion_video_rounded,
                title: l10n.settingsFrameRate,
                options: <SettingsOption<int>>[
                  for (final int fps in CameraConfig.fpsOptions)
                    SettingsOption<int>(fps, fps == 0 ? l10n.auto : l10n.digits('$fps')),
                ],
                value: s.targetFps,
                hint: l10n.settingsFrameRateHint(s.targetFps),
                onChanged: (int v) => unawaited(controller.setTargetFps(v)),
              ),
              SettingsChoiceTile<String>(
                key: SettingsScreen.resolutionKey,
                icon: Icons.hd_outlined,
                title: l10n.settingsResolution,
                options: const <SettingsOption<String>>[
                  SettingsOption<String>(CameraConfig.resolution720p, '720p'),
                  SettingsOption<String>(CameraConfig.resolution1080p, '1080p'),
                ],
                value: s.resolution,
                hint: l10n.settingsResolutionHint(s.resolution == CameraConfig.resolution1080p),
                onChanged: (String v) => unawaited(controller.setResolution(v)),
              ),
              SettingsSwitchTile(
                key: SettingsScreen.motionFreezeKey,
                icon: Icons.shutter_speed_outlined,
                title: l10n.settingsMotionFreeze,
                subtitle: indoor ? l10n.settingsMotionFreezeIndoor : l10n.settingsMotionFreezeHint,
                value: s.motionFreeze,
                onChanged: indoor ? null : (bool v) => unawaited(controller.setMotionFreeze(v)),
              ),
              SettingsChoiceTile<String>(
                key: SettingsScreen.lightingKey,
                icon: indoor ? Icons.light_outlined : Icons.wb_sunny_outlined,
                color: AppColors.warning,
                title: l10n.settingsLighting,
                options: <SettingsOption<String>>[
                  SettingsOption<String>(CameraConfig.lightingOutdoor, l10n.settingsOutdoor),
                  SettingsOption<String>(CameraConfig.lightingIndoor, l10n.settingsIndoor),
                ],
                value: s.lighting,
                hint: l10n.settingsLightingHint(indoor),
                onChanged: (String v) => unawaited(controller.setLighting(v)),
              ),
              SettingsSliderTile(
                key: SettingsScreen.sensitivityKey,
                icon: Icons.track_changes_rounded,
                title: l10n.settingsSensitivity,
                value: sensitivity,
                valueLabel: _sensitivityLabel(sensitivity, l10n),
                minLabel: l10n.settingsSensitivityStrict,
                maxLabel: l10n.settingsSensitivitySensitive,
                hint: l10n.settingsSensitivityHint,
                onChanged: (double v) => setState(() => _sensitivityDraft = v),
                onChangeEnd: (double v) {
                  setState(() => _sensitivityDraft = null);
                  unawaited(controller.setSensitivity(v));
                },
              ),
            ],
          ),
          SettingsGroup(
            title: l10n.settingsDisplay,
            children: <Widget>[
              SettingsSwitchTile(
                key: SettingsScreen.trackKey,
                icon: Icons.timeline_rounded,
                color: AppColors.accentCyan,
                title: l10n.settingsTrack,
                subtitle: l10n.settingsTrackHint,
                value: s.showTrackOverlay,
                onChanged: (bool v) => unawaited(controller.setShowTrackOverlay(v)),
              ),
              SettingsChoiceTile<HeadlineSpeed>(
                key: SettingsScreen.headlineKey,
                icon: Icons.flag_outlined,
                color: AppColors.accentCyan,
                title: l10n.settingsHeadline,
                options: <SettingsOption<HeadlineSpeed>>[
                  SettingsOption<HeadlineSpeed>(HeadlineSpeed.release, l10n.settingsRelease),
                  SettingsOption<HeadlineSpeed>(HeadlineSpeed.average, l10n.settingsAverage),
                ],
                value: s.headlineSpeed,
                hint: l10n.settingsHeadlineHint(s.headlineSpeed == HeadlineSpeed.average),
                onChanged: (HeadlineSpeed v) => unawaited(controller.setHeadlineSpeed(v)),
              ),
            ],
          ),
          SettingsGroup(
            title: l10n.settingsPlayers,
            children: <Widget>[
              SettingsLinkTile(
                key: SettingsScreen.playersKey,
                icon: Icons.groups_outlined,
                color: AppColors.accentCyan,
                title: l10n.players,
                subtitle: l10n.settingsPlayersSummary(s.players.length, s.currentPlayer),
                onTap: () => AppRoutes.openPlayers(context),
              ),
            ],
          ),
          SettingsGroup(
            title: l10n.settingsData,
            children: <Widget>[
              SettingsLinkTile(
                key: SettingsScreen.exportKey,
                icon: Icons.ios_share_rounded,
                title: l10n.settingsExport,
                subtitle: l10n.settingsExportHint(history.length, s.unit.label(l10n)),
                enabled: !history.isEmpty,
                onTap: history.isEmpty ? null : () => unawaited(_export()),
              ),
              SettingsLinkTile(
                key: SettingsScreen.clearKey,
                icon: Icons.delete_outline_rounded,
                color: AppColors.danger,
                destructive: true,
                title: l10n.settingsClearHistory,
                subtitle: l10n.settingsClearHistoryHint,
                enabled: !history.isEmpty,
                onTap: history.isEmpty ? null : () => unawaited(_clearHistory()),
              ),
              SettingsLinkTile(
                key: SettingsScreen.resetKey,
                icon: Icons.restart_alt_rounded,
                color: AppColors.warning,
                title: l10n.settingsReset,
                subtitle: l10n.settingsResetHint,
                onTap: () => unawaited(_resetPreferences()),
              ),
            ],
          ),
          SettingsGroup(
            title: l10n.settingsAbout,
            children: <Widget>[
              SettingsLinkTile(
                key: SettingsScreen.versionKey,
                icon: Icons.info_outline_rounded,
                color: AppColors.textMuted,
                title: l10n.settingsVersion,
                value: version,
                showChevron: false,
              ),
              SettingsLinkTile(
                key: SettingsScreen.accuracyKey,
                icon: Icons.verified_outlined,
                title: l10n.settingsAccuracyInfo,
                subtitle: l10n.settingsAccuracyInfoHint,
                onTap: () => AppRoutes.openAccuracyInfo(context),
              ),
              SettingsLinkTile(
                key: SettingsScreen.guideKey,
                icon: Icons.menu_book_outlined,
                title: l10n.setupGuide,
                subtitle: l10n.settingsSetupGuideHint,
                onTap: () => AppRoutes.openSetupGuide(context, sport: s.lastSport),
              ),
              SettingsLinkTile(
                key: SettingsScreen.privacyKey,
                icon: Icons.shield_outlined,
                title: l10n.settingsPrivacy,
                subtitle: l10n.settingsPrivacyHint,
                onTap: () => AppRoutes.openPrivacy(context),
              ),
              SettingsLinkTile(
                key: SettingsScreen.termsKey,
                icon: Icons.gavel_rounded,
                title: l10n.settingsTerms,
                subtitle: l10n.settingsTermsHint,
                onTap: () => AppRoutes.openTerms(context),
              ),
              SettingsLinkTile(
                key: SettingsScreen.licencesKey,
                icon: Icons.description_outlined,
                title: l10n.settingsLicences,
                onTap: _showLicences,
              ),
              SettingsSwitchTile(
                key: SettingsScreen.demoKey,
                icon: Icons.science_outlined,
                color: AppColors.accentCyan,
                title: l10n.settingsDemo,
                subtitle: l10n.settingsDemoHint,
                value: s.demoMode,
                onChanged: (bool v) => unawaited(_setDemoMode(v)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const ExcludeSemantics(
            child: Center(child: Opacity(opacity: 0.8, child: LogoMark(size: 28))),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            info == null || info.versionLabel.isEmpty ? l10n.appName : '${l10n.appName} ${info.versionLabel}',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.settingsFooter, textAlign: TextAlign.center, style: AppText.caption),
        ],
      ),
    );
  }
}
