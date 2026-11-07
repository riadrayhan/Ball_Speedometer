import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import 'sport.dart';
import 'wire.dart';

/// A tapped ground mark: [position] in view-normalized coords (0..1) and its
/// distance along the ball path in metres.
@immutable
class CalibrationPoint {
  const CalibrationPoint(this.position, this.meters);

  final Offset position;
  final double meters;

  /// `[nx, ny, meters]` as sent to native `setCalibration` / `videoAnalyze`.
  List<double> toWire() => <double>[position.dx, position.dy, meters];

  Map<String, Object?> toJson() => <String, Object?>{'x': position.dx, 'y': position.dy, 'm': meters};

  /// Reads `{x, y, m}` or `[x, y, m]`; null when malformed.
  static CalibrationPoint? tryParse(Object? v) {
    if (v is List && v.length >= 3) {
      final Offset? p = Wire.toOffset(v);
      final double? m = Wire.toDouble(v[2]);
      return p != null && m != null ? CalibrationPoint(p, m) : null;
    }
    final Map<String, Object?>? map = Wire.toMap(v);
    if (map == null) return null;
    final Offset? p = Wire.toOffset(map);
    final double? m = Wire.toDouble(map['m'] ?? map['meters']);
    return p != null && m != null ? CalibrationPoint(p, m) : null;
  }

  CalibrationPoint copyWith({Offset? position, double? meters}) =>
      CalibrationPoint(position ?? this.position, meters ?? this.meters);

  @override
  bool operator ==(Object other) =>
      other is CalibrationPoint && other.position == position && other.meters == meters;

  @override
  int get hashCode => Object.hash(position, meters);

  @override
  String toString() => 'CalibrationPoint(${position.dx.toStringAsFixed(3)}, '
      '${position.dy.toStringAsFixed(3)}, $meters m)';
}

/// Error codes returned by native `setCalibration` (and `calibration:<code>`
/// from `videoAnalyze`), with user-facing text.
abstract final class CalibrationErrors {
  static const String tooFewPoints = 'tooFewPoints';
  static const String pointsTooClose = 'pointsTooClose';
  static const String duplicateDistance = 'duplicateDistance';
  static const String nonMonotonic = 'nonMonotonic';
  static const String axisTooVertical = 'axisTooVertical';
  static const String noFrame = 'noFrame';

  static String message(String code, L10n l10n) => switch (code) {
        tooFewPoints => l10n.t(
            'Tap at least two marks on the ground.',
            'মাটিতে অন্তত দুটি চিহ্নে ট্যাপ করুন।',
          ),
        pointsTooClose => l10n.t(
            'The marks are too close together on screen. Use marks further apart.',
            'স্ক্রিনে চিহ্নগুলো খুব কাছাকাছি। আরও দূরের চিহ্ন ব্যবহার করুন।',
          ),
        duplicateDistance => l10n.t(
            'Two marks have the same distance. Each mark needs its own distance.',
            'দুটি চিহ্নের দূরত্ব একই। প্রতিটি চিহ্নের আলাদা দূরত্ব দিন।',
          ),
        nonMonotonic => l10n.t(
            'The distances must increase along the path, in the order you tap.',
            'ট্যাপের ক্রম অনুযায়ী পথ বরাবর দূরত্ব বাড়তে হবে।',
          ),
        axisTooVertical => l10n.t(
            'The path runs too steeply on screen. Place the phone side-on to the ball path.',
            'স্ক্রিনে পথটি খুব খাড়া। ফোনটি বলের পথের পাশে রাখুন।',
          ),
        noFrame => l10n.t(
            'The camera is not ready yet. Try again in a moment.',
            'ক্যামেরা এখনও প্রস্তুত নয়। একটু পরে আবার চেষ্টা করুন।',
          ),
        _ => l10n.t('Calibration failed. Tap the marks again.', 'ক্যালিব্রেশন ব্যর্থ। আবার চিহ্নে ট্যাপ করুন।'),
      };
}

/// Warning codes in a successful calibration, with user-facing text.
abstract final class CalibrationWarnings {
  static const String ballTooSmall = 'ballTooSmall';
  static const String steepAxis = 'steepAxis';
  static const String shortBaseline = 'shortBaseline';

  static String message(String code, L10n l10n) => switch (code) {
        ballTooSmall => l10n.t(
            'The ball will look very small. Move closer or zoom in.',
            'বলটি খুব ছোট দেখাবে। কাছে আসুন বা জুম করুন।',
          ),
        steepAxis => l10n.t(
            'The path is tilted on screen. A side-on view is more accurate.',
            'স্ক্রিনে পথটি হেলানো। পাশ থেকে দেখলে বেশি নির্ভুল হয়।',
          ),
        shortBaseline => l10n.t(
            'The marks cover a small part of the view. Wider marks are more accurate.',
            'চিহ্নগুলো দৃশ্যের অল্প অংশ জুড়ে আছে। আরও দূরের চিহ্ন বেশি নির্ভুল।',
          ),
        _ => l10n.t('Check the calibration.', 'ক্যালিব্রেশন যাচাই করুন।'),
      };
}

/// Result of native `setCalibration`.
@immutable
class CalibrationResult {
  CalibrationResult({
    required this.ok,
    this.error,
    List<Offset> roi = const <Offset>[],
    this.ballSizePx = 0,
    this.pixelsPerMeter = 0,
    this.axisAngleDeg = 0,
    List<String> warnings = const <String>[],
  })  : roi = List<Offset>.unmodifiable(roi),
        warnings = List<String>.unmodifiable(warnings);

