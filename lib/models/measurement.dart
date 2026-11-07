import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import 'sport.dart';
import 'wire.dart';

/// Where a measurement came from.
enum MeasurementSource {
  live('live'),
  video('video'),
  manual('manual');

  const MeasurementSource(this.key);

  final String key;

  String label(L10n l10n) => switch (this) {
        MeasurementSource.live => l10n.liveCamera,
        MeasurementSource.video => l10n.slowMotionVideo,
        MeasurementSource.manual => l10n.manual,
      };

  static MeasurementSource fromKey(String? key) {
    for (final MeasurementSource s in values) {
      if (s.key == key) return s;
    }
    return MeasurementSource.live;
  }
}

/// Which speed is shown as the headline number (a user setting).
enum HeadlineSpeed {
  /// Speed at the first tracked point (what broadcast speed guns show).
  release('release'),

  /// Path distance / time over the measured segment.
  average('average');

  const HeadlineSpeed(this.key);

  final String key;

  String label(L10n l10n) => switch (this) {
        HeadlineSpeed.release => l10n.releaseSpeed,
        HeadlineSpeed.average => l10n.averageSpeed,
      };

  static HeadlineSpeed fromKey(String? key) =>
      key == HeadlineSpeed.average.key ? HeadlineSpeed.average : HeadlineSpeed.release;
}

/// Coarse confidence buckets: high >= 0.75, medium >= 0.45, else low.
enum ConfidenceLevel {
  high,
  medium,
  low;

  static const double highThreshold = 0.75;
  static const double mediumThreshold = 0.45;

  static ConfidenceLevel fromConfidence(double confidence) {
    if (confidence >= highThreshold) return ConfidenceLevel.high;
    if (confidence >= mediumThreshold) return ConfidenceLevel.medium;
    return ConfidenceLevel.low;
  }

  String label(L10n l10n) => switch (this) {
        ConfidenceLevel.high => l10n.high,
        ConfidenceLevel.medium => l10n.medium,
        ConfidenceLevel.low => l10n.low,
      };

  Color get color => switch (this) {
        ConfidenceLevel.high => AppColors.accent,
        ConfidenceLevel.medium => AppColors.warning,
        ConfidenceLevel.low => AppColors.danger,
      };
}

/// Warning codes the engine attaches to a measurement, with user-facing text.
abstract final class MeasurementWarnings {
  static const String lowFps = 'lowFps';
  static const String fewPoints = 'fewPoints';
  static const String shortSpan = 'shortSpan';
  static const String steepAxis = 'steepAxis';
  static const String fitDisagreement = 'fitDisagreement';

  static String message(String code, L10n l10n) => switch (code) {
        lowFps => l10n.t(
            'Low frame rate: the speed is less precise.',
            'কম ফ্রেম রেট: গতি কম নির্ভুল।',
          ),
        fewPoints => l10n.t(
            'The ball was seen in only a few frames.',
            'বলটি মাত্র কয়েকটি ফ্রেমে দেখা গেছে।',
          ),
        shortSpan => l10n.t(
            'Only a short part of the flight was tracked.',
            'উড়ানের অল্প অংশই ট্র্যাক করা গেছে।',
          ),
        steepAxis => l10n.t(
            'The camera is not side-on to the ball path.',
            'ক্যামেরা বলের পথের পাশাপাশি নেই।',
          ),
        fitDisagreement => l10n.t(
            'Speed models disagree: treat this result with care.',
            'গতির মডেলগুলো মিলছে না: ফলাফলটি সতর্কভাবে দেখুন।',
          ),
        _ => l10n.t('Check the setup for this result.', 'এই ফলাফলের জন্য সেটআপ যাচাই করুন।'),
      };
}

/// One measured delivery / throw / kick. All speeds are km/h; [track] is in
/// view-normalized coordinates (0..1, x right, y down).
@immutable
class Measurement {
  Measurement({
    required this.id,
    required this.timestamp,
    required this.sport,
    required this.source,
    required this.speedKmh,
    required this.releaseSpeedKmh,
    required this.averageSpeedKmh,
    this.endSpeedKmh,
    this.postBounceSpeedKmh,
    required this.confidence,
    required this.errorMarginKmh,
    required this.pointsUsed,
    required this.fps,
    required this.flightTimeMs,
    required this.distanceM,
    this.bounceIndex,
    this.releaseHeightM,
    List<Offset> track = const <Offset>[],
    List<String> warnings = const <String>[],
    this.playerName,
    this.note,
  })  : track = List<Offset>.unmodifiable(track),
        warnings = List<String>.unmodifiable(warnings);

