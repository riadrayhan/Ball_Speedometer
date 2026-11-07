import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import 'wire.dart';

/// Camera permission as reported by native.
enum CameraPermissionStatus {
  granted('granted'),
  denied('denied'),

  /// Denied with "don't ask again": only the system settings can grant it.
  permanentlyDenied('permanentlyDenied');

  const CameraPermissionStatus(this.wire);

  final String wire;

  bool get isGranted => this == CameraPermissionStatus.granted;

  static CameraPermissionStatus fromWire(Object? value) {
    for (final CameraPermissionStatus s in values) {
      if (s.wire == value) return s;
    }
    return CameraPermissionStatus.denied;
  }
}

/// Camera lifecycle state carried by `cameraState` events.
enum CameraState {
  starting('starting'),
  running('running'),
  stopped('stopped'),
  error('error');

  const CameraState(this.wire);

  final String wire;

  static CameraState fromWire(Object? value) {
    for (final CameraState s in values) {
      if (s.wire == value) return s;
    }
    return CameraState.error;
  }
}

/// Requested capture configuration (arguments of `startCamera`).
@immutable
class CameraConfig {
  const CameraConfig({
    this.targetFps = 0,
    this.resolution = resolution720p,
    this.motionFreeze = true,
    this.lighting = lightingOutdoor,
  });

  static const String resolution720p = '720p';
  static const String resolution1080p = '1080p';
  static const String lightingOutdoor = 'outdoor';
  static const String lightingIndoor = 'indoor';

  /// Allowed [targetFps] values; 0 = automatic (highest the device supports).
  static const List<int> fpsOptions = <int>[0, 30, 60, 120];

  final int targetFps;

  /// `720p` or `1080p`.
  final String resolution;

  /// Short "motion-freeze" shutter (outdoor only; ignored by native indoors).
  final bool motionFreeze;

  /// `outdoor` or `indoor` (anti-flicker, no short shutter).
  final String lighting;

  Map<String, Object?> toWire() => <String, Object?>{
        'targetFps': fpsOptions.contains(targetFps) ? targetFps : 0,
        'resolution': resolution == resolution1080p ? resolution1080p : resolution720p,
        'motionFreeze': motionFreeze,
        'lighting': lighting == lightingIndoor ? lightingIndoor : lightingOutdoor,
      };

  CameraConfig copyWith({int? targetFps, String? resolution, bool? motionFreeze, String? lighting}) =>
      CameraConfig(
        targetFps: targetFps ?? this.targetFps,
        resolution: resolution ?? this.resolution,
        motionFreeze: motionFreeze ?? this.motionFreeze,
        lighting: lighting ?? this.lighting,
      );

  @override
  bool operator ==(Object other) =>
      other is CameraConfig &&
      other.targetFps == targetFps &&
      other.resolution == resolution &&
      other.motionFreeze == motionFreeze &&
      other.lighting == lighting;

  @override
  int get hashCode => Object.hash(targetFps, resolution, motionFreeze, lighting);

  @override
  String toString() => 'CameraConfig(fps $targetFps, $resolution, freeze $motionFreeze, $lighting)';
}

/// A supported AE frame-rate range `[min, max]`.
@immutable
class FpsRange {
  const FpsRange(this.min, this.max);

  final int min;
  final int max;

  bool get isFixed => min == max;

  @override
  bool operator ==(Object other) => other is FpsRange && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(min, max);

  @override
  String toString() => '[$min, $max]';
}

/// Result of `startCamera`.
@immutable
class CameraStartResult {
  CameraStartResult({
    required this.fps,
    required this.resolution,
    required this.manualExposureSupported,
    List<FpsRange> fpsRanges = const <FpsRange>[],
    required this.viewAspect,
    this.torchAvailable = false,
  }) : fpsRanges = List<FpsRange>.unmodifiable(fpsRanges);

  factory CameraStartResult.fromMap(Object? map) {
    final Map<String, Object?> m = Wire.toMap(map) ?? const <String, Object?>{};
    final List<FpsRange> ranges = <FpsRange>[
      for (final Object? r in Wire.toList(m['fpsRanges']) ?? const <Object?>[])
        if (r is List && r.length >= 2)
          if ((Wire.toInt(r[0]), Wire.toInt(r[1])) case (final int lo, final int hi)) FpsRange(lo, hi),
    ];
    final double aspect = Wire.toDouble(m['viewAspect']) ?? 16 / 9;
    return CameraStartResult(
      fps: Wire.toInt(m['fps']) ?? 30,
      resolution: Wire.toStr(m['resolution']) ?? '',
      manualExposureSupported: Wire.toBool(m['manualExposureSupported']) ?? false,
      fpsRanges: ranges,
      viewAspect: aspect > 0 ? aspect : 16 / 9,
      torchAvailable: Wire.toBool(m['torchAvailable']) ?? false,
    );
  }

  /// Frame rate the session was configured for (the real rate comes in stats).
  final int fps;

  /// Buffer size, e.g. `1280x720`.
  final String resolution;
  final bool manualExposureSupported;
  final List<FpsRange> fpsRanges;

  /// Upright width / height of the displayed preview (use for the AspectRatio
  /// that hosts `CameraPreviewView`).
  final double viewAspect;