  /// A failed result with [code] (see [CalibrationErrors]).
  factory CalibrationResult.failure(String code) => CalibrationResult(ok: false, error: code);

  /// Parses `{ok: true, roi, ballSizePx, pixelsPerMeter, axisAngleDeg, warnings}`
  /// or `{ok: false, error}`. Anything unreadable becomes a failure.
  factory CalibrationResult.fromMap(Object? map) {
    final Map<String, Object?>? m = Wire.toMap(map);
    if (m == null) return CalibrationResult.failure('invalidResponse');
    if (Wire.toBool(m['ok']) != true) {
      return CalibrationResult.failure(Wire.toStr(m['error']) ?? 'unknown');
    }
    return CalibrationResult(
      ok: true,
      roi: Wire.toOffsets(m['roi']),
      ballSizePx: Wire.toDouble(m['ballSizePx']) ?? 0,
      pixelsPerMeter: Wire.toDouble(m['pixelsPerMeter']) ?? 0,
      axisAngleDeg: Wire.toDouble(m['axisAngleDeg']) ?? 0,
      warnings: Wire.toStringList(m['warnings']),
    );
  }

  final bool ok;

  /// Error code when ![ok] (see [CalibrationErrors]).
  final String? error;

  /// Detection band polygon, view-normalized.
  final List<Offset> roi;

  /// Expected ball diameter in buffer pixels along the path.
  final double ballSizePx;
  final double pixelsPerMeter;

  /// Path angle vs. image horizontal (0 = ideal side-on).
  final double axisAngleDeg;

  /// Codes from [CalibrationWarnings].
  final List<String> warnings;

  bool hasWarning(String code) => warnings.contains(code);

  /// Localized error text, or null when [ok].
  String? errorMessage(L10n l10n) => ok ? null : CalibrationErrors.message(error ?? '', l10n);

  @override
  bool operator ==(Object other) =>
      other is CalibrationResult &&
      other.ok == ok &&
      other.error == error &&
      listEquals(other.roi, roi) &&
      other.ballSizePx == ballSizePx &&
      other.pixelsPerMeter == pixelsPerMeter &&
      other.axisAngleDeg == axisAngleDeg &&
      listEquals(other.warnings, warnings);

  @override
  int get hashCode =>
      Object.hash(ok, error, Object.hashAll(roi), ballSizePx, pixelsPerMeter, axisAngleDeg, Object.hashAll(warnings));

  @override
  String toString() => ok
      ? 'CalibrationResult(ok, ${ballSizePx.toStringAsFixed(1)} px ball, '
          '${axisAngleDeg.toStringAsFixed(1)}°, warnings: $warnings)'
      : 'CalibrationResult(error: $error)';
}

/// The last calibration of a sport, persisted in settings so the user can
/// reuse it when the phone has not moved.
@immutable
class SavedCalibration {
  SavedCalibration({
    required this.sport,
    required this.presetId,
    required List<CalibrationPoint> points,
    required this.zoomLinear,
    required this.savedAt,
  }) : points = List<CalibrationPoint>.unmodifiable(points);

  /// Parses [toJson] output; throws [FormatException] when malformed.
  factory SavedCalibration.fromJson(Map<String, Object?> json) =>
      tryFromJson(json) ?? (throw FormatException('Invalid saved calibration', json.toString()));

  /// Parses [toJson] output; null when malformed.
  static SavedCalibration? tryFromJson(Object? json) {
    final Map<String, Object?>? m = Wire.toMap(json);
    if (m == null) return null;
    final Sport? sport = Sport.tryFromKey(Wire.toStr(m['sport']));
    final int? savedAtMs = Wire.toInt(m['savedAt']);
    final List<CalibrationPoint> points = <CalibrationPoint>[
      for (final Object? p in Wire.toList(m['points']) ?? const <Object?>[])
        if (CalibrationPoint.tryParse(p) case final CalibrationPoint cp) cp,
    ];
    if (sport == null || savedAtMs == null || points.length < 2) return null;
    return SavedCalibration(
      sport: sport,
      presetId: Wire.toStr(m['presetId']) ?? sport.defaultPreset.id,
      points: points,
      zoomLinear: (Wire.toDouble(m['zoomLinear']) ?? 0).clamp(0.0, 1.0),
      savedAt: DateTime.fromMillisecondsSinceEpoch(savedAtMs),
    );
  }

  final Sport sport;

  /// [DistancePreset.id] used for this calibration.
  final String presetId;
  final List<CalibrationPoint> points;

  /// Linear zoom (0..1) at calibration time; a different zoom invalidates it.
  final double zoomLinear;
  final DateTime savedAt;

  DistancePreset get preset => sport.presetById(presetId);

  Map<String, Object?> toJson() => <String, Object?>{
        'sport': sport.key,
        'presetId': presetId,
        'points': <Map<String, Object?>>[for (final CalibrationPoint p in points) p.toJson()],
        'zoomLinear': zoomLinear,
        'savedAt': savedAt.millisecondsSinceEpoch,
      };

  @override
  bool operator ==(Object other) =>
      other is SavedCalibration &&
      other.sport == sport &&
      other.presetId == presetId &&
      listEquals(other.points, points) &&
      other.zoomLinear == zoomLinear &&
      other.savedAt.millisecondsSinceEpoch == savedAt.millisecondsSinceEpoch;

  @override
  int get hashCode => Object.hash(sport, presetId, Object.hashAll(points), zoomLinear, savedAt.millisecondsSinceEpoch);

  @override
  String toString() => 'SavedCalibration(${sport.key}/$presetId, ${points.length} points, zoom $zoomLinear)';
}
