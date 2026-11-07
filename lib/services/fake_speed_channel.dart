import 'dart:async';
import 'dart:io' show ZLibEncoder;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import '../models/calibration.dart';
import '../models/camera_info.dart';
import '../models/speed_event.dart';
import '../models/sport.dart';
import '../models/video_info.dart';
import 'speed_channel.dart';

/// Geometry of the simulated scene shared by [FakeSpeedChannel] and the demo
/// illustration in `CameraPreviewView(demo: true)`: a side-on pitch whose two
/// ground marks sit at [markStart] / [markEnd] (view-normalized).
abstract final class DemoScene {
  static const Offset markStart = Offset(0.14, 0.70);
  static const Offset markEnd = Offset(0.86, 0.70);

  /// Simulated preview size (16:9).
  static const double viewWidthPx = 1280;
  static const double viewHeightPx = 720;

  /// Calibration points that match the illustration, using [sport]'s default preset distance.
  static List<CalibrationPoint> calibrationPoints(Sport sport) => <CalibrationPoint>[
        const CalibrationPoint(markStart, 0),
        CalibrationPoint(markEnd, sport.defaultPreset.meters),
      ];
}

/// Simulated [SpeedChannel] for Demo mode and tests. Deterministic for a
/// given [seed] and call/time sequence (use `fake_async` or `tester.pump` to
/// drive time).
///
/// Behaviour:
/// * Permission: [permission] (default granted); [requestCameraPermission]
///   grants unless it is `permanentlyDenied` or [grantOnRequest] is false.
/// * [startCamera]: `cameraState` starting -> running, 60 fps (30 if 30 was
///   requested), stats every [statsInterval].
/// * [setCalibration]: validates like native (codes in [CalibrationErrors],
///   `noFrame` while the camera is stopped) and returns an ROI band above the
///   path between the first and last point.
/// * While running + calibrated + detection enabled (and [autoDeliver]), a
///   delivery is simulated after [firstAutoDeliveryDelay] and then every
///   [autoDeliveryInterval]: ~30 Hz [TrackEvent]s along the calibrated path,
///   then a [MeasurementEvent] for the configured sport, then a clearing
///   `TrackEvent(points: [])`. [emitDemoDelivery] runs one on demand.
/// * Video: [videoOpen] returns a fixed 240 fps slow-motion clip
///   (480 frames, 1280x720, time-stretched to 30 fps); [videoFrame] returns
///   generated PNG frames (Image.memory decodes them like JPEG) with a ball
///   in flight over frames [demoFlightFirstFrame]..[demoFlightLastFrame];
///   [videoAnalyze] emits [VideoProgressEvent]s over ~1.2 s and returns a
///   measurement whose speed follows from the marked distance and the given
///   capture fps. Nothing here throws [UnsupportedError].
class FakeSpeedChannel implements SpeedChannel {
  FakeSpeedChannel({
    int seed = 42,
    this.permission = CameraPermissionStatus.granted,
    this.grantOnRequest = true,
    this.autoDeliver = true,
    this.statsInterval = const Duration(milliseconds: 500),
    this.firstAutoDeliveryDelay = const Duration(milliseconds: 2500),
    this.autoDeliveryInterval = const Duration(seconds: 7),
  }) : _random = math.Random(seed);

  static const int demoFrameCount = 480;
  static const double demoCaptureFps = 240;
  static const int demoFlightFirstFrame = 150;
  static const int demoFlightLastFrame = 330;
  static const Duration _trackStep = Duration(milliseconds: 33);
  static const Duration _progressStep = Duration(milliseconds: 50);
  static const int _progressSteps = 24;

  final math.Random _random;
  final StreamController<SpeedEvent> _events = StreamController<SpeedEvent>.broadcast();

  /// Current permission (tests may change it).
  CameraPermissionStatus permission;

  /// Whether [requestCameraPermission] grants a `denied` permission.
  bool grantOnRequest;

  /// Simulate deliveries periodically while detecting.
  final bool autoDeliver;
  final Duration statsInterval;
  final Duration firstAutoDeliveryDelay;
  final Duration autoDeliveryInterval;

