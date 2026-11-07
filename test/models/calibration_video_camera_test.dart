import 'dart:convert';

import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/models/video_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('calibration', () {
    test('CalibrationPoint wire and parsing', () {
      const CalibrationPoint p = CalibrationPoint(Offset(0.1, 0.7), 20.12);
      expect(p.toWire(), <double>[0.1, 0.7, 20.12]);
      expect(CalibrationPoint.tryParse(p.toJson()), p);
      expect(CalibrationPoint.tryParse(<Object?>[0.1, 0.7, 20.12]), p);
      expect(CalibrationPoint.tryParse(<Object?>[0.1, 0.7]), isNull);
      expect(CalibrationPoint.tryParse('x'), isNull);
    });

    test('CalibrationResult.fromMap', () {
      final CalibrationResult ok = CalibrationResult.fromMap(const <Object?, Object?>{
        'ok': true,
        'roi': <Object?>[
          <Object?>[0, 0],
          <Object?>[1, 0.5],
        ],
        'ballSizePx': 4,
        'pixelsPerMeter': 45.5,
        'axisAngleDeg': 2.0,
        'warnings': <Object?>['shortBaseline'],
      });
      expect(ok.ok, isTrue);
      expect(ok.roi, const <Offset>[Offset(0, 0), Offset(1, 0.5)]);
      expect(ok.ballSizePx, 4.0);
      expect(ok.hasWarning(CalibrationWarnings.shortBaseline), isTrue);
      expect(ok.errorMessage(L10n.en), isNull);

      final CalibrationResult bad = CalibrationResult.fromMap(const <String, Object?>{'ok': false, 'error': 'pointsTooClose'});
      expect(bad.ok, isFalse);
      expect(bad.error, CalibrationErrors.pointsTooClose);
      expect(bad.errorMessage(L10n.bn), isNotEmpty);
      expect(CalibrationResult.fromMap(null).error, 'invalidResponse');
    });

    test('SavedCalibration JSON round trip', () {
      final SavedCalibration c = SavedCalibration(
        sport: Sport.footballKick,
        presetId: 'penalty',
        points: const <CalibrationPoint>[CalibrationPoint(Offset(0.2, 0.8), 0), CalibrationPoint(Offset(0.8, 0.75), 11)],
        zoomLinear: 0.25,
        savedAt: DateTime.fromMillisecondsSinceEpoch(1762500000000),
      );
      final SavedCalibration back =
          SavedCalibration.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>);
      expect(back, c);
      expect(back.preset.meters, 11.0);
      expect(SavedCalibration.tryFromJson(<String, Object?>{'sport': 'custom'}), isNull);
      expect(() => SavedCalibration.fromJson(const <String, Object?>{}), throwsFormatException);
    });

    test('every error and warning code has a message', () {
      for (final String code in <String>[
        CalibrationErrors.tooFewPoints,
        CalibrationErrors.pointsTooClose,
        CalibrationErrors.duplicateDistance,
        CalibrationErrors.nonMonotonic,
        CalibrationErrors.axisTooVertical,
        CalibrationErrors.noFrame,
        'whatever',
      ]) {
        expect(CalibrationErrors.message(code, L10n.en), isNotEmpty);
        expect(CalibrationErrors.message(code, L10n.bn), isNotEmpty);
      }
      expect(CalibrationWarnings.message(CalibrationWarnings.ballTooSmall, L10n.en), contains('small'));
    });
  });

  group('camera info', () {
    test('permission and state wire values', () {
      expect(CameraPermissionStatus.fromWire('granted'), CameraPermissionStatus.granted);
      expect(CameraPermissionStatus.fromWire('permanentlyDenied'), CameraPermissionStatus.permanentlyDenied);
      expect(CameraPermissionStatus.fromWire(null), CameraPermissionStatus.denied);
      expect(CameraState.fromWire('stopped'), CameraState.stopped);
    });

    test('CameraStartResult.fromMap', () {
      final CameraStartResult r = CameraStartResult.fromMap(const <Object?, Object?>{
        'fps': 60,
        'resolution': '1280x720',
        'manualExposureSupported': true,
        'fpsRanges': <Object?>[
          <Object?>[15, 30],
          <Object?>[60, 60],
          <Object?>[120.0, 120.0],
          'bad',
        ],
        'viewAspect': 1.7777,
      });
      expect(r.fps, 60);
      expect(r.fpsRanges, const <FpsRange>[FpsRange(15, 30), FpsRange(60, 60), FpsRange(120, 120)]);
      expect(r.maxFixedFps, 120);
      expect(r.viewAspect, 1.7777);
      expect(CameraStartResult.fromMap(const <String, Object?>{'viewAspect': -1}).viewAspect, closeTo(16 / 9, 1e-9));
    });

    test('CameraConfig wire args are sanitized', () {
      expect(const CameraConfig(targetFps: 45, resolution: '4k', lighting: 'moon').toWire(), <String, Object?>{
        'targetFps': 0,
        'resolution': '720p',
        'motionFreeze': true,
        'lighting': 'outdoor',
      });
    });
  });

  group('video', () {
    test('VideoInfo.fromMap', () {
      final VideoInfo v = VideoInfo.fromMap(const <Object?, Object?>{
        'frameCount': 480,
        'durationMs': 16000,
        'width': 1280,
        'height': 720,
        'rotation': 90,
        'captureFps': 240,
        'captureFpsSource': 'samsung',
        'fileFps': 30.0,
        'timeStretched': true,
        'supported': true,
      });
      expect(v.captureFps, 240.0);
      expect(v.captureFpsSource, CaptureFpsSource.samsung);
      expect(v.needsCaptureFpsInput, isFalse);
      expect(v.aspectRatio, closeTo(16 / 9, 1e-9));
      expect(v.duration, const Duration(seconds: 16));
      expect(v.realSecondsBetween(0, 240, 240), 1.0);

      final VideoInfo unknown = VideoInfo.fromMap(const <String, Object?>{'captureFps': null, 'captureFpsSource': null});
      expect(unknown.needsCaptureFpsInput, isTrue);
      expect(unknown.captureFpsSource, isNull);
      expect(VideoInfo.fromMap(const <String, Object?>{'captureFps': 960}).likelyInterpolated, isTrue);
    });

    test('VideoAnalysisResult.fromMap', () {
      final VideoAnalysisResult ok = VideoAnalysisResult.fromMap(const <Object?, Object?>{
        'ok': true,
        'measurement': <Object?, Object?>{'speedKmh': 101, 'confidence': 0.9},
        'firstFrame': 10,
        'lastFrame': 60.0,
      });
      expect(ok.ok, isTrue);
      expect(ok.lastFrame, 60);
      final Measurement? m = ok.toMeasurement(sport: Sport.cricketBowling, playerName: 'P');
      expect(m!.source, MeasurementSource.video);
      expect(m.speedKmh, 101);

      final VideoAnalysisResult cal =
          VideoAnalysisResult.fromMap(const <String, Object?>{'ok': false, 'error': 'calibration:nonMonotonic', 'detail': 'x'});
      expect(cal.isCalibrationError, isTrue);
      expect(cal.calibrationErrorCode, 'nonMonotonic');
      expect(cal.errorMessage(L10n.en), CalibrationErrors.message('nonMonotonic', L10n.en));
      expect(cal.toMeasurement(sport: Sport.custom), isNull);

      expect(VideoAnalysisResult.fromMap(const <String, Object?>{'ok': false, 'error': 'cancelled'}).cancelled, isTrue);
      expect(VideoAnalysisResult.fromMap(const <String, Object?>{'ok': true}).ok, isFalse);
      expect(VideoAnalysisResult.fromMap('nope').error, 'invalidResponse');
    });
  });
}
