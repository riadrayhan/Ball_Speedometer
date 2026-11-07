import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/state/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemorySettingsStore store;
  late SettingsController controller;
  late int notifications;

  setUp(() {
    store = MemorySettingsStore();
    controller = SettingsController(store: store);
    notifications = 0;
    controller.addListener(() => notifications++);
  });

  tearDown(() => controller.dispose());

  test('load reads the store', () async {
    final SettingsController loaded =
        await SettingsController.load(MemorySettingsStore(AppSettings(unit: SpeedUnit.mph)));
    expect(loaded.unit, SpeedUnit.mph);
    loaded.dispose();
  });

  test('every setter notifies and persists', () async {
    await controller.setLanguage(AppLanguage.bn);
    await controller.setUnit(SpeedUnit.mps);
    await controller.setVoiceEnabled(false);
    await controller.setHapticsEnabled(false);
    await controller.setTargetFps(120);
    await controller.setResolution('1080p');
    await controller.setMotionFreeze(false);
    await controller.setLighting('indoor');
    await controller.setSensitivity(0.9);
    await controller.setShowTrackOverlay(false);
    await controller.setHeadlineSpeed(HeadlineSpeed.average);
    await controller.setOnboardingDone(true);
    await controller.setDemoMode(true);
    await controller.setLastSport(Sport.footballKick);
    await controller.setCustomBallDiameterM(0.05);
    expect(notifications, 15);
    expect(store.saveCount, 15);
    final AppSettings s = store.stored!;
    expect(s.language, AppLanguage.bn);
    expect(controller.l10n, L10n.bn);
    expect(s.unit, SpeedUnit.mps);
    expect(s.voiceEnabled, isFalse);
    expect(s.hapticsEnabled, isFalse);
    expect(s.targetFps, 120);
    expect(s.resolution, '1080p');
    expect(s.motionFreeze, isFalse);
    expect(s.lighting, 'indoor');
    expect(s.sensitivity, 0.9);
    expect(s.showTrackOverlay, isFalse);
    expect(s.headlineSpeed, HeadlineSpeed.average);
    expect(s.onboardingDone, isTrue);
    expect(s.demoMode, isTrue);
    expect(s.lastSport, Sport.footballKick);
    expect(s.customBallDiameterM, 0.05);
  });

  test('no-op changes neither notify nor save', () async {
    await controller.setUnit(SpeedUnit.kmh);
    expect(notifications, 0);
    expect(store.saveCount, 0);
  });

  test('storage failures keep the in-memory value', () async {
    store.failWith = StateError('full');
    await controller.setUnit(SpeedUnit.mph);
    expect(controller.unit, SpeedUnit.mph);
    expect(notifications, 1);
  });

  test('players: add, duplicates, rename, reorder, remove, current', () async {
    expect(await controller.addPlayer('  Riad  '), isTrue);
    expect(await controller.addPlayer('riad'), isFalse);
    expect(await controller.addPlayer('   '), isFalse);
    expect(await controller.addPlayer('Ana', makeCurrent: true), isTrue);
    expect(controller.players, <String>['Riad', 'Ana']);
    expect(controller.currentPlayer, 'Ana');

    expect(await controller.renamePlayer('Ana', 'Anika'), isTrue);
    expect(controller.players, <String>['Riad', 'Anika']);
    expect(controller.currentPlayer, 'Anika');
    expect(await controller.renamePlayer('Anika', 'RIAD'), isFalse);
    expect(await controller.renamePlayer('Ghost', 'X'), isFalse);
    expect(await controller.renamePlayer('Riad', 'riad'), isTrue);

    await controller.reorderPlayer(0, 2);
    expect(controller.players, <String>['Anika', 'riad']);

    await controller.setCurrentPlayer('Ghost');
    expect(controller.currentPlayer, 'Anika');
    await controller.setCurrentPlayer(null);
    expect(controller.currentPlayer, isNull);
    await controller.setCurrentPlayer('riad');
    await controller.removePlayer('riad');
    expect(controller.players, <String>['Anika']);
    expect(controller.currentPlayer, isNull);
    expect(store.stored!.players, <String>['Anika']);
  });

  test('long player names are trimmed to the limit', () async {
    await controller.addPlayer('x' * 100);
    expect(controller.players.single.length, SettingsController.maxPlayerNameLength);
  });

  test('saved calibrations per sport', () async {
    final SavedCalibration c = SavedCalibration(
      sport: Sport.cricketBowling,
      presetId: 'stumps',
      points: const <CalibrationPoint>[CalibrationPoint(Offset(0.1, 0.7), 0), CalibrationPoint(Offset(0.9, 0.7), 20.12)],
      zoomLinear: 0,
      savedAt: DateTime(2026, 11, 7),
    );
    await controller.saveCalibration(c);
    expect(controller.calibrationFor(Sport.cricketBowling), c);
    expect(controller.calibrationFor(Sport.footballKick), isNull);
    await controller.clearCalibration(Sport.cricketBowling);
    expect(controller.calibrationFor(Sport.cricketBowling), isNull);
    expect(store.stored!.savedCalibrations, isEmpty);
  });

  test('resetPreferences keeps players, onboarding and calibrations', () async {
    await controller.addPlayer('Riad', makeCurrent: true);
    await controller.setOnboardingDone(true);
    await controller.setUnit(SpeedUnit.mph);
    await controller.setSensitivity(0.1);
    await controller.resetPreferences();
    expect(controller.unit, SpeedUnit.kmh);
    expect(controller.settings.sensitivity, 0.5);
    expect(controller.players, <String>['Riad']);
    expect(controller.currentPlayer, 'Riad');
    expect(controller.onboardingDone, isTrue);
  });
}
