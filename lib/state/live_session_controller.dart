import 'dart:async';
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import '../models/calibration.dart';
import '../models/camera_info.dart';
import '../models/measurement.dart';
import '../models/speed_event.dart';
import '../models/sport.dart';
import '../services/announcer.dart';
import '../services/settings_store.dart';
import '../services/speed_channel.dart';
import 'history_controller.dart';
import 'settings_controller.dart';

/// Where a live session is in its lifecycle.
enum LivePhase {
  /// Checking the permission, waiting for the preview or starting the camera.
  initializing,

  /// The camera permission is not granted (see [LiveSessionController.permissionStatus]).
  permission,

  /// The camera failed to start or stopped unexpectedly (see [LiveSessionController.cameraError]).
  cameraError,

  /// The camera runs; the user is placing the ground marks.
  calibrating,

  /// Calibrated and detecting: waiting for a ball.
  ready,

  /// A confirmed ball track is in flight.
  tracking,

  /// A measurement just arrived; returns to [ready] after [LiveSessionController.resultHold].
  result;

  /// Calibrated and detecting (ready, tracking or showing a result).
  bool get isMeasuring => this == ready || this == tracking || this == result;
}

/// How usable the calibrated ball size is for detection.
enum BallSizeVerdict {
  /// Below [fairFromPx]: the detector will often miss the ball.
  poor,

  /// Detectable, but small.
  fair,

  /// Comfortably detectable.
  good;

  /// The engine warns (`ballTooSmall`) below 3 px.
  static const double fairFromPx = 3;
  static const double goodFromPx = 5;

  static BallSizeVerdict fromPixels(double px) {
    if (!px.isFinite || px < fairFromPx) return BallSizeVerdict.poor;
    if (px < goodFromPx) return BallSizeVerdict.fair;
    return BallSizeVerdict.good;
  }
}

/// Kinds of transient messages shown in the status line.
enum LiveNoticeKind {
  /// The engine rejected a track; [LiveNotice.code] is the `RejectedEvent` reason.
  rejected,

  /// A measurement event carried no usable speed.
  unreadable,

  /// The zoom changed, so the marks had to be cleared.
  zoomChanged,

  /// The preview changed shape, so the marks had to be cleared.
  layoutChanged,

  /// The previous calibration was re-applied after the camera restarted.
  calibrationRestored,

  /// Re-applying the calibration after a restart failed; [LiveNotice.code] is the error.
  calibrationLost,
}

/// A transient status-line message. [id] grows with every notice so the UI
/// can animate each one.
@immutable
class LiveNotice {
  const LiveNotice(this.kind, this.id, {this.code});

  final LiveNoticeKind kind;
  final int id;
  final String? code;

  @override
  String toString() => 'LiveNotice(${kind.name}${code == null ? '' : ': $code'})';
}

/// Why the camera is unavailable. [code] is the native error code (or
/// `interrupted` when the camera stopped without being asked to).
@immutable
class LiveCameraError {
  const LiveCameraError(this.code, [this.message]);

  static const String interrupted = 'interrupted';

  final String code;

  /// Diagnostic text from native (not localized).
  final String? message;

  @override
  String toString() => 'LiveCameraError($code${message == null ? '' : ': $message'})';
}

/// Runs one live measuring session for [sport]: camera permission, camera
/// start/stop (also across app backgrounding), calibration, detection and
/// the results of the session.
///
/// Usage: create it, call [start], and call [onPreviewCreated] once the
/// `CameraPreviewView` exists; the camera starts only after both. Dispose it
/// to stop the camera.
class LiveSessionController extends ChangeNotifier with WidgetsBindingObserver {
  LiveSessionController({
    required this.sport,
    required SpeedChannel channel,
    required SettingsController settings,
    required HistoryController history,
    required Announcer announcer,
    this.resultHold = const Duration(seconds: 4),
    this.noticeHold = const Duration(seconds: 4),
    this.settingsDebounce = const Duration(milliseconds: 400),
    DateTime Function()? clock,
    bool observeLifecycle = true,
  })  : _channel = channel,
        _settings = settings,
        _history = history,
        _announcer = announcer,
        _clock = clock ?? DateTime.now,
        _observeLifecycle = observeLifecycle {
    final SavedCalibration? saved = settings.calibrationFor(sport);
    _preset = saved?.preset ?? sport.defaultPreset;
    if (saved != null && saved.preset.isCustom && saved.points.length >= 2) {
      final double span = _span(saved.points);
      if (_validCustomMeters(span)) _customMeters = span;
    }
    _customMeters ??= sport.presets.firstWhere((DistancePreset p) => p.isCustom, orElse: () => _preset).meters;
  }

  /// Number of ground marks the calibration uses (start and end of the known distance).
  /// Most marks any preset uses.
  static const int maxMarkerCount = 4;

  /// Marks the current preset needs (2, or 4 for the full-pitch preset).
  int get markerCount => _preset.markerCount;

  /// Accepted range for a custom calibration distance (m).
  static const double minCustomMeters = 1;
  static const double maxCustomMeters = 150;

  /// How many results the "last results" strip shows.
  static const int recentCount = 5;