  /// Builds a measurement from the native MeasurementMap (ARCHITECTURE.md §6).
  ///
  /// Tolerant of int/double mixing and missing optional keys. Track points are
  /// rounded to 4 decimals (0.1 px on a 1280 px view) so stored history stays
  /// compact. Throws [FormatException] when no usable speed is present.
  factory Measurement.fromNative(
    Map<Object?, Object?> data, {
    required Sport sport,
    required MeasurementSource source,
    String? playerName,
    DateTime? now,
    String? id,
  }) {
    final Map<String, Object?> m = Wire.toMap(data)!;
    final double? release = Wire.toDouble(m['releaseSpeedKmh']);
    final double? headline = Wire.toDouble(m['speedKmh']) ?? release;
    if (headline == null || headline <= 0) {
      throw const FormatException('Measurement map has no valid speedKmh');
    }
    final double releaseKmh = release ?? headline;
    final String? player = playerName?.trim();
    return Measurement(
      id: id ?? newId(),
      timestamp: now ?? DateTime.now(),
      sport: sport,
      source: source,
      speedKmh: headline,
      releaseSpeedKmh: releaseKmh,
      averageSpeedKmh: Wire.toDouble(m['averageSpeedKmh']) ?? releaseKmh,
      endSpeedKmh: Wire.toDouble(m['endSpeedKmh']),
      postBounceSpeedKmh: Wire.toDouble(m['postBounceSpeedKmh']),
      confidence: (Wire.toDouble(m['confidence']) ?? 0).clamp(0.0, 1.0),
      errorMarginKmh: (Wire.toDouble(m['errorMarginKmh']) ?? 0).abs(),
      pointsUsed: math.max(0, Wire.toInt(m['pointsUsed']) ?? 0),
      fps: Wire.toDouble(m['fps']) ?? 0,
      flightTimeMs: Wire.toDouble(m['flightTimeMs']) ?? 0,
      distanceM: Wire.toDouble(m['distanceM']) ?? 0,
      bounceIndex: Wire.toInt(m['bounceIndex']),
      releaseHeightM: Wire.toDouble(m['releaseHeightM']),
      track: <Offset>[
        for (final Offset p in Wire.toOffsets(m['track'])) Offset(Wire.round(p.dx, 4), Wire.round(p.dy, 4)),
      ],
      warnings: Wire.toStringList(m['warnings']),
      playerName: player == null || player.isEmpty ? null : player,
    );
  }

  /// A hand-entered result (e.g. timed over a known distance).
  factory Measurement.manual({
    required Sport sport,
    required double speedKmh,
    double distanceM = 0,
    double flightTimeMs = 0,
    String? playerName,
    String? note,
    DateTime? now,
    String? id,
  }) {
    return Measurement(
      id: id ?? newId(),
      timestamp: now ?? DateTime.now(),
      sport: sport,
      source: MeasurementSource.manual,
      speedKmh: speedKmh,
      releaseSpeedKmh: speedKmh,
      averageSpeedKmh: speedKmh,
      confidence: 1,
      errorMarginKmh: 0,
      pointsUsed: 0,
      fps: 0,
      flightTimeMs: flightTimeMs,
      distanceM: distanceM,
      playerName: playerName,
      note: note,
    );
  }

