
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/speed_event.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cameraState', () {
    final SpeedEvent? e = SpeedEvent.fromMap(<Object?, Object?>{
      'type': 'cameraState',
      'state': 'running',
      'fps': 60.0,
      'resolution': '1280x720',
      'manualExposure': true,
      'unexpected': 1,
    });
    expect(e, isA<CameraStateEvent>());
    final CameraStateEvent c = e! as CameraStateEvent;
    expect(c.state, CameraState.running);
    expect(c.fps, 60);
    expect(c.resolution, '1280x720');
    expect(c.manualExposure, isTrue);

    final CameraStateEvent err = SpeedEvent.fromMap(<String, Object?>{'type': 'cameraState', 'state': 'error', 'message': 'boom'})!
        as CameraStateEvent;
    expect(err.state, CameraState.error);
    expect(err.message, 'boom');
    expect(err.fps, isNull);
  });

  test('stats with int/double mixing and missing optionals', () {
    final StatsEvent e = SpeedEvent.fromMap(<String, Object?>{
      'type': 'stats',
      'fps': 60,
      'processingMs': 4.5,
      'brightness': 120,
      'iso': 800.0,
      'motionFreeze': true,
      'shake': false,
      'tracking': 1,
    })! as StatsEvent;
    expect(e.stats.fps, 60.0);
    expect(e.stats.iso, 800);
    expect(e.stats.exposureUs, isNull);
    expect(e.stats.tracking, isTrue);
    expect(e.stats.rollDeg, isNull);
    expect(e.stats.lowFps, isFalse);

    final StatsEvent empty = SpeedEvent.fromMap(<String, Object?>{'type': 'stats'})! as StatsEvent;
    expect(empty.stats.fps, 0);
    expect(empty.stats.shake, isFalse);
  });

  test('track', () {
    final TrackEvent e = SpeedEvent.fromMap(<String, Object?>{
      'type': 'track',
      'points': <Object?>[
        <Object?>[0.1, 0.2],
        <Object?>[1, 0],
        <Object?>['bad'],
      ],
      'confirmed': true,
    })! as TrackEvent;
    expect(e.points, const <Offset>[Offset(0.1, 0.2), Offset(1, 0)]);
    expect(e.confirmed, isTrue);
    expect(e.isClear, isFalse);
    final TrackEvent clear = SpeedEvent.fromMap(<String, Object?>{'type': 'track', 'points': <Object?>[]})! as TrackEvent;
    expect(clear.isClear, isTrue);
    expect(clear.confirmed, isFalse);
    expect(SpeedEvent.fromMap(<String, Object?>{'type': 'track'}), isA<TrackEvent>());
  });

  test('measurement', () {
    final MeasurementEvent e = SpeedEvent.fromMap(<Object?, Object?>{
      'type': 'measurement',
      'data': <Object?, Object?>{'speedKmh': 120, 'confidence': 0.5, 'track': <Object?>[]},
    })! as MeasurementEvent;
    final Measurement? m = e.toMeasurement(sport: Sport.cricketThrow, playerName: 'A');
    expect(m, isNotNull);
    expect(m!.speedKmh, 120);
    expect(m.sport, Sport.cricketThrow);
    expect(m.playerName, 'A');
    expect(m.source, MeasurementSource.live);

    expect(SpeedEvent.fromMap(<String, Object?>{'type': 'measurement'}), isNull);
    final MeasurementEvent bad = SpeedEvent.fromMap(<String, Object?>{
      'type': 'measurement',
      'data': <String, Object?>{'confidence': 1},
    })! as MeasurementEvent;
    expect(bad.toMeasurement(sport: Sport.custom), isNull);
  });

  test('rejected and videoProgress', () {
    final RejectedEvent r = SpeedEvent.fromMap(<String, Object?>{'type': 'rejected', 'reason': 'tooSlow'})! as RejectedEvent;
    expect(r.reason, RejectedEvent.tooSlow);
    expect(r.detail, '');
    final VideoProgressEvent p = SpeedEvent.fromMap(<String, Object?>{'type': 'videoProgress', 'progress': 1})! as VideoProgressEvent;
    expect(p.progress, 1.0);
    final VideoProgressEvent over =
        SpeedEvent.fromMap(<String, Object?>{'type': 'videoProgress', 'progress': 7.5})! as VideoProgressEvent;
    expect(over.progress, 1.0);
  });

  test('unknown or malformed input yields null', () {
    expect(SpeedEvent.fromMap(null), isNull);
    expect(SpeedEvent.fromMap('text'), isNull);
    expect(SpeedEvent.fromMap(<String, Object?>{}), isNull);
    expect(SpeedEvent.fromMap(<String, Object?>{'type': 'futureEvent'}), isNull);
  });

  test('events are exhaustively switchable', () {
    String describe(SpeedEvent e) => switch (e) {
          CameraStateEvent() => 'camera',
          StatsEvent() => 'stats',
          TrackEvent() => 'track',
          MeasurementEvent() => 'measurement',
          RejectedEvent() => 'rejected',
          VideoProgressEvent() => 'progress',
        };
    expect(describe(const VideoProgressEvent(0.5)), 'progress');
  });
}
