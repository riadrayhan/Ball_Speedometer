import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';

/// What is being measured. [key] matches the native engine's `Sport.key`.
enum Sport {
  cricketBowling('cricket_bowling'),
  cricketThrow('cricket_throw'),
  footballKick('football_kick'),
  custom('custom');

  const Sport(this.key);

  /// Wire / persistence identifier.
  final String key;

  static Sport fromKey(String? key, {Sport fallback = Sport.cricketBowling}) {
    for (final Sport s in values) {
      if (s.key == key) return s;
    }
    return fallback;
  }

  /// Like [fromKey] but null for unknown keys.
  static Sport? tryFromKey(String? key) {
    for (final Sport s in values) {
      if (s.key == key) return s;
    }
    return null;
  }

  bool get isCricket => this == Sport.cricketBowling || this == Sport.cricketThrow;

  bool get isFootball => this == Sport.footballKick;

  /// Only the custom sport lets the user set the ball diameter.
  bool get allowsCustomBallDiameter => this == Sport.custom;

  String title(L10n l10n) => switch (this) {
        Sport.cricketBowling => l10n.t('Cricket bowling', 'ক্রিকেট বোলিং'),
        Sport.cricketThrow => l10n.t('Cricket throw', 'ক্রিকেট থ্রো'),
        Sport.footballKick => l10n.t('Football kick', 'ফুটবল কিক'),
        Sport.custom => l10n.t('Custom', 'কাস্টম'),
      };

  String subtitle(L10n l10n) => switch (this) {
        Sport.cricketBowling => l10n.t(
            'Release speed of a delivery, stumps to stumps',
            'ডেলিভারির রিলিজ গতি, স্টাম্প থেকে স্টাম্প',
          ),
        Sport.cricketThrow => l10n.t(
            'Fielding throws over a marked distance',
            'চিহ্নিত দূরত্বে ফিল্ডিং থ্রো',
          ),
        Sport.footballKick => l10n.t(
            'Shot power from the penalty spot or any mark',
            'পেনাল্টি স্পট বা যেকোনো চিহ্ন থেকে শটের গতি',
          ),
        Sport.custom => l10n.t(
            'Any ball over your own distance',
            'নিজের দূরত্বে যেকোনো বল',
          ),
      };

  IconData get icon => switch (this) {
        Sport.cricketBowling => Icons.sports_cricket,
        Sport.cricketThrow => Icons.sports_handball,
        Sport.footballKick => Icons.sports_soccer,
        Sport.custom => Icons.speed,
      };

  Color get tint => switch (this) {
        Sport.cricketBowling || Sport.cricketThrow => AppColors.cricket,
        Sport.footballKick => AppColors.football,
        Sport.custom => AppColors.accentCyan,
      };

  /// Full scale of the speedometer gauge (km/h).
  double get gaugeMaxKmh => switch (this) {
        Sport.cricketBowling => 180,
        Sport.cricketThrow => 160,
        Sport.footballKick => 160,
        Sport.custom => 200,
      };

  /// Ball diameter (m) the engine assumes (cricket 72 mm, football 22 cm, custom 70 mm).
  double get defaultBallDiameterM => switch (this) {
        Sport.cricketBowling || Sport.cricketThrow => 0.072,
        Sport.footballKick => 0.22,
        Sport.custom => 0.07,
      };

  /// Allowed custom ball diameter range (m), matching the engine's clamp.
  static const double minBallDiameterM = 0.02;
  static const double maxBallDiameterM = 0.40;

