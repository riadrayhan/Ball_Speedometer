import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import 'camera_info.dart';
import 'measurement.dart';
import 'sport.dart';
import 'wire.dart';

/// An event from the native EventChannel `com.riad.ball_speedometer/speed_events`.
///
/// Switch exhaustively over the subclasses:
/// ```dart
/// switch (event) {
///   case CameraStateEvent(): ...
///   case StatsEvent(:final stats): ...
///   case TrackEvent(:final points, :final confirmed): ...
///   case MeasurementEvent(): ...
///   case RejectedEvent(:final reason): ...
///   case VideoProgressEvent(:final progress): ...
/// }
/// ```
@immutable
sealed class SpeedEvent {
  const SpeedEvent();

  /// Parses an event map; null for unknown `type`s or non-map input, so newer
  /// native builds can add events without breaking older Dart code.
  static SpeedEvent? fromMap(Object? raw) {
    final Map<String, Object?>? m = Wire.toMap(raw);
    if (m == null) return null;
    switch (Wire.toStr(m['type'])) {
      case 'cameraState':
        return CameraStateEvent(
          state: CameraState.fromWire(m['state']),
          message: Wire.toStr(m['message']),
          fps: Wire.toInt(m['fps']),
          resolution: Wire.toStr(m['resolution']),
          manualExposure: Wire.toBool(m['manualExposure']),
        );
      case 'stats':
        return StatsEvent(CameraStats.fromMap(m));
      case 'track':
        return TrackEvent(points: Wire.toOffsets(m['points']), confirmed: Wire.toBool(m['confirmed']) ?? false);
      case 'measurement':
        final Map<String, Object?>? data = Wire.toMap(m['data']);
        return data == null ? null : MeasurementEvent(data);
      case 'rejected':
        return RejectedEvent(
          reason: Wire.toStr(m['reason']) ?? 'unknown',
          detail: Wire.toStr(m['detail']) ?? '',
        );
      case 'videoProgress':
        return VideoProgressEvent((Wire.toDouble(m['progress']) ?? 0).clamp(0.0, 1.0));
      default:
        return null;
    }
  }
}

/// Camera lifecycle: `starting` / `running` / `stopped` / `error`.
final class CameraStateEvent extends SpeedEvent {
  const CameraStateEvent({required this.state, this.message, this.fps, this.resolution, this.manualExposure});

  final CameraState state;

  /// Error / diagnostic text (not localized).
  final String? message;
  final int? fps;
  final String? resolution;
  final bool? manualExposure;

  @override
  bool operator ==(Object other) =>
      other is CameraStateEvent &&
      other.state == state &&
      other.message == message &&
      other.fps == fps &&
      other.resolution == resolution &&
      other.manualExposure == manualExposure;

  @override
  int get hashCode => Object.hash(state, message, fps, resolution, manualExposure);

  @override
  String toString() => 'CameraStateEvent(${state.wire}${message == null ? '' : ': $message'})';
}

/// Pipeline statistics, ~2 Hz while the camera runs.
final class StatsEvent extends SpeedEvent {
  const StatsEvent(this.stats);

  final CameraStats stats;

  @override
  bool operator ==(Object other) => other is StatsEvent && other.stats == stats;

  @override
  int get hashCode => stats.hashCode;

  @override
  String toString() => 'StatsEvent($stats)';
}

/// The current ball track (view-normalized). Empty [points] clears the overlay.
final class TrackEvent extends SpeedEvent {
  TrackEvent({required List<Offset> points, required this.confirmed}) : points = List<Offset>.unmodifiable(points);

  final List<Offset> points;

  /// The track moves like a ball (passed the engine's confirmation gates).
  final bool confirmed;

  bool get isClear => points.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is TrackEvent && other.confirmed == confirmed && listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(confirmed, Object.hashAll(points));

  @override
  String toString() => 'TrackEvent(${points.length} points, confirmed $confirmed)';
}

/// A finished measurement; [data] is the native MeasurementMap.
final class MeasurementEvent extends SpeedEvent {
  MeasurementEvent(Map<String, Object?> data) : data = Map<String, Object?>.unmodifiable(data);

  final Map<String, Object?> data;

  /// Builds the [Measurement]; null when the map has no usable speed.
  Measurement? toMeasurement({
    required Sport sport,
    MeasurementSource source = MeasurementSource.live,
    String? playerName,
    DateTime? now,
    String? id,
  }) {
    try {
      return Measurement.fromNative(data, sport: sport, source: source, playerName: playerName, now: now, id: id);
    } on FormatException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) => other is MeasurementEvent && Wire.deepEquals(other.data, data);

  @override
  int get hashCode => Object.hashAllUnordered(data.keys);

  @override
  String toString() => 'MeasurementEvent(${data['speedKmh']} km/h)';
}

/// A track that ended without a valid measurement.
final class RejectedEvent extends SpeedEvent {
  const RejectedEvent({required this.reason, required this.detail});

  static const String tooFewPoints = 'tooFewPoints';
  static const String tooSlow = 'tooSlow';
  static const String tooFast = 'tooFast';
  static const String poorFit = 'poorFit';
  static const String shortSpan = 'shortSpan';
  static const String wrongDirection = 'wrongDirection';

  final String reason;

  /// Diagnostic detail from the engine (not localized).
  final String detail;

  /// User-facing explanation of [reason].
  String message(L10n l10n) => switch (reason) {
        tooFewPoints => l10n.t(
            'The ball was not seen in enough frames.',
            'যথেষ্ট ফ্রেমে বলটি দেখা যায়নি।',
          ),
        tooSlow => l10n.t('Too slow to be a ball in play.', 'খেলার বল হিসেবে খুব ধীর।'),
        tooFast => l10n.t(
            'Implausibly fast: probably not the ball.',
            'অবিশ্বাস্য রকম দ্রুত: সম্ভবত বল নয়।',
          ),
        poorFit => l10n.t(
            'The ball path was too irregular to measure.',
            'বলের পথ মাপার জন্য খুব অনিয়মিত ছিল।',
          ),
        shortSpan => l10n.t(
            'The ball covered too little of the marked path.',
            'চিহ্নিত পথের খুব অল্প অংশ বলটি পার হয়েছে।',
          ),
        wrongDirection => l10n.t(
            'The ball moved the wrong way along the path.',
            'বলটি পথ বরাবর উল্টো দিকে গেছে।',
          ),
        _ => l10n.t('That one could not be measured.', 'এটি মাপা যায়নি।'),
      };

  @override
  bool operator ==(Object other) => other is RejectedEvent && other.reason == reason && other.detail == detail;

  @override
  int get hashCode => Object.hash(reason, detail);

  @override
  String toString() => 'RejectedEvent($reason: $detail)';
}

/// Progress of `videoAnalyze`, 0..1.
final class VideoProgressEvent extends SpeedEvent {
  const VideoProgressEvent(this.progress);

  final double progress;

  @override
  bool operator ==(Object other) => other is VideoProgressEvent && other.progress == progress;

  @override
  int get hashCode => progress.hashCode;

  @override
  String toString() => 'VideoProgressEvent(${(progress * 100).toStringAsFixed(0)}%)';
}
