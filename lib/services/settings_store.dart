import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n.dart';
import '../core/units.dart';
import '../models/calibration.dart';
import '../models/camera_info.dart';
import '../models/measurement.dart';
import '../models/sport.dart';
import '../models/wire.dart';

/// All user settings, immutable. Change them through `SettingsController`.
@immutable
class AppSettings {
  AppSettings({
    this.language = AppLanguage.en,
    this.unit = SpeedUnit.kmh,
    this.voiceEnabled = true,
    this.hapticsEnabled = true,
    int targetFps = 0,
    String resolution = CameraConfig.resolution720p,
    this.motionFreeze = true,
    String lighting = CameraConfig.lightingOutdoor,
    double sensitivity = defaultSensitivity,
    this.showTrackOverlay = true,
    this.headlineSpeed = HeadlineSpeed.release,
    this.onboardingDone = false,
    this.demoMode = false,
    List<String> players = const <String>[],
    this.currentPlayer,
    Map<String, SavedCalibration> savedCalibrations = const <String, SavedCalibration>{},
    this.lastSport = Sport.cricketBowling,
    double customBallDiameterM = 0.07,
  })  : targetFps = CameraConfig.fpsOptions.contains(targetFps) ? targetFps : 0,
        resolution = resolution == CameraConfig.resolution1080p ? CameraConfig.resolution1080p : CameraConfig.resolution720p,
        lighting = lighting == CameraConfig.lightingIndoor ? CameraConfig.lightingIndoor : CameraConfig.lightingOutdoor,
        sensitivity = sensitivity.isFinite ? sensitivity.clamp(0.0, 1.0) : defaultSensitivity,
        players = List<String>.unmodifiable(players),
        savedCalibrations = Map<String, SavedCalibration>.unmodifiable(savedCalibrations),
        customBallDiameterM = customBallDiameterM.isFinite
            ? customBallDiameterM.clamp(Sport.minBallDiameterM, Sport.maxBallDiameterM)
            : 0.07;

  static const double defaultSensitivity = 0.5;
  static const int jsonVersion = 1;

  final AppLanguage language;
  final SpeedUnit unit;
  final bool voiceEnabled;
  final bool hapticsEnabled;

  /// 0 = auto (highest available), 30, 60 or 120.
  final int targetFps;

  /// `720p` or `1080p`.
  final String resolution;

  /// Short shutter to freeze the ball (outdoor light).
  final bool motionFreeze;

  /// `outdoor` or `indoor`.
  final String lighting;

  /// Detection sensitivity 0..1 (higher accepts weaker tracks).
  final double sensitivity;
  final bool showTrackOverlay;
  final HeadlineSpeed headlineSpeed;
  final bool onboardingDone;

  /// Use the simulated camera (`FakeSpeedChannel`) instead of the real one.
  final bool demoMode;

  /// Player names, in the user's order.
  final List<String> players;

  /// Player that new measurements are attributed to (null = none).
  final String? currentPlayer;

  /// Last calibration per [Sport.key].
  final Map<String, SavedCalibration> savedCalibrations;

  /// Sport last measured (pre-selects pickers).
  final Sport lastSport;

  /// Ball diameter (m) for [Sport.custom].
  final double customBallDiameterM;

  L10n get l10n => L10n(language);

  /// Arguments for `SpeedChannel.startCamera`.
  CameraConfig get cameraConfig => CameraConfig(
        targetFps: targetFps,
        resolution: resolution,
        motionFreeze: motionFreeze,
        lighting: lighting,
      );

  SavedCalibration? calibrationFor(Sport sport) => savedCalibrations[sport.key];

  /// Ball diameter to pass to `configureEngine` (null = the sport's default).
  double? ballDiameterFor(Sport sport) => sport.allowsCustomBallDiameter ? customBallDiameterM : null;