  /// Names of the methods called, in order (for tests).
  final List<String> calls = <String>[];

  bool _disposed = false;
  bool _cameraRunning = false;
  CameraConfig _config = const CameraConfig();
  int _fps = 60;
  Sport _sport = Sport.cricketBowling;
  double _sensitivity = 0.5;
  double? _ballDiameterM;
  List<CalibrationPoint>? _calibration;
  bool _detectionEnabled = false;
  double _zoomLinear = 0;
  bool _tracking = false;
  int _deliveries = 0;

  Timer? _statsTimer;
  Timer? _autoTimer;
  Timer? _trackTimer;
  Completer<Map<String, Object?>?>? _delivery;

  VideoInfo? _video;
  Timer? _videoTimer;
  Completer<VideoAnalysisResult>? _analysis;
  final Map<int, Uint8List> _frameCache = <int, Uint8List>{};

  bool get cameraRunning => _cameraRunning;
  bool get calibrated => _calibration != null;
  bool get detectionEnabled => _detectionEnabled;
  bool get isTracking => _tracking;
  bool get isDisposed => _disposed;
  Sport get sport => _sport;
  double get sensitivity => _sensitivity;
  double? get ballDiameterM => _ballDiameterM;
  double get zoomLinear => _zoomLinear;
  CameraConfig get cameraConfig => _config;
  List<CalibrationPoint>? get calibrationPoints => _calibration;
  VideoInfo? get openVideo => _video;

  /// Number of simulated deliveries completed (measurement emitted).
  int get deliveries => _deliveries;

  @override
  Stream<SpeedEvent> get events => _events.stream;

  void _emit(SpeedEvent event) {
    if (!_disposed && !_events.isClosed) _events.add(event);
  }

  double _between(double lo, double hi) => lo + _random.nextDouble() * (hi - lo);

  // ---------------------------------------------------------------- permission

  @override
  Future<CameraPermissionStatus> cameraPermissionStatus() async {
    calls.add('cameraPermissionStatus');
    return permission;
  }

  @override
  Future<CameraPermissionStatus> requestCameraPermission() async {
    calls.add('requestCameraPermission');
    if (permission == CameraPermissionStatus.denied && grantOnRequest) {
      permission = CameraPermissionStatus.granted;
    }
    return permission;
  }

  @override
  Future<void> openAppSettings() async {
    calls.add('openAppSettings');
  }

  // -------------------------------------------------------------------- camera

  @override
  Future<CameraStartResult> startCamera(CameraConfig config) async {
    calls.add('startCamera');
    _checkAlive();
    if (!permission.isGranted) {
      throw const SpeedChannelException('permissionDenied', 'Camera permission not granted');
    }
    _config = config;
    _fps = config.targetFps == 30 ? 30 : 60;
    final String resolution = config.resolution == CameraConfig.resolution1080p ? '1920x1080' : '1280x720';
    _emit(const CameraStateEvent(state: CameraState.starting));
    _cameraRunning = true;
    _emit(CameraStateEvent(
      state: CameraState.running,
      fps: _fps,
      resolution: resolution,
      manualExposure: config.motionFreeze && config.lighting == CameraConfig.lightingOutdoor,
    ));
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(statsInterval, (_) => _emitStats());
    _updateAutoDelivery();
    return CameraStartResult(
      fps: _fps,
      resolution: resolution,
      manualExposureSupported: true,
      fpsRanges: const <FpsRange>[FpsRange(15, 30), FpsRange(30, 30), FpsRange(60, 60)],
      viewAspect: DemoScene.viewWidthPx / DemoScene.viewHeightPx,
      torchAvailable: true,
    );
  }

  @override
  Future<void> stopCamera() async {
    calls.add('stopCamera');
    if (!_cameraRunning) return;
    _cameraRunning = false;
    _torch = false;
    _statsTimer?.cancel();
    _statsTimer = null;
    _cancelDelivery();
    _updateAutoDelivery();
    _emit(const CameraStateEvent(state: CameraState.stopped));
  }

