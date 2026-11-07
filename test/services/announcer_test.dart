import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/services/announcer.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_harness.dart';

void main() {
  test('English number words', () {
    expect(Announcer.spellNumberEn(0), 'zero');
    expect(Announcer.spellNumberEn(7), 'seven');
    expect(Announcer.spellNumberEn(19), 'nineteen');
    expect(Announcer.spellNumberEn(40), 'forty');
    expect(Announcer.spellNumberEn(132), 'one hundred thirty two');
    expect(Announcer.spellNumberEn(100), 'one hundred');
    expect(Announcer.spellNumberEn(1205), 'one thousand two hundred five');
    expect(Announcer.spellNumberEn(36.7, decimals: 1), 'thirty six point seven');
    expect(Announcer.spellNumberEn(36.0, decimals: 1), 'thirty six');
    expect(Announcer.spellNumberEn(132.6), 'one hundred thirty three');
  });

  test('phrases', () {
    expect(Announcer.phrase(132.4, SpeedUnit.kmh, bangla: false), 'one hundred thirty two kilometres per hour');
    expect(Announcer.phrase(160.9344, SpeedUnit.mph, bangla: false), 'one hundred miles per hour');
    expect(Announcer.phrase(132.12, SpeedUnit.mps, bangla: false), 'thirty six point seven metres per second');
    expect(Announcer.phrase(132.4, SpeedUnit.kmh, bangla: true), 'ঘণ্টায় ১৩২ কিলোমিটার');
    expect(Announcer.phrase(160.9344, SpeedUnit.mph, bangla: true), 'ঘণ্টায় ১০০ মাইল');
    expect(Announcer.phrase(132.12, SpeedUnit.mps, bangla: true), 'সেকেন্ডে ৩৬.৭ মিটার');
  });

  test('announces in Bangla with a Bangla voice, plus haptic', () async {
    final RecordingSpeechEngine engine = RecordingSpeechEngine();
    int haptics = 0;
    final Announcer announcer = Announcer(speech: engine, haptic: () async => haptics++);
    await announcer.announce(sampleMeasurement(speedKmh: 132.4), SpeedUnit.kmh, AppLanguage.bn);
    expect(engine.spoken, <String>['ঘণ্টায় ১৩২ কিলোমিটার']);
    expect(engine.languages, <String>['bn-BD']);
    expect(haptics, 1);
  });

  test('falls back to English when no Bangla voice exists', () async {
    final RecordingSpeechEngine engine = RecordingSpeechEngine(availableTags: <String>{'en-US'});
    final Announcer announcer = Announcer(speech: engine, haptic: () async {});
    await announcer.announce(sampleMeasurement(speedKmh: 132.4), SpeedUnit.kmh, AppLanguage.bn);
    expect(engine.spoken, <String>['one hundred thirty two kilometres per hour']);
    expect(engine.languages, <String>['en-US']);
  });

  test('respects settings: headline, voice and haptics switches', () async {
    final RecordingSpeechEngine engine = RecordingSpeechEngine();
    int haptics = 0;
    final Announcer announcer = Announcer(speech: engine, haptic: () async => haptics++);
    final Measurement m = sampleMeasurement(speedKmh: 120);
    await announcer.announceWithSettings(m, AppSettings(headlineSpeed: HeadlineSpeed.average, hapticsEnabled: false));
    expect(engine.spoken.single, 'one hundred fourteen kilometres per hour');
    expect(haptics, 0);
    await announcer.announceWithSettings(m, AppSettings(voiceEnabled: false));
    expect(engine.spoken.length, 1);
    expect(haptics, 1);
  });

  test('never throws when the engine or haptic fails', () async {
    final RecordingSpeechEngine engine = RecordingSpeechEngine()..failWith = StateError('tts died');
    final Announcer announcer = Announcer(speech: engine, haptic: () async => throw StateError('no vibrator'));
    await announcer.announce(sampleMeasurement(), SpeedUnit.kmh, AppLanguage.en);
    await announcer.stop();
    announcer.dispose();
    await announcer.announce(sampleMeasurement(), SpeedUnit.kmh, AppLanguage.en);
    expect(engine.spoken, isEmpty);
  });
}