  /// Copy with replaced fields. Use [withCurrentPlayer] to clear [currentPlayer].
  AppSettings copyWith({
    AppLanguage? language,
    SpeedUnit? unit,
    bool? voiceEnabled,
    bool? hapticsEnabled,
    int? targetFps,
    String? resolution,
    bool? motionFreeze,
    String? lighting,
    double? sensitivity,
    bool? showTrackOverlay,
    HeadlineSpeed? headlineSpeed,
    bool? onboardingDone,
    bool? demoMode,
    List<String>? players,
    String? currentPlayer,
    Map<String, SavedCalibration>? savedCalibrations,
    Sport? lastSport,
    double? customBallDiameterM,
  }) {
    return AppSettings(
      language: language ?? this.language,
      unit: unit ?? this.unit,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      targetFps: targetFps ?? this.targetFps,
      resolution: resolution ?? this.resolution,
      motionFreeze: motionFreeze ?? this.motionFreeze,
      lighting: lighting ?? this.lighting,
      sensitivity: sensitivity ?? this.sensitivity,
      showTrackOverlay: showTrackOverlay ?? this.showTrackOverlay,
      headlineSpeed: headlineSpeed ?? this.headlineSpeed,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      demoMode: demoMode ?? this.demoMode,
      players: players ?? this.players,
      currentPlayer: currentPlayer ?? this.currentPlayer,
      savedCalibrations: savedCalibrations ?? this.savedCalibrations,
      lastSport: lastSport ?? this.lastSport,
      customBallDiameterM: customBallDiameterM ?? this.customBallDiameterM,
    );
  }