  void _emitStats() {
    final bool freeze = _config.motionFreeze && _config.lighting == CameraConfig.lightingOutdoor;
    _emit(StatsEvent(CameraStats(
      fps: (_fps - 0.6 + _random.nextDouble() * 0.8).clamp(1, 240).toDouble(),
      processingMs: _between(3.2, 6.4),
      brightness: _between(112, 134),
      exposureUs: freeze ? 1000 : 1e6 / _fps * 0.5,
      iso: freeze ? 800 + _random.nextInt(200) : 200 + _random.nextInt(100),
      motionFreeze: freeze,
      shake: false,
      tracking: _tracking,
      rollDeg: _between(-0.6, 0.6),
      pitchDeg: _between(-3, -1),
    )));
  }

  @override
  Future<void> configureEngine({required Sport sport, required double sensitivity, double? ballDiameterM}) async {
    calls.add('configureEngine');
    _checkAlive();
    _sport = sport;
    _sensitivity = sensitivity.clamp(0.0, 1.0);
    _ballDiameterM = ballDiameterM;
  }

  @override
  Future<CalibrationResult> setCalibration(List<CalibrationPoint> points) async {
    calls.add('setCalibration');
    if (_disposed) return CalibrationResult.failure('disposed');
    if (!_cameraRunning) return CalibrationResult.failure(CalibrationErrors.noFrame);
    final (CalibrationResult result, List<CalibrationPoint>? accepted) = _calibrate(points);
    _cancelDelivery();
    _calibration = accepted;
    _updateAutoDelivery();
    return result;
  }

  (CalibrationResult, List<CalibrationPoint>?) _calibrate(List<CalibrationPoint> points) {
    if (points.length < 2) return (CalibrationResult.failure(CalibrationErrors.tooFewPoints), null);
    Offset px(Offset view) => Offset(view.dx * DemoScene.viewWidthPx, view.dy * DemoScene.viewHeightPx);
    for (int i = 0; i < points.length; i++) {
      for (int j = i + 1; j < points.length; j++) {
        if ((px(points[i].position) - px(points[j].position)).distance < 40) {
          return (CalibrationResult.failure(CalibrationErrors.pointsTooClose), null);
        }
        if ((points[i].meters - points[j].meters).abs() < 1e-6) {
          return (CalibrationResult.failure(CalibrationErrors.duplicateDistance), null);
        }
      }
    }
    final List<CalibrationPoint> sorted = List<CalibrationPoint>.of(points)
      ..sort((CalibrationPoint a, CalibrationPoint b) => a.meters.compareTo(b.meters));
    final Offset a = px(sorted.first.position);
    final Offset b = px(sorted.last.position);
    final Offset axis = b - a;
    double previous = double.negativeInfinity;
    for (final CalibrationPoint p in sorted) {
      final Offset d = px(p.position) - a;
      final double along = (d.dx * axis.dx + d.dy * axis.dy) / axis.distance;
      if (along <= previous) return (CalibrationResult.failure(CalibrationErrors.nonMonotonic), null);
      previous = along;
    }
    final double angle = math.atan2(axis.dy.abs(), axis.dx.abs()) * 180 / math.pi;
    if (angle > 70) return (CalibrationResult.failure(CalibrationErrors.axisTooVertical), null);

    final double spanM = sorted.last.meters - sorted.first.meters;
    final double pixelsPerMeter = axis.distance / spanM;
    final double ballSizePx = (_ballDiameterM ?? _sport.defaultBallDiameterM) * pixelsPerMeter;
    final List<String> warnings = <String>[
      if (ballSizePx < 3) CalibrationWarnings.ballTooSmall,
      if (angle > 35) CalibrationWarnings.steepAxis,
      if (axis.dx.abs() < 0.25 * DemoScene.viewWidthPx) CalibrationWarnings.shortBaseline,
    ];
    // ROI: the path extended by 2 m each side, band up to the sport's ROI height.
    final Offset dir = axis / axis.distance;
    final double marginPx = 2.0 * pixelsPerMeter;
    final double bandPx = _roiHeightM(_sport) * pixelsPerMeter;
    final Offset start = a - dir * marginPx;
    final Offset end = b + dir * marginPx;
    Offset view(Offset p) => Offset(
          (p.dx / DemoScene.viewWidthPx).clamp(0.0, 1.0),
          (p.dy / DemoScene.viewHeightPx).clamp(0.0, 1.0),
        );
    final List<Offset> roi = <Offset>[
      view(start + const Offset(0, 0.4) * pixelsPerMeter),
      view(end + const Offset(0, 0.4) * pixelsPerMeter),
      view(end - Offset(0, bandPx)),
      view(start - Offset(0, bandPx)),
    ];
    return (
      CalibrationResult(
        ok: true,
        roi: roi,
        ballSizePx: ballSizePx,
        pixelsPerMeter: pixelsPerMeter,
        axisAngleDeg: angle,
        warnings: warnings,
      ),
      List<CalibrationPoint>.unmodifiable(sorted),
    );
  }