  static const Duration _noFrameRetryDelay = Duration(milliseconds: 300);
  static const int _noFrameRetries = 5;

  final Sport sport;

  /// How long a result stays on screen before returning to [LivePhase.ready].
  final Duration resultHold;

  /// How long a [LiveNotice] stays.
  final Duration noticeHold;

  /// Coalesces camera-setting changes before the camera restarts.
  final Duration settingsDebounce;

  final SpeedChannel _channel;
  final SettingsController _settings;
  final HistoryController _history;
  final Announcer _announcer;
  final DateTime Function() _clock;
  final bool _observeLifecycle;

  // Lifecycle.
  bool _started = false;
  bool _disposed = false;
  bool _observing = false;
  bool _previewReady = false;
  final Set<_Suspension> _suspensions = <_Suspension>{};
  bool _restoreAfterResume = false;

  /// Incremented whenever pending async work must be ignored (stop, restart, dispose).
  int _epoch = 0;
  StreamSubscription<SpeedEvent>? _events;

  // Permission / camera.
  LivePhase _phase = LivePhase.initializing;
  CameraPermissionStatus? _permission;
  bool _askedPermission = false;
  bool _requestingPermission = false;
  bool _starting = false;
  bool _cameraActive = false;
  LiveCameraError? _cameraError;
  CameraStartResult? _cameraInfo;
  CameraConfig? _appliedConfig;
  double? _appliedSensitivity;
  double? _appliedBallDiameter;
  bool _appliedEngine = false;
  CameraStats? _stats;
  int? _runningFps;
  Timer? _settingsTimer;

  // Zoom.
  double _zoomLinear = 0;
  double _zoomRatio = 1;
  double? _pendingZoom;
  bool _zoomBusy = false;
  Completer<void>? _zoomIdle;

  // Calibration.
  late DistancePreset _preset;
  double? _customMeters;
  List<Offset> _points = const <Offset>[];
  String? _calibrationError;
  bool _submitting = false;
  CalibrationResult? _calibration;
  List<CalibrationPoint>? _activePoints;
  bool _recalibrating = false;
  int _calibrationSerial = 0;
  Size? _previewSize;
  Size? _deferredPreviewSize;

  // Tracking and results.
  List<Offset> _track = const <Offset>[];
  bool _trackConfirmed = false;
  Measurement? _lastResult;
  bool _lastResultIsPersonalBest = false;
  int _resultSerial = 0;
  List<Measurement> _session = const <Measurement>[];
  Measurement? _discarded;
  bool _discardedWasLast = false;
  Timer? _resultTimer;

  // Notices.
  LiveNotice? _notice;
  int _noticeSerial = 0;
  Timer? _noticeTimer;

  // ----------------------------------------------------------------- getters

  LivePhase get phase => _phase;

  /// Null until the first check completes.
  CameraPermissionStatus? get permissionStatus => _permission;

  bool get permissionGranted => _permission?.isGranted ?? false;

  bool get isRequestingPermission => _requestingPermission;

  /// True while `startCamera` is in flight.
  bool get isStartingCamera => _starting;

  /// The camera is running for this session.
  bool get cameraActive => _cameraActive;

  LiveCameraError? get cameraError => _cameraError;

  /// Result of the last successful `startCamera`.
  CameraStartResult? get cameraInfo => _cameraInfo;

  /// Upright aspect of the displayed preview reported by the camera.
  double? get viewAspect => _cameraInfo?.viewAspect;

  /// Frame rate reported by the last `running` camera state (measured by native).
  int? get runningFps => _runningFps ?? _cameraInfo?.fps;

  /// Latest pipeline statistics (cleared when the camera stops).
  CameraStats? get stats => _stats;

  bool get isSuspended => _suspensions.isNotEmpty;

  double get zoomLinear => _zoomLinear;

  bool _torchWanted = false;
  bool _torchOn = false;

  /// The camera has a flash usable as a torch.
  bool get torchAvailable => _cameraActive && (_cameraInfo?.torchAvailable ?? false);

  /// The torch is on right now (it goes off whenever the camera stops).
  bool get torchOn => _torchOn;

  /// Switches the torch. The choice is remembered for this screen, so the torch comes back after
  /// the camera restarts (settings change, returning from the background).
  Future<void> toggleTorch() async {
    if (_disposed || !torchAvailable) return;
    _torchWanted = !_torchOn;
    await _applyTorch(_torchWanted);
  }

  Future<void> _applyTorch(bool on) async {
    try {
      final bool state = await _channel.setTorch(on);
      if (_disposed) return;
      _torchOn = state;
    } on Object catch (e) {
      debugPrint('LiveSessionController: setTorch failed: $e');
      if (_disposed) return;
      _torchOn = false;
    }
    _notify();
  }

  double get zoomRatio => _zoomRatio;

  /// Selected distance preset.
  DistancePreset get preset => _preset;

  List<DistancePreset> get presets => sport.presets;

  /// Distance used when [preset] is custom.
  double get customMeters => _customMeters ?? _preset.meters;

  /// Distance between the two marks (m).
  double get calibrationDistanceM => _preset.isCustom ? customMeters : _preset.meters;

