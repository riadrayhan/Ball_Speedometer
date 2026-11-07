import 'dart:convert';

import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:flutter_test/flutter_test.dart';

Map<Object?, Object?> nativeMap() => <Object?, Object?>{
      'speedKmh': 132,
      'releaseSpeedKmh': 132.4,
      'averageSpeedKmh': 126,
      'endSpeedKmh': 119.25,
      'postBounceSpeedKmh': 101.5,
      'confidence': 0.86,
      'errorMarginKmh': 3.1,
      'pointsUsed': 27.0,
      'fps': 60,
      'flightTimeMs': 512.25,
      'distanceM': 18.9,
      'bounceIndex': 21,
      'releaseHeightM': 2.12,
      'track': <Object?>[
        <Object?>[0.123456789, 0.5],
        <Object?>[0.2, 0.55, 99],
        'garbage',
        <Object?>[0.3],
      ],
      'warnings': <Object?>['lowFps'],
      'extraKey': 'ignored',
    };

void main() {
  group('Measurement.fromNative', () {
    test('parses a full map with int/double mixing', () {
      final DateTime now = DateTime(2026, 11, 7, 18, 30, 12, 345, 678);
      final Measurement m = Measurement.fromNative(
        nativeMap(),
        sport: Sport.cricketBowling,
        source: MeasurementSource.live,
        playerName: '  Riad ',
        now: now,
        id: 'abc',
      );
      expect(m.id, 'abc');
      expect(m.timestamp, now);
      expect(m.speedKmh, 132.0);
      expect(m.releaseSpeedKmh, 132.4);
      expect(m.averageSpeedKmh, 126.0);
      expect(m.endSpeedKmh, 119.25);
      expect(m.postBounceSpeedKmh, 101.5);
      expect(m.pointsUsed, 27);
      expect(m.fps, 60.0);
      expect(m.bounceIndex, 21);
      expect(m.releaseHeightM, 2.12);
      expect(m.track, const <Offset>[Offset(0.1235, 0.5), Offset(0.2, 0.55)]);
      expect(m.warnings, <String>['lowFps']);
      expect(m.playerName, 'Riad');
      expect(m.confidenceLevel, ConfidenceLevel.high);
      expect(m.hasBounce, isTrue);
    });

    test('tolerates missing optional keys', () {
      final Measurement m = Measurement.fromNative(
        const <String, Object?>{'speedKmh': 80, 'confidence': 2.5, 'errorMarginKmh': -4},
        sport: Sport.footballKick,
        source: MeasurementSource.video,
      );
      expect(m.releaseSpeedKmh, 80);
      expect(m.averageSpeedKmh, 80);
      expect(m.endSpeedKmh, isNull);
      expect(m.bounceIndex, isNull);
      expect(m.track, isEmpty);
      expect(m.confidence, 1.0);
      expect(m.errorMarginKmh, 4);
      expect(m.id, isNotEmpty);
      expect(m.source, MeasurementSource.video);
    });

    test('falls back to release speed and rejects maps without speed', () {
      expect(
        Measurement.fromNative(const <String, Object?>{'releaseSpeedKmh': 99.5}, sport: Sport.custom, source: MeasurementSource.live)
            .speedKmh,
        99.5,
      );
      expect(
        () => Measurement.fromNative(const <String, Object?>{'confidence': 1}, sport: Sport.custom, source: MeasurementSource.live),
        throwsFormatException,
      );
      expect(
        () => Measurement.fromNative(const <String, Object?>{'speedKmh': double.nan}, sport: Sport.custom, source: MeasurementSource.live),
        throwsFormatException,
      );
    });
  });

  group('JSON', () {
    test('round-trips exactly, also through a JSON string', () {
      final Measurement m = Measurement.fromNative(
        nativeMap(),
        sport: Sport.cricketBowling,
        source: MeasurementSource.live,
        playerName: 'Riad',
        now: DateTime(2026, 11, 7, 18, 30, 12, 345, 678),
        id: 'x1',
      ).withNote('Second spell, "yorker"');
      final Measurement direct = Measurement.fromJson(m.toJson());
      expect(direct, m);
      final Map<String, Object?> decoded = jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>;
      final Measurement viaString = Measurement.fromJson(decoded);
      expect(viaString, m);
      expect(viaString.timestamp.microsecondsSinceEpoch, m.timestamp.microsecondsSinceEpoch);
      expect(viaString.note, 'Second spell, "yorker"');
      expect(viaString.hashCode, m.hashCode);
    });

    test('round-trips a measurement without optional fields', () {
      final Measurement m = Measurement.manual(sport: Sport.custom, speedKmh: 50, now: DateTime(2026), id: 'man');
      final Measurement back = Measurement.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>);
      expect(back, m);
      expect(back.source, MeasurementSource.manual);
      expect(back.playerName, isNull);
    });

    test('non-finite values do not break encoding', () {
      final Measurement m = Measurement.manual(sport: Sport.custom, speedKmh: 50, id: 'n').copyWith(fps: double.infinity);
      expect(() => jsonEncode(m.toJson()), returnsNormally);
    });

    test('fromJson rejects incomplete entries', () {
      expect(() => Measurement.fromJson(const <String, Object?>{'id': 'a'}), throwsFormatException);
      expect(
        () => Measurement.fromJson(const <String, Object?>{'id': 'a', 'timestampUs': 1, 'sport': 'tennis', 'speedKmh': 3}),
        throwsFormatException,
      );
    });
  });

  test('copyWith, withPlayer, withNote, headlineKmh', () {
    final Measurement m = Measurement.fromNative(nativeMap(), sport: Sport.cricketBowling, source: MeasurementSource.live, id: 'c');
    expect(m.copyWith(speedKmh: 140).speedKmh, 140);
    expect(m.copyWith(speedKmh: 140).id, 'c');
    expect(m.withPlayer('Ana').playerName, 'Ana');
    expect(m.withPlayer('Ana').withPlayer('  ').playerName, isNull);
    expect(m.withNote('n').withNote(null).note, isNull);
    expect(m.headlineKmh(HeadlineSpeed.release), 132.4);
    expect(m.headlineKmh(HeadlineSpeed.average), 126);
    expect(m.track, isA<List<Offset>>());
    expect(() => m.track.add(Offset.zero), throwsUnsupportedError);
  });

  test('confidence levels', () {
    expect(ConfidenceLevel.fromConfidence(0.75), ConfidenceLevel.high);
    expect(ConfidenceLevel.fromConfidence(0.7499), ConfidenceLevel.medium);
    expect(ConfidenceLevel.fromConfidence(0.45), ConfidenceLevel.medium);
    expect(ConfidenceLevel.fromConfidence(0.44), ConfidenceLevel.low);
  });

  test('enum keys', () {
    expect(MeasurementSource.fromKey('video'), MeasurementSource.video);
    expect(MeasurementSource.fromKey('x'), MeasurementSource.live);
    expect(HeadlineSpeed.fromKey('average'), HeadlineSpeed.average);
    expect(HeadlineSpeed.fromKey(null), HeadlineSpeed.release);
  });

  test('ids are unique', () {
    final Set<String> ids = <String>{for (int i = 0; i < 500; i++) Measurement.newId()};
    expect(ids.length, 500);
  });
}