  static double _roiHeightM(Sport sport) => switch (sport) {
        Sport.cricketBowling => 3.2,
        Sport.cricketThrow => 4.0,
        Sport.footballKick => 5.0,
        Sport.custom => 4.0,
      };

  @override
  Future<void> clearCalibration() async {
    calls.add('clearCalibration');
    _cancelDelivery();
    _calibration = null;
    _updateAutoDelivery();
  }

  @override
  Future<void> setDetectionEnabled(bool enabled) async {
    calls.add('setDetectionEnabled');
    _checkAlive();
    _detectionEnabled = enabled;
    if (!enabled) _cancelDelivery();
    _updateAutoDelivery();
  }

  @override
  Future<double> setZoom(double linear) async {
    calls.add('setZoom');
    _checkAlive();
    _zoomLinear = linear.isNaN ? 0 : linear.clamp(0.0, 1.0);
    return 1 + _zoomLinear * 7;
  }

  @override
  Future<void> focusAt(Offset point) async {
    calls.add('focusAt');
  }

  @override
  Future<void> remeter() async {
    calls.add('remeter');
  }

  // ------------------------------------------------------------- deliveries

  void _updateAutoDelivery() {
    final bool shouldRun = !_disposed && autoDeliver && _cameraRunning && calibrated && _detectionEnabled;
    if (!shouldRun) {
      _autoTimer?.cancel();
      _autoTimer = null;
      return;
    }
    if (_autoTimer != null) return;
    _autoTimer = Timer(firstAutoDeliveryDelay, () {
      _autoTimer = Timer.periodic(autoDeliveryInterval, (_) => _autoDeliver());
      _autoDeliver();
    });
  }

  void _autoDeliver() {
    if (_delivery == null) unawaited(emitDemoDelivery());
  }

  /// Simulates one delivery now: animated track, then a measurement for the
  /// configured sport. Completes with the MeasurementMap sent, or null if it
  /// was interrupted (camera stopped, detection disabled, calibration changed,
  /// disposed). While one is running, returns that delivery's future.
  Future<Map<String, Object?>?> emitDemoDelivery() {
    final Completer<Map<String, Object?>?>? running = _delivery;
    if (running != null) return running.future;
    final Completer<Map<String, Object?>?> completer = Completer<Map<String, Object?>?>();
    if (_disposed) {
      completer.complete(null);
      return completer.future;
    }
    _delivery = completer;
    final _DemoFlight flight = _planFlight();
    _tracking = true;
    int shown = 0;
    final int perStep = math.max(1, (flight.points.length * _trackStep.inMilliseconds / flight.flightTimeMs).ceil());
    _trackTimer = Timer.periodic(_trackStep, (Timer timer) {
      shown = math.min(flight.points.length, shown + perStep);
      _emit(TrackEvent(points: flight.points.sublist(0, shown), confirmed: shown >= 5));
      if (shown < flight.points.length) return;
      timer.cancel();
      _trackTimer = null;
      _tracking = false;
      _deliveries++;
      _emit(MeasurementEvent(flight.measurement));
      _emit(TrackEvent(points: const <Offset>[], confirmed: false));
      _delivery = null;
      completer.complete(flight.measurement);
    });
    return completer.future;
  }

