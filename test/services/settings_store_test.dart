import 'dart:convert';

import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppSettings customized() => AppSettings(
      language: AppLanguage.bn,
      unit: SpeedUnit.mph,
      voiceEnabled: false,
      hapticsEnabled: false,
      targetFps: 120,
      resolution: '1080p',
      motionFreeze: false,
      lighting: 'indoor',
      sensitivity: 0.8,
      showTrackOverlay: false,
      headlineSpeed: HeadlineSpeed.average,
      onboardingDone: true,
      demoMode: true,
      players: const <String>['Riad', 'Ana'],
      currentPlayer: 'Ana',
      savedCalibrations: <String, SavedCalibration>{
        Sport.cricketBowling.key: SavedCalibration(
          sport: Sport.cricketBowling,
          presetId: 'stumps',
          points: const <CalibrationPoint>[
            CalibrationPoint(Offset(0.12, 0.7), 0),
            CalibrationPoint(Offset(0.88, 0.71), 20.12),
          ],
          zoomLinear: 0.1,
          savedAt: DateTime.fromMillisecondsSinceEpoch(1762500000000),
        ),
      },
      lastSport: Sport.footballKick,
      customBallDiameterM: 0.067,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('defaults', () {
    final AppSettings s = AppSettings();
    expect(s.language, AppLanguage.en);
    expect(s.unit, SpeedUnit.kmh);
    expect(s.voiceEnabled, isTrue);
    expect(s.targetFps, 0);
    expect(s.resolution, '720p');
    expect(s.lighting, 'outdoor');
    expect(s.sensitivity, 0.5);
    expect(s.headlineSpeed, HeadlineSpeed.release);
    expect(s.onboardingDone, isFalse);
    expect(s.demoMode, isFalse);
    expect(s.players, isEmpty);
    expect(s.currentPlayer, isNull);
    expect(s.savedCalibrations, isEmpty);
    expect(s.cameraConfig.toWire()['targetFps'], 0);
    expect(s.ballDiameterFor(Sport.custom), 0.07);
    expect(s.ballDiameterFor(Sport.cricketBowling), isNull);
  });

  test('constructor sanitizes values', () {
    final AppSettings s = AppSettings(targetFps: 45, resolution: '4k', lighting: 'x', sensitivity: 4, customBallDiameterM: 9);
    expect(s.targetFps, 0);
    expect(s.resolution, '720p');
    expect(s.lighting, 'outdoor');
    expect(s.sensitivity, 1.0);
    expect(s.customBallDiameterM, Sport.maxBallDiameterM);
  });

  test('JSON round trip', () {
    final AppSettings s = customized();
    final AppSettings back = AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
    expect(back, s);
    expect(back.hashCode, s.hashCode);
    expect(back.calibrationFor(Sport.cricketBowling)!.points.length, 2);
  });

  test('fromJson drops unknown current player and bad calibrations', () {
    final AppSettings s = AppSettings.fromJson(<String, Object?>{
      'players': const <Object?>['A', ' A ', '', 'B'],
      'currentPlayer': 'Ghost',
      'savedCalibrations': <String, Object?>{'custom': 'junk', 'football_kick': customized().calibrationFor(Sport.cricketBowling)!.toJson()},
      'unit': 'furlongs',
    });
    expect(s.players, <String>['A', 'B']);
    expect(s.currentPlayer, isNull);
    expect(s.savedCalibrations, isEmpty);
    expect(s.unit, SpeedUnit.kmh);
  });

  test('copyWith and withCurrentPlayer', () {
    final AppSettings s = customized();
    expect(s.copyWith(unit: SpeedUnit.kmh).unit, SpeedUnit.kmh);
    expect(s.copyWith(unit: SpeedUnit.kmh).players, s.players);
    expect(s.withCurrentPlayer(null).currentPlayer, isNull);
    expect(s.withCurrentPlayer(null).players, s.players);
  });

  group('SharedPreferencesSettingsStore', () {
    test('save + load round trip', () async {
      final SharedPreferencesSettingsStore store = SharedPreferencesSettingsStore(deviceLanguage: AppLanguage.en);
      await store.save(customized());
      final AppSettings loaded = await SharedPreferencesSettingsStore().load();
      expect(loaded, customized());
    });

    test('first run uses the device language', () async {
      final AppSettings s = await SharedPreferencesSettingsStore(deviceLanguage: AppLanguage.bn).load();
      expect(s.language, AppLanguage.bn);
      expect(s.onboardingDone, isFalse);
    });

    test('corrupted value falls back to defaults', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{SharedPreferencesSettingsStore.storageKey: '{oops'});
      final AppSettings s = await SharedPreferencesSettingsStore(deviceLanguage: AppLanguage.en).load();
      expect(s, AppSettings());
    });

    test('partial JSON keeps defaults for missing keys', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesSettingsStore.storageKey: jsonEncode(<String, Object?>{'unit': 'mps', 'onboardingDone': true}),
      });
      final AppSettings s = await SharedPreferencesSettingsStore(deviceLanguage: AppLanguage.bn).load();
      expect(s.unit, SpeedUnit.mps);
      expect(s.onboardingDone, isTrue);
      expect(s.language, AppLanguage.bn);
      expect(s.voiceEnabled, isTrue);
    });
  });
}