  /// Marks placed so far (view-normalized), at most [markerCount].
  List<Offset> get points => _points;

  /// Distance along the path of mark [index] (the first mark is 0 m).
  double metersForMarker(int index) {
    final List<double> meters = _preset.markerMeters(calibrationDistanceM);
    return meters[index.clamp(0, meters.length - 1)];
  }

  /// Calibration error code from the last submit (see `CalibrationErrors`), cleared on edit.
  String? get calibrationError => _calibrationError;

  bool get isSubmittingCalibration => _submitting;

  bool get canSubmitCalibration =>
      _phase == LivePhase.calibrating && _points.length >= markerCount && !_submitting && _cameraActive;

  /// The calibration in use (null while uncalibrated).
  CalibrationResult? get calibration => _calibration;

  /// Marks of the calibration in use.
  List<CalibrationPoint> get activeCalibrationPoints => _activePoints ?? const <CalibrationPoint>[];

  bool get isCalibrated => _calibration != null;

  /// Re-placing the marks while a calibration exists (it can be cancelled).
  bool get isRecalibrating => _recalibrating;

  /// Increments on every successful calibration (to show its summary once).
  int get calibrationSerial => _calibrationSerial;

  BallSizeVerdict? get ballSizeVerdict {
    final CalibrationResult? c = _calibration;
    return c == null ? null : BallSizeVerdict.fromPixels(c.ballSizePx);
  }

  /// The stored calibration of this sport, if any ("Use last setup").
  SavedCalibration? get savedCalibration => _settings.calibrationFor(sport);

  /// Current ball track (view-normalized), empty when none.
  List<Offset> get liveTrack => _track;

  bool get liveTrackConfirmed => _trackConfirmed;

  /// The newest result of this session (null after it was discarded).
  Measurement? get lastResult => _lastResult;

  /// Whether [lastResult] beat a previous best of the same sport and player.
  bool get lastResultIsPersonalBest => _lastResultIsPersonalBest;

  /// Increments with every new result (to trigger the result animation).
  int get resultSerial => _resultSerial;

  /// Results of this session, newest first.
  List<Measurement> get session => _session;

  /// Count / best / average of this session for the user's headline speed.
  HistoryStats get sessionStats => HistoryController.statsOf(_session, headline: _settings.headlineSpeed);

  /// The newest [recentCount] results.
  List<Measurement> get recentResults =>
      _session.length <= recentCount ? _session : _session.sublist(0, recentCount);

  /// A discarded result that [undoDiscard] can restore.
  Measurement? get discarded => _discarded;

  LiveNotice? get notice => _notice;

  // --------------------------------------------------------------- lifecycle

  /// Subscribes to events and checks (and if needed requests) the camera
  /// permission. The camera starts once [onPreviewCreated] was called too.
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    if (_observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _settings.addListener(_onSettingsChanged);
    _subscribe();
    await _checkPermission(requestIfNeeded: true);
  }

  /// The platform view (or demo preview) exists; start the camera when allowed.
  void onPreviewCreated(int viewId) {
    if (_disposed) return;
    _previewReady = true;
    _maybeStartCamera();
  }

  /// Reports the size of the preview box. A change of shape invalidates the
  /// marks, which are relative to the preview.
  void previewLayoutChanged(Size size) {
    if (_disposed || size.isEmpty) return;
    if (isSuspended) {
      // Evaluated on resume: the layout may change while another page is on top.
      _deferredPreviewSize = size;
      return;
    }
    final Size? previous = _previewSize;
    _previewSize = size;
    if (previous == null) return;
    final double before = previous.width / previous.height;
    final double now = size.width / size.height;
    if ((now / before - 1).abs() > 0.01) {
      _invalidateCalibration(LiveNoticeKind.layoutChanged);
      _notify();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _suspend(_Suspension.background);
      case AppLifecycleState.resumed:
        _resume(_Suspension.background);
      case AppLifecycleState.inactive:
        // Also reported while the permission dialog is up: keep running.
        break;
    }
  }

  /// Stops the camera while another page covers the live screen.
  void suspendForNavigation() => _suspend(_Suspension.navigation);

  /// Restarts the camera after [suspendForNavigation].
  void resumeAfterNavigation() => _resume(_Suspension.navigation);

  void _suspend(_Suspension reason) {
    if (_disposed || !_started) return;
    final bool wasRunning = _suspensions.isEmpty;
    _suspensions.add(reason);
    if (!wasRunning) return;
    _epoch++;
    final bool hadCamera = _cameraActive || _starting;
    _starting = false;
    _submitting = false;
    _cameraActive = false;
    _settingsTimer?.cancel();
    _resultTimer?.cancel();
    unawaited(_events?.cancel());
    _events = null;
    if (hadCamera) unawaited(_channel.stopCamera());
    _torchOn = false;
    if (reason == _Suspension.background) _restoreAfterResume = _activePoints != null;
    _stats = null;
    _track = const <Offset>[];
    _trackConfirmed = false;
    if (_phase != LivePhase.permission) {
      _phase = LivePhase.initializing;
      _cameraError = null;
    }
    _notify();
  }