  /// Emits a [RejectedEvent] (e.g. to preview the "not measured" UI).
  void emitDemoRejection({String reason = RejectedEvent.tooSlow, String detail = 'demo'}) {
    _emit(RejectedEvent(reason: reason, detail: detail));
  }

  void _cancelDelivery() {
    _trackTimer?.cancel();
    _trackTimer = null;
    final Completer<Map<String, Object?>?>? running = _delivery;
    _delivery = null;
    if (running != null) {
      _tracking = false;
      _emit(TrackEvent(points: const <Offset>[], confirmed: false));
      running.complete(null);
    }
  }

  _DemoFlight _planFlight() {
    final List<CalibrationPoint> marks = _calibration ?? DemoScene.calibrationPoints(_sport);
    final Offset startView = marks.first.position;
    final Offset endView = marks.last.position;
    final double spanM = (marks.last.meters - marks.first.meters).abs().clamp(1.0, 200.0);
    final Offset a = Offset(startView.dx * DemoScene.viewWidthPx, startView.dy * DemoScene.viewHeightPx);
    final Offset b = Offset(endView.dx * DemoScene.viewWidthPx, endView.dy * DemoScene.viewHeightPx);
    final double pixelsPerMeter = (b - a).distance / spanM;

    final (double lo, double hi) = switch (_sport) {
      Sport.cricketBowling => (112.0, 146.0),
      Sport.cricketThrow => (78.0, 118.0),
      Sport.footballKick => (68.0, 122.0),
      Sport.custom => (45.0, 115.0),
    };
    final double release = _between(lo, hi);
    final double average = release * (_sport == Sport.footballKick ? _between(0.92, 0.95) : _between(0.94, 0.965));
    final double end = release * _between(0.88, 0.92);
    final bool bounce = _sport == Sport.cricketBowling;
    final double distanceM = spanM * _between(0.9, 0.97);
    final double flightTimeMs = distanceM / (average / 3.6) * 1000;
    final int n = (flightTimeMs / 1000 * _fps).round().clamp(8, 120);
    final double bounceAt = _between(0.74, 0.84);
    final double? releaseHeight = switch (_sport) {
      Sport.cricketBowling => _between(2.0, 2.3),
      Sport.cricketThrow => _between(1.6, 1.9),
      Sport.footballKick => 0.11,
      Sport.custom => null,
    };

    double heightAt(double s) => switch (_sport) {
          Sport.cricketBowling => s <= bounceAt
              ? releaseHeight! * (1 - s / bounceAt) * (1 - 0.15 * s)
              : 0.65 * math.pow((s - bounceAt) / (1 - bounceAt), 0.8).toDouble(),
          Sport.cricketThrow => releaseHeight! + 1.1 * math.sin(math.pi * s) - 1.4 * s,
          Sport.footballKick => 0.11 + 1.6 * s * (1.15 - 0.55 * s),
          Sport.custom => 1.0 + 0.6 * math.sin(math.pi * s) - 0.8 * s,
        };

    final List<Offset> points = <Offset>[];
    for (int i = 0; i < n; i++) {
      final double t = i / (n - 1);
      // Drag: slightly decelerating progress along the path.
      final double s = t + 0.05 * t * (1 - t);
      final Offset ground = Offset.lerp(a, b, s)!;
      final double h = math.max(0, heightAt(s)) * pixelsPerMeter;
      final Offset p = ground - Offset(0, h) + Offset(_between(-0.8, 0.8), _between(-0.8, 0.8));
      points.add(Offset(
        _round4((p.dx / DemoScene.viewWidthPx).clamp(0.0, 1.0)),
        _round4((p.dy / DemoScene.viewHeightPx).clamp(0.0, 1.0)),
      ));
    }

    final double margin = release * _between(0.02, 0.035);
    final Map<String, Object?> measurement = <String, Object?>{
      'speedKmh': _round2(release),
      'releaseSpeedKmh': _round2(release),
      'averageSpeedKmh': _round2(average),
      'endSpeedKmh': _round2(end),
      if (bounce) 'postBounceSpeedKmh': _round2(end * _between(0.84, 0.88)),
      'confidence': _round2(_between(0.72, 0.95)),
      'errorMarginKmh': _round2(margin),
      'pointsUsed': n,
      'fps': _fps.toDouble(),
      'flightTimeMs': _round2(flightTimeMs),
      'distanceM': _round2(distanceM),
      if (bounce) 'bounceIndex': (bounceAt * (n - 1)).round(),
      if (releaseHeight != null) 'releaseHeightM': _round2(releaseHeight),
      'track': <List<double>>[for (final Offset p in points) <double>[p.dx, p.dy]],
      'warnings': <String>[if (_fps < 45) 'lowFps'],
    };
    return _DemoFlight(points, flightTimeMs, measurement);
  }

