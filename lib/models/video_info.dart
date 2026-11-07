import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import 'calibration.dart';
import 'measurement.dart';
import 'sport.dart';
import 'wire.dart';

/// Where the capture frame rate of an imported clip was read from.
enum CaptureFpsSource {
  /// `com.android.capture.fps` (Android camera apps).
  android('android'),

  /// Samsung slow-motion metadata (SEF / smta).
  samsung('samsung'),

  /// `MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE`.
  platform('platform');

  const CaptureFpsSource(this.wire);

  final String wire;

  static CaptureFpsSource? fromWire(Object? value) {
    for (final CaptureFpsSource s in values) {
      if (s.wire == value) return s;
    }
    return null;
  }
}

/// Metadata of an opened video (`videoOpen`).
@immutable
class VideoInfo {
  const VideoInfo({
    required this.frameCount,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.rotation,
    this.captureFps,
    this.captureFpsSource,
    required this.fileFps,
    required this.timeStretched,
    required this.supported,
  });

  factory VideoInfo.fromMap(Object? map) {
    final Map<String, Object?> m = Wire.toMap(map) ?? const <String, Object?>{};
    final double? capture = Wire.toDouble(m['captureFps']);
    return VideoInfo(
      frameCount: Wire.toInt(m['frameCount']) ?? 0,
      durationMs: Wire.toDouble(m['durationMs']) ?? 0,
      width: Wire.toInt(m['width']) ?? 0,
      height: Wire.toInt(m['height']) ?? 0,
      rotation: Wire.toInt(m['rotation']) ?? 0,
      captureFps: capture != null && capture > 0 ? capture : null,
      captureFpsSource: CaptureFpsSource.fromWire(m['captureFpsSource']),
      fileFps: Wire.toDouble(m['fileFps']) ?? 0,
      timeStretched: Wire.toBool(m['timeStretched']) ?? false,
      supported: Wire.toBool(m['supported']) ?? false,
    );
  }

  /// Rates above this are usually interpolated, not real sensor frames.
  static const double interpolationSuspectFps = 480;

  /// Common slow-motion capture rates offered when the rate is unknown.
  static const List<double> commonCaptureRates = <double>[30, 60, 120, 240, 480, 960];

  final int frameCount;

  /// File playback duration.
  final double durationMs;

  /// Upright frame size.
  final int width;
  final int height;

  /// Rotation metadata (0/90/180/270).
  final int rotation;

  /// Real capture rate, if the file says so. Null: ask the user (never assume).
  final double? captureFps;
  final CaptureFpsSource? captureFpsSource;

  /// Playback frame rate of the file.
  final double fileFps;

  /// The file plays slower than it was captured (slow-motion export).
  final bool timeStretched;

  /// Frame-accurate decoding is available (API >= 28).
  final bool supported;

  bool get needsCaptureFpsInput => captureFps == null;

  bool get likelyInterpolated => (captureFps ?? 0) > interpolationSuspectFps;

  /// Upright width / height (16/9 when unknown).
  double get aspectRatio => width > 0 && height > 0 ? width / height : 16 / 9;

  Duration get duration => Duration(microseconds: (durationMs * 1000).round());

  /// Real-time seconds between two frames given the capture rate in use.
  double realSecondsBetween(int fromIndex, int toIndex, double effectiveCaptureFps) {
    if (effectiveCaptureFps <= 0) return 0;
    return (toIndex - fromIndex) / effectiveCaptureFps;
  }

  @override
  bool operator ==(Object other) =>
      other is VideoInfo &&
      other.frameCount == frameCount &&
      other.durationMs == durationMs &&
      other.width == width &&
      other.height == height &&
      other.rotation == rotation &&
      other.captureFps == captureFps &&
      other.captureFpsSource == captureFpsSource &&
      other.fileFps == fileFps &&
      other.timeStretched == timeStretched &&
      other.supported == supported;

  @override
  int get hashCode => Object.hash(frameCount, durationMs, width, height, rotation, captureFps, captureFpsSource,
      fileFps, timeStretched, supported);

  @override
  String toString() => 'VideoInfo($frameCount frames, ${width}x$height, capture $captureFps fps '
      '(${captureFpsSource?.wire}), file $fileFps fps, stretched $timeStretched, supported $supported)';
}