  /// Parses the persisted form written by [toJson]. Throws [FormatException]
  /// when required fields are missing.
  factory Measurement.fromJson(Map<String, Object?> json) {
    final String? id = Wire.toStr(json['id']);
    final int? us = Wire.toInt(json['timestampUs']);
    final Sport? sport = Sport.tryFromKey(Wire.toStr(json['sport']));
    final double? speed = Wire.toDouble(json['speedKmh']);
    if (id == null || id.isEmpty || us == null || sport == null || speed == null) {
      throw FormatException('Invalid measurement JSON', json.toString());
    }
    return Measurement(
      id: id,
      timestamp: DateTime.fromMicrosecondsSinceEpoch(us),
      sport: sport,
      source: MeasurementSource.fromKey(Wire.toStr(json['source'])),
      speedKmh: speed,
      releaseSpeedKmh: Wire.toDouble(json['releaseSpeedKmh']) ?? speed,
      averageSpeedKmh: Wire.toDouble(json['averageSpeedKmh']) ?? speed,
      endSpeedKmh: Wire.toDouble(json['endSpeedKmh']),
      postBounceSpeedKmh: Wire.toDouble(json['postBounceSpeedKmh']),
      confidence: Wire.toDouble(json['confidence']) ?? 0,
      errorMarginKmh: Wire.toDouble(json['errorMarginKmh']) ?? 0,
      pointsUsed: Wire.toInt(json['pointsUsed']) ?? 0,
      fps: Wire.toDouble(json['fps']) ?? 0,
      flightTimeMs: Wire.toDouble(json['flightTimeMs']) ?? 0,
      distanceM: Wire.toDouble(json['distanceM']) ?? 0,
      bounceIndex: Wire.toInt(json['bounceIndex']),
      releaseHeightM: Wire.toDouble(json['releaseHeightM']),
      track: Wire.toOffsets(json['track']),
      warnings: Wire.toStringList(json['warnings']),
      playerName: Wire.toStr(json['playerName']),
      note: Wire.toStr(json['note']),
    );
  }

  final String id;
  final DateTime timestamp;
  final Sport sport;
  final MeasurementSource source;

  /// Headline speed as reported by the engine (= release speed).
  final double speedKmh;
  final double releaseSpeedKmh;
  final double averageSpeedKmh;
  final double? endSpeedKmh;
  final double? postBounceSpeedKmh;

  /// 0..1.
  final double confidence;

  /// ~95 % half-width of the speed estimate.
  final double errorMarginKmh;
  final int pointsUsed;
  final double fps;
  final double flightTimeMs;
  final double distanceM;

  /// Index into [track] of the bounce point, if any.
  final int? bounceIndex;
  final double? releaseHeightM;

  /// Ball path in view-normalized coordinates, chronological.
  final List<Offset> track;

  /// Codes from [MeasurementWarnings].
  final List<String> warnings;
  final String? playerName;
  final String? note;

  ConfidenceLevel get confidenceLevel => ConfidenceLevel.fromConfidence(confidence);

  bool get hasBounce => bounceIndex != null;

  /// The speed to headline according to the user's [HeadlineSpeed] setting.
  double headlineKmh(HeadlineSpeed headline) =>
      headline == HeadlineSpeed.average ? averageSpeedKmh : releaseSpeedKmh;

  /// Unique, roughly time-ordered id: base-36 microseconds + random suffix.
  static String newId() {
    final String time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final String rand = _random.nextInt(0x7fffffff).toRadixString(36).padLeft(6, '0');
    return '$time-$rand';
  }

  static final math.Random _random = math.Random();

