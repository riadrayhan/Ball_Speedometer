import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import '../core/units.dart';
import '../models/calibration.dart';
import '../models/measurement.dart';
import '../models/sport.dart';
import '../services/settings_store.dart';

/// Owns [AppSettings]. Every setter updates memory, notifies listeners
/// immediately and then persists; a storage failure is logged and the
/// in-memory value is kept (the returned future still completes normally).
class SettingsController extends ChangeNotifier {
  SettingsController({required SettingsStore store, AppSettings? initial})
      : _store = store,
        _settings = initial ?? AppSettings();

  /// Loads the stored settings (defaults when none). Never throws.
  static Future<SettingsController> load(SettingsStore store) async {
    final AppSettings settings = await store.load();
    return SettingsController(store: store, initial: settings);
  }

  /// Longest accepted player name.
  static const int maxPlayerNameLength = 40;

  final SettingsStore _store;
  AppSettings _settings;
  bool _disposed = false;

  AppSettings get settings => _settings;

  AppLanguage get language => _settings.language;
  L10n get l10n => _settings.l10n;
  SpeedUnit get unit => _settings.unit;
  bool get demoMode => _settings.demoMode;
  bool get onboardingDone => _settings.onboardingDone;
  List<String> get players => _settings.players;
  String? get currentPlayer => _settings.currentPlayer;
  HeadlineSpeed get headlineSpeed => _settings.headlineSpeed;

  /// Applies [next] (if different), notifies, persists.
  Future<void> replace(AppSettings next) async {
    if (next == _settings) return;
    _settings = next;
    if (!_disposed) notifyListeners();
    try {
      await _store.save(next);
    } catch (e) {
      debugPrint('SettingsController: saving settings failed: $e');
    }
  }

  /// `update((s) => s.copyWith(...))`.
  Future<void> update(AppSettings Function(AppSettings current) change) => replace(change(_settings));

  Future<void> setLanguage(AppLanguage value) => update((AppSettings s) => s.copyWith(language: value));

  Future<void> setUnit(SpeedUnit value) => update((AppSettings s) => s.copyWith(unit: value));

  Future<void> setVoiceEnabled(bool value) => update((AppSettings s) => s.copyWith(voiceEnabled: value));

  Future<void> setHapticsEnabled(bool value) => update((AppSettings s) => s.copyWith(hapticsEnabled: value));

  /// 0 (auto), 30, 60 or 120; other values become 0.
  Future<void> setTargetFps(int value) => update((AppSettings s) => s.copyWith(targetFps: value));

  /// `720p` or `1080p`.
  Future<void> setResolution(String value) => update((AppSettings s) => s.copyWith(resolution: value));

  Future<void> setMotionFreeze(bool value) => update((AppSettings s) => s.copyWith(motionFreeze: value));

  /// `outdoor` or `indoor`.
  Future<void> setLighting(String value) => update((AppSettings s) => s.copyWith(lighting: value));

  /// Clamped to 0..1.
  Future<void> setSensitivity(double value) => update((AppSettings s) => s.copyWith(sensitivity: value));

  Future<void> setShowTrackOverlay(bool value) => update((AppSettings s) => s.copyWith(showTrackOverlay: value));

  Future<void> setHeadlineSpeed(HeadlineSpeed value) => update((AppSettings s) => s.copyWith(headlineSpeed: value));

  Future<void> setOnboardingDone(bool value) => update((AppSettings s) => s.copyWith(onboardingDone: value));

  Future<void> setDemoMode(bool value) => update((AppSettings s) => s.copyWith(demoMode: value));

  Future<void> setLastSport(Sport value) => update((AppSettings s) => s.copyWith(lastSport: value));

  /// Clamped to the engine's range (0.02..0.40 m).
  Future<void> setCustomBallDiameterM(double value) =>
      update((AppSettings s) => s.copyWith(customBallDiameterM: value));