  static double _round2(double v) => (v * 100).roundToDouble() / 100;

  static double _round4(double v) => (v * 10000).roundToDouble() / 10000;

  // --------------------------------------------------------------------- video

  bool _torch = false;

  /// Current fake torch state.
  bool get torchOn => _torch;

  @override
  Future<bool> setTorch(bool on) async {
    calls.add('setTorch');
    _checkAlive();
    _torch = on && _cameraRunning;
    return _torch;
  }

  @override
  Future<VideoInfo> videoOpen(String path) async {
    calls.add('videoOpen');
    _checkAlive();
    if (path.trim().isEmpty) throw const SpeedChannelException('openFailed', 'Empty path');
    _frameCache.clear();
    return _video = const VideoInfo(
      frameCount: demoFrameCount,
      durationMs: demoFrameCount / 30 * 1000,
      width: 1280,
      height: 720,
      rotation: 0,
      captureFps: demoCaptureFps,
      captureFpsSource: CaptureFpsSource.android,
      fileFps: 30,
      timeStretched: true,
      supported: true,
    );
  }

  @override
  Future<Uint8List> videoFrame(int index, {required int maxWidth}) async {
    calls.add('videoFrame');
    _checkAlive();
    final VideoInfo? video = _video;
    if (video == null) throw const SpeedChannelException('noVideo', 'No video is open');
    if (index < 0 || index >= video.frameCount) {
      throw SpeedChannelException('badIndex', 'Frame $index outside 0..${video.frameCount - 1}');
    }
    final int width = maxWidth.clamp(64, 640);
    final int key = index * 10000 + width;
    final Uint8List? cached = _frameCache[key];
    if (cached != null) return cached;
    final Uint8List png = _renderFrame(index, width, (width * 9 / 16).round());
    if (_frameCache.length > 48) _frameCache.remove(_frameCache.keys.first);
    return _frameCache[key] = png;
  }

