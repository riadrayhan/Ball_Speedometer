import 'l10n.dart';

/// Display unit for speeds. All speeds are stored and computed in km/h;
/// convert only for display with [fromKmh].
enum SpeedUnit {
  kmh('kmh', 1.0, 'km/h', 0),
  mph('mph', 1 / 1.609344, 'mph', 0),
  mps('mps', 1 / 3.6, 'm/s', 1);

  const SpeedUnit(this.key, this.factorFromKmh, this.symbol, this.decimals);

  /// Persisted identifier.
  final String key;

  /// Multiply a km/h value by this to get this unit.
  final double factorFromKmh;

  /// Latin unit symbol shown next to hero numbers (`km/h`, `mph`, `m/s`).
  final String symbol;

  /// Default fraction digits for display.
  final int decimals;

  double fromKmh(double kmh) => kmh * factorFromKmh;

  double toKmh(double value) => value / factorFromKmh;

  /// Localized short label (`km/h` / `কিমি/ঘণ্টা`) for running text.
  String label(L10n l10n) => switch (this) {
        SpeedUnit.kmh => l10n.kmhLabel,
        SpeedUnit.mph => l10n.mphLabel,
        SpeedUnit.mps => l10n.mpsLabel,
      };

  /// Localized long name (`Kilometres per hour`).
  String longName(L10n l10n) => switch (this) {
        SpeedUnit.kmh => l10n.kmhName,
        SpeedUnit.mph => l10n.mphName,
        SpeedUnit.mps => l10n.mpsName,
      };

  static SpeedUnit fromKey(String? key) {
    for (final SpeedUnit u in values) {
      if (u.key == key) return u;
    }
    return SpeedUnit.kmh;
  }
}

/// Converts [kmh] from km/h into [unit].
double convertSpeed(double kmh, SpeedUnit unit) => unit.fromKmh(kmh);

/// Speed number only, in Latin digits, for hero readouts and gauges:
/// `formatSpeedValue(132.4, SpeedUnit.kmh)` -> `132`. Null / non-finite -> `--`.
String formatSpeedValue(double? kmh, SpeedUnit unit, {int? decimals}) {
  if (kmh == null || !kmh.isFinite) return '--';
  return L10n.formatLatinNumber(unit.fromKmh(kmh), decimals: decimals ?? unit.decimals);
}

/// Speed for running text, localized digits and unit label:
/// `formatSpeed(132.4, SpeedUnit.kmh, l10n)` -> `132 km/h` / `১৩২ কিমি/ঘণ্টা`.
String formatSpeed(double? kmh, SpeedUnit unit, L10n l10n, {int? decimals, bool withUnit = true}) {
  final String value = l10n.digits(formatSpeedValue(kmh, unit, decimals: decimals));
  return withUnit ? '$value ${unit.label(l10n)}' : value;
}

/// Error margin for running text: `±3 km/h` / `±৩ কিমি/ঘণ্টা`.
/// Uses one more decimal than [SpeedUnit.decimals] when the margin is below 1 unit.
String formatSpeedMargin(double marginKmh, SpeedUnit unit, L10n l10n, {bool withUnit = true}) {
  final double v = unit.fromKmh(marginKmh.abs());
  final int d = v < 1 ? unit.decimals + 1 : unit.decimals;
  final String value = '±${l10n.digits(L10n.formatLatinNumber(v, decimals: d))}';
  return withUnit ? '$value ${unit.label(l10n)}' : value;
}

/// Speed with its margin: `132 ± 3 km/h`.
String formatSpeedWithMargin(double kmh, double marginKmh, SpeedUnit unit, L10n l10n) {
  final String value = formatSpeed(kmh, unit, l10n, withUnit: false);
  final String margin = formatSpeedMargin(marginKmh, unit, l10n, withUnit: false).substring(1);
  return '$value ± $margin ${unit.label(l10n)}';
}
