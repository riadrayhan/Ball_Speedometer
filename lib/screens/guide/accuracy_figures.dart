import 'package:flutter/foundation.dart';

import '../../core/l10n.dart';
import '../../core/units.dart';
import '../../models/sport.dart';

/// A ± percentage range, e.g. ±2–4 %.
@immutable
class PercentRange {
  const PercentRange(this.low, this.high);

  final double low;
  final double high;

  /// `±2–4 %` / `±২–৪ %`.
  String percent(L10n l10n) => '±${span(l10n)}';

  /// Without the sign: `4–6 %`.
  String span(L10n l10n) => l10n.digits('${_n(low)}–${_n(high)} %');

  /// The range as speeds at [kmh]: `±3–5 km/h` at 130 km/h.
  String speedsAt(double kmh, SpeedUnit unit, L10n l10n) {
    final double lo = unit.fromKmh(kmh * low / 100);
    final double hi = unit.fromKmh(kmh * high / 100);
    final int decimals = hi < 2 ? unit.decimals + 1 : unit.decimals;
    String f(double v) => L10n.formatLatinNumber(v, decimals: decimals);
    return '±${l10n.digits('${f(lo)}–${f(hi)}')} ${unit.label(l10n)}';
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

/// The accuracy figures quoted by the guide and accuracy screens, kept in one
/// place.
///
/// They are the expected ranges from docs/ARCHITECTURE.md §1 (engine design
/// targets, backed by its synthetic accuracy tests) and published studies of
/// camera-based ball speed, and the screens always present them as expected
/// ranges with a good setup, never as a guarantee. docs/ACCURACY_VALIDATION.md
/// §6 decides which figures a release may quote; change them here.
abstract final class AccuracyFigures {
  /// Live camera at 30 fps.
  static const PercentRange live30 = PercentRange(6, 10);

  /// Live camera at 60 fps or more, good side-on tripod setup.
  static const PercentRange live60 = PercentRange(2, 4);

  /// Slow-motion video at 240 fps with marked frames over a known distance.
  static const PercentRange slowMotion240 = PercentRange(1, 2);

  /// Speed used to turn percentages into an example margin.
  static const double exampleKmh = 130;

  /// Average speed to the bounce is this far below release for a cricket delivery.
  static const PercentRange averageBelowRelease = PercentRange(4, 6);
}

/// A typical flight per sport, used to show how many frames see the ball.
@immutable
class TypicalFlight {
  const TypicalFlight(this.kmh, this.meters);

  final double kmh;
  final double meters;

  static TypicalFlight of(Sport sport) => switch (sport) {
        Sport.cricketBowling => const TypicalFlight(130, 20.12),
        Sport.cricketThrow => const TypicalFlight(100, 20),
        Sport.footballKick => const TypicalFlight(100, 11),
        Sport.custom => const TypicalFlight(80, 10),
      };

  double get seconds => meters / (kmh / 3.6);

  /// Frames in which a camera at [fps] sees the ball over this flight.
  int framesAt(double fps) => (seconds * fps).round();
}