  /// Ball position (view-normalized) in frame [index] of the demo clip, or null.
  static Offset? demoBallAt(int index) {
    if (index < demoFlightFirstFrame || index > demoFlightLastFrame) return null;
    final double s = (index - demoFlightFirstFrame) / (demoFlightLastFrame - demoFlightFirstFrame);
    const Offset a = DemoScene.markStart;
    const Offset b = DemoScene.markEnd;
    final double x = a.dx + (b.dx - a.dx) * s;
    final double lift = s < 0.78 ? 0.16 * (1 - s / 0.78) : 0.05 * (s - 0.78) / 0.22;
    return Offset(x, a.dy - 0.012 - lift);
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
    calls.add('videoAnalyze');
    if (_disposed) return VideoAnalysisResult.failure(VideoAnalysisErrors.cancelled);
    final VideoInfo? video = _video;
    if (video == null) return VideoAnalysisResult.failure(VideoAnalysisErrors.decodeError, detail: 'No video is open');
    if (_analysis != null) return VideoAnalysisResult.failure('busy', detail: 'Analysis already running');
    final (CalibrationResult calibration, List<CalibrationPoint>? sorted) = _calibrateFor(points, sport);
    if (!calibration.ok || sorted == null) {
      return VideoAnalysisResult.failure('${VideoAnalysisErrors.calibrationPrefix}${calibration.error}');
    }
    final int first = math.max(startIndex, demoFlightFirstFrame);
    final int last = math.min(endIndex, demoFlightLastFrame);
    final Completer<VideoAnalysisResult> completer = Completer<VideoAnalysisResult>();
    _analysis = completer;
    int step = 0;
    _videoTimer = Timer.periodic(_progressStep, (Timer timer) {
      step++;
      _emit(VideoProgressEvent(step / _progressSteps));
      if (step < _progressSteps) return;
      timer.cancel();
      _videoTimer = null;
      _analysis = null;
      if (captureFps <= 0 || last - first < 8) {
        completer.complete(VideoAnalysisResult.failure(VideoAnalysisErrors.noBallFound, detail: 'demo'));
        return;
      }
      completer.complete(_videoResult(sorted, sport, captureFps, first, last));
    });
    return completer.future;
  }

  (CalibrationResult, List<CalibrationPoint>?) _calibrateFor(List<CalibrationPoint> points, Sport sport) {
    final Sport previous = _sport;
    _sport = sport;
    try {
      return _calibrate(points);
    } finally {
      _sport = previous;
    }
  }

  VideoAnalysisResult _videoResult(List<CalibrationPoint> marks, Sport sport, double captureFps, int first, int last) {
    final double spanM = (marks.last.meters - marks.first.meters).abs();
    final double fullFlightS = (demoFlightLastFrame - demoFlightFirstFrame) / captureFps;
    final double average = spanM / fullFlightS * 3.6 * _between(0.995, 1.005);
    final double release = average * 1.04;
    final double seconds = (last - first) / captureFps;
    final List<List<double>> track = <List<double>>[
      for (int i = first; i <= last; i += 2)
        if (demoBallAt(i) case final Offset p) <double>[_round4(p.dx), _round4(p.dy)],
    ];
    final bool bounce = sport == Sport.cricketBowling;
    return VideoAnalysisResult(
      ok: true,
      firstFrame: first,
      lastFrame: last,
      measurementData: <String, Object?>{
        'speedKmh': _round2(release),
        'releaseSpeedKmh': _round2(release),
        'averageSpeedKmh': _round2(average),
        'endSpeedKmh': _round2(average * 0.96),
        if (bounce) 'postBounceSpeedKmh': _round2(average * 0.82),
        'confidence': 0.9,
        'errorMarginKmh': _round2(release * 0.012),
        'pointsUsed': last - first + 1,
        'fps': captureFps,
        'flightTimeMs': _round2(seconds * 1000),
        'distanceM': _round2(spanM * (last - first) / (demoFlightLastFrame - demoFlightFirstFrame)),
        if (bounce) 'bounceIndex': (track.length * 0.78).round(),
        'track': track,
        'warnings': <String>[if (captureFps < 45) 'lowFps'],
      },
    );
  }

  @override
  Future<void> videoCancel() async {
    calls.add('videoCancel');
    _cancelAnalysis();
  }

  @override
  Future<void> videoClose() async {
    calls.add('videoClose');
    _cancelAnalysis();
    _video = null;
    _frameCache.clear();
  }

  void _cancelAnalysis() {
    _videoTimer?.cancel();
    _videoTimer = null;
    final Completer<VideoAnalysisResult>? running = _analysis;
    _analysis = null;
    running?.complete(VideoAnalysisResult.failure(VideoAnalysisErrors.cancelled));
  }

  // ------------------------------------------------------------------ lifecycle

  void _checkAlive() {
    if (_disposed) throw const SpeedChannelException('disposed', 'FakeSpeedChannel was disposed');
  }

