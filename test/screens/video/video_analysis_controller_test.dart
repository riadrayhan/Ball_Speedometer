import 'dart:typed_data';

import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/models/video_info.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/history_store.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/services/speed_channel.dart';
import 'package:ball_speedometer/services/video_picker.dart';
import 'package:ball_speedometer/state/history_controller.dart';
import 'package:ball_speedometer/state/settings_controller.dart';
import 'package:ball_speedometer/state/video_analysis_controller.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'video_test_support.dart';

/// Controller wired to in-memory stores and a fake channel.
class _Env {
  _Env({
    FakeSpeedChannel? channel,
    VideoPickFunction? pick,
    AppSettings? settings,
    Sport sport = Sport.cricketBowling,
  }) : channel = channel ?? FakeSpeedChannel(autoDeliver: false) {
    this.settings = SettingsController(
      store: MemorySettingsStore(),
      initial: settings ?? AppSettings(onboardingDone: true, players: const <String>['Taskin'], currentPlayer: 'Taskin'),
    );
    history = HistoryController(store: MemoryHistoryStore());
    controller = VideoAnalysisController(
      channel: this.channel,
      settings: this.settings,
      history: history,
      sport: sport,
      pickVideo: pick ?? () async => const VideoPickResult.picked('/storage/clip.mp4'),
      frameMaxWidth: 320,
    );
  }

  final FakeSpeedChannel channel;
  late final SettingsController settings;
  late final HistoryController history;
  late final VideoAnalysisController controller;

  /// Opens the demo clip (240 fps, 480 frames) and lets frames load.
  void open(FakeAsync async) {
    controller.pickVideo();
    async.flushMicrotasks();
  }

  void dispose() {
    controller.dispose();
    channel.dispose();
  }
}