  void _resume(_Suspension reason) {
    if (_disposed || !_started || !_suspensions.remove(reason) || _suspensions.isNotEmpty) return;
    final Size? deferred = _deferredPreviewSize;
    _deferredPreviewSize = null;
    if (deferred != null) previewLayoutChanged(deferred);
    _subscribe();
    unawaited(_checkPermission(requestIfNeeded: false));
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_onSettingsChanged);
    _settingsTimer?.cancel();
    _resultTimer?.cancel();
    _noticeTimer?.cancel();
    unawaited(_events?.cancel());
    _events = null;
    // Also cancels a start that is still in flight on the native side.
    if (_started) unawaited(_channel.stopCamera());
    super.dispose();
  }

  bool _alive(int epoch) => !_disposed && epoch == _epoch;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _subscribe() {
    if (_events != null || _disposed) return;
    _events = _channel.events.listen(_onEvent, onError: (Object error) {
      debugPrint('LiveSessionController: event stream error: $error');
    });
  }

  // -------------------------------------------------------------- permission

  Future<void> _checkPermission({required bool requestIfNeeded}) async {
    final int epoch = _epoch;
    CameraPermissionStatus status = await _channel.cameraPermissionStatus();
    if (!_alive(epoch)) return;
    if (status == CameraPermissionStatus.denied && requestIfNeeded && !_askedPermission) {
      _askedPermission = true;
      _requestingPermission = true;
      _notify();
      status = await _channel.requestCameraPermission();
      _requestingPermission = false;
      if (!_alive(epoch)) return;
    }
    _applyPermission(status);
  }

  void _applyPermission(CameraPermissionStatus status) {
    _permission = status;
    if (status.isGranted) {
      if (_phase == LivePhase.permission) _phase = LivePhase.initializing;
      _notify();
      _maybeStartCamera();
    } else {
      _phase = LivePhase.permission;
      _notify();
    }
  }

  /// Shows the system permission dialog (when the status is `denied`).
  Future<void> requestPermission() async {
    if (_disposed || _requestingPermission) return;
    _askedPermission = true;
    _requestingPermission = true;
    _notify();
    final CameraPermissionStatus status = await _channel.requestCameraPermission();
    _requestingPermission = false;
    if (_disposed) return;
    _applyPermission(status);
  }

  /// Opens the system settings page of the app; the permission is checked
  /// again when the app returns to the foreground.
  Future<void> openAppSettings() => _channel.openAppSettings();

  // ------------------------------------------------------------------ camera

  void _maybeStartCamera() {
    if (_disposed || !_started || isSuspended || !_previewReady || !permissionGranted) return;
    if (_cameraActive || _starting) return;
    unawaited(_startCamera());
  }

  /// Starts the camera again after a [LivePhase.cameraError].
  void retry() {
    if (_disposed || isSuspended) return;
    if (!permissionGranted) {
      unawaited(_checkPermission(requestIfNeeded: false));
      return;
    }
    if (_starting) return;
    _cameraActive = false;
    if (_previewReady) unawaited(_startCamera());
  }

  Future<void> _startCamera() async {
    final int epoch = ++_epoch;
    final bool restore = _activePoints != null;
    final bool announceRestore = _restoreAfterResume;
    _restoreAfterResume = false;
    _starting = true;
    _cameraError = null;
    _stats = null;
    _track = const <Offset>[];
    _resultTimer?.cancel();
    _phase = LivePhase.initializing;
    _notify();
    final CameraConfig config = _settings.settings.cameraConfig;
    try {
      final CameraStartResult info = await _channel.startCamera(config);
      if (!_alive(epoch)) {
        // Dispose / backgrounding happened during the start: make sure it does not keep running.
        if (_disposed || isSuspended) unawaited(_channel.stopCamera());
        return;
      }
      _cameraInfo = info;
      _appliedConfig = config;
      _cameraActive = true;
      _torchOn = false;
      await _configureEngine();
      if (!_alive(epoch)) return;
      if (_torchWanted && info.torchAvailable) await _applyTorch(true);
      if (!_alive(epoch)) return;
      if (_zoomLinear > 0) await _applyZoom(_zoomLinear);
      if (!_alive(epoch)) return;
      if (restore) {
        await _restoreCalibration(epoch, announce: announceRestore);
      } else {
        await _bestEffort('clearCalibration', _channel.clearCalibration);
        await _bestEffort('setDetectionEnabled', () => _channel.setDetectionEnabled(false));
        if (!_alive(epoch)) return;
        _phase = LivePhase.calibrating;
      }
    } on SpeedChannelException catch (e) {
      if (!_alive(epoch)) return;
      _cameraActive = false;
      if (e.code == 'permissionDenied') {
        final CameraPermissionStatus status = await _channel.cameraPermissionStatus();
        if (!_alive(epoch)) return;
        if (!status.isGranted) {
          _starting = false;
          _applyPermission(status);
          return;
        }
      }
      _cameraError = LiveCameraError(e.code, e.message);
      _phase = LivePhase.cameraError;
    } finally {
      if (epoch == _epoch) _starting = false;
    }
    if (!_alive(epoch)) return;
    _notify();
    // Settings may have changed while the camera was starting.
    if (_cameraActive && _settings.settings.cameraConfig != _appliedConfig) _scheduleSettingsApply();
  }

  Future<void> _configureEngine() async {
    final AppSettings s = _settings.settings;
    final double sensitivity = s.sensitivity;
    final double? ball = s.ballDiameterFor(sport);
    await _channel.configureEngine(sport: sport, sensitivity: sensitivity, ballDiameterM: ball);
    _appliedSensitivity = sensitivity;
    _appliedBallDiameter = ball;
    _appliedEngine = true;
  }

  Future<void> _restoreCalibration(int epoch, {required bool announce}) async {
    final List<CalibrationPoint> points = _activePoints!;
    CalibrationResult result = await _channel.setCalibration(points);
    for (int i = 0; i < _noFrameRetries && !result.ok && result.error == CalibrationErrors.noFrame; i++) {
      await Future<void>.delayed(_noFrameRetryDelay);
      if (!_alive(epoch)) return;
      result = await _channel.setCalibration(points);
    }
    if (!_alive(epoch)) return;
    if (result.ok) {
      try {
        await _channel.setDetectionEnabled(true);
      } on SpeedChannelException catch (e) {
        if (!_alive(epoch)) return;
        _cameraError = LiveCameraError(e.code, e.message);
        _phase = LivePhase.cameraError;
        return;
      }
      if (!_alive(epoch)) return;
      _calibration = result;
      _recalibrating = false;
      _phase = LivePhase.ready;
      if (announce) _postNotice(LiveNoticeKind.calibrationRestored);
    } else {
      _calibration = null;
      _activePoints = null;
      _recalibrating = false;
      _points = <Offset>[for (final CalibrationPoint p in points) p.position];
      _calibrationError = result.error;
      _phase = LivePhase.calibrating;
      _postNotice(LiveNoticeKind.calibrationLost, code: result.error);
    }
  }

  Future<void> _bestEffort(String what, Future<void> Function() call) async {
    try {
      await call();
    } on SpeedChannelException catch (e) {
      debugPrint('LiveSessionController: $what failed: $e');
    }
  }

  /// Re-measures the exposure for the motion-freeze shutter.
  Future<void> remeter() => _channel.remeter();

  void _onSettingsChanged() {
    if (_disposed) return;
    final AppSettings s = _settings.settings;
    final bool cameraChanged = _appliedConfig != null && s.cameraConfig != _appliedConfig;
    final bool engineChanged =
        _appliedEngine && (s.sensitivity != _appliedSensitivity || s.ballDiameterFor(sport) != _appliedBallDiameter);
    if (cameraChanged || engineChanged) _scheduleSettingsApply();
    _notify();
  }

  void _scheduleSettingsApply() {
    _settingsTimer?.cancel();
    _settingsTimer = Timer(settingsDebounce, _applySettings);
  }

  void _applySettings() {
    if (_disposed || isSuspended || !_cameraActive || _starting) return;
    final AppSettings s = _settings.settings;
    if (s.cameraConfig != _appliedConfig) {
      // startCamera replaces the running session; the calibration is re-applied after it.
      unawaited(_startCamera());
      return;
    }
    if (s.sensitivity != _appliedSensitivity || s.ballDiameterFor(sport) != _appliedBallDiameter) {
      final int epoch = _epoch;
      unawaited(() async {
        try {
          await _configureEngine();
        } on SpeedChannelException catch (e) {
          debugPrint('LiveSessionController: configureEngine failed: $e');
        }
        if (_alive(epoch)) _notify();
      }());
    }
  }

  // ------------------------------------------------------------------ events

  void _onEvent(SpeedEvent event) {
    if (_disposed || isSuspended) return;
    switch (event) {
      case CameraStateEvent():
        _onCameraState(event);
      case StatsEvent(:final CameraStats stats):
        if (!_cameraActive) return;
        _stats = stats;
        _notify();
      case TrackEvent():
        _onTrack(event);
      case MeasurementEvent():
        _onMeasurement(event);
      case RejectedEvent():
        _onRejected(event);
      case VideoProgressEvent():
        break;
    }
  }

  void _onCameraState(CameraStateEvent event) {
    switch (event.state) {
      case CameraState.starting:
        break;
      case CameraState.running:
        if (event.fps != null) _runningFps = event.fps;
        if (_phase == LivePhase.cameraError && !_starting && _cameraActive) {
          // Native recovered by itself (e.g. another app released the camera).
          _cameraError = null;
          final int epoch = _epoch;
          if (_activePoints != null) {
            _phase = LivePhase.initializing;
            unawaited(_restoreCalibration(epoch, announce: false).whenComplete(_notify));
          } else {
            _phase = LivePhase.calibrating;
          }
        }
        _notify();
      case CameraState.error:
        // A failing startCamera reports its own error with more detail.
        if (_starting) return;
        _enterCameraError(LiveCameraError(event.message ?? 'cameraError'));
      case CameraState.stopped:
        if (_cameraActive && !_starting) {
          _cameraActive = false;
          _enterCameraError(const LiveCameraError(LiveCameraError.interrupted));
        }
    }
  }

  void _enterCameraError(LiveCameraError error) {
    if (_phase == LivePhase.permission) return;
    _cameraError = error;
    _phase = LivePhase.cameraError;
    _stats = null;
    _track = const <Offset>[];
    _trackConfirmed = false;
    _resultTimer?.cancel();
    _notify();
  }

  void _onTrack(TrackEvent event) {
    if (!_phase.isMeasuring) return;
    if (event.isClear) {
      if (_track.isEmpty) return;
      _track = const <Offset>[];
      _trackConfirmed = false;
      if (_phase == LivePhase.tracking) _phase = LivePhase.ready;
    } else {
      _track = event.points;
      _trackConfirmed = event.confirmed;
      // Unconfirmed tracks are often people or birds: show them faintly without
      // changing the phase.
      if (event.confirmed && _phase != LivePhase.tracking) {
        _resultTimer?.cancel();
        _phase = LivePhase.tracking;
      }
    }
    _notify();
  }

  void _onMeasurement(MeasurementEvent event) {
    if (!_phase.isMeasuring) return;
    final Measurement? m = event.toMeasurement(
      sport: sport,
      source: MeasurementSource.live,
      playerName: _settings.currentPlayer,
      now: _clock(),
    );
    if (m == null) {
      _postNotice(LiveNoticeKind.unreadable);
      if (_phase == LivePhase.tracking) _phase = LivePhase.ready;
      _notify();
      return;
    }
    final HeadlineSpeed headline = _settings.headlineSpeed;
    final bool hadPrevious =
        _history.query(sport: sport, player: m.playerName ?? HistoryController.noPlayerFilter).isNotEmpty;
    // HistoryController.add updates memory synchronously, then persists.
    unawaited(_history.add(m));
    _lastResultIsPersonalBest = hadPrevious && _history.isPersonalBest(m, headline: headline);
    _session = List<Measurement>.unmodifiable(<Measurement>[m, ..._session]);
    _lastResult = m;
    _resultSerial++;
    _discarded = null;
    _track = const <Offset>[];
    _trackConfirmed = false;
    _phase = LivePhase.result;
    _resultTimer?.cancel();
    _resultTimer = Timer(resultHold, _endResult);
    if (_notice?.kind == LiveNoticeKind.rejected) _clearNotice();
    _notify();
    unawaited(_announcer.announceWithSettings(m, _settings.settings));
    if (_settings.settings.lastSport != sport) unawaited(_settings.setLastSport(sport));
  }

  void _endResult() {
    if (_disposed || _phase != LivePhase.result) return;
    _phase = LivePhase.ready;
    _notify();
  }

  void _onRejected(RejectedEvent event) {
    if (!_phase.isMeasuring) return;
    _track = const <Offset>[];
    _trackConfirmed = false;
    if (_phase == LivePhase.tracking) _phase = LivePhase.ready;
    _postNotice(LiveNoticeKind.rejected, code: event.reason);
    _notify();
  }

  void _postNotice(LiveNoticeKind kind, {String? code}) {
    final LiveNotice notice = LiveNotice(kind, ++_noticeSerial, code: code);
    _notice = notice;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(noticeHold, () {
      if (_disposed || !identical(_notice, notice)) return;
      _notice = null;
      _notify();
    });
  }

  void _clearNotice() {
    _noticeTimer?.cancel();
    _notice = null;
  }

  /// Hides the current notice early.
  void dismissNotice() {
    if (_notice == null) return;
    _clearNotice();
    _notify();
  }

  // ------------------------------------------------------------- calibration

  /// Places the next mark at view-normalized [position]; false when both are placed.
  bool addPoint(Offset position) {
    if (_phase != LivePhase.calibrating || _points.length >= markerCount || _submitting) return false;
    _points = List<Offset>.unmodifiable(<Offset>[..._points, _clampView(position)]);
    _calibrationError = null;
    _notify();
    return true;
  }

  /// Moves mark [index] to [position] (dragging).
  void movePoint(int index, Offset position) {
    if (_phase != LivePhase.calibrating || index < 0 || index >= _points.length || _submitting) return;
    final Offset p = _clampView(position);
    if (_points[index] == p) return;
    _points = List<Offset>.unmodifiable(<Offset>[for (int i = 0; i < _points.length; i++) i == index ? p : _points[i]]);
    _calibrationError = null;
    _notify();
  }

  /// Removes the newest mark.
  void removeLast() {
    if (_phase != LivePhase.calibrating || _points.isEmpty || _submitting) return;
    _points = List<Offset>.unmodifiable(_points.sublist(0, _points.length - 1));
    _calibrationError = null;
    _notify();
  }

  /// Removes every mark.
  void clearPoints() {
    if (_phase != LivePhase.calibrating || _points.isEmpty || _submitting) return;
    _points = const <Offset>[];
    _calibrationError = null;
    _notify();
  }

  /// Selects one of [presets].
  void setPreset(DistancePreset preset) {
    if (!sport.presets.contains(preset) || preset == _preset) return;
    _preset = preset;
    if (_points.length > preset.markerCount) {
      _points = List<Offset>.unmodifiable(_points.sublist(0, preset.markerCount));
    }
    _calibrationError = null;
    _notify();
  }

  static bool _validCustomMeters(double m) => m.isFinite && m >= minCustomMeters && m <= maxCustomMeters;

  /// Sets the custom distance (m); false when outside [minCustomMeters]..[maxCustomMeters].
  bool setCustomMeters(double meters) {
    if (!_validCustomMeters(meters)) return false;
    final double rounded = (meters * 100).roundToDouble() / 100;
    if (rounded != _customMeters) {
      _customMeters = rounded;
      _calibrationError = null;
      _notify();
    }
    return true;
  }

  /// Sends the marks to the engine. On success the calibration is saved for
  /// the sport, detection starts and the phase becomes [LivePhase.ready].
  Future<CalibrationResult> submitCalibration() async {
    if (_phase != LivePhase.calibrating || _submitting) {
      return CalibrationResult.failure(_submitting ? 'busy' : 'notCalibrating');
    }
    if (_points.length < markerCount) {
      _calibrationError = CalibrationErrors.tooFewPoints;
      _notify();
      return CalibrationResult.failure(CalibrationErrors.tooFewPoints);
    }
    final int epoch = _epoch;
    final List<CalibrationPoint> points = <CalibrationPoint>[
      for (int i = 0; i < _points.length; i++) CalibrationPoint(_points[i], metersForMarker(i)),
    ];
    _submitting = true;
    _calibrationError = null;
    _notify();
    final CalibrationResult result = await _channel.setCalibration(points);
    if (!_alive(epoch)) return result;
    _submitting = false;
    if (!result.ok) {
      _calibrationError = result.error ?? 'unknown';
      _notify();
      return result;
    }
    try {
      await _channel.setDetectionEnabled(true);
    } on SpeedChannelException catch (e) {
      if (_alive(epoch)) _enterCameraError(LiveCameraError(e.code, e.message));
      return result;
    }
    if (!_alive(epoch)) return result;
    _calibration = result;
    _activePoints = List<CalibrationPoint>.unmodifiable(points);
    _recalibrating = false;
    _calibrationSerial++;
    _track = const <Offset>[];
    _phase = LivePhase.ready;
    _notify();
    // Lock focus on the middle of the path so the scale cannot drift.
    unawaited(_channel.focusAt(Offset.lerp(points.first.position, points.last.position, 0.5)!));
    await _settings.saveCalibration(SavedCalibration(
      sport: sport,
      presetId: _preset.id,
      points: points,
      zoomLinear: _zoomLinear,
      savedAt: _clock(),
    ));
    return result;
  }

  /// Loads the saved marks and zoom of this sport and submits them.
  Future<CalibrationResult?> useLastSetup() async {
    final SavedCalibration? saved = savedCalibration;
    if (saved == null || _phase != LivePhase.calibrating || _submitting) return null;
    final List<CalibrationPoint> sorted = List<CalibrationPoint>.of(saved.points)
      ..sort((CalibrationPoint a, CalibrationPoint b) => a.meters.compareTo(b.meters));
    _preset = saved.preset;
    if (_preset.isCustom) {
      final double span = _span(sorted);
      if (_validCustomMeters(span)) _customMeters = (span * 100).roundToDouble() / 100;
    }
    _points = List<Offset>.unmodifiable(<Offset>[sorted.first.position, sorted.last.position]);
    _calibrationError = null;
    _notify();
    if ((saved.zoomLinear - _zoomLinear).abs() > 0.0005) {
      _zoomLinear = saved.zoomLinear;
      _notify();
      await _applyZoom(saved.zoomLinear);
      if (_disposed || _phase != LivePhase.calibrating) return null;
    }
    return submitCalibration();
  }

  static double _span(List<CalibrationPoint> points) {
    double lo = double.infinity;
    double hi = double.negativeInfinity;
    for (final CalibrationPoint p in points) {
      if (p.meters < lo) lo = p.meters;
      if (p.meters > hi) hi = p.meters;
    }
    return hi - lo;
  }

  /// Re-opens the marks of the current calibration for editing; detection
  /// pauses until the new marks are confirmed or [cancelRecalibration].
  void beginRecalibration() {
    if (!_phase.isMeasuring) return;
    _recalibrating = _calibration != null;
    _points = List<Offset>.unmodifiable(<Offset>[
      for (final CalibrationPoint p in activeCalibrationPoints) p.position,
    ]);
    _calibrationError = null;
    _track = const <Offset>[];
    _trackConfirmed = false;
    _resultTimer?.cancel();
    _phase = LivePhase.calibrating;
    _notify();
    unawaited(_bestEffort('setDetectionEnabled', () => _channel.setDetectionEnabled(false)));
  }

  /// Leaves [beginRecalibration] and keeps measuring with the previous calibration.
  Future<void> cancelRecalibration() async {
    if (!_recalibrating || _calibration == null || _phase != LivePhase.calibrating || _submitting) return;
    final int epoch = _epoch;
    _recalibrating = false;
    _calibrationError = null;
    _points = List<Offset>.unmodifiable(<Offset>[
      for (final CalibrationPoint p in activeCalibrationPoints) p.position,
    ]);
    _phase = LivePhase.ready;
    _notify();
    try {
      await _channel.setDetectionEnabled(true);
    } on SpeedChannelException catch (e) {
      if (_alive(epoch)) _enterCameraError(LiveCameraError(e.code, e.message));
    }
  }

  /// Sets the linear zoom (0..1). Any marks or calibration are cleared because
  /// they no longer match the image.
  Future<void> setZoom(double linear) async {
    if (_disposed) return;
    final double v = linear.isFinite ? linear.clamp(0.0, 1.0) : 0.0;
    if ((v - _zoomLinear).abs() < 0.0005) return;
    _zoomLinear = v;
    _invalidateCalibration(LiveNoticeKind.zoomChanged);
    _notify();
    if (_cameraActive) await _applyZoom(v);
  }

  /// Sends the newest requested zoom, one call at a time (slider drags
  /// produce many values). Completes when no zoom call is pending.
  Future<void> _applyZoom(double linear) {
    _pendingZoom = linear;
    final Completer<void> idle = _zoomIdle ??= Completer<void>();
    if (!_zoomBusy) unawaited(_drainZoom());
    return idle.future;
  }

  Future<void> _drainZoom() async {
    _zoomBusy = true;
    while (_pendingZoom != null && !_disposed) {
      final double target = _pendingZoom!;
      _pendingZoom = null;
      try {
        final double ratio = await _channel.setZoom(target);
        if (!_disposed && ratio.isFinite && ratio > 0) {
          _zoomRatio = ratio;
          _notify();
        }
      } on SpeedChannelException catch (e) {
        debugPrint('LiveSessionController: setZoom failed: $e');
      }
    }
    _pendingZoom = null;
    _zoomBusy = false;
    final Completer<void>? idle = _zoomIdle;
    _zoomIdle = null;
    idle?.complete();
  }

  void _invalidateCalibration(LiveNoticeKind reason) {
    if (_calibration == null && _activePoints == null && _points.isEmpty) return;
    final bool hadNative = _calibration != null && _cameraActive;
    _calibration = null;
    _activePoints = null;
    _recalibrating = false;
    _points = const <Offset>[];
    _calibrationError = null;
    _track = const <Offset>[];
    _trackConfirmed = false;
    _resultTimer?.cancel();
    if (_phase.isMeasuring) _phase = LivePhase.calibrating;
    if (hadNative) {
      unawaited(_bestEffort('setDetectionEnabled', () => _channel.setDetectionEnabled(false)));
      unawaited(_bestEffort('clearCalibration', _channel.clearCalibration));
    }
    _postNotice(reason);
  }

  static Offset _clampView(Offset p) => Offset(
        p.dx.isFinite ? p.dx.clamp(0.0, 1.0) : 0.5,
        p.dy.isFinite ? p.dy.clamp(0.0, 1.0) : 0.5,
      );

  // ----------------------------------------------------------------- results

  /// Removes a result of this session from the history (see [undoDiscard]).
  Future<Measurement?> discard(String id) async {
    final int index = _session.indexWhere((Measurement m) => m.id == id);
    if (index < 0 || _disposed) return null;
    final Measurement m = _session[index];
    _session = List<Measurement>.unmodifiable(<Measurement>[for (final Measurement e in _session) if (e.id != id) e]);
    _discarded = m;
    _discardedWasLast = _lastResult?.id == id;
    if (_discardedWasLast) {
      _lastResult = null;
      _lastResultIsPersonalBest = false;
      if (_phase == LivePhase.result) {
        _resultTimer?.cancel();
        _phase = LivePhase.ready;
      }
    }
    _notify();
    await _history.remove(id);
    // The live screen offers its own undo; do not leave one pending in the history.
    _history.dropUndo();
    return m;
  }

  /// Restores the result removed by the last [discard].
  Future<void> undoDiscard() async {
    final Measurement? m = _discarded;
    if (m == null || _disposed) return;
    _discarded = null;
    final List<Measurement> restored = <Measurement>[m, ..._session]
      ..sort((Measurement a, Measurement b) => b.timestamp.compareTo(a.timestamp));
    _session = List<Measurement>.unmodifiable(restored);
    if (_discardedWasLast && (_lastResult == null || !_lastResult!.timestamp.isAfter(m.timestamp))) {
      _lastResult = m;
    }
    _notify();
    await _history.add(m);
  }

  /// Assigns (or with null clears) the player of a session result.
  Future<void> tagPlayer(String id, String? playerName) async {
    final int index = _session.indexWhere((Measurement m) => m.id == id);
    if (index < 0 || _disposed) return;
    final Measurement updated = _session[index].withPlayer(playerName);
    if (updated == _session[index]) return;
    _session = List<Measurement>.unmodifiable(
      <Measurement>[for (final Measurement e in _session) e.id == id ? updated : e],
    );
    if (_lastResult?.id == id) _lastResult = updated;
    _notify();
    await _history.update(updated);
  }
}

enum _Suspension { background, navigation }
