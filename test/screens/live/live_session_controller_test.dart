import 'dart:async';
import 'dart:ui' show Offset, Size;

import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/speed_event.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/live/live_strings.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/services/speed_channel.dart';
import 'package:ball_speedometer/state/live_session_controller.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';

/// A [FakeSpeedChannel] whose first camera start fails with `cameraInUse`.
class _FlakyCameraChannel extends FakeSpeedChannel {
  _FlakyCameraChannel() : super(autoDeliver: false);

  static const String code = 'cameraInUse';
  int failures = 1;

  @override
  Future<CameraStartResult> startCamera(CameraConfig config) async {
    if (failures > 0) {
      failures--;
      calls.add('startCamera');
      throw const SpeedChannelException(code, 'simulated failure');
    }
    return super.startCamera(config);
  }
}

/// One controller on a [TestHarness]. Everything is disposed by [close] (and
/// again, harmlessly, in tear-down when a test fails early).
class _Session {
  _Session({FakeSpeedChannel? channel, AppSettings? settings, this.sport = Sport.cricketBowling})
      : harness = TestHarness(channel: channel ?? FakeSpeedChannel(autoDeliver: false), settings: settings) {
    controller = LiveSessionController(
      sport: sport,
      channel: harness.channel,
      settings: harness.settings,
      history: harness.history,
      announcer: harness.announcer,
      clock: () => DateTime(2026, 11, 7, 18, 30),
    );
    addTearDown(close);
  }

  final TestHarness harness;
  final Sport sport;
  late final LiveSessionController controller;

  FakeSpeedChannel get channel => harness.channel;

  /// Starts and lets the preview "appear" so the camera starts.
  Future<void> open(WidgetTester tester) async {
    unawaited(controller.start());
    await tester.pump();
    controller.onPreviewCreated(-1);
    await tester.pump();
  }

  Future<CalibrationResult> calibrate(WidgetTester tester) async {
    controller
      ..addPoint(DemoScene.markStart)
      ..addPoint(DemoScene.markEnd);
    final CalibrationResult result = await controller.submitCalibration();
    await tester.pump();
    return result;
  }

  void close() {
    controller.dispose();
    harness.dispose();
  }
}

