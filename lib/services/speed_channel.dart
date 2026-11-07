import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/calibration.dart';
import '../models/camera_info.dart';
import '../models/speed_event.dart';
import '../models/sport.dart';
import '../models/video_info.dart';

/// A failed native call. [code] is the native `result.error` code, or
/// `unavailable` when the plugin is missing, or `invalidResponse`.
class SpeedChannelException implements Exception {
  const SpeedChannelException(this.code, [this.message, this.details]);

  final String code;
  final String? message;
  final Object? details;

  @override
  String toString() => 'SpeedChannelException($code${message == null ? '' : ': $message'})';
}

/// Everything Dart may ask of the native camera / vision layer
/// (ARCHITECTURE.md §6). Obtain it with `context.read<SpeedChannel>()`; it is
/// a [FakeSpeedChannel] in Demo mode and in tests.
///
/// Error policy:
/// * [setCalibration] and [videoAnalyze] never throw: failures come back as
///   typed results (`ok == false` with an error code).
/// * [cameraPermissionStatus] / [requestCameraPermission] never throw: a
///   failure reads as [CameraPermissionStatus.denied].
/// * [stopCamera], [focusAt], [remeter], [openAppSettings], [videoCancel] and
///   [videoClose] are best-effort and never throw.
/// * Everything else throws [SpeedChannelException].
abstract class SpeedChannel {
  /// Native events, broadcast (any number of listeners).
  Stream<SpeedEvent> get events;

  Future<CameraPermissionStatus> cameraPermissionStatus();

  Future<CameraPermissionStatus> requestCameraPermission();

  /// Opens this app's page in the system settings.
  Future<void> openAppSettings();

  Future<CameraStartResult> startCamera(CameraConfig config);

  Future<void> stopCamera();

  /// Sets the sport profile and sensitivity (0..1). [ballDiameterM] only for
  /// [Sport.custom].
  Future<void> configureEngine({required Sport sport, required double sensitivity, double? ballDiameterM});

  Future<CalibrationResult> setCalibration(List<CalibrationPoint> points);

  Future<void> clearCalibration();

  Future<void> setDetectionEnabled(bool enabled);

  /// Linear zoom 0..1; returns the resulting zoom ratio (e.g. 2.0).
  Future<double> setZoom(double linear);

  /// Tap-to-focus at a view-normalized point (focus then stays locked).
  Future<void> focusAt(Offset point);

  /// Re-measures exposure for the motion-freeze shutter.
  Future<void> remeter();

  /// Switches the torch (continuous flash) and returns whether it is now on. False when the
  /// camera has no flash. It turns off by itself whenever the camera stops.
  Future<bool> setTorch(bool on);

  Future<VideoInfo> videoOpen(String path);

  /// Upright JPEG of frame [index], at most [maxWidth] px wide.
  Future<Uint8List> videoFrame(int index, {required int maxWidth});

  /// Analyses frames [startIndex]..[endIndex] of the open video. Progress
  /// arrives as [VideoProgressEvent]s on [events].
  Future<VideoAnalysisResult> videoAnalyze({
    required List<CalibrationPoint> points,
    required Sport sport,
    required double sensitivity,
    double? ballDiameterM,
    required double captureFps,
    required int startIndex,
    required int endIndex,
  });

  Future<void> videoCancel();

  Future<void> videoClose();

  /// Releases resources held by this object (timers in the fake). The app
  /// calls this when the channel is replaced or the app shuts down.
  void dispose();
}

/// The real implementation over the platform channels.
class MethodChannelSpeedChannel implements SpeedChannel {
  MethodChannelSpeedChannel({
    MethodChannel methodChannel = const MethodChannel(methodChannelName),
    EventChannel eventChannel = const EventChannel(eventChannelName),
  })  : _method = methodChannel,
        _eventChannel = eventChannel;

  static const String methodChannelName = 'com.riad.ball_speedometer/speed';
  static const String eventChannelName = 'com.riad.ball_speedometer/speed_events';
  static const String previewViewType = 'com.riad.ball_speedometer/camera_preview';

  final MethodChannel _method;
  final EventChannel _eventChannel;

  // One shared native subscription: every receiveBroadcastStream() listen
  // would otherwise re-register (and a cancel would tear down) the native sink.
  late final Stream<SpeedEvent> _events = _eventChannel
      .receiveBroadcastStream()
      .transform(StreamTransformer<dynamic, SpeedEvent>.fromHandlers(
        handleData: (dynamic raw, EventSink<SpeedEvent> sink) {
          final SpeedEvent? event = SpeedEvent.fromMap(raw);
          if (event != null) sink.add(event);
        },
        handleError: (Object error, StackTrace stack, EventSink<SpeedEvent> sink) {
          // Native stream errors surface as camera errors instead of breaking listeners.
          final String message = error is PlatformException ? (error.message ?? error.code) : error.toString();
          debugPrint('SpeedChannel event error: $message');
          sink.add(CameraStateEvent(state: CameraState.error, message: message));
        },
      ))
      .asBroadcastStream();