  /// The camera has a flash usable as a torch (`setTorch`).
  final bool torchAvailable;

  /// Highest fixed frame rate the device offers (0 if none reported).
  int get maxFixedFps {
    int best = 0;
    for (final FpsRange r in fpsRanges) {
      if (r.isFixed && r.max > best) best = r.max;
    }
    return best;
  }

  @override
  bool operator ==(Object other) =>
      other is CameraStartResult &&
      other.fps == fps &&
      other.resolution == resolution &&
      other.manualExposureSupported == manualExposureSupported &&
      listEquals(other.fpsRanges, fpsRanges) &&
      other.viewAspect == viewAspect &&
      other.torchAvailable == torchAvailable;

  @override
  int get hashCode =>
      Object.hash(fps, resolution, manualExposureSupported, Object.hashAll(fpsRanges), viewAspect, torchAvailable);

  @override
  String toString() => 'CameraStartResult($fps fps, $resolution, manual $manualExposureSupported, '
      'aspect ${viewAspect.toStringAsFixed(3)})';
}

/// Live pipeline statistics (`stats` event, ~2 Hz).
@immutable
class CameraStats {
  const CameraStats({
    required this.fps,
    required this.processingMs,
    required this.brightness,
    this.exposureUs,
    this.iso,
    required this.motionFreeze,
    required this.shake,
    required this.tracking,
    this.rollDeg,
    this.pitchDeg,
    this.exposureNote,
  });

  factory CameraStats.fromMap(Object? map) {
    final Map<String, Object?> m = Wire.toMap(map) ?? const <String, Object?>{};
    return CameraStats(
      fps: Wire.toDouble(m['fps']) ?? 0,
      processingMs: Wire.toDouble(m['processingMs']) ?? 0,
      brightness: Wire.toDouble(m['brightness']) ?? 0,
      exposureUs: Wire.toDouble(m['exposureUs']),
      iso: Wire.toInt(m['iso']),
      motionFreeze: Wire.toBool(m['motionFreeze']) ?? false,
      shake: Wire.toBool(m['shake']) ?? false,
      tracking: Wire.toBool(m['tracking']) ?? false,
      rollDeg: Wire.toDouble(m['rollDeg']),
      pitchDeg: Wire.toDouble(m['pitchDeg']),
      exposureNote: Wire.toStr(m['exposureNote']),
    );
  }

  /// Real frame rate measured from sensor timestamps.
  final double fps;

  /// Vision processing time per frame.
  final double processingMs;

  /// Mean luma of the analysed region, 0..255.
  final double brightness;

  /// Actual exposure time (µs), when known.
  final double? exposureUs;
  final int? iso;

  /// Whether the short "motion-freeze" shutter is active.
  final bool motionFreeze;

  /// Global motion detected (phone moving / exposure jump).
  final bool shake;

  /// A ball track is currently open.
  final bool tracking;

  /// Device roll / pitch from the gravity sensor (degrees), when available.
  final double? rollDeg;
  final double? pitchDeg;

  /// Why the exposure differs from the request, from native (`lowLight`, `tooDark`,
  /// `indoorNoShortShutter`, `noManualExposure`, ...); null when everything is as requested.
  final String? exposureNote;

  /// Dim light: the short shutter is kept but ISO is raised (grainier picture, still measuring), or
  /// it is [tooDarkForFastBalls].
  bool get lowLight => exposureNote == 'lowLight' || tooDarkForFastBalls;

  /// Even 1/500 s at the dim-light ISO cap is more than two stops too dark: the camera runs plain
  /// auto exposure (clean picture) and a fast ball smears too much to be measured. Native returns
  /// to the short shutter by itself when the light improves.
  bool get tooDarkForFastBalls => exposureNote == 'tooDark';

  /// Below ~45 fps fast balls are measured less precisely.
  bool get lowFps => fps > 0 && fps < 45;

  /// Too dark for reliable detection: mean luma below ~45 / 255, or the camera had to leave
  /// motion-freeze because of low light.
  bool get tooDark => (brightness > 0 && brightness < 45) || tooDarkForFastBalls;

  /// Shutter speed as `1/1000 s` text, or null when unknown.
  String? shutterLabel(L10n l10n) {
    final double? us = exposureUs;
    if (us == null || us <= 0) return null;
    return l10n.digits('1/${(1e6 / us).round()} ${l10n.seconds}');
  }

  @override
  bool operator ==(Object other) =>
      other is CameraStats &&
      other.fps == fps &&
      other.processingMs == processingMs &&
      other.brightness == brightness &&
      other.exposureUs == exposureUs &&
      other.iso == iso &&
      other.motionFreeze == motionFreeze &&
      other.shake == shake &&
      other.tracking == tracking &&
      other.rollDeg == rollDeg &&
      other.pitchDeg == pitchDeg &&
      other.exposureNote == exposureNote;

  @override
  int get hashCode => Object.hash(
      fps, processingMs, brightness, exposureUs, iso, motionFreeze, shake, tracking, rollDeg, pitchDeg, exposureNote);

  @override
  String toString() => 'CameraStats(${fps.toStringAsFixed(1)} fps, ${processingMs.toStringAsFixed(1)} ms, '
      'brightness ${brightness.toStringAsFixed(0)}, tracking $tracking, shake $shake)';
}