  /// Calibration distance presets; the first is the default.
  List<DistancePreset> get presets => switch (this) {
        Sport.cricketBowling => const <DistancePreset>[
            // Two marks are exact when the phone faces the pitch square-on (the default, quickest).
            DistancePreset._(Sport.cricketBowling, DistancePreset.stumpsId, 20.12),
            // Four marks let the engine correct a camera that looks at the pitch at an angle.
            DistancePreset._(Sport.cricketBowling, DistancePreset.pitchFourId, 20.12),
            DistancePreset._(Sport.cricketBowling, DistancePreset.creasesId, 17.68),
            DistancePreset._(Sport.cricketBowling, DistancePreset.customId, 10.0),
          ],
        Sport.cricketThrow => const <DistancePreset>[
            DistancePreset._(Sport.cricketThrow, DistancePreset.customId, 10.0),
          ],
        Sport.footballKick => const <DistancePreset>[
            DistancePreset._(Sport.footballKick, DistancePreset.penaltyId, 11.0),
            DistancePreset._(Sport.footballKick, DistancePreset.sixYardId, 5.5),
            DistancePreset._(Sport.footballKick, DistancePreset.customId, 10.0),
          ],
        Sport.custom => const <DistancePreset>[
            DistancePreset._(Sport.custom, DistancePreset.customId, 10.0),
          ],
      };

  DistancePreset get defaultPreset => presets.first;

  /// Presets that use exactly two marks (the video analysis flow places two).
  List<DistancePreset> get twoMarkPresets =>
      <DistancePreset>[for (final DistancePreset p in presets) if (p.markerCount == 2) p];

  /// The preset with [id], or [defaultPreset] when unknown.
  DistancePreset presetById(String? id) {
    for (final DistancePreset p in presets) {
      if (p.id == id) return p;
    }
    return defaultPreset;
  }

  /// Pace bands from slowest to fastest; each band covers [lowerKmh, next.lowerKmh).
  List<PaceCategory> get paceBands => switch (this) {
        Sport.cricketBowling => _cricketBands,
        Sport.cricketThrow => _throwBands,
        Sport.footballKick => _footballBands,
        Sport.custom => _customBands,
      };

  /// The pace band that [kmh] falls into.
  PaceCategory paceCategory(double kmh) {
    final List<PaceCategory> bands = paceBands;
    PaceCategory result = bands.first;
    for (final PaceCategory band in bands) {
      if (kmh >= band.lowerKmh) result = band;
    }
    return result;
  }
}

/// A known distance between two ground marks used to calibrate the camera.
@immutable
class DistancePreset {
  const DistancePreset._(this.sport, this.id, this.meters);

  /// Four marks: both stump bases and both popping creases (0, 1.22, 18.90, 20.12 m).
  static const String pitchFourId = 'pitch4';
  static const String stumpsId = 'stumps';
  static const String creasesId = 'creases';
  static const String penaltyId = 'penalty';
  static const String sixYardId = 'sixYard';
  static const String customId = 'custom';

  final Sport sport;

  /// Persisted identifier (`stumps`, `creases`, `penalty`, `sixYard`, `custom`).
  final String id;

  /// Distance between the two marks (m). For [isCustom] it is only the default
  /// the user starts from.
  final double meters;

  bool get isCustom => id == customId;

  /// Number of ground marks the user places.
  int get markerCount => id == pitchFourId ? 4 : 2;

  /// Distance along the path of each mark, for a two-mark preset at [distance] (m).
  List<double> markerMeters(double distance) =>
      id == pitchFourId ? const <double>[0, 1.22, 18.90, 20.12] : <double>[0, distance];

  /// Instruction for mark [index] (0-based).
  String pointHint(L10n l10n, int index) {
    if (id == pitchFourId) {
      return switch (index) {
        0 => l10n.t("1 of 4: tap the base of the bowler's stumps", '৪টির ১: বোলারের স্টাম্পের গোড়ায় ট্যাপ করুন'),
        1 => l10n.t(
            "2 of 4: tap the bowler's popping crease, middle of the pitch",
            '৪টির ২: বোলারের পপিং ক্রিজে, পিচের মাঝ বরাবর ট্যাপ করুন',
          ),
        2 => l10n.t(
            "3 of 4: tap the batter's popping crease, middle of the pitch",
            '৪টির ৩: ব্যাটারের পপিং ক্রিজে, পিচের মাঝ বরাবর ট্যাপ করুন',
          ),
        _ => l10n.t("4 of 4: tap the base of the batter's stumps", '৪টির ৪: ব্যাটারের স্টাম্পের গোড়ায় ট্যাপ করুন'),
      };
    }
    return index <= 0 ? firstPointHint(l10n) : secondPointHint(l10n);
  }