  /// Copy with [currentPlayer] set or cleared.
  AppSettings withCurrentPlayer(String? player) {
    return AppSettings(
      language: language,
      unit: unit,
      voiceEnabled: voiceEnabled,
      hapticsEnabled: hapticsEnabled,
      targetFps: targetFps,
      resolution: resolution,
      motionFreeze: motionFreeze,
      lighting: lighting,
      sensitivity: sensitivity,
      showTrackOverlay: showTrackOverlay,
      headlineSpeed: headlineSpeed,
      onboardingDone: onboardingDone,
      demoMode: demoMode,
      players: players,
      currentPlayer: player,
      savedCalibrations: savedCalibrations,
      lastSport: lastSport,
      customBallDiameterM: customBallDiameterM,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'version': jsonVersion,
        'language': language.code,
        'unit': unit.key,
        'voiceEnabled': voiceEnabled,
        'hapticsEnabled': hapticsEnabled,
        'targetFps': targetFps,
        'resolution': resolution,
        'motionFreeze': motionFreeze,
        'lighting': lighting,
        'sensitivity': sensitivity,
        'showTrackOverlay': showTrackOverlay,
        'headlineSpeed': headlineSpeed.key,
        'onboardingDone': onboardingDone,
        'demoMode': demoMode,
        'players': players,
        'currentPlayer': ?currentPlayer,
        'savedCalibrations': <String, Object?>{
          for (final MapEntry<String, SavedCalibration> e in savedCalibrations.entries) e.key: e.value.toJson(),
        },
        'lastSport': lastSport.key,
        'customBallDiameterM': customBallDiameterM,
      };

  /// Parses [toJson] output; unknown or malformed values fall back to defaults.
  factory AppSettings.fromJson(Map<String, Object?> json, {AppSettings? defaults}) {
    final AppSettings d = defaults ?? AppSettings();
    final List<String> players = _uniquePlayers(Wire.toStringList(json['players']));
    final String? current = Wire.toStr(json['currentPlayer']);
    final Map<String, SavedCalibration> calibrations = <String, SavedCalibration>{};
    final Map<String, Object?>? rawCalibrations = Wire.toMap(json['savedCalibrations']);
    if (rawCalibrations != null) {
      for (final MapEntry<String, Object?> e in rawCalibrations.entries) {
        final SavedCalibration? c = SavedCalibration.tryFromJson(e.value);
        if (c != null && c.sport.key == e.key) calibrations[e.key] = c;
      }
    }
    return AppSettings(
      language: json.containsKey('language') ? AppLanguage.fromCode(Wire.toStr(json['language'])) : d.language,
      unit: json.containsKey('unit') ? SpeedUnit.fromKey(Wire.toStr(json['unit'])) : d.unit,
      voiceEnabled: Wire.toBool(json['voiceEnabled']) ?? d.voiceEnabled,
      hapticsEnabled: Wire.toBool(json['hapticsEnabled']) ?? d.hapticsEnabled,
      targetFps: Wire.toInt(json['targetFps']) ?? d.targetFps,
      resolution: Wire.toStr(json['resolution']) ?? d.resolution,
      motionFreeze: Wire.toBool(json['motionFreeze']) ?? d.motionFreeze,
      lighting: Wire.toStr(json['lighting']) ?? d.lighting,
      sensitivity: Wire.toDouble(json['sensitivity']) ?? d.sensitivity,
      showTrackOverlay: Wire.toBool(json['showTrackOverlay']) ?? d.showTrackOverlay,
      headlineSpeed: json.containsKey('headlineSpeed')
          ? HeadlineSpeed.fromKey(Wire.toStr(json['headlineSpeed']))
          : d.headlineSpeed,
      onboardingDone: Wire.toBool(json['onboardingDone']) ?? d.onboardingDone,
      demoMode: Wire.toBool(json['demoMode']) ?? d.demoMode,
      players: players,
      currentPlayer: current != null && players.contains(current) ? current : null,
      savedCalibrations: calibrations,
      lastSport: Sport.fromKey(Wire.toStr(json['lastSport']), fallback: d.lastSport),
      customBallDiameterM: Wire.toDouble(json['customBallDiameterM']) ?? d.customBallDiameterM,
    );
  }

  static List<String> _uniquePlayers(List<String> names) {
    final List<String> out = <String>[];
    for (final String raw in names) {
      final String name = raw.trim();
      if (name.isNotEmpty && !out.contains(name)) out.add(name);
    }
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.language == language &&
      other.unit == unit &&
      other.voiceEnabled == voiceEnabled &&
      other.hapticsEnabled == hapticsEnabled &&
      other.targetFps == targetFps &&
      other.resolution == resolution &&
      other.motionFreeze == motionFreeze &&
      other.lighting == lighting &&
      other.sensitivity == sensitivity &&
      other.showTrackOverlay == showTrackOverlay &&
      other.headlineSpeed == headlineSpeed &&
      other.onboardingDone == onboardingDone &&
      other.demoMode == demoMode &&
      listEquals(other.players, players) &&
      other.currentPlayer == currentPlayer &&
      mapEquals(other.savedCalibrations, savedCalibrations) &&
      other.lastSport == lastSport &&
      other.customBallDiameterM == customBallDiameterM;

  @override
  int get hashCode => Object.hashAll(<Object?>[
        language,
        unit,
        voiceEnabled,
        hapticsEnabled,
        targetFps,
        resolution,
        motionFreeze,
        lighting,
        sensitivity,
        showTrackOverlay,
        headlineSpeed,
        onboardingDone,
        demoMode,
        Object.hashAll(players),
        currentPlayer,
        Object.hashAllUnordered(savedCalibrations.values),
        lastSport,
        customBallDiameterM,
      ]);

  @override
  String toString() => 'AppSettings(${jsonEncode(toJson())})';
}

/// Loads and saves [AppSettings].
abstract class SettingsStore {
  /// Never throws; returns defaults when nothing (valid) is stored.
  Future<AppSettings> load();

  /// Persists [settings]. Throws on storage failure (the controller logs it).
  Future<void> save(AppSettings settings);
}

/// [SettingsStore] backed by `shared_preferences` (one JSON value).
class SharedPreferencesSettingsStore implements SettingsStore {
  SharedPreferencesSettingsStore({Future<SharedPreferences> Function()? preferences, AppLanguage? deviceLanguage})
      : _preferences = preferences ?? SharedPreferences.getInstance,
        _deviceLanguage = deviceLanguage;

  static const String storageKey = 'app_settings_v1';

  final Future<SharedPreferences> Function() _preferences;
  final AppLanguage? _deviceLanguage;

  /// First-run defaults: Bangla UI when the device language is Bangla.
  AppSettings get defaults {
    final AppLanguage language = _deviceLanguage ??
        (PlatformDispatcher.instance.locale.languageCode == AppLanguage.bn.code ? AppLanguage.bn : AppLanguage.en);
    return AppSettings(language: language);
  }

  @override
  Future<AppSettings> load() async {
    try {
      final SharedPreferences prefs = await _preferences();
      final String? raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return defaults;
      final Map<String, Object?>? json = Wire.toMap(jsonDecode(raw));
      if (json == null) return defaults;
      return AppSettings.fromJson(json, defaults: defaults);
    } catch (e) {
      debugPrint('SettingsStore: could not load settings ($e); using defaults');
      return defaults;
    }
  }

  @override
  Future<void> save(AppSettings settings) async {
    final SharedPreferences prefs = await _preferences();
    final bool ok = await prefs.setString(storageKey, jsonEncode(settings.toJson()));
    if (!ok) throw StateError('shared_preferences rejected the settings write');
  }
}

/// In-memory [SettingsStore] for tests and previews.
class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this.stored]);

  /// What [load] returns (defaults when null); updated by [save].
  AppSettings? stored;

  /// Number of successful [save] calls.
  int saveCount = 0;

  /// When set, [save] throws it (to test failure handling).
  Object? failWith;

  @override
  Future<AppSettings> load() async => stored ?? AppSettings();

  @override
  Future<void> save(AppSettings settings) async {
    final Object? failure = failWith;
    if (failure != null) throw failure;
    stored = settings;
    saveCount++;
  }
}