void main() {
  group('ManualSpeedResult', () {
    test('17.68 m over 109 frames at 240 fps is ~140.1 km/h with a ±1-frame-per-end margin', () {
      final ManualSpeedResult r = ManualSpeedResult.compute(distanceM: 17.68, frames: 109, captureFps: 240)!;
      // 17.68 m / (109 / 240 s) = 38.93 m/s = 140.14 km/h.
      expect(r.speedKmh, closeTo(140.14, 0.01));
      expect(r.seconds, closeTo(0.45417, 1e-5));
      // Worst case 107 frames: 142.76 km/h -> margin 2.62 km/h (~1.9 %).
      expect(r.errorMarginKmh, closeTo(2.62, 0.01));
      expect(r.confidence, closeTo(0.925, 0.005));
      expect(ConfidenceLevel.fromConfidence(r.confidence), ConfidenceLevel.high);
      expect(r.implausible, isFalse);

      final Measurement m = r.toMeasurement(sport: Sport.cricketBowling, playerName: ' Taskin ', id: 'x');
      expect(m.source, MeasurementSource.manual);
      expect(m.speedKmh, r.speedKmh);
      expect(m.releaseSpeedKmh, r.speedKmh);
      expect(m.averageSpeedKmh, r.speedKmh);
      expect(m.pointsUsed, 2);
      expect(m.fps, 240);
      expect(m.distanceM, 17.68);
      expect(m.flightTimeMs, closeTo(454.17, 0.01));
      expect(m.errorMarginKmh, r.errorMarginKmh);
      expect(m.playerName, 'Taskin');
      expect(m.warnings, isEmpty);
      expect(Measurement.fromJson(m.toJson()), m);
    });

    test('confidence follows the frame rate; low rates and typed-in rates are capped', () {
      expect(ManualSpeedResult.fpsConfidence(30), closeTo(0.5, 1e-9));
      expect(ManualSpeedResult.fpsConfidence(60), closeTo(0.7, 1e-9));
      expect(ManualSpeedResult.fpsConfidence(120), closeTo(0.85, 1e-9));
      expect(ManualSpeedResult.fpsConfidence(240), closeTo(0.95, 1e-9));
      expect(ManualSpeedResult.fpsConfidence(960), 0.95);

      // Same delivery at 30 fps: ~14 frames -> ±17 % -> low confidence, lowFps warning.
      final ManualSpeedResult low = ManualSpeedResult.compute(distanceM: 17.68, frames: 14, captureFps: 30)!;
      expect(low.confidence, lessThan(ConfidenceLevel.mediumThreshold));
      expect(low.toMeasurement(sport: Sport.cricketBowling).warnings, <String>[MeasurementWarnings.lowFps]);

      final ManualSpeedResult typed =
          ManualSpeedResult.compute(distanceM: 17.68, frames: 109, captureFps: 240, fpsFromMetadata: false)!;
      expect(typed.confidence, 0.8);
      final ManualSpeedResult interpolated = ManualSpeedResult.compute(distanceM: 17.68, frames: 436, captureFps: 960)!;
      expect(interpolated.confidence, 0.6);
    });

    test('rejects unusable inputs and flags implausible speeds', () {
      expect(ManualSpeedResult.compute(distanceM: 0, frames: 100, captureFps: 240), isNull);
      expect(ManualSpeedResult.compute(distanceM: 10, frames: 2, captureFps: 240), isNull);
      expect(ManualSpeedResult.compute(distanceM: 10, frames: 100, captureFps: 0), isNull);
      expect(ManualSpeedResult.compute(distanceM: double.nan, frames: 100, captureFps: 240), isNull);
      // 20.12 m in 5 frames at 30 fps would be ~435 km/h.
      expect(ManualSpeedResult.compute(distanceM: 20.12, frames: 5, captureFps: 30)!.implausible, isTrue);
    });
  });

  group('VideoFrameCache', () {
    test('evicts the least recently used frame', () {
      final VideoFrameCache cache = VideoFrameCache(capacity: 3);
      for (final int i in <int>[1, 2, 3]) {
        cache.put(i, Uint8List.fromList(<int>[i]));
      }
      expect(cache.get(1), isNotNull); // 1 is now most recent
      cache.put(4, Uint8List.fromList(<int>[4]));
      expect(cache.contains(2), isFalse);
      expect(cache.indices, <int>[3, 1, 4]);
      cache.put(3, Uint8List.fromList(<int>[30]));
      expect(cache.indices, <int>[1, 4, 3]);
      expect(cache.get(3), <int>[30]);
      cache.clear();
      expect(cache.length, 0);
    });
  });

  group('opening and capture fps', () {
    test('picks, opens and pre-fills the rate from metadata; analysis waits for confirmation', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        expect(c.loadState, VideoLoadState.empty);
        env.open(async);
        expect(c.loadState, VideoLoadState.ready);
        expect(c.videoPath, '/storage/clip.mp4');
        expect(c.frameCount, FakeSpeedChannel.demoFrameCount);
        expect(c.selectedFps, 240);
        expect(c.fpsConfirmed, isFalse);
        expect(c.captureFps, isNull);
        expect(c.fpsWarnings, isEmpty);
        expect(c.analyzeBlockers, contains(AnalyzeBlocker.fpsNotConfirmed));
        expect(c.manualIssue, ManualIssue.fpsNotConfirmed);
        expect(c.rangeStart, 0);
        expect(c.rangeEnd, 479);

        c.confirmFps();
        expect(c.captureFps, 240);
        expect(c.fpsFromMetadata, isTrue);
        expect(c.analyzeBlockers, isNot(contains(AnalyzeBlocker.fpsNotConfirmed)));

        c.editFps();
        expect(c.fpsConfirmed, isFalse);
        c.selectFps(120);
        c.confirmFps();
        expect(c.captureFps, 120);
        expect(c.fpsFromMetadata, isFalse);
        env.dispose();
      });
    });

    test('no metadata on a 30 fps file: ask, warn about re-encoding, never assume', () {
      fakeAsync((FakeAsync async) {
        final ConfigurableVideoChannel channel = ConfigurableVideoChannel(info: reencodedInfo);
        final _Env env = _Env(channel: channel);
        final VideoAnalysisController c = env.controller;
        env.open(async);
        expect(c.selectedFps, isNull);
        expect(c.fpsWarnings, <CaptureFpsWarning>[CaptureFpsWarning.noMetadata, CaptureFpsWarning.likelyReencoded]);
        c.confirmFps();
        expect(c.fpsConfirmed, isFalse, reason: 'nothing selected yet');

        c.selectFps(5); // below the accepted range
        expect(c.selectedFps, isNull);
        c.selectFps(960);
        expect(c.fpsWarnings, contains(CaptureFpsWarning.likelyInterpolated));
        c.selectFps(240);
        expect(c.fpsWarnings, isNot(contains(CaptureFpsWarning.likelyInterpolated)));
        c.confirmFps();
        expect(c.captureFps, 240);
        expect(c.fpsFromMetadata, isFalse);
        env.dispose();
      });
    });

    test('warns when the chosen rate is below the file rate', () {
      fakeAsync((FakeAsync async) {
        final ConfigurableVideoChannel channel = ConfigurableVideoChannel(
          info: const VideoInfo(
            frameCount: 480,
            durationMs: 8000,
            width: 1920,
            height: 1080,
            rotation: 90,
            fileFps: 60,
            timeStretched: false,
            supported: true,
          ),
        );
        final _Env env = _Env(channel: channel);
        env.open(async);
        env.controller.selectFps(30);
        expect(env.controller.fpsWarnings, <CaptureFpsWarning>[
          CaptureFpsWarning.noMetadata,
          CaptureFpsWarning.belowFileRate,
        ]);
        env.dispose();
      });
    });

    test('unsupported devices, open failures, too-short clips and picker outcomes', () {
      fakeAsync((FakeAsync async) {
        final ConfigurableVideoChannel channel = ConfigurableVideoChannel(
          info: const VideoInfo(
            frameCount: 300,
            durationMs: 10000,
            width: 1280,
            height: 720,
            rotation: 0,
            fileFps: 30,
            timeStretched: false,
            supported: false,
          ),
        );
        VideoPickResult next = const VideoPickResult.cancelled();
        final _Env env = _Env(channel: channel, pick: () async => next);
        final VideoAnalysisController c = env.controller;

        c.pickVideo();
        async.flushMicrotasks();
        expect(c.loadState, VideoLoadState.empty);
        expect(c.pickErrorCode, isNull);

        next = const VideoPickResult.failed('already_active');
        c.pickVideo();
        async.flushMicrotasks();
        expect(c.pickErrorCode, isNull);

        next = const VideoPickResult.failed('photo_access_denied');
        c.pickVideo();
        async.flushMicrotasks();
        expect(c.pickErrorCode, 'photo_access_denied');

        next = const VideoPickResult.picked('/clip.mp4');
        c.pickVideo();
        async.flushMicrotasks();
        expect(c.loadState, VideoLoadState.unsupported);
        expect(channel.calls.last, 'videoClose');

        channel.info = const VideoInfo(
          frameCount: 1,
          durationMs: 33,
          width: 1280,
          height: 720,
          rotation: 0,
          fileFps: 30,
          timeStretched: false,
          supported: true,
        );
        c.openVideo('/one.mp4');
        async.flushMicrotasks();
        expect(c.loadState, VideoLoadState.failed);
        expect(c.openErrorCode, VideoErrorCodes.tooShort);

        channel.openError = const SpeedChannelException('openFailed', 'bad file');
        c.openVideo('/bad.mp4');
        async.flushMicrotasks();
        expect(c.loadState, VideoLoadState.failed);
        expect(c.openErrorCode, 'openFailed');
        env.dispose();
      });
    });
  });

  group('frames', () {
    test('shows frame 0, prefetches neighbours, keeps the old frame while loading', () {
      fakeAsync((FakeAsync async) {
        final ConfigurableVideoChannel channel = ConfigurableVideoChannel();
        final _Env env = _Env(channel: channel);
        final VideoAnalysisController c = env.controller;
        env.open(async);
        expect(c.shownFrameIndex, 0);
        expect(c.frameBytes, isNotNull);
        expect(c.frameLoading, isFalse);
        expect(<int>[for (int i = 0; i < 4; i++) if (c.isFrameCached(i)) i], <int>[0, 1, 2, 3]);

        c.seek(1); // cached: immediate
        expect(c.shownFrameIndex, 1);

        final Uint8List? before = c.frameBytes;
        channel.requestedFrames.clear();
        c.seek(200);
        // The fake answers synchronously; the result is delivered on the next microtask.
        expect(c.frameLoading, isTrue);
        expect(c.frameBytes, same(before));
        async.flushMicrotasks();
        expect(c.shownFrameIndex, 200);
        expect(channel.requestedFrames.first, 200);
        expect(channel.requestedFrames, containsAll(<int>[201, 199, 202, 203, 198]));

        c.step(-500);
        expect(c.frameIndex, 0);
        c.step(10000);
        expect(c.frameIndex, 479);
        async.flushMicrotasks();
        expect(c.realTimeAt(240), const Duration(seconds: 1));
        env.dispose();
      });
    });

    test('a failing frame reports an error and can be retried', () {
      fakeAsync((FakeAsync async) {
        final ConfigurableVideoChannel channel = ConfigurableVideoChannel(failingFrames: <int>{50});
        final _Env env = _Env(channel: channel);
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.seek(50);
        async.flushMicrotasks();
        expect(c.frameErrorCode, 'decodeFailed');
        expect(c.frameLoading, isFalse);
        channel.failingFrames.clear();
        c.retryFrame();
        async.flushMicrotasks();
        expect(c.frameErrorCode, isNull);
        expect(c.shownFrameIndex, 50);
        env.dispose();
      });
    });

    test('slow preview plays at a fraction of real time and stops at the end', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.confirmFps();
        // 240 fps at 1/8 real time = 30 frames per second on screen.
        expect(c.playbackRate, 0.125);
        expect(c.playbackInterval.inMicroseconds, closeTo(33333, 1));
        c.play();
        expect(c.isPlaying, isTrue);
        async.elapse(const Duration(seconds: 1));
        expect(c.frameIndex, inInclusiveRange(25, 30));
        c.pause();
        final int at = c.frameIndex;
        async.elapse(const Duration(seconds: 1));
        expect(c.frameIndex, at);

        c.cyclePlaybackRate();
        expect(c.playbackRate, 0.0625);
        c.cyclePlaybackRate();
        expect(c.playbackRate, 0.25);

        c.seek(470);
        async.flushMicrotasks();
        c.play();
        async.elapse(const Duration(seconds: 2));
        expect(c.frameIndex, 479);
        expect(c.isPlaying, isFalse);
        env.dispose();
      });
    });
  });

  group('auto mode', () {
    void calibrate(VideoAnalysisController c) {
      c.confirmFps();
      c.tapFrame(DemoScene.markStart);
      c.tapFrame(DemoScene.markEnd);
    }

    test('analyses with progress and returns a video measurement over the tracked frames', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        expect(c.analyzeBlockers, <AnalyzeBlocker>[AnalyzeBlocker.fpsNotConfirmed, AnalyzeBlocker.marksMissing]);
        calibrate(c);
        expect(c.calibrationPoints, <CalibrationPoint>[
          const CalibrationPoint(DemoScene.markStart, 0),
          const CalibrationPoint(DemoScene.markEnd, 20.12),
        ]);
        expect(c.canAnalyze, isTrue);

        final List<double> progress = <double>[];
        c.addListener(() {
          if (c.isAnalyzing) progress.add(c.progress);
        });
        c.analyze();
        expect(c.autoState, AutoAnalysisState.running);
        expect(c.marksLocked, isTrue);
        async.elapse(const Duration(milliseconds: 600));
        expect(c.progress, inExclusiveRange(0.3, 0.7));
        async.elapse(const Duration(seconds: 1));

        expect(c.autoState, AutoAnalysisState.done);
        final Measurement m = c.autoMeasurement!;
        expect(m.source, MeasurementSource.video);
        expect(m.sport, Sport.cricketBowling);
        expect(m.playerName, 'Taskin');
        // 20.12 m over frames 150..330 at 240 fps = 0.75 s -> ~96.6 km/h average.
        expect(m.averageSpeedKmh, closeTo(96.6, 1.0));
        expect(m.track, isNotEmpty);
        expect(c.autoResult!.firstFrame, FakeSpeedChannel.demoFlightFirstFrame);
        expect(c.autoResult!.lastFrame, FakeSpeedChannel.demoFlightLastFrame);
        expect(c.frameIndex, FakeSpeedChannel.demoFlightFirstFrame, reason: 'jumps to the first tracked frame');
        expect(progress, isNotEmpty);
        for (int i = 1; i < progress.length; i++) {
          expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
        }
        expect(c.result, m);

        // Marks are locked while a result is shown.
        c.tapFrame(const Offset(0.5, 0.5));
        expect(c.marks, <Offset>[DemoScene.markStart, DemoScene.markEnd]);
        c.editMarks();
        expect(c.autoMeasurement, isNull);
        c.tapFrame(const Offset(0.8, 0.69));
        expect(c.marks.last, const Offset(0.8, 0.69), reason: 'moves the nearest mark');
        env.dispose();
      });
    });

    test('no ball in the range -> noBallFound; bad marks -> calibration error', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        calibrate(c);
        c.setRangeStart(400);
        expect(c.rangeStart, 400);
        expect(c.rangeEnd, 479);
        c.analyze();
        async.elapse(const Duration(seconds: 2));
        expect(c.autoState, AutoAnalysisState.failed);
        expect(c.autoErrorCode, VideoAnalysisErrors.noBallFound);
        expect(c.calibrationErrorCode, isNull);
        expect(c.autoMeasurement, isNull);
        expect(c.marksLocked, isFalse);

        c.resetRange();
        c.clearMarks();
        c.tapFrame(const Offset(0.50, 0.70));
        c.tapFrame(const Offset(0.51, 0.70)); // ~13 px apart at 1280x720
        c.analyze();
        async.flushMicrotasks();
        expect(c.autoState, AutoAnalysisState.failed);
        expect(c.calibrationErrorCode, CalibrationErrors.pointsTooClose);
        env.dispose();
      });
    });

    test('cancel ends the analysis without an error', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        calibrate(c);
        c.analyze();
        async.elapse(const Duration(milliseconds: 300));
        c.cancelAnalysis();
        expect(c.autoState, AutoAnalysisState.cancelling);
        async.flushMicrotasks();
        expect(c.autoState, AutoAnalysisState.idle);
        expect(c.lastAnalysisCancelled, isTrue);
        expect(c.autoErrorCode, isNull);
        expect(env.channel.calls, contains('videoCancel'));
        async.elapse(const Duration(seconds: 2));
        expect(c.autoMeasurement, isNull);
        env.dispose();
      });
    });

    test('a different confirmed rate or range invalidates the result', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        calibrate(c);
        c.analyze();
        async.elapse(const Duration(seconds: 2));
        expect(c.autoMeasurement, isNotNull);
        c.editFps();
        c.selectFps(240);
        c.confirmFps();
        expect(c.autoMeasurement, isNotNull, reason: 'same rate keeps the result');
        c.editFps();
        c.selectFps(120);
        c.confirmFps();
        expect(c.autoMeasurement, isNull);

        c.analyze();
        async.elapse(const Duration(seconds: 2));
        expect(c.autoMeasurement!.fps, 120);
        c.setRangeEnd(300);
        expect(c.autoMeasurement, isNull);
        env.dispose();
      });
    });

    test('range keeps a minimum span', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.setRangeStart(478);
        expect(c.rangeEnd - c.rangeStart, VideoAnalysisController.minRangeFrames);
        expect(c.rangeEnd, 479);
        c.setRangeEnd(3);
        expect(c.rangeStart, 0);
        expect(c.rangeEnd, VideoAnalysisController.minRangeFrames);
        expect(c.hasCustomRange, isTrue);
        c.resetRange();
        expect(c.hasCustomRange, isFalse);
        env.dispose();
      });
    });
  });

  group('manual mode', () {
    test('release and arrival frames give distance / time, saved for the current player', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.setMode(VideoAnalysisMode.manual);
        expect(c.manualPreset.id, DistancePreset.creasesId, reason: 'bowling starts with crease to crease');
        expect(c.manualPresets.map((DistancePreset p) => p.id), <String>['creases', 'stumps', 'custom']);
        expect(c.manualDistanceM, 17.68);

        c.seek(100);
        c.markRelease();
        expect(c.manualIssue, ManualIssue.fpsNotConfirmed);
        c.confirmFps();
        expect(c.manualIssue, ManualIssue.arrivalMissing);
        c.seek(209);
        c.markArrival();
        expect(c.manualFrameSpan, 109);
        expect(c.manualIssue, isNull);

        final ManualSpeedResult r = c.manualResult!;
        expect(r.speedKmh, closeTo(140.14, 0.01));
        expect(r.errorMarginKmh, closeTo(2.62, 0.01));
        final Measurement m = c.manualMeasurement!;
        expect(c.manualMeasurement, same(m), reason: 'stable while inputs are unchanged');
        expect(m.source, MeasurementSource.manual);
        expect(m.pointsUsed, 2);
        expect(m.releaseSpeedKmh, m.averageSpeedKmh);
        expect(c.result, m);
        expect(c.hasUnsavedResult, isTrue);

        VideoSaveOutcome? outcome;
        c.saveResult().then((VideoSaveOutcome? o) => outcome = o);
        async.flushMicrotasks();
        expect(outcome!.measurement.playerName, 'Taskin');
        expect(outcome!.personalBest, isFalse, reason: 'nothing earlier to beat');
        expect(env.history.items.single.id, m.id);
        expect(env.history.items.single.source, MeasurementSource.manual);
        expect(c.isResultSaved, isTrue);
        expect(c.hasUnsavedResult, isFalse);
        VideoSaveOutcome? again;
        c.saveResult().then((VideoSaveOutcome? o) => again = o);
        async.flushMicrotasks();
        expect(again, isNull);
        expect(env.history.length, 1);

        // Stumps preset on the same frames: a new, faster result that beats the first.
        c.setManualPreset(DistancePreset.stumpsId);
        expect(c.manualDistanceM, 20.12);
        expect(c.isResultSaved, isFalse);
        c.saveResult().then((VideoSaveOutcome? o) => outcome = o);
        async.flushMicrotasks();
        expect(outcome!.personalBest, isTrue);
        expect(env.history.length, 2);

        c.setManualCustomDistance(15);
        expect(c.manualPreset.isCustom, isTrue);
        expect(c.manualDistanceM, 15);
        c.setManualCustomDistance(0.1); // ignored
        expect(c.manualDistanceM, 15);
        env.dispose();
      });
    });

    test('reversed or too-close frames are explained, not computed', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.confirmFps();
        c.markRelease(200);
        c.markArrival(150);
        expect(c.manualIssue, ManualIssue.arrivalBeforeRelease);
        expect(c.manualResult, isNull);
        c.markArrival(202);
        expect(c.manualIssue, ManualIssue.tooFewFrames);
        c.markArrival(9999);
        expect(c.arrivalFrame, 479);
        c.clearManualMarks();
        expect(c.manualIssue, ManualIssue.releaseMissing);
        env.dispose();
      });
    });
  });

  group('lifecycle', () {
    test('dispose closes the video (and cancels a running analysis)', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        expect(env.channel.openVideo, isNotNull);
        c.confirmFps();
        c.tapFrame(DemoScene.markStart);
        c.tapFrame(DemoScene.markEnd);
        c.analyze();
        async.elapse(const Duration(milliseconds: 200));
        c.play();
        c.dispose();
        async.flushMicrotasks();
        expect(env.channel.calls, containsAllInOrder(<String>['videoCancel', 'videoClose']));
        expect(env.channel.openVideo, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(async.pendingTimers, isEmpty);
        env.channel.dispose();
      });
    });

    test('opening another clip closes the previous one and resets the session', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.confirmFps();
        c.tapFrame(DemoScene.markStart);
        c.markRelease(10);
        env.channel.calls.clear();
        c.openVideo('/other.mp4');
        async.flushMicrotasks();
        expect(env.channel.calls.take(2), <String>['videoClose', 'videoOpen']);
        expect(c.loadState, VideoLoadState.ready);
        expect(c.fpsConfirmed, isFalse);
        expect(c.marks, isEmpty);
        expect(c.releaseFrame, isNull);
        expect(c.videoPath, '/other.mp4');

        c.closeVideo();
        async.flushMicrotasks();
        expect(c.loadState, VideoLoadState.empty);
        expect(env.channel.openVideo, isNull);
        env.dispose();
      });
    });

    test('changing the sport resets presets and the result', () {
      fakeAsync((FakeAsync async) {
        final _Env env = _Env();
        final VideoAnalysisController c = env.controller;
        env.open(async);
        c.setSport(Sport.footballKick);
        expect(c.autoPreset.id, DistancePreset.penaltyId);
        expect(c.manualPreset.id, DistancePreset.penaltyId);
        expect(c.autoDistanceM, 11);
        c.setAutoCustomDistance(9.15);
        expect(c.autoPreset.isCustom, isTrue);
        expect(c.autoDistanceM, 9.15);
        env.dispose();
      });
    });
  });
}