  String title(L10n l10n) => switch (id) {
        pitchFourId => l10n.t('Full pitch · 4 marks (most accurate)', 'পুরো পিচ · ৪টি চিহ্ন (সবচেয়ে নির্ভুল)'),
        stumpsId => l10n.t('Stumps to stumps', 'স্টাম্প থেকে স্টাম্প'),
        creasesId => l10n.t('Crease to crease', 'ক্রিজ থেকে ক্রিজ'),
        penaltyId => l10n.t('Penalty spot to goal line', 'পেনাল্টি স্পট থেকে গোললাইন'),
        sixYardId => l10n.t('Six-yard line to goal line', 'ছয় গজের লাইন থেকে গোললাইন'),
        _ => l10n.t('Custom distance', 'নিজের দূরত্ব'),
      };

  /// One-line description of what the two marks are.
  String description(L10n l10n) => switch (id) {
        pitchFourId => l10n.t(
            'Both stump bases and both popping creases: corrects for the camera angle',
            'দুই স্টাম্পের গোড়া ও দুই পপিং ক্রিজ: ক্যামেরার কোণ ঠিক করে নেয়',
          ),
        stumpsId => l10n.t(
            "Base of the bowler's stumps to base of the batter's stumps",
            'বোলারের স্টাম্পের গোড়া থেকে ব্যাটারের স্টাম্পের গোড়া',
          ),
        creasesId => l10n.t(
            'Popping crease to popping crease',
            'এক পপিং ক্রিজ থেকে অন্য পপিং ক্রিজ',
          ),
        penaltyId => l10n.t(
            'Penalty spot to the goal line straight ahead',
            'পেনাল্টি স্পট থেকে ঠিক সামনের গোললাইন',
          ),
        sixYardId => l10n.t(
            'Front edge of the goal area to the goal line',
            'গোল এরিয়ার সামনের দাগ থেকে গোললাইন',
          ),
        _ => l10n.t(
            'Two marks on the ground along the ball path',
            'বলের পথ বরাবর মাটিতে দুটি চিহ্ন',
          ),
      };

  String firstPointHint(L10n l10n) => switch (id) {
        stumpsId => l10n.t(
            "Tap the base of the bowler's stumps",
            'বোলারের প্রান্তের স্টাম্পের গোড়ায় ট্যাপ করুন',
          ),
        creasesId => l10n.t(
            "Tap the bowler's popping crease, in the middle of the pitch",
            'বোলারের প্রান্তের পপিং ক্রিজে, পিচের মাঝ বরাবর ট্যাপ করুন',
          ),
        penaltyId => l10n.t('Tap the penalty spot', 'পেনাল্টি স্পটে ট্যাপ করুন'),
        sixYardId => l10n.t(
            'Tap the six-yard line (front of the goal area)',
            'ছয় গজের লাইনে (গোল এরিয়ার সামনে) ট্যাপ করুন',
          ),
        _ => l10n.t(
            'Tap the first mark (start, 0 m)',
            'প্রথম চিহ্নে ট্যাপ করুন (শুরু, ০ মি)',
          ),
      };

  String secondPointHint(L10n l10n) => switch (id) {
        stumpsId => l10n.t(
            "Tap the base of the batter's stumps",
            'ব্যাটারের প্রান্তের স্টাম্পের গোড়ায় ট্যাপ করুন',
          ),
        creasesId => l10n.t(
            "Tap the batter's popping crease",
            'ব্যাটারের প্রান্তের পপিং ক্রিজে ট্যাপ করুন',
          ),
        penaltyId => l10n.t(
            'Tap the goal line straight in front of the spot',
            'স্পটের ঠিক সামনে গোললাইনে ট্যাপ করুন',
          ),
        sixYardId => l10n.t(
            'Tap the goal line straight behind it',
            'তার ঠিক পেছনে গোললাইনে ট্যাপ করুন',
          ),
        _ => l10n.t(
            'Tap the second mark at the distance you entered',
            'আপনার দেওয়া দূরত্বে দ্বিতীয় চিহ্নে ট্যাপ করুন',
          ),
      };