void main() {
  testWidgets('starts the camera only once the preview exists, then asks for calibration', (WidgetTester tester) async {
    final _Session s = _Session();
    unawaited(s.controller.start());
    await tester.pump();
    expect(s.controller.phase, LivePhase.initializing);
    expect(s.controller.permissionGranted, isTrue);
    expect(s.channel.calls, isNot(contains('startCamera')));

    s.controller.onPreviewCreated(-1);
    await tester.pump();
    expect(s.channel.cameraRunning, isTrue);
    expect(s.channel.sport, Sport.cricketBowling);
    expect(s.channel.calls, containsAllInOrder(<String>['startCamera', 'configureEngine', 'clearCalibration']));
    expect(s.channel.detectionEnabled, isFalse);
    expect(s.controller.phase, LivePhase.calibrating);
    expect(s.controller.cameraInfo?.viewAspect, closeTo(16 / 9, 1e-9));

    await tester.pump(const Duration(milliseconds: 600));
    expect(s.controller.stats, isNotNull);
    expect(s.controller.stats!.fps, greaterThan(50));
    s.close();
  });

  testWidgets('denied permission: the user can request it again and the camera starts', (WidgetTester tester) async {
    final _Session s = _Session(
      channel: FakeSpeedChannel(autoDeliver: false, permission: CameraPermissionStatus.denied, grantOnRequest: false),
    );
    await s.open(tester);
    expect(s.channel.calls, contains('requestCameraPermission'));
    expect(s.controller.phase, LivePhase.permission);
    expect(s.controller.permissionStatus, CameraPermissionStatus.denied);
    expect(s.channel.calls, isNot(contains('startCamera')));

    s.channel.grantOnRequest = true;
    await s.controller.requestPermission();
    await tester.pump();
    expect(s.controller.permissionGranted, isTrue);
    expect(s.channel.cameraRunning, isTrue);
    expect(s.controller.phase, LivePhase.calibrating);
    s.close();
  });

  testWidgets('permanently denied: opens the settings and re-checks when the app returns', (WidgetTester tester) async {
    final _Session s = _Session(
      channel: FakeSpeedChannel(autoDeliver: false, permission: CameraPermissionStatus.permanentlyDenied),
    );
    await s.open(tester);
    expect(s.controller.phase, LivePhase.permission);
    expect(s.controller.permissionStatus, CameraPermissionStatus.permanentlyDenied);

    await s.controller.openAppSettings();
    expect(s.channel.calls, contains('openAppSettings'));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    s.channel.permission = CameraPermissionStatus.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(s.controller.permissionGranted, isTrue);
    expect(s.channel.cameraRunning, isTrue);
    expect(s.controller.phase, LivePhase.calibrating);
    s.close();
  });

  testWidgets('a successful calibration arms detection and is saved with the zoom', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    expect(s.controller.addPoint(DemoScene.markStart), isTrue);
    expect(s.controller.addPoint(DemoScene.markEnd), isTrue);
    expect(s.controller.addPoint(const Offset(0.5, 0.5)), isFalse, reason: 'only two marks');
    expect(s.controller.canSubmitCalibration, isTrue);

    final CalibrationResult result = await s.controller.submitCalibration();
    await tester.pump();
    expect(result.ok, isTrue);
    expect(s.controller.phase, LivePhase.ready);
    expect(s.controller.isCalibrated, isTrue);
    expect(s.controller.calibrationSerial, 1);
    expect(s.controller.calibration!.roi, isNotEmpty);
    expect(s.controller.ballSizeVerdict, isNotNull);
    expect(s.channel.detectionEnabled, isTrue);
    expect(s.channel.calibrationPoints!.map((CalibrationPoint p) => p.meters), <double>[0, 20.12]);
    expect(s.channel.calls, contains('focusAt'));

    final SavedCalibration? saved = s.harness.settings.calibrationFor(Sport.cricketBowling);
    expect(saved, isNotNull);
    expect(saved!.presetId, DistancePreset.stumpsId);
    expect(saved.zoomLinear, 0);
    expect(saved.points.map((CalibrationPoint p) => p.position), <Offset>[DemoScene.markStart, DemoScene.markEnd]);
    expect(s.harness.settingsStore.stored?.calibrationFor(Sport.cricketBowling), isNotNull);
    s.close();
  });

  testWidgets('calibration errors are explained in plain language and cleared on edit', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);

    s.controller.addPoint(const Offset(0.5, 0.2));
    final CalibrationResult tooFew = await s.controller.submitCalibration();
    expect(tooFew.error, CalibrationErrors.tooFewPoints);
    expect(s.controller.calibrationError, CalibrationErrors.tooFewPoints);

    s.controller.addPoint(const Offset(0.52, 0.9));
    expect(s.controller.calibrationError, isNull);
    final CalibrationResult steep = await s.controller.submitCalibration();
    await tester.pump();
    expect(steep.ok, isFalse);
    expect(s.controller.calibrationError, CalibrationErrors.axisTooVertical);
    expect(s.controller.phase, LivePhase.calibrating);
    expect(s.channel.detectionEnabled, isFalse);
    expect(L10n.en.liveCalibrationErrorTitle(CalibrationErrors.axisTooVertical), 'Move the phone to the side of the pitch');
    expect(L10n.bn.liveCalibrationErrorTitle(CalibrationErrors.axisTooVertical), 'ফোনটি পিচের পাশে সরিয়ে রাখুন');

    s.controller.movePoint(1, const Offset(0.9, 0.25));
    expect(s.controller.calibrationError, isNull);
    s.controller.removeLast();
    expect(s.controller.points, hasLength(1));
    s.close();
  });

  testWidgets('warnings and the ball-size verdict come back with a short baseline', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    s.controller
      ..addPoint(const Offset(0.4, 0.7))
      ..addPoint(const Offset(0.6, 0.7));
    final CalibrationResult result = await s.controller.submitCalibration();
    expect(result.ok, isTrue);
    expect(result.warnings, containsAll(<String>[CalibrationWarnings.shortBaseline, CalibrationWarnings.ballTooSmall]));
    expect(s.controller.ballSizeVerdict, BallSizeVerdict.poor);
    expect(L10n.en.liveCalibrationWarning(CalibrationWarnings.ballTooSmall), contains('move closer or zoom in'));
    expect(BallSizeVerdict.fromPixels(3.5), BallSizeVerdict.fair);
    expect(BallSizeVerdict.fromPixels(6), BallSizeVerdict.good);
    s.close();
  });

  testWidgets('a measurement is stored, announced and added to the session', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.harness.settings.addPlayer('Taskin', makeCurrent: true);
    await s.open(tester);
    await s.calibrate(tester);

    final Future<Map<String, Object?>?> delivery = s.channel.emitDemoDelivery();
    await tester.pump(const Duration(milliseconds: 250));
    expect(s.controller.phase, LivePhase.tracking);
    expect(s.controller.liveTrack, isNotEmpty);
    expect(s.controller.liveTrackConfirmed, isTrue);

    await tester.pump(const Duration(seconds: 2));
    final Map<String, Object?>? sent = await delivery;
    expect(sent, isNotNull);
    await tester.pump();
    expect(s.controller.phase, LivePhase.result);
    expect(s.harness.history.length, 1);
    final Measurement m = s.harness.history.items.single;
    expect(m.source, MeasurementSource.live);
    expect(m.sport, Sport.cricketBowling);
    expect(m.playerName, 'Taskin');
    expect(m.speedKmh, sent!['speedKmh']);
    expect(s.controller.lastResult, m);
    expect(s.controller.lastResultIsPersonalBest, isFalse, reason: 'nothing to beat yet');
    expect(s.controller.session, <Measurement>[m]);
    expect(s.controller.sessionStats.count, 1);
    expect(s.controller.recentResults, <Measurement>[m]);
    expect(s.controller.resultSerial, 1);
    expect(s.controller.liveTrack, isEmpty);
    await tester.pump();
    expect(s.harness.speech.spoken, hasLength(1));
    expect(s.harness.hapticCount, 1);
    expect(s.harness.settings.settings.lastSport, Sport.cricketBowling);

    await tester.pump(const Duration(seconds: 4));
    expect(s.controller.phase, LivePhase.ready);

    // A second, faster delivery from the same player is a personal best.
    final Future<Map<String, Object?>?> second = s.channel.emitDemoDelivery();
    await tester.pump(const Duration(seconds: 2));
    final Map<String, Object?>? sent2 = await second;
    await tester.pump();
    expect(s.controller.session, hasLength(2));
    expect(s.controller.sessionStats.count, 2);
    final bool faster = (sent2!['releaseSpeedKmh']! as num) > (sent['releaseSpeedKmh']! as num);
    expect(s.controller.lastResultIsPersonalBest, faster);
    s.close();
  });

  testWidgets('measurement events are ignored while calibrating', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);
    s.controller.beginRecalibration();
    await tester.pump();
    expect(s.controller.phase, LivePhase.calibrating);
    expect(s.controller.isRecalibrating, isTrue);
    expect(s.controller.points, <Offset>[DemoScene.markStart, DemoScene.markEnd]);
    expect(s.channel.detectionEnabled, isFalse);

    await s.controller.cancelRecalibration();
    await tester.pump();
    expect(s.controller.phase, LivePhase.ready);
    expect(s.channel.detectionEnabled, isTrue);
    expect(s.harness.history.isEmpty, isTrue);
    s.close();
  });

  testWidgets('rejections show a transient hint and end tracking', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);

    s.channel.emitDemoRejection(reason: RejectedEvent.tooFast);
    await tester.pump();
    expect(s.controller.notice?.kind, LiveNoticeKind.rejected);
    expect(s.controller.notice?.code, RejectedEvent.tooFast);
    expect(s.controller.phase, LivePhase.ready);

    await tester.pump(const Duration(seconds: 4));
    expect(s.controller.notice, isNull);
    s.close();
  });

  testWidgets('changing the zoom clears the calibration', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);
    expect(s.channel.calibrated, isTrue);

    await s.controller.setZoom(0.3);
    await tester.pump();
    expect(s.controller.zoomLinear, 0.3);
    expect(s.channel.zoomLinear, 0.3);
    expect(s.controller.zoomRatio, closeTo(1 + 0.3 * 7, 1e-9));
    expect(s.controller.isCalibrated, isFalse);
    expect(s.controller.points, isEmpty);
    expect(s.controller.phase, LivePhase.calibrating);
    expect(s.controller.notice?.kind, LiveNoticeKind.zoomChanged);
    expect(s.channel.calibrated, isFalse);
    expect(s.channel.detectionEnabled, isFalse);

    // Zooming with no marks placed has nothing to clear.
    await tester.pump(const Duration(seconds: 5));
    await s.controller.setZoom(0.4);
    expect(s.controller.notice, isNull);
    s.close();
  });

  testWidgets('"Use last setup" applies the saved marks, distance and zoom', (WidgetTester tester) async {
    final SavedCalibration saved = SavedCalibration(
      sport: Sport.footballKick,
      presetId: DistancePreset.customId,
      points: const <CalibrationPoint>[
        CalibrationPoint(Offset(0.2, 0.72), 0),
        CalibrationPoint(Offset(0.8, 0.7), 16.5),
      ],
      zoomLinear: 0.25,
      savedAt: DateTime(2026, 11, 1),
    );
    final _Session s = _Session(
      sport: Sport.footballKick,
      settings: AppSettings(
        onboardingDone: true,
        demoMode: true,
        savedCalibrations: <String, SavedCalibration>{Sport.footballKick.key: saved},
      ),
    );
    expect(s.controller.preset.isCustom, isTrue, reason: 'the saved preset is pre-selected');
    expect(s.controller.customMeters, 16.5);
    await s.open(tester);
    expect(s.controller.savedCalibration, saved);

    final CalibrationResult? result = await s.controller.useLastSetup();
    await tester.pump();
    expect(result?.ok, isTrue);
    expect(s.controller.phase, LivePhase.ready);
    expect(s.channel.zoomLinear, 0.25);
    expect(s.controller.zoomLinear, 0.25);
    expect(s.channel.calibrationPoints!.last.meters, 16.5);
    expect(s.channel.sport, Sport.footballKick);
    s.close();
  });

  testWidgets('custom distance must be within range', (WidgetTester tester) async {
    final _Session s = _Session(sport: Sport.cricketThrow);
    expect(s.controller.preset.isCustom, isTrue);
    expect(s.controller.setCustomMeters(0.5), isFalse);
    expect(s.controller.setCustomMeters(151), isFalse);
    expect(s.controller.setCustomMeters(double.nan), isFalse);
    expect(s.controller.setCustomMeters(27.456), isTrue);
    expect(s.controller.calibrationDistanceM, 27.46);
    expect(s.controller.metersForMarker(0), 0);
    expect(s.controller.metersForMarker(1), 27.46);
    s.close();
  });

  testWidgets('backgrounding stops the camera; returning restarts it with the calibration', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(s.channel.cameraRunning, isTrue, reason: 'inactive (e.g. a dialog) keeps the camera');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(s.channel.cameraRunning, isFalse);
    expect(s.controller.isSuspended, isTrue);
    expect(s.controller.phase, LivePhase.initializing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(s.channel.cameraRunning, isTrue);
    expect(s.channel.calibrated, isTrue);
    expect(s.channel.detectionEnabled, isTrue);
    expect(s.controller.phase, LivePhase.ready);
    expect(s.controller.notice?.kind, LiveNoticeKind.calibrationRestored);
    s.close();
  });

  testWidgets('flash: toggles, goes off with the camera, and comes back after a restart', (WidgetTester tester) async {
    final _Session s = _Session();
    expect(s.controller.torchAvailable, isFalse, reason: 'no camera yet');
    await s.open(tester);
    expect(s.controller.torchAvailable, isTrue);
    expect(s.controller.torchOn, isFalse);

    await s.controller.toggleTorch();
    await tester.pump();
    expect(s.controller.torchOn, isTrue);
    expect(s.channel.torchOn, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(s.controller.torchOn, isFalse, reason: 'the torch goes off with the camera');
    expect(s.channel.torchOn, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(s.channel.cameraRunning, isTrue);
    expect(s.controller.torchOn, isTrue, reason: 'the choice is remembered on this screen');

    await s.controller.toggleTorch();
    await tester.pump();
    expect(s.controller.torchOn, isFalse);
    expect(s.channel.torchOn, isFalse);
    s.close();
  });

  testWidgets('a page on top suspends the camera without losing the marks', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    s.controller.addPoint(DemoScene.markStart);
    s.controller.previewLayoutChanged(const Size(800, 450));

    s.controller.suspendForNavigation();
    await tester.pump();
    expect(s.channel.cameraRunning, isFalse);
    s.controller.previewLayoutChanged(const Size(450, 800));
    s.controller.previewLayoutChanged(const Size(800, 450));

    s.controller.resumeAfterNavigation();
    await tester.pump();
    expect(s.channel.cameraRunning, isTrue);
    expect(s.controller.phase, LivePhase.calibrating);
    expect(s.controller.points, <Offset>[DemoScene.markStart]);

    // A real change of shape while measuring clears the marks.
    s.controller.previewLayoutChanged(const Size(800, 600));
    expect(s.controller.points, isEmpty);
    expect(s.controller.notice?.kind, LiveNoticeKind.layoutChanged);
    s.close();
  });

  testWidgets('camera settings changes restart the camera and keep the calibration', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);
    final int starts = s.channel.calls.where((String c) => c == 'startCamera').length;

    await s.harness.settings.setTargetFps(30);
    await s.harness.settings.setSensitivity(0.8);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(s.channel.calls.where((String c) => c == 'startCamera').length, starts + 1);
    expect(s.channel.cameraConfig.targetFps, 30);
    expect(s.channel.sensitivity, 0.8);
    expect(s.controller.phase, LivePhase.ready);
    expect(s.channel.calibrated, isTrue);
    expect(s.controller.notice, isNull, reason: 'a settings restart is not announced');

    await s.harness.settings.setSensitivity(0.3);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(s.channel.sensitivity, closeTo(0.3, 1e-9));
    expect(s.channel.calls.where((String c) => c == 'startCamera').length, starts + 1, reason: 'no restart');
    s.close();
  });

  testWidgets('a failed start shows the camera error; Retry recovers', (WidgetTester tester) async {
    final _Session s = _Session(channel: _FlakyCameraChannel());
    await s.open(tester);
    expect(s.controller.phase, LivePhase.cameraError);
    expect(s.controller.cameraError?.code, 'cameraInUse');
    expect(L10n.en.liveCameraErrorBody('cameraInUse'), contains('Another app'));

    s.controller.retry();
    await tester.pump();
    expect(s.controller.phase, LivePhase.calibrating);
    expect(s.controller.cameraError, isNull);
    expect(s.channel.cameraRunning, isTrue);
    s.close();
  });

  testWidgets('an unexpected camera stop becomes an interrupted error', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    // Stopped behind the controller's back (e.g. the native view went away).
    await s.channel.stopCamera();
    await tester.pump();
    expect(s.controller.phase, LivePhase.cameraError);
    expect(s.controller.cameraError?.code, LiveCameraError.interrupted);
    s.close();
  });

  testWidgets('discard removes a result and undo brings it back; tagging a player', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);
    final Future<Map<String, Object?>?> delivery = s.channel.emitDemoDelivery();
    await tester.pump(const Duration(seconds: 2));
    await delivery;
    await tester.pump();
    final Measurement m = s.controller.lastResult!;

    await s.harness.settings.addPlayer('Mustafiz');
    await s.controller.tagPlayer(m.id, 'Mustafiz');
    expect(s.controller.lastResult!.playerName, 'Mustafiz');
    expect(s.harness.history.byId(m.id)!.playerName, 'Mustafiz');

    final Measurement? removed = await s.controller.discard(m.id);
    expect(removed?.id, m.id);
    expect(s.controller.session, isEmpty);
    expect(s.controller.lastResult, isNull);
    expect(s.controller.phase, LivePhase.ready);
    expect(s.harness.history.isEmpty, isTrue);
    expect(s.harness.history.canUndo, isFalse);

    await s.controller.undoDiscard();
    expect(s.controller.session.single.id, m.id);
    expect(s.controller.lastResult?.id, m.id);
    expect(s.harness.history.byId(m.id)?.playerName, 'Mustafiz');
    expect(s.controller.discarded, isNull);

    await s.controller.tagPlayer(m.id, null);
    expect(s.harness.history.byId(m.id)!.playerName, isNull);
    s.close();
  });

  testWidgets('dispose stops the camera', (WidgetTester tester) async {
    final _Session s = _Session();
    await s.open(tester);
    await s.calibrate(tester);
    expect(s.channel.cameraRunning, isTrue);
    s.controller.dispose();
    await tester.pump();
    expect(s.channel.cameraRunning, isFalse);
    expect(s.channel.calls.last, 'stopCamera');
    s.close();
  });

  testWidgets('disposing during the start leaves the camera stopped', (WidgetTester tester) async {
    final _Session s = _Session();
    unawaited(s.controller.start());
    await tester.pump();
    s.controller.onPreviewCreated(-1);
    s.controller.dispose();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(s.channel.cameraRunning, isFalse);
    s.close();
  });
}