/// Error codes of `videoAnalyze`, with user-facing text.
abstract final class VideoAnalysisErrors {
  static const String noBallFound = 'noBallFound';
  static const String cancelled = 'cancelled';
  static const String decodeError = 'decodeError';

  /// Prefix of calibration failures: `calibration:<CalibrationErrors code>`.
  static const String calibrationPrefix = 'calibration:';

  static String message(String code, L10n l10n) {
    if (code.startsWith(calibrationPrefix)) {
      return CalibrationErrors.message(code.substring(calibrationPrefix.length), l10n);
    }
    return switch (code) {
      noBallFound => l10n.t(
          'No ball flight was found between the selected frames. Check the marks and the frame range.',
          'নির্বাচিত ফ্রেমগুলোর মধ্যে বলের উড়ান পাওয়া যায়নি। চিহ্ন ও ফ্রেম পরিসর যাচাই করুন।',
        ),
      cancelled => l10n.t('Analysis cancelled.', 'বিশ্লেষণ বাতিল করা হয়েছে।'),
      decodeError => l10n.t(
          'This video could not be decoded.',
          'এই ভিডিওটি ডিকোড করা যায়নি।',
        ),
      _ => l10n.t('Video analysis failed.', 'ভিডিও বিশ্লেষণ ব্যর্থ হয়েছে।'),
    };
  }
}

/// Result of `videoAnalyze`.
@immutable
class VideoAnalysisResult {
  VideoAnalysisResult({
    required this.ok,
    Map<String, Object?>? measurementData,
    this.firstFrame,
    this.lastFrame,
    this.error,
    this.detail,
  }) : measurementData = measurementData == null ? null : Map<String, Object?>.unmodifiable(measurementData);

  factory VideoAnalysisResult.failure(String error, {String? detail}) =>
      VideoAnalysisResult(ok: false, error: error, detail: detail);

  /// Parses `{ok: true, measurement, firstFrame, lastFrame}` or `{ok: false, error, detail}`.
  factory VideoAnalysisResult.fromMap(Object? map) {
    final Map<String, Object?>? m = Wire.toMap(map);
    if (m == null) return VideoAnalysisResult.failure('invalidResponse');
    final Map<String, Object?>? data = Wire.toMap(m['measurement']);
    if (Wire.toBool(m['ok']) != true || data == null) {
      return VideoAnalysisResult.failure(
        Wire.toStr(m['error']) ?? VideoAnalysisErrors.noBallFound,
        detail: Wire.toStr(m['detail']),
      );
    }
    return VideoAnalysisResult(
      ok: true,
      measurementData: data,
      firstFrame: Wire.toInt(m['firstFrame']),
      lastFrame: Wire.toInt(m['lastFrame']),
    );
  }

  final bool ok;

  /// Native MeasurementMap when [ok]; turn it into a [Measurement] with [toMeasurement].
  final Map<String, Object?>? measurementData;

  /// Frame indices of the first / last tracked ball position.
  final int? firstFrame;
  final int? lastFrame;

  /// Error code when ![ok] (see [VideoAnalysisErrors]).
  final String? error;
  final String? detail;

  bool get cancelled => error == VideoAnalysisErrors.cancelled;

  bool get isCalibrationError => error?.startsWith(VideoAnalysisErrors.calibrationPrefix) ?? false;

  /// The calibration error code inside `calibration:<code>`, else null.
  String? get calibrationErrorCode =>
      isCalibrationError ? error!.substring(VideoAnalysisErrors.calibrationPrefix.length) : null;

  String? errorMessage(L10n l10n) => ok ? null : VideoAnalysisErrors.message(error ?? '', l10n);

  /// The measurement (source = video). Null when ![ok] or the data is unusable.
  Measurement? toMeasurement({required Sport sport, String? playerName, DateTime? now, String? id}) {
    final Map<String, Object?>? data = measurementData;
    if (!ok || data == null) return null;
    try {
      return Measurement.fromNative(
        data,
        sport: sport,
        source: MeasurementSource.video,
        playerName: playerName,
        now: now,
        id: id,
      );
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() => ok
      ? 'VideoAnalysisResult(ok, frames $firstFrame..$lastFrame, ${measurementData?['speedKmh']} km/h)'
      : 'VideoAnalysisResult(error: $error, detail: $detail)';
}
