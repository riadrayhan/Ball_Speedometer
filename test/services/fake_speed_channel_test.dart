import 'dart:async';
import 'dart:typed_data';

import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/speed_event.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/models/video_info.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/speed_channel.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs a scripted live session on a fresh channel and returns every event.
List<SpeedEvent> runSession(int seed) {
  final List<SpeedEvent> events = <SpeedEvent>[];
  fakeAsync((FakeAsync async) {
    final FakeSpeedChannel channel = FakeSpeedChannel(seed: seed);
    final StreamSubscription<SpeedEvent> sub = channel.events.listen(events.add);
    channel.startCamera(const CameraConfig());
    async.flushMicrotasks();
    channel.configureEngine(sport: Sport.cricketBowling, sensitivity: 0.5);
    channel.setCalibration(DemoScene.calibrationPoints(Sport.cricketBowling));
    channel.setDetectionEnabled(true);
    async.elapse(const Duration(seconds: 12));
    channel.stopCamera();
    async.flushMicrotasks();
    sub.cancel();
    channel.dispose();
    async.flushMicrotasks();
  });
  return events;
}

void main() {
  test('is deterministic for a seed', () {
    final List<SpeedEvent> a = runSession(7);
    final List<SpeedEvent> b = runSession(7);
    final List<SpeedEvent> c = runSession(8);
    expect(a, isNotEmpty);
    expect(a, b);
    expect(a, isNot(equals(c)));
  });

  test('live session: camera states, stats, deliveries, measurement', () {
    final List<SpeedEvent> events = runSession(3);
    expect(events.first, const CameraStateEvent(state: CameraState.starting));
    expect((events[1] as CameraStateEvent).state, CameraState.running);
    expect((events[1] as CameraStateEvent).fps, 60);
    expect(events.last, const CameraStateEvent(state: CameraState.stopped));

    final List<StatsEvent> stats = events.whereType<StatsEvent>().toList();
    // 12 s at 2 Hz.
    expect(stats.length, inInclusiveRange(23, 24));
    expect(stats.first.stats.fps, closeTo(60, 1));

    final List<MeasurementEvent> measurements = events.whereType<MeasurementEvent>().toList();
    // First delivery at 2.5 s, then every 7 s -> 2 within 12 s.
    expect(measurements.length, 2);
    final Measurement m = measurements.first.toMeasurement(sport: Sport.cricketBowling)!;
    expect(m.releaseSpeedKmh, inInclusiveRange(112, 146));
    expect(m.averageSpeedKmh, lessThan(m.releaseSpeedKmh));
    expect(m.bounceIndex, isNotNull);
    expect(m.postBounceSpeedKmh, isNotNull);
    expect(m.track.length, m.pointsUsed);
    expect(m.confidence, inInclusiveRange(0.7, 0.96));
    for (final Offset p in m.track) {
      expect(p.dx, inInclusiveRange(0, 1));
      expect(p.dy, inInclusiveRange(0, 1));
    }

    // Track events grow, get confirmed, and are cleared after the measurement.
    final int mIndex = events.indexOf(measurements.first);
    final List<TrackEvent> before = events.sublist(0, mIndex).whereType<TrackEvent>().toList();
    expect(before.length, greaterThan(5));
    expect(before.last.confirmed, isTrue);
    expect(before.last.points.length, m.track.length);
    expect((events[mIndex + 1] as TrackEvent).isClear, isTrue);
  });

  test('emitDemoDelivery on demand and interruption', () {
    fakeAsync((FakeAsync async) {
      final FakeSpeedChannel channel = FakeSpeedChannel(autoDeliver: false);
      final List<SpeedEvent> events = <SpeedEvent>[];
      channel.events.listen(events.add);
      channel.startCamera(const CameraConfig(targetFps: 30));
      channel.configureEngine(sport: Sport.footballKick, sensitivity: 0.5);
      Map<String, Object?>? data;
      channel.emitDemoDelivery().then((Map<String, Object?>? d) => data = d);
      async.elapse(const Duration(seconds: 2));
      expect(data, isNotNull);
      expect(data!['bounceIndex'], isNull);
      expect(data!['warnings'], <String>['lowFps']);
      expect(channel.deliveries, 1);
      expect(events.whereType<MeasurementEvent>().length, 1);

      Map<String, Object?>? interrupted = <String, Object?>{};
      channel.emitDemoDelivery().then((Map<String, Object?>? d) => interrupted = d);
      async.elapse(const Duration(milliseconds: 100));
      expect(channel.isTracking, isTrue);
      channel.stopCamera();
      async.flushMicrotasks();
      expect(interrupted, isNull);
      expect(channel.isTracking, isFalse);
      channel.dispose();
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('permission flow', () async {
    final FakeSpeedChannel channel = FakeSpeedChannel(permission: CameraPermissionStatus.denied);
    expect(await channel.cameraPermissionStatus(), CameraPermissionStatus.denied);
    await expectLater(channel.startCamera(const CameraConfig()), throwsA(isA<SpeedChannelException>()));
    expect(await channel.requestCameraPermission(), CameraPermissionStatus.granted);
    channel.permission = CameraPermissionStatus.permanentlyDenied;
    expect(await channel.requestCameraPermission(), CameraPermissionStatus.permanentlyDenied);
    channel.dispose();
  });

  test('calibration validation and ROI', () async {
    final FakeSpeedChannel channel = FakeSpeedChannel(autoDeliver: false);
    expect((await channel.setCalibration(DemoScene.calibrationPoints(Sport.custom))).error, CalibrationErrors.noFrame);
    await channel.startCamera(const CameraConfig());
    expect((await channel.setCalibration(const <CalibrationPoint>[])).error, CalibrationErrors.tooFewPoints);
    expect(
      (await channel.setCalibration(const <CalibrationPoint>[
        CalibrationPoint(Offset(0.5, 0.5), 0),
        CalibrationPoint(Offset(0.51, 0.5), 10),
      ]))
          .error,
      CalibrationErrors.pointsTooClose,
    );
    expect(
      (await channel.setCalibration(const <CalibrationPoint>[
        CalibrationPoint(Offset(0.1, 0.5), 5),
        CalibrationPoint(Offset(0.9, 0.5), 5),
      ]))
          .error,
      CalibrationErrors.duplicateDistance,
    );
    expect(
      (await channel.setCalibration(const <CalibrationPoint>[
        CalibrationPoint(Offset(0.1, 0.5), 0),
        CalibrationPoint(Offset(0.9, 0.5), 10),
        CalibrationPoint(Offset(0.3, 0.5), 20),
      ]))
          .error,
      CalibrationErrors.nonMonotonic,
    );
    expect(
      (await channel.setCalibration(const <CalibrationPoint>[
        CalibrationPoint(Offset(0.5, 0.1), 0),
        CalibrationPoint(Offset(0.52, 0.9), 10),
      ]))
          .error,
      CalibrationErrors.axisTooVertical,
    );
    expect(channel.calibrated, isFalse);

    final CalibrationResult ok = await channel.setCalibration(DemoScene.calibrationPoints(Sport.cricketBowling));
    expect(ok.ok, isTrue);
    expect(ok.roi.length, 4);
    expect(ok.axisAngleDeg, closeTo(0, 1e-9));
    expect(ok.pixelsPerMeter, closeTo(0.72 * 1280 / 20.12, 1e-6));
    expect(ok.ballSizePx, closeTo(0.072 * ok.pixelsPerMeter, 1e-9));
    expect(ok.warnings, isEmpty);
    for (final Offset p in ok.roi) {
      expect(p.dx, inInclusiveRange(0, 1));
      expect(p.dy, inInclusiveRange(0, 1));
    }
    expect(channel.calibrated, isTrue);

    final CalibrationResult shortBase = await channel.setCalibration(const <CalibrationPoint>[
      CalibrationPoint(Offset(0.4, 0.7), 0),
      CalibrationPoint(Offset(0.5, 0.7), 20),
    ]);
    expect(shortBase.ok, isTrue);
    expect(shortBase.warnings, contains(CalibrationWarnings.shortBaseline));
    expect(shortBase.warnings, contains(CalibrationWarnings.ballTooSmall));
    channel.dispose();
  });

  test('zoom and settings mirrors', () async {
    final FakeSpeedChannel channel = FakeSpeedChannel(autoDeliver: false);
    expect(await channel.setZoom(0.5), 4.5);
    expect(await channel.setZoom(3), 8.0);
    await channel.configureEngine(sport: Sport.custom, sensitivity: 0.9, ballDiameterM: 0.06);
    expect(channel.sport, Sport.custom);
    expect(channel.ballDiameterM, 0.06);
    channel.dispose();
    await expectLater(channel.setZoom(0.1), throwsA(isA<SpeedChannelException>()));
  });

  group('video', () {
    test('open, frames are PNG, analyze with progress', () {
      fakeAsync((FakeAsync async) {
        final FakeSpeedChannel channel = FakeSpeedChannel();
        final List<double> progress = <double>[];
        channel.events.listen((SpeedEvent e) {
          if (e is VideoProgressEvent) progress.add(e.progress);
        });
        VideoInfo? info;
        channel.videoOpen('/clip.mp4').then((VideoInfo v) => info = v);
        async.flushMicrotasks();
        expect(info!.captureFps, FakeSpeedChannel.demoCaptureFps);
        expect(info!.timeStretched, isTrue);

        Uint8List? frame;
        channel.videoFrame(200, maxWidth: 320).then((Uint8List f) => frame = f);
        async.flushMicrotasks();
        expect(frame!.sublist(0, 8), <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

        VideoAnalysisResult? result;
        channel
            .videoAnalyze(
              points: DemoScene.calibrationPoints(Sport.cricketBowling),
              sport: Sport.cricketBowling,
              sensitivity: 0.5,
              captureFps: 240,
              startIndex: 0,
              endIndex: 479,
            )
            .then((VideoAnalysisResult r) => result = r);
        async.elapse(const Duration(seconds: 2));
        expect(result!.ok, isTrue);
        expect(progress.last, 1.0);
        expect(progress.length, 24);
        final Measurement m = result!.toMeasurement(sport: Sport.cricketBowling)!;
        // 20.12 m over 180 frames at 240 fps = 0.75 s -> ~96.6 km/h average.
        expect(m.averageSpeedKmh, closeTo(96.6, 1.0));
        expect(m.source, MeasurementSource.video);
        channel.dispose();
      });
    });

    test('cancel, bad frames, missing video, calibration errors', () {
      fakeAsync((FakeAsync async) {
        final FakeSpeedChannel channel = FakeSpeedChannel();
        VideoAnalysisResult? noVideo;
        channel
            .videoAnalyze(
              points: const <CalibrationPoint>[],
              sport: Sport.custom,
              sensitivity: 0.5,
              captureFps: 240,
              startIndex: 0,
              endIndex: 10,
            )
            .then((VideoAnalysisResult r) => noVideo = r);
        async.flushMicrotasks();
        expect(noVideo!.error, VideoAnalysisErrors.decodeError);

        channel.videoOpen('/clip.mp4');
        async.flushMicrotasks();
        Object? frameError;
        channel.videoFrame(9999, maxWidth: 100).catchError((Object e) {
          frameError = e;
          return Uint8List(0);
        });
        async.flushMicrotasks();
        expect(frameError, isA<SpeedChannelException>());

        VideoAnalysisResult? calibration;
        channel
            .videoAnalyze(
              points: const <CalibrationPoint>[CalibrationPoint(Offset(0.1, 0.5), 0)],
              sport: Sport.custom,
              sensitivity: 0.5,
              captureFps: 240,
              startIndex: 0,
              endIndex: 10,
            )
            .then((VideoAnalysisResult r) => calibration = r);
        async.flushMicrotasks();
        expect(calibration!.calibrationErrorCode, CalibrationErrors.tooFewPoints);

        VideoAnalysisResult? cancelled;
        channel
            .videoAnalyze(
              points: DemoScene.calibrationPoints(Sport.custom),
              sport: Sport.custom,
              sensitivity: 0.5,
              captureFps: 240,
              startIndex: 0,
              endIndex: 479,
            )
            .then((VideoAnalysisResult r) => cancelled = r);
        async.elapse(const Duration(milliseconds: 300));
        channel.videoCancel();
        async.flushMicrotasks();
        expect(cancelled!.cancelled, isTrue);

        VideoAnalysisResult? outside;
        channel
            .videoAnalyze(
              points: DemoScene.calibrationPoints(Sport.custom),
              sport: Sport.custom,
              sensitivity: 0.5,
              captureFps: 240,
              startIndex: 400,
              endIndex: 479,
            )
            .then((VideoAnalysisResult r) => outside = r);
        async.elapse(const Duration(seconds: 2));
        expect(outside!.error, VideoAnalysisErrors.noBallFound);
        channel.videoClose();
        channel.dispose();
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
