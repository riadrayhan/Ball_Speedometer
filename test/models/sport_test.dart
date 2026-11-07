import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keys match the native engine', () {
    expect(Sport.cricketBowling.key, 'cricket_bowling');
    expect(Sport.cricketThrow.key, 'cricket_throw');
    expect(Sport.footballKick.key, 'football_kick');
    expect(Sport.custom.key, 'custom');
    for (final Sport s in Sport.values) {
      expect(Sport.fromKey(s.key), s);
    }
    expect(Sport.fromKey('nope'), Sport.cricketBowling);
    expect(Sport.tryFromKey('nope'), isNull);
  });

  test('gauge max and ball diameter', () {
    expect(Sport.cricketBowling.gaugeMaxKmh, 180);
    expect(Sport.cricketThrow.gaugeMaxKmh, 160);
    expect(Sport.footballKick.gaugeMaxKmh, 160);
    expect(Sport.custom.gaugeMaxKmh, 200);
    expect(Sport.cricketBowling.defaultBallDiameterM, 0.072);
    expect(Sport.footballKick.defaultBallDiameterM, 0.22);
  });

  test('calibration presets', () {
    final List<DistancePreset> bowling = Sport.cricketBowling.presets;
    expect(bowling.map((DistancePreset p) => p.id), <String>['stumps', 'pitch4', 'creases', 'custom']);
    expect(bowling.first.meters, 20.12);
    expect(bowling.first.markerCount, 2);
    expect(Sport.cricketBowling.presetById('pitch4').markerCount, 4);
    expect(Sport.cricketBowling.presetById('pitch4').markerMeters(0), <double>[0, 1.22, 18.90, 20.12]);
    expect(Sport.cricketBowling.presetById('creases').meters, 17.68);
    expect(Sport.cricketBowling.twoMarkPresets.map((DistancePreset p) => p.id), <String>['stumps', 'creases', 'custom']);
    expect(Sport.cricketThrow.presets.single.id, 'custom');
    expect(Sport.cricketThrow.presets.single.meters, 10.0);
    expect(Sport.footballKick.presets.map((DistancePreset p) => p.id), <String>['penalty', 'sixYard', 'custom']);
    expect(Sport.footballKick.presetById('penalty').meters, 11.0);
    expect(Sport.footballKick.presetById('sixYard').meters, 5.5);
    expect(Sport.custom.defaultPreset.meters, 10.0);
    expect(Sport.footballKick.presetById('unknown'), Sport.footballKick.defaultPreset);
    for (final Sport s in Sport.values) {
      for (final DistancePreset p in s.presets) {
        for (final L10n l in <L10n>[L10n.en, L10n.bn]) {
          expect(p.title(l), isNotEmpty);
          expect(p.firstPointHint(l), isNotEmpty);
          expect(p.secondPointHint(l), isNotEmpty);
          expect(p.description(l), isNotEmpty);
        }
      }
      expect(s.presets.last.isCustom, isTrue);
    }
  });

  test('cricket pace bands', () {
    String label(double kmh) => Sport.cricketBowling.paceCategory(kmh).label(L10n.en);
    expect(label(0), 'Slow');
    expect(label(79.9), 'Slow');
    expect(label(80), 'Slow-medium');
    expect(label(96.9), 'Slow-medium');
    expect(label(97), 'Medium');
    expect(label(113), 'Medium-fast');
    expect(label(130), 'Fast');
    expect(label(144.9), 'Fast');
    expect(label(145), 'Express');
    expect(label(170), 'Express');
    expect(Sport.cricketBowling.paceCategory(150).label(L10n.bn), 'এক্সপ্রেস');
  });

  test('football pace bands', () {
    String label(double kmh) => Sport.footballKick.paceCategory(kmh).label(L10n.en);
    expect(label(59), 'Soft');
    expect(label(60), 'Good');
    expect(label(90), 'Powerful');
    expect(label(110), 'Rocket');
    expect(label(130), 'Elite');
  });

  test('every sport has ordered bands with colours and labels', () {
    for (final Sport s in Sport.values) {
      final List<PaceCategory> bands = s.paceBands;
      expect(bands.first.lowerKmh, 0);
      for (int i = 1; i < bands.length; i++) {
        expect(bands[i].lowerKmh, greaterThan(bands[i - 1].lowerKmh));
      }
      expect(s.title(L10n.bn), isNotEmpty);
      expect(s.subtitle(L10n.en), isNotEmpty);
      expect(s.paceCategory(-5), bands.first);
    }
  });
}