  static const int jsonVersion = 1;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'timestampUs': timestamp.microsecondsSinceEpoch,
        'sport': sport.key,
        'source': source.key,
        'speedKmh': _finite(speedKmh),
        'releaseSpeedKmh': _finite(releaseSpeedKmh),
        'averageSpeedKmh': _finite(averageSpeedKmh),
        if (endSpeedKmh != null) 'endSpeedKmh': _finite(endSpeedKmh!),
        if (postBounceSpeedKmh != null) 'postBounceSpeedKmh': _finite(postBounceSpeedKmh!),
        'confidence': _finite(confidence),
        'errorMarginKmh': _finite(errorMarginKmh),
        'pointsUsed': pointsUsed,
        'fps': _finite(fps),
        'flightTimeMs': _finite(flightTimeMs),
        'distanceM': _finite(distanceM),
        'bounceIndex': ?bounceIndex,
        if (releaseHeightM != null) 'releaseHeightM': _finite(releaseHeightM!),
        'track': Wire.fromOffsets(track),
        'warnings': warnings,
        'playerName': ?playerName,
        'note': ?note,
      };

  // jsonEncode throws on NaN / Infinity.
  static double? _finite(double v) => v.isFinite ? v : null;

  /// Copy with replaced fields. Nullable fields can only be replaced with a
  /// value here; use [withPlayer] / [withNote] to clear them.
  Measurement copyWith({
    String? id,
    DateTime? timestamp,
    Sport? sport,
    MeasurementSource? source,
    double? speedKmh,
    double? releaseSpeedKmh,
    double? averageSpeedKmh,
    double? endSpeedKmh,
    double? postBounceSpeedKmh,
    double? confidence,
    double? errorMarginKmh,
    int? pointsUsed,
    double? fps,
    double? flightTimeMs,
    double? distanceM,
    int? bounceIndex,
    double? releaseHeightM,
    List<Offset>? track,
    List<String>? warnings,
    String? playerName,
    String? note,
  }) {
    return Measurement(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      sport: sport ?? this.sport,
      source: source ?? this.source,
      speedKmh: speedKmh ?? this.speedKmh,
      releaseSpeedKmh: releaseSpeedKmh ?? this.releaseSpeedKmh,
      averageSpeedKmh: averageSpeedKmh ?? this.averageSpeedKmh,
      endSpeedKmh: endSpeedKmh ?? this.endSpeedKmh,
      postBounceSpeedKmh: postBounceSpeedKmh ?? this.postBounceSpeedKmh,
      confidence: confidence ?? this.confidence,
      errorMarginKmh: errorMarginKmh ?? this.errorMarginKmh,
      pointsUsed: pointsUsed ?? this.pointsUsed,
      fps: fps ?? this.fps,
      flightTimeMs: flightTimeMs ?? this.flightTimeMs,
      distanceM: distanceM ?? this.distanceM,
      bounceIndex: bounceIndex ?? this.bounceIndex,
      releaseHeightM: releaseHeightM ?? this.releaseHeightM,
      track: track ?? this.track,
      warnings: warnings ?? this.warnings,
      playerName: playerName ?? this.playerName,
      note: note ?? this.note,
    );
  }

  /// Copy with [playerName] set or cleared (null / blank clears it).
  Measurement withPlayer(String? playerName) => _withNullable(player: _clean(playerName), note: note);

  /// Copy with [note] set or cleared (null / blank clears it).
  Measurement withNote(String? note) => _withNullable(player: playerName, note: _clean(note));

  static String? _clean(String? s) {
    final String? trimmed = s?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  Measurement _withNullable({required String? player, required String? note}) {
    return Measurement(
      id: id,
      timestamp: timestamp,
      sport: sport,
      source: source,
      speedKmh: speedKmh,
      releaseSpeedKmh: releaseSpeedKmh,
      averageSpeedKmh: averageSpeedKmh,
      endSpeedKmh: endSpeedKmh,
      postBounceSpeedKmh: postBounceSpeedKmh,
      confidence: confidence,
      errorMarginKmh: errorMarginKmh,
      pointsUsed: pointsUsed,
      fps: fps,
      flightTimeMs: flightTimeMs,
      distanceM: distanceM,
      bounceIndex: bounceIndex,
      releaseHeightM: releaseHeightM,
      track: track,
      warnings: warnings,
      playerName: player,
      note: note,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is Measurement &&
        other.id == id &&
        other.timestamp.microsecondsSinceEpoch == timestamp.microsecondsSinceEpoch &&
        other.sport == sport &&
        other.source == source &&
        other.speedKmh == speedKmh &&
        other.releaseSpeedKmh == releaseSpeedKmh &&
        other.averageSpeedKmh == averageSpeedKmh &&
        other.endSpeedKmh == endSpeedKmh &&
        other.postBounceSpeedKmh == postBounceSpeedKmh &&
        other.confidence == confidence &&
        other.errorMarginKmh == errorMarginKmh &&
        other.pointsUsed == pointsUsed &&
        other.fps == fps &&
        other.flightTimeMs == flightTimeMs &&
        other.distanceM == distanceM &&
        other.bounceIndex == bounceIndex &&
        other.releaseHeightM == releaseHeightM &&
        listEquals(other.track, track) &&
        listEquals(other.warnings, warnings) &&
        other.playerName == playerName &&
        other.note == note;
  }

  @override
  int get hashCode => Object.hash(
        id,
        timestamp.microsecondsSinceEpoch,
        sport,
        source,
        speedKmh,
        releaseSpeedKmh,
        averageSpeedKmh,
        confidence,
        pointsUsed,
        Object.hashAll(track),
        Object.hashAll(warnings),
        playerName,
        note,
      );

  @override
  String toString() =>
      'Measurement($id, ${sport.key}, ${speedKmh.toStringAsFixed(1)} km/h, ${source.key}, $timestamp)';
}
