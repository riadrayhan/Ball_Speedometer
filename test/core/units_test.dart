import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SpeedUnit', () {
    test('converts from and to km/h', () {
      expect(SpeedUnit.kmh.fromKmh(132), 132);
      expect(SpeedUnit.mph.fromKmh(160.9344), closeTo(100, 1e-9));
      expect(SpeedUnit.mps.fromKmh(36), closeTo(10, 1e-12));
      for (final SpeedUnit u in SpeedUnit.values) {
        expect(u.toKmh(u.fromKmh(123.456)), closeTo(123.456, 1e-9));
      }
    });

    test('symbols, decimals and keys', () {
      expect(SpeedUnit.kmh.symbol, 'km/h');
      expect(SpeedUnit.mph.symbol, 'mph');
      expect(SpeedUnit.mps.symbol, 'm/s');
      expect(SpeedUnit.mps.decimals, 1);
      expect(SpeedUnit.kmh.decimals, 0);
      expect(SpeedUnit.fromKey('mph'), SpeedUnit.mph);
      expect(SpeedUnit.fromKey('bogus'), SpeedUnit.kmh);
      expect(SpeedUnit.fromKey(null), SpeedUnit.kmh);
    });

    test('localized labels', () {
      expect(SpeedUnit.kmh.label(L10n.en), 'km/h');
      expect(SpeedUnit.kmh.label(L10n.bn), 'কিমি/ঘণ্টা');
      expect(SpeedUnit.mps.longName(L10n.en), 'Metres per second');
    });
  });

  group('formatting', () {
    test('formatSpeedValue keeps Latin digits and handles null', () {
      expect(formatSpeedValue(132.4, SpeedUnit.kmh), '132');
      expect(formatSpeedValue(132.6, SpeedUnit.kmh), '133');
      expect(formatSpeedValue(36, SpeedUnit.mps), '10.0');
      expect(formatSpeedValue(null, SpeedUnit.kmh), '--');
      expect(formatSpeedValue(double.nan, SpeedUnit.kmh), '--');
      expect(formatSpeedValue(132.44, SpeedUnit.kmh, decimals: 1), '132.4');
    });

    test('formatSpeed localizes digits and unit', () {
      expect(formatSpeed(132.4, SpeedUnit.kmh, L10n.en), '132 km/h');
      expect(formatSpeed(132.4, SpeedUnit.kmh, L10n.bn), '১৩২ কিমি/ঘণ্টা');
      expect(formatSpeed(132.4, SpeedUnit.kmh, L10n.en, withUnit: false), '132');
    });

    test('margins', () {
      expect(formatSpeedMargin(3.2, SpeedUnit.kmh, L10n.en), '±3 km/h');
      expect(formatSpeedMargin(0.6, SpeedUnit.kmh, L10n.en), '±0.6 km/h');
      expect(formatSpeedMargin(3.2, SpeedUnit.kmh, L10n.bn), '±৩ কিমি/ঘণ্টা');
      expect(formatSpeedWithMargin(132.4, 3.2, SpeedUnit.kmh, L10n.en), '132 ± 3 km/h');
    });
  });
}