  @override
  bool operator ==(Object other) =>
      other is DistancePreset && other.sport == sport && other.id == id && other.meters == meters;

  @override
  int get hashCode => Object.hash(sport, id, meters);

  @override
  String toString() => 'DistancePreset(${sport.key}/$id, $meters m)';
}

/// A named pace band, e.g. cricket "Fast" for 130-145 km/h.
@immutable
class PaceCategory {
  const PaceCategory(this.id, this.lowerKmh, this._en, this._bn, this.color);

  /// Stable identifier (`slow`, `fast`, `express`, ...).
  final String id;

  /// Inclusive lower bound (km/h); the band ends where the next one starts.
  final double lowerKmh;

  final String _en;
  final String _bn;

  /// Display colour taken from the gauge gradient (slow = cyan, fastest = red).
  final Color color;

  String label(L10n l10n) => l10n.t(_en, _bn);

  @override
  bool operator ==(Object other) => other is PaceCategory && other.id == id && other.lowerKmh == lowerKmh;

  @override
  int get hashCode => Object.hash(id, lowerKmh);

  @override
  String toString() => 'PaceCategory($id >= $lowerKmh km/h)';
}

const Color _band0 = AppColors.accentCyan;
const Color _band1 = Color(0xFF7DEB97);
const Color _band2 = AppColors.accent;
const Color _band3 = Color(0xFFE4D827);
const Color _band4 = AppColors.warning;
const Color _band5 = AppColors.danger;

const List<PaceCategory> _cricketBands = <PaceCategory>[
  PaceCategory('slow', 0, 'Slow', 'ধীর', _band0),
  PaceCategory('slowMedium', 80, 'Slow-medium', 'ধীর-মাঝারি', _band1),
  PaceCategory('medium', 97, 'Medium', 'মাঝারি', _band2),
  PaceCategory('mediumFast', 113, 'Medium-fast', 'মাঝারি-দ্রুত', _band3),
  PaceCategory('fast', 130, 'Fast', 'দ্রুত', _band4),
  PaceCategory('express', 145, 'Express', 'এক্সপ্রেস', _band5),
];

const List<PaceCategory> _throwBands = <PaceCategory>[
  PaceCategory('gentle', 0, 'Gentle', 'হালকা', _band0),
  PaceCategory('solid', 60, 'Solid', 'মজবুত', _band1),
  PaceCategory('strong', 85, 'Strong', 'জোরালো', _band2),
  PaceCategory('bullet', 105, 'Bullet', 'বুলেট', _band4),
  PaceCategory('cannon', 125, 'Cannon arm', 'কামানের মতো', _band5),
];

const List<PaceCategory> _footballBands = <PaceCategory>[
  PaceCategory('soft', 0, 'Soft', 'হালকা', _band0),
  PaceCategory('good', 60, 'Good', 'ভালো', _band1),
  PaceCategory('powerful', 90, 'Powerful', 'শক্তিশালী', _band2),
  PaceCategory('rocket', 110, 'Rocket', 'রকেট', _band4),
  PaceCategory('elite', 130, 'Elite', 'এলিট', _band5),
];

const List<PaceCategory> _customBands = <PaceCategory>[
  PaceCategory('slow', 0, 'Slow', 'ধীর', _band0),
  PaceCategory('moderate', 30, 'Moderate', 'মাঝারি', _band1),
  PaceCategory('quick', 60, 'Quick', 'দ্রুত', _band2),
  PaceCategory('veryFast', 100, 'Very fast', 'খুব দ্রুত', _band4),
  PaceCategory('extreme', 150, 'Extreme', 'চরম', _band5),
];
