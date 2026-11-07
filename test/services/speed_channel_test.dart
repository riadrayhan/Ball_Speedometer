import 'dart:async';

import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/speed_event.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/models/video_info.dart';
import 'package:ball_speedometer/services/speed_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel method = MethodChannel(MethodChannelSpeedChannel.methodChannelName);
  const EventChannel events = EventChannel(MethodChannelSpeedChannel.eventChannelName);
  final TestDefaultBinaryMessenger messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final List<MethodCall> calls = <MethodCall>[];
  late Object? Function(MethodCall call) respond;

  setUp(() {
    calls.clear();
    respond = (MethodCall call) => null;
    messenger.setMockMethodCallHandler(method, (MethodCall call) async {
      calls.add(call);
      return respond(call);
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(method, null);
    messenger.setMockStreamHandler(events, null);
  });

  test('names and arguments match the contract', () async {
    final MethodChannelSpeedChannel channel = MethodChannelSpeedChannel();
    respond = (MethodCall call) => switch (call.method) {
          'cameraPermissionStatus' || 'requestCameraPermission' => 'granted',
          'startCamera' => <String, Object?>{
              'fps': 60,
              'resolution': '1280x720',
              'manualExposureSupported': true,
              'fpsRanges': <Object?>[
                <Object?>[30, 30],
              ],
              'viewAspect': 16 / 9,
            },
          'setCalibration' => <String, Object?>{'ok': true, 'roi': <Object?>[], 'ballSizePx': 4.0},
          'setZoom' => <String, Object?>{'zoomRatio': 2},
          'videoOpen' => <String, Object?>{'frameCount': 10, 'captureFps': 240.0, 'supported': true},
          'videoFrame' => Uint8List.fromList(<int>[1, 2, 3]),
          'videoAnalyze' => <String, Object?>{
              'ok': true,
              'measurement': <String, Object?>{'speedKmh': 100.0},
              'firstFrame': 1,
              'lastFrame': 9,
            },
          _ => null,
        };

    expect(await channel.cameraPermissionStatus(), CameraPermissionStatus.granted);
    expect(await channel.requestCameraPermission(), CameraPermissionStatus.granted);
    await channel.openAppSettings();
    final CameraStartResult start = await channel.startCamera(
      const CameraConfig(targetFps: 60, resolution: '1080p', motionFreeze: false, lighting: 'indoor'),
    );
    expect(start.fps, 60);
    await channel.configureEngine(sport: Sport.custom, sensitivity: 1.7, ballDiameterM: 0.067);
    await channel.configureEngine(sport: Sport.cricketBowling, sensitivity: 0.5);
    final CalibrationResult cal = await channel.setCalibration(const <CalibrationPoint>[
      CalibrationPoint(Offset(0.1, 0.7), 0),
      CalibrationPoint(Offset(0.9, 0.7), 20.12),
    ]);
    expect(cal.ok, isTrue);
    await channel.clearCalibration();
    await channel.setDetectionEnabled(true);
    expect(await channel.setZoom(0.5), 2.0);
    await channel.focusAt(const Offset(0.5, 1.5));
    await channel.remeter();
    final VideoInfo info = await channel.videoOpen('/tmp/clip.mp4');
    expect(info.captureFps, 240);
    expect(await channel.videoFrame(3, maxWidth: 640), <int>[1, 2, 3]);
    final VideoAnalysisResult analysis = await channel.videoAnalyze(
      points: const <CalibrationPoint>[CalibrationPoint(Offset(0.1, 0.7), 0), CalibrationPoint(Offset(0.9, 0.7), 20.12)],
      sport: Sport.cricketBowling,
      sensitivity: 0.5,
      captureFps: 240,
      startIndex: 0,
      endIndex: 9,
    );
    expect(analysis.ok, isTrue);
    await channel.videoCancel();
    await channel.videoClose();
    await channel.stopCamera();

    expect(calls.map((MethodCall c) => c.method), <String>[
      'cameraPermissionStatus',
      'requestCameraPermission',
      'openAppSettings',
      'startCamera',
      'configureEngine',
      'configureEngine',
      'setCalibration',
      'clearCalibration',
      'setDetectionEnabled',
      'setZoom',
      'focusAt',
      'remeter',
      'videoOpen',
      'videoFrame',
      'videoAnalyze',
      'videoCancel',
      'videoClose',
      'stopCamera',
    ]);
    Map<Object?, Object?> args(String name, [int nth = 0]) =>
        calls.where((MethodCall c) => c.method == name).elementAt(nth).arguments as Map<Object?, Object?>;
    expect(args('startCamera'), <String, Object?>{
      'targetFps': 60,
      'resolution': '1080p',
      'motionFreeze': false,
      'lighting': 'indoor',
    });
    expect(args('configureEngine'), <String, Object?>{'sport': 'custom', 'sensitivity': 1.0, 'ballDiameterM': 0.067});
    expect(args('configureEngine', 1), <String, Object?>{'sport': 'cricket_bowling', 'sensitivity': 0.5});
    expect(args('setCalibration')['points'], <Object?>[
      <Object?>[0.1, 0.7, 0.0],
      <Object?>[0.9, 0.7, 20.12],
    ]);
    expect(args('setDetectionEnabled'), <String, Object?>{'enabled': true});
    expect(args('setZoom'), <String, Object?>{'linear': 0.5});
    expect(args('focusAt'), <String, Object?>{'x': 0.5, 'y': 1.0});
    expect(args('videoOpen'), <String, Object?>{'path': '/tmp/clip.mp4'});
    expect(args('videoFrame'), <String, Object?>{'index': 3, 'maxWidth': 640});
    final Map<Object?, Object?> analyze = args('videoAnalyze');
    expect(analyze['sport'], 'cricket_bowling');
    expect(analyze['captureFps'], 240.0);
    expect(analyze['startIndex'], 0);
    expect(analyze['endIndex'], 9);
    expect(analyze.containsKey('ballDiameterM'), isFalse);
  });

  test('errors become typed results or SpeedChannelException', () async {
    final MethodChannelSpeedChannel channel = MethodChannelSpeedChannel();
    respond = (MethodCall call) => throw PlatformException(code: call.method == 'setCalibration' ? 'noFrame' : 'boom');

    expect(await channel.cameraPermissionStatus(), CameraPermissionStatus.denied);
    final CalibrationResult cal = await channel.setCalibration(const <CalibrationPoint>[]);
    expect(cal.ok, isFalse);
    expect(cal.error, 'noFrame');
    final VideoAnalysisResult analysis = await channel.videoAnalyze(
      points: const <CalibrationPoint>[],
      sport: Sport.custom,
      sensitivity: 0.5,
      captureFps: 240,
      startIndex: 0,
      endIndex: 1,
    );
    expect(analysis.ok, isFalse);
    expect(analysis.error, 'boom');
    await expectLater(channel.startCamera(const CameraConfig()), throwsA(isA<SpeedChannelException>()));
    await expectLater(
      channel.videoOpen('x'),
      throwsA(isA<SpeedChannelException>().having((SpeedChannelException e) => e.code, 'code', 'boom')),
    );
    // Best-effort calls swallow failures.
    await channel.stopCamera();
    await channel.videoClose();
    await channel.focusAt(Offset.zero);
  });

  test('missing plugin maps to "unavailable"', () async {
    messenger.setMockMethodCallHandler(method, null);
    final MethodChannelSpeedChannel channel = MethodChannelSpeedChannel();
    await expectLater(
      channel.setZoom(0.2),
      throwsA(isA<SpeedChannelException>().having((SpeedChannelException e) => e.code, 'code', 'unavailable')),
    );
  });

  test('invalid responses throw invalidResponse', () async {
    final MethodChannelSpeedChannel channel = MethodChannelSpeedChannel();
    respond = (MethodCall call) => 'nonsense';
    await expectLater(
      channel.startCamera(const CameraConfig()),
      throwsA(isA<SpeedChannelException>().having((SpeedChannelException e) => e.code, 'code', 'invalidResponse')),
    );
    await expectLater(channel.videoFrame(0, maxWidth: 10), throwsA(isA<SpeedChannelException>()));
  });

  test('events are parsed, unknown ones dropped, errors become camera errors', () async {
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (Object? arguments, MockStreamHandlerEventSink sink) {
        sink.success(<String, Object?>{'type': 'cameraState', 'state': 'running', 'fps': 60});
        sink.success(<String, Object?>{'type': 'somethingNew'});
        sink.success(<String, Object?>{
          'type': 'track',
          'points': <Object?>[
            <Object?>[0.5, 0.5],
          ],
          'confirmed': false,
        });
        sink.error(code: 'cameraFailed', message: 'Camera disconnected');
      }),
    );
    final MethodChannelSpeedChannel channel = MethodChannelSpeedChannel();
    final List<SpeedEvent> received = <SpeedEvent>[];
    final StreamSubscription<SpeedEvent> a = channel.events.listen(received.add);
    final List<SpeedEvent> second = <SpeedEvent>[];
    final StreamSubscription<SpeedEvent> b = channel.events.listen(second.add);
    await pumpEventQueue();
    expect(received.length, 3);
    expect(received[0], isA<CameraStateEvent>());
    expect(received[1], isA<TrackEvent>());
    expect((received[2] as CameraStateEvent).state, CameraState.error);
    expect((received[2] as CameraStateEvent).message, 'Camera disconnected');
    expect(second.length, 3);
    await a.cancel();
    await b.cancel();
  });
}