  @override
  Stream<SpeedEvent> get events => _events;

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _method.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw SpeedChannelException(e.code, e.message, e.details);
    } on MissingPluginException catch (e) {
      throw SpeedChannelException('unavailable', e.message);
    }
  }

  Future<void> _bestEffort(String method, [Map<String, Object?>? args]) async {
    try {
      await _invoke<Object?>(method, args);
    } on SpeedChannelException catch (e) {
      debugPrint('SpeedChannel.$method failed: $e');
    }
  }

  Future<CameraPermissionStatus> _permission(String method) async {
    try {
      return CameraPermissionStatus.fromWire(await _invoke<Object?>(method));
    } on SpeedChannelException catch (e) {
      debugPrint('SpeedChannel.$method failed: $e');
      return CameraPermissionStatus.denied;
    }
  }

  @override
  Future<CameraPermissionStatus> cameraPermissionStatus() => _permission('cameraPermissionStatus');

  @override
  Future<CameraPermissionStatus> requestCameraPermission() => _permission('requestCameraPermission');

  @override
  Future<void> openAppSettings() => _bestEffort('openAppSettings');

  @override
  Future<CameraStartResult> startCamera(CameraConfig config) async {
    final Object? result = await _invoke<Object?>('startCamera', config.toWire());
    if (result is! Map) throw const SpeedChannelException('invalidResponse', 'startCamera returned no map');
    return CameraStartResult.fromMap(result);
  }

  @override
  Future<void> stopCamera() => _bestEffort('stopCamera');

  @override
  Future<void> configureEngine({required Sport sport, required double sensitivity, double? ballDiameterM}) {
    return _invoke<Object?>('configureEngine', <String, Object?>{
      'sport': sport.key,
      'sensitivity': _unit(sensitivity),
      'ballDiameterM': ?ballDiameterM,
    });
  }

  @override
  Future<CalibrationResult> setCalibration(List<CalibrationPoint> points) async {
    try {
      final Object? result = await _invoke<Object?>('setCalibration', <String, Object?>{
        'points': <List<double>>[for (final CalibrationPoint p in points) p.toWire()],
      });
      return CalibrationResult.fromMap(result);
    } on SpeedChannelException catch (e) {
      return CalibrationResult.failure(e.code);
    }
  }

  @override
  Future<void> clearCalibration() => _invoke<Object?>('clearCalibration');

  @override
  Future<void> setDetectionEnabled(bool enabled) =>
      _invoke<Object?>('setDetectionEnabled', <String, Object?>{'enabled': enabled});

  @override
  Future<double> setZoom(double linear) async {
    final Object? result = await _invoke<Object?>('setZoom', <String, Object?>{'linear': _unit(linear)});
    if (result is Map) {
      final Object? ratio = result['zoomRatio'];
      if (ratio is num) return ratio.toDouble();
    }
    throw const SpeedChannelException('invalidResponse', 'setZoom returned no zoomRatio');
  }

  @override
  Future<void> focusAt(Offset point) =>
      _bestEffort('focusAt', <String, Object?>{'x': _unit(point.dx), 'y': _unit(point.dy)});

  @override
  Future<void> remeter() => _bestEffort('remeter');

  @override
  Future<bool> setTorch(bool on) async {
    final Object? result = await _invoke<Object?>('setTorch', <String, Object?>{'on': on});
    if (result is Map) return result['on'] == true;
    return false;
  }

  @override
  Future<VideoInfo> videoOpen(String path) async {
    final Object? result = await _invoke<Object?>('videoOpen', <String, Object?>{'path': path});
    if (result is! Map) throw const SpeedChannelException('invalidResponse', 'videoOpen returned no map');
    return VideoInfo.fromMap(result);
  }

  @override
  Future<Uint8List> videoFrame(int index, {required int maxWidth}) async {
    final Object? result = await _invoke<Object?>('videoFrame', <String, Object?>{
      'index': index,
      'maxWidth': maxWidth,
    });
    if (result is Uint8List) return result;
    if (result is List<int>) return Uint8List.fromList(result);
    throw const SpeedChannelException('invalidResponse', 'videoFrame returned no bytes');
  }

  @override
  Future<VideoAnalysisResult> videoAnalyze({
    required List<CalibrationPoint> points,
    required Sport sport,
    required double sensitivity,
    double? ballDiameterM,
    required double captureFps,
    required int startIndex,
    required int endIndex,
  }) async {
    try {
      final Object? result = await _invoke<Object?>('videoAnalyze', <String, Object?>{
        'points': <List<double>>[for (final CalibrationPoint p in points) p.toWire()],
        'sport': sport.key,
        'sensitivity': _unit(sensitivity),
        'ballDiameterM': ?ballDiameterM,
        'captureFps': captureFps,
        'startIndex': startIndex,
        'endIndex': endIndex,
      });
      return VideoAnalysisResult.fromMap(result);
    } on SpeedChannelException catch (e) {
      return VideoAnalysisResult.failure(e.code, detail: e.message);
    }
  }

  @override
  Future<void> videoCancel() => _bestEffort('videoCancel');

  @override
  Future<void> videoClose() => _bestEffort('videoClose');

  @override
  void dispose() {}

  static double _unit(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0);
}