  /// Cancels all timers and closes [events]. Safe to call twice.
  @override
  void dispose() {
    if (_disposed) return;
    _cancelDelivery();
    _cancelAnalysis();
    _disposed = true;
    _cameraRunning = false;
    _statsTimer?.cancel();
    _autoTimer?.cancel();
    _statsTimer = null;
    _autoTimer = null;
    unawaited(_events.close());
  }

  // ------------------------------------------------------------- frame render

  static Uint8List _renderFrame(int index, int width, int height) {
    final Uint8List rgb = Uint8List(width * height * 3);
    final Offset? ball = demoBallAt(index);
    final double ballR = math.max(2.0, width * 0.009);
    final double horizon = height * 0.5;
    final double groundY = DemoScene.markStart.dy * height;
    final double pitchTop = groundY - height * 0.025;
    final double pitchBottom = groundY + height * 0.035;
    final double pitchLeft = (DemoScene.markStart.dx - 0.05) * width;
    final double pitchRight = (DemoScene.markEnd.dx + 0.05) * width;
    int o = 0;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        int r;
        int g;
        int b;
        if (y < horizon) {
          final double t = y / horizon;
          r = (6 + 14 * t).round();
          g = (10 + 20 * t).round();
          b = (20 + 34 * t).round();
        } else {
          final bool stripe = ((x + (y - horizon) * 0.6) ~/ (width / 10)).isEven;
          final double t = (y - horizon) / (height - horizon);
          r = (16 - 6 * t).round();
          g = ((stripe ? 74 : 64) - 18 * t).round();
          b = (40 - 12 * t).round();
          if (y >= pitchTop && y <= pitchBottom && x >= pitchLeft && x <= pitchRight) {
            r = 120;
            g = 112;
            b = 78;
          }
        }
        if (ball != null) {
          final double dx = x - ball.dx * width;
          final double dy = y - ball.dy * height;
          if (dx * dx + dy * dy <= ballR * ballR) {
            r = 226;
            g = 69;
            b = 60;
          }
        }
        rgb[o++] = r;
        rgb[o++] = g;
        rgb[o++] = b;
      }
    }
    return _encodePng(width, height, rgb);
  }

  static Uint8List _encodePng(int width, int height, Uint8List rgb) {
    final int stride = width * 3;
    final Uint8List raw = Uint8List((stride + 1) * height);
    for (int y = 0; y < height; y++) {
      raw[y * (stride + 1)] = 0; // filter: none
      raw.setRange(y * (stride + 1) + 1, (y + 1) * (stride + 1), rgb, y * stride);
    }
    final ByteData header = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8) // bit depth
      ..setUint8(9, 2) // colour type: RGB
      ..setUint8(10, 0)
      ..setUint8(11, 0)
      ..setUint8(12, 0);
    final BytesBuilder out = BytesBuilder(copy: false)
      ..add(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    _chunk(out, 'IHDR', header.buffer.asUint8List());
    _chunk(out, 'IDAT', Uint8List.fromList(ZLibEncoder(level: 6).convert(raw)));
    _chunk(out, 'IEND', Uint8List(0));
    return out.toBytes();
  }

  static void _chunk(BytesBuilder out, String type, Uint8List data) {
    final Uint8List typeBytes = Uint8List.fromList(type.codeUnits);
    final ByteData length = ByteData(4)..setUint32(0, data.length);
    out
      ..add(length.buffer.asUint8List())
      ..add(typeBytes)
      ..add(data);
    int crc = 0xFFFFFFFF;
    for (final Uint8List part in <Uint8List>[typeBytes, data]) {
      for (final int byte in part) {
        crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >>> 8);
      }
    }
    final ByteData crcBytes = ByteData(4)..setUint32(0, crc ^ 0xFFFFFFFF);
    out.add(crcBytes.buffer.asUint8List());
  }

  static final List<int> _crcTable = List<int>.generate(256, (int n) {
    int c = n;
    for (int k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    }
    return c;
  });
}

class _DemoFlight {
  const _DemoFlight(this.points, this.flightTimeMs, this.measurement);

  final List<Offset> points;
  final double flightTimeMs;
  final Map<String, Object?> measurement;
}