  /// Restores defaults but keeps onboarding state, players and calibrations.
  Future<void> resetPreferences() => update((AppSettings s) => AppSettings(
        language: s.language,
        onboardingDone: s.onboardingDone,
        players: s.players,
        currentPlayer: s.currentPlayer,
        savedCalibrations: s.savedCalibrations,
        lastSport: s.lastSport,
      ));

  // ------------------------------------------------------------------ players

  /// Trimmed, length-limited name; null when empty.
  static String? normalizePlayerName(String name) {
    final String trimmed = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return null;
    return trimmed.length > maxPlayerNameLength ? trimmed.substring(0, maxPlayerNameLength) : trimmed;
  }

  bool hasPlayer(String name) {
    final String? n = normalizePlayerName(name);
    return n != null && _settings.players.any((String p) => p.toLowerCase() == n.toLowerCase());
  }

  /// Adds a player; returns false for an empty or duplicate (case-insensitive)
  /// name. With [makeCurrent] the new player becomes the current one.
  Future<bool> addPlayer(String name, {bool makeCurrent = false}) async {
    final String? n = normalizePlayerName(name);
    if (n == null || hasPlayer(n)) return false;
    final AppSettings next = _settings.copyWith(players: <String>[..._settings.players, n]);
    await replace(makeCurrent ? next.withCurrentPlayer(n) : next);
    return true;
  }

  /// Renames [from] to [to]; returns false if [from] is unknown or [to] is
  /// empty / taken by another player. Also call
  /// `HistoryController.renamePlayer(from, to)` to update past results.
  Future<bool> renamePlayer(String from, String to) async {
    final String? n = normalizePlayerName(to);
    final int index = _settings.players.indexOf(from);
    if (n == null || index < 0) return false;
    if (n != from && _settings.players.any((String p) => p != from && p.toLowerCase() == n.toLowerCase())) {
      return false;
    }
    final List<String> players = List<String>.of(_settings.players)..[index] = n;
    final AppSettings next = _settings.copyWith(players: players);
    await replace(_settings.currentPlayer == from ? next.withCurrentPlayer(n) : next);
    return true;
  }

  /// Removes [name] (past results keep their player name).
  Future<void> removePlayer(String name) async {
    if (!_settings.players.contains(name)) return;
    final AppSettings next =
        _settings.copyWith(players: <String>[for (final String p in _settings.players) if (p != name) p]);
    await replace(_settings.currentPlayer == name ? next.withCurrentPlayer(null) : next);
  }

  /// Moves a player within the list (for reorderable lists; same index
  /// semantics as `ReorderableListView.onReorder`).
  Future<void> reorderPlayer(int oldIndex, int newIndex) async {
    final List<String> players = List<String>.of(_settings.players);
    if (oldIndex < 0 || oldIndex >= players.length) return;
    final int target = (newIndex > oldIndex ? newIndex - 1 : newIndex).clamp(0, players.length - 1);
    final String moved = players.removeAt(oldIndex);
    players.insert(target, moved);
    await replace(_settings.copyWith(players: players));
  }

  /// Sets the current player (null = none). Unknown names are ignored.
  Future<void> setCurrentPlayer(String? name) async {
    if (name != null && !_settings.players.contains(name)) return;
    await replace(_settings.withCurrentPlayer(name));
  }

  // ------------------------------------------------------------- calibrations

  SavedCalibration? calibrationFor(Sport sport) => _settings.calibrationFor(sport);

  Future<void> saveCalibration(SavedCalibration calibration) => update((AppSettings s) => s.copyWith(
        savedCalibrations: <String, SavedCalibration>{
          ...s.savedCalibrations,
          calibration.sport.key: calibration,
        },
      ));

  Future<void> clearCalibration(Sport sport) async {
    if (!_settings.savedCalibrations.containsKey(sport.key)) return;
    await update((AppSettings s) => s.copyWith(
          savedCalibrations: <String, SavedCalibration>{
            for (final MapEntry<String, SavedCalibration> e in s.savedCalibrations.entries)
              if (e.key != sport.key) e.key: e.value,
          },
        ));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
