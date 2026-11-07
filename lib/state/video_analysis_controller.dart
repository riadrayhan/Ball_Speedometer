import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../models/calibration.dart';
import '../models/measurement.dart';
import '../models/speed_event.dart';
import '../models/sport.dart';
import '../models/video_info.dart';
import '../services/speed_channel.dart';
import '../services/video_picker.dart';
import 'history_controller.dart';
import 'settings_controller.dart';

/// Picks a clip; [VideoPicker.pick] in the app, a fake in tests.
typedef VideoPickFunction = Future<VideoPickResult> Function();

/// Where the screen is in loading a clip.
enum VideoLoadState {
  /// No clip yet: show how to record one and the picker button.
  empty,

  /// `videoOpen` is running.
  opening,

  /// A clip is open and frames can be shown.
  ready,

  /// The device cannot decode frame-accurately (Android 9+ is needed).
  unsupported,

  /// Opening failed ([VideoAnalysisController.openErrorCode]).
  failed,
}

/// How the speed is measured from the clip.
enum VideoAnalysisMode {
  /// Calibrate on a frame, the native engine finds and fits the ball.
  auto,

  /// The user marks the release and arrival frames over a known distance.
  manual,
}

/// State of the automatic analysis.
enum AutoAnalysisState { idle, running, cancelling, done, failed }

/// Reasons to double-check the capture frame rate.
enum CaptureFpsWarning {
  /// The file carries no capture-rate metadata.
  noMetadata,

  /// No metadata and the file plays at ~30 fps: probably trimmed, edited or
  /// sent through a messenger, which drops the slow-motion data.
  likelyReencoded,

  /// The chosen rate is above 480 fps (often interpolated frames).
  likelyInterpolated,

  /// The chosen rate is below the file's own frame rate.
  belowFileRate,
}

/// Why automatic analysis cannot start yet.
enum AnalyzeBlocker { fpsNotConfirmed, marksMissing, distanceInvalid, rangeTooShort }

/// Why the manual result cannot be computed yet.
enum ManualIssue { fpsNotConfirmed, distanceInvalid, releaseMissing, arrivalMissing, arrivalBeforeRelease, tooFewFrames }

/// Error codes produced by the controller itself (others are native codes).
abstract final class VideoErrorCodes {
  /// The clip has fewer than two frames.
  static const String tooShort = 'tooShort';

  /// The native reply could not be turned into a measurement.
  static const String invalidResponse = 'invalidResponse';

  /// Anything unexpected.
  static const String unknown = 'unknown';

  /// The picker is already open (ignored silently).
  static const String pickerAlreadyActive = 'already_active';
}

/// Result of [VideoAnalysisController.saveResult].
@immutable
class VideoSaveOutcome {
  const VideoSaveOutcome({required this.measurement, required this.personalBest});

  /// The stored measurement (with the current player).
  final Measurement measurement;

  /// A new personal best for this sport and player (only when an earlier
  /// result existed to beat).
  final bool personalBest;
}

/// Least-recently-used cache of encoded frames (JPEG/PNG bytes by frame index).
class VideoFrameCache {
  VideoFrameCache({this.capacity = 36}) : assert(capacity > 0);

  final int capacity;
  final LinkedHashMap<int, Uint8List> _frames = LinkedHashMap<int, Uint8List>();

  int get length => _frames.length;

  /// Cached indices, least recently used first.
  Iterable<int> get indices => _frames.keys;

  bool contains(int index) => _frames.containsKey(index);

  /// The bytes of [index] (marks it as most recently used), or null.
  Uint8List? get(int index) {
    final Uint8List? bytes = _frames.remove(index);
    if (bytes != null) _frames[index] = bytes;
    return bytes;
  }

  void put(int index, Uint8List bytes) {
    _frames.remove(index);
    _frames[index] = bytes;
    while (_frames.length > capacity) {
      _frames.remove(_frames.keys.first);
    }
  }

  void clear() => _frames.clear();
}

/// Speed from two hand-marked frames over a known distance:
/// `speed = distance / (frames / captureFps)`.
///
/// The margin assumes each mark may be off by one frame
/// ([frameToleranceEachEnd]), i.e. the frame count may be off by two; the
/// larger of the two resulting deviations is reported (conservative).
@immutable
class ManualSpeedResult {
  const ManualSpeedResult._({
    required this.distanceM,
    required this.frames,
    required this.captureFps,
    required this.seconds,
    required this.speedKmh,
    required this.errorMarginKmh,
    required this.confidence,
  });

  /// Marking uncertainty at each end, in frames.
  static const int frameToleranceEachEnd = 1;

  /// Fewest frames between the marks for a usable result.
  static const int minFrames = 3;

  /// Outside this range a result is flagged as implausible (km/h).
  static const double plausibleMinKmh = 5;
  static const double plausibleMaxKmh = 250;

  final double distanceM;
  final int frames;
  final double captureFps;

  /// Real elapsed time between the two marked frames.
  final double seconds;
  final double speedKmh;
  final double errorMarginKmh;

  /// 0..1, from the frame rate and the relative margin.
  final double confidence;

  bool get implausible => speedKmh < plausibleMinKmh || speedKmh > plausibleMaxKmh;

  /// Null when the inputs cannot give a speed (non-positive distance or
  /// rate, or fewer than [minFrames] frames).
  static ManualSpeedResult? compute({
    required double distanceM,
    required int frames,
    required double captureFps,
    bool fpsFromMetadata = true,
  }) {
    if (!distanceM.isFinite || distanceM <= 0 || !captureFps.isFinite || captureFps <= 0 || frames < minFrames) {
      return null;
    }
    double kmhFor(int n) => distanceM / (n / captureFps) * 3.6;
    const int tolerance = 2 * frameToleranceEachEnd;
    final double kmh = kmhFor(frames);
    final double fast = kmhFor(frames - tolerance);
    final double slow = kmhFor(frames + tolerance);
    final double margin = math.max(fast - kmh, kmh - slow);
    double confidence = math.min(fpsConfidence(captureFps), 1 - 4 * margin / kmh);
    if (captureFps > VideoInfo.interpolationSuspectFps) confidence = math.min(confidence, 0.6);
    // A rate the user typed in cannot be verified.
    if (!fpsFromMetadata) confidence = math.min(confidence, 0.8);
    return ManualSpeedResult._(
      distanceM: distanceM,
      frames: frames,
      captureFps: captureFps,
      seconds: frames / captureFps,
      speedKmh: kmh,
      errorMarginKmh: margin,
      confidence: confidence.clamp(0.05, 0.95),
    );
  }

  /// Upper bound on manual confidence from the capture rate alone:
  /// 30 fps 0.5, 60 fps 0.7, 120 fps 0.85, 240+ fps 0.95 (log-interpolated).
  static double fpsConfidence(double fps) {
    if (!fps.isFinite || fps <= 0) return 0;
    if (fps <= 30) return (0.5 * fps / 30).clamp(0.2, 0.5);
    const List<(double, double)> anchors = <(double, double)>[(30, 0.5), (60, 0.7), (120, 0.85), (240, 0.95)];
    for (int i = 1; i < anchors.length; i++) {
      final (double f0, double c0) = anchors[i - 1];
      final (double f1, double c1) = anchors[i];
      if (fps <= f1) {
        final double t = (math.log(fps) - math.log(f0)) / (math.log(f1) - math.log(f0));
        return c0 + (c1 - c0) * t;
      }
    }
    return 0.95;
  }

  /// As a stored measurement: source manual, release = average = headline, 2 points.
  Measurement toMeasurement({required Sport sport, String? playerName, DateTime? now, String? id}) {
    final String? player = playerName?.trim();
    return Measurement(
      id: id ?? Measurement.newId(),
      timestamp: now ?? DateTime.now(),
      sport: sport,
      source: MeasurementSource.manual,
      speedKmh: speedKmh,
      releaseSpeedKmh: speedKmh,
      averageSpeedKmh: speedKmh,
      confidence: confidence,
      errorMarginKmh: errorMarginKmh,
      pointsUsed: 2,
      fps: captureFps,
      flightTimeMs: seconds * 1000,
      distanceM: distanceM,
      warnings: <String>[if (captureFps < 45) MeasurementWarnings.lowFps],
      playerName: player == null || player.isEmpty ? null : player,
    );
  }

  @override
  String toString() => 'ManualSpeedResult(${speedKmh.toStringAsFixed(2)} ± ${errorMarginKmh.toStringAsFixed(2)} km/h, '
      '$frames frames @ $captureFps fps, ${distanceM}m)';
}

/// State of the slow-motion video analysis screen: picking and opening the
/// clip, confirming the capture frame rate, a frame cache with prefetch, a
/// slow preview player, and the two measuring modes (auto / manual).
///
/// All native access goes through [SpeedChannel]; [dispose] cancels a running
/// analysis and closes the video.
class VideoAnalysisController extends ChangeNotifier {
  VideoAnalysisController({
    required SpeedChannel channel,
    required SettingsController settings,
    required HistoryController history,
    Sport? sport,
    VideoPickFunction? pickVideo,
    int frameMaxWidth = 960,
    int frameCacheSize = 36,
  })  : _channel = channel,
        _settings = settings,
        _history = history,
        _pick = pickVideo,
        _sport = sport ?? settings.settings.lastSport,
        _frameMaxWidth = _normalizeWidth(frameMaxWidth),
        _cache = VideoFrameCache(capacity: frameCacheSize) {
    _resetPresets();
    _events = channel.events.listen(_onEvent);
  }

  /// Bounds of the requested frame width (px).
  static const int minFrameWidth = 320;
  static const int maxFrameWidth = 1280;

  /// Shortest automatic analysis range (frames).
  static const int minRangeFrames = 8;

  /// Accepted distance between marks / events (m).
  static const double minDistanceM = 0.5;
  static const double maxDistanceM = 150;

  /// Accepted capture rates (fps).
  static const double minCaptureFps = 10;
  static const double maxCaptureFps = 2000;

  /// Preview speeds as fractions of real time (1/4, 1/8, 1/16).
  static const List<double> playbackRates = <double>[0.25, 0.125, 0.0625];

  /// Preview display rate cap (frames per second on screen).
  static const double maxPreviewDisplayFps = 30;

  final SpeedChannel _channel;
  final SettingsController _settings;
  final HistoryController _history;
  final VideoPickFunction? _pick;
  final VideoFrameCache _cache;
  StreamSubscription<SpeedEvent>? _events;
  bool _disposed = false;

  // ------------------------------------------------------------------ clip
  VideoLoadState _loadState = VideoLoadState.empty;
  bool _picking = false;
  String? _pickErrorCode;
  String? _openErrorCode;
  VideoInfo? _info;
  String? _path;
  int _openGeneration = 0;

  VideoLoadState get loadState => _loadState;
  bool get isPicking => _picking;
  bool get isReady => _loadState == VideoLoadState.ready && _info != null;

  /// Picker failure code (e.g. `photo_access_denied`), cleared on the next pick.
  String? get pickErrorCode => _pickErrorCode;

  /// `videoOpen` failure code (native code, `unavailable`, [VideoErrorCodes.tooShort]).
  String? get openErrorCode => _openErrorCode;
  VideoInfo? get info => _info;
  String? get videoPath => _path;
  int get frameCount => _info?.frameCount ?? 0;
  int get lastFrameIndex => math.max(0, frameCount - 1);

  // --------------------------------------------------------------- capture fps
  double? _selectedFps;
  bool _fpsConfirmed = false;

  /// The rate the user picked (pre-filled from metadata), not yet necessarily confirmed.
  double? get selectedFps => _selectedFps;
  bool get fpsConfirmed => _fpsConfirmed && _selectedFps != null;

  /// The confirmed capture rate used for all timing, or null.
  double? get captureFps => fpsConfirmed ? _selectedFps : null;

  /// The confirmed rate equals the one found in the file.
  bool get fpsFromMetadata {
    final double? meta = _info?.captureFps;
    final double? chosen = _selectedFps;
    return meta != null && chosen != null && (meta - chosen).abs() < 0.5;
  }

  /// Rate used to show real time on the timeline (chosen, else detected, else file rate).
  double get timelineFps {
    for (final double? f in <double?>[_selectedFps, _info?.captureFps, _info?.fileFps]) {
      if (f != null && f.isFinite && f > 0) return f;
    }
    return 30;
  }

  /// Things to double-check about the capture rate.
  List<CaptureFpsWarning> get fpsWarnings {
    final VideoInfo? info = _info;
    if (info == null) return const <CaptureFpsWarning>[];
    final double? chosen = _selectedFps;
    return <CaptureFpsWarning>[
      if (info.captureFps == null) CaptureFpsWarning.noMetadata,
      if (info.captureFps == null && (info.fileFps - 30).abs() <= 1.5) CaptureFpsWarning.likelyReencoded,
      if (chosen != null && chosen > VideoInfo.interpolationSuspectFps) CaptureFpsWarning.likelyInterpolated,
      if (chosen != null && info.fileFps > 0 && chosen < info.fileFps * 0.9) CaptureFpsWarning.belowFileRate,
    ];
  }

  // ------------------------------------------------------------------ frames
  int _frameMaxWidth;
  int _frameIndex = 0;
  int? _shownIndex;
  Uint8List? _frameBytes;
  String? _frameErrorCode;
  int? _inFlight;
  int _cacheGeneration = 0;
  final Set<int> _failedFrames = <int>{};

  int get frameMaxWidth => _frameMaxWidth;

  /// The frame the user is on.
  int get frameIndex => _frameIndex;

  /// Bytes on screen (may still be the previous frame while [frameLoading]).
  Uint8List? get frameBytes => _frameBytes;

  /// Index of [frameBytes].
  int? get shownFrameIndex => _shownIndex;
  bool get frameLoading => isReady && _shownIndex != _frameIndex && _frameErrorCode == null;

  /// `videoFrame` failure code for the current frame.
  String? get frameErrorCode => _frameErrorCode;

  /// Number of frames held in the LRU cache.
  int get cachedFrameCount => _cache.length;
  bool isFrameCached(int index) => _cache.contains(index);

  // ---------------------------------------------------------------- playback
  Timer? _playTimer;
  double _playbackRate = 0.125;

  bool get isPlaying => _playTimer != null;
  double get playbackRate => _playbackRate;

  /// Time between preview frames: real time slowed to [playbackRate],
  /// at most [maxPreviewDisplayFps] frames per second on screen.
  Duration get playbackInterval {
    final double displayFps = (timelineFps * _playbackRate).clamp(1.0, maxPreviewDisplayFps);
    return Duration(microseconds: (1e6 / displayFps).round());
  }

  // ------------------------------------------------------------- sport/mode
  Sport _sport;
  VideoAnalysisMode _mode = VideoAnalysisMode.auto;

  Sport get sport => _sport;
  VideoAnalysisMode get mode => _mode;

  // -------------------------------------------------------------------- auto
  String _autoPresetId = '';
  double _autoCustomM = 10;
  List<Offset> _marks = const <Offset>[];
  int? _calibrationFrame;
  int _rangeStart = 0;
  int _rangeEnd = 0;
  AutoAnalysisState _autoState = AutoAnalysisState.idle;
  double _progress = 0;
  VideoAnalysisResult? _autoResult;
  Measurement? _autoMeasurement;
  String? _autoErrorCode;
  bool _lastAnalysisCancelled = false;
  int _analysisGeneration = 0;

  DistancePreset get autoPreset => _sport.presetById(_autoPresetId);
  /// Video marks are always two, so four-mark presets are left out.
  List<DistancePreset> get autoPresets => _sport.twoMarkPresets;

  /// Distance between the two ground marks (m).
  double get autoDistanceM => autoPreset.isCustom ? _autoCustomM : autoPreset.meters;

  /// Tapped ground marks (view-normalized, at most two, first = 0 m).
  List<Offset> get marks => _marks;

  /// The marks with their distances, for overlays (also with one mark).
  List<CalibrationPoint> get markPoints => <CalibrationPoint>[
        for (int i = 0; i < _marks.length; i++) CalibrationPoint(_marks[i], i == 0 ? 0 : autoDistanceM),
      ];

  /// Calibration for `videoAnalyze`: both marks, else empty.
  List<CalibrationPoint> get calibrationPoints => _marks.length == 2 ? markPoints : const <CalibrationPoint>[];

  /// Frame on which the first mark was placed.
  int? get calibrationFrameIndex => _calibrationFrame;
  int get rangeStart => _rangeStart;
  int get rangeEnd => _rangeEnd;
  bool get hasCustomRange => isReady && (_rangeStart != 0 || _rangeEnd != lastFrameIndex);
  AutoAnalysisState get autoState => _autoState;
  bool get isAnalyzing => _autoState == AutoAnalysisState.running || _autoState == AutoAnalysisState.cancelling;

  /// 0..1 while analysing.
  double get progress => _progress;
  VideoAnalysisResult? get autoResult => _autoResult;
  Measurement? get autoMeasurement => _autoMeasurement;

  /// Failure code of the last analysis (see [VideoAnalysisErrors]).
  String? get autoErrorCode => _autoErrorCode;

  /// The calibration error inside `calibration:<code>`, if the last analysis failed that way.
  String? get calibrationErrorCode {
    final String? code = _autoErrorCode;
    if (code == null || !code.startsWith(VideoAnalysisErrors.calibrationPrefix)) return null;
    return code.substring(VideoAnalysisErrors.calibrationPrefix.length);
  }

  /// The last analysis ended because the user cancelled it.
  bool get lastAnalysisCancelled => _lastAnalysisCancelled;

  /// Marks are locked while a result is shown (avoids losing it to a stray tap).
  bool get marksLocked => _autoState == AutoAnalysisState.done || isAnalyzing;

  List<AnalyzeBlocker> get analyzeBlockers => <AnalyzeBlocker>[
        if (!fpsConfirmed) AnalyzeBlocker.fpsNotConfirmed,
        if (_marks.length < 2) AnalyzeBlocker.marksMissing,
        if (!isValidDistance(autoDistanceM)) AnalyzeBlocker.distanceInvalid,
        if (_rangeEnd - _rangeStart < minRangeFrames) AnalyzeBlocker.rangeTooShort,
      ];

  bool get canAnalyze => isReady && !isAnalyzing && analyzeBlockers.isEmpty;

  // ------------------------------------------------------------------ manual
  String _manualPresetId = '';
  double _manualCustomM = 10;
  int? _releaseFrame;
  int? _arrivalFrame;
  String? _manualSignature;
  Measurement? _manualMeasurement;

  /// Manual distance presets; bowling starts with crease to crease (release
  /// happens at the popping crease).
  static List<DistancePreset> manualPresetsFor(Sport sport) {
    if (sport != Sport.cricketBowling) return sport.twoMarkPresets;
    return <DistancePreset>[
      sport.presetById(DistancePreset.creasesId),
      for (final DistancePreset p in sport.twoMarkPresets)
        if (p.id != DistancePreset.creasesId) p,
    ];
  }

  List<DistancePreset> get manualPresets => manualPresetsFor(_sport);
  DistancePreset get manualPreset => _sport.presetById(_manualPresetId);
  double get manualDistanceM => manualPreset.isCustom ? _manualCustomM : manualPreset.meters;
  int? get releaseFrame => _releaseFrame;
  int? get arrivalFrame => _arrivalFrame;

  /// Frames between the release and arrival marks (may be <= 0 when reversed).
  int? get manualFrameSpan {
    final int? a = _releaseFrame;
    final int? b = _arrivalFrame;
    return a == null || b == null ? null : b - a;
  }

  ManualIssue? get manualIssue {
    if (!fpsConfirmed) return ManualIssue.fpsNotConfirmed;
    if (!isValidDistance(manualDistanceM)) return ManualIssue.distanceInvalid;
    if (_releaseFrame == null) return ManualIssue.releaseMissing;
    if (_arrivalFrame == null) return ManualIssue.arrivalMissing;
    final int span = manualFrameSpan!;
    if (span <= 0) return ManualIssue.arrivalBeforeRelease;
    if (span < ManualSpeedResult.minFrames) return ManualIssue.tooFewFrames;
    return null;
  }

  ManualSpeedResult? get manualResult {
    if (manualIssue != null) return null;
    return ManualSpeedResult.compute(
      distanceM: manualDistanceM,
      frames: manualFrameSpan!,
      captureFps: captureFps!,
      fpsFromMetadata: fpsFromMetadata,
    );
  }

  /// The manual result as a measurement. Stable (same id) while its inputs
  /// do not change, so "saved" state survives rebuilds.
  Measurement? get manualMeasurement {
    final ManualSpeedResult? r = manualResult;
    if (r == null) return null;
    final String signature = '${_sport.key}|${r.distanceM}|${r.frames}|${r.captureFps}|${r.confidence}';
    if (signature != _manualSignature || _manualMeasurement == null) {
      _manualSignature = signature;
      _manualMeasurement = r.toMeasurement(sport: _sport, playerName: _settings.currentPlayer);
    }
    return _manualMeasurement;
  }

  // ------------------------------------------------------------------ result
  final Set<String> _savedIds = <String>{};

  /// The result of the current mode, or null.
  Measurement? get result => _mode == VideoAnalysisMode.auto ? _autoMeasurement : manualMeasurement;

  bool get isResultSaved {
    final Measurement? m = result;
    return m != null && _savedIds.contains(m.id);
  }

  /// A result exists in either mode that was not saved.
  bool get hasUnsavedResult {
    final Measurement? auto = _autoMeasurement;
    final Measurement? manual = manualMeasurement;
    return (auto != null && !_savedIds.contains(auto.id)) || (manual != null && !_savedIds.contains(manual.id));
  }

  static bool isValidDistance(double m) => m.isFinite && m >= minDistanceM && m <= maxDistanceM;

  static bool isValidCaptureFps(double fps) => fps.isFinite && fps >= minCaptureFps && fps <= maxCaptureFps;

  // ============================================================== actions

  /// Opens the system picker and then the chosen clip. Ignored while busy.
  Future<void> pickVideo() async {
    if (_disposed || _picking || _loadState == VideoLoadState.opening || isAnalyzing) return;
    _picking = true;
    _pickErrorCode = null;
    _notify();
    VideoPickResult picked;
    try {
      picked = await (_pick ?? VideoPicker().pick)();
    } catch (e) {
      debugPrint('VideoAnalysisController: picker failed: $e');
      picked = const VideoPickResult.failed(VideoErrorCodes.unknown);
    }
    if (_disposed) return;
    _picking = false;
    final String? path = picked.path;
    if (path != null) {
      await openVideo(path);
      return;
    }
    if (picked.error != null && picked.error != VideoErrorCodes.pickerAlreadyActive) _pickErrorCode = picked.error;
    _notify();
  }

  /// Opens [path] (closing any open clip first) and shows its first frame.
  Future<void> openVideo(String path) async {
    if (_disposed) return;
    final int generation = ++_openGeneration;
    final bool wasAnalyzing = isAnalyzing;
    final bool hadClip = _info != null;
    // Reset first: in-flight frame / analysis results of the old clip are then ignored.
    _resetForNewClip();
    _loadState = VideoLoadState.opening;
    _notify();
    if (wasAnalyzing) await _channel.videoCancel();
    if (hadClip) await _channel.videoClose();
    if (_disposed || generation != _openGeneration) return;
    try {
      final VideoInfo info = await _channel.videoOpen(path);
      if (_disposed) {
        unawaited(_channel.videoClose());
        return;
      }
      if (generation != _openGeneration) return;
      if (!info.supported || info.frameCount < 2) {
        unawaited(_channel.videoClose());
        _info = info;
        _loadState = info.supported ? VideoLoadState.failed : VideoLoadState.unsupported;
        _openErrorCode = info.supported ? VideoErrorCodes.tooShort : null;
        _notify();
        return;
      }
      _info = info;
      _path = path;
      _selectedFps = info.captureFps;
      _rangeStart = 0;
      _rangeEnd = info.frameCount - 1;
      _loadState = VideoLoadState.ready;
      _notify();
      _scheduleFetch();
    } on SpeedChannelException catch (e) {
      _openFailed(generation, e.code);
    } catch (e) {
      debugPrint('VideoAnalysisController: videoOpen failed: $e');
      _openFailed(generation, VideoErrorCodes.unknown);
    }
  }

  void _openFailed(int generation, String code) {
    if (_disposed || generation != _openGeneration) return;
    _loadState = VideoLoadState.failed;
    _openErrorCode = code;
    _notify();
  }

  /// Closes the clip and returns to the empty state.
  Future<void> closeVideo() async {
    if (_disposed) return;
    _openGeneration++;
    final bool wasAnalyzing = isAnalyzing;
    final bool wasOpen = _info != null;
    _resetForNewClip();
    _notify();
    if (wasAnalyzing) await _channel.videoCancel();
    if (wasOpen) await _channel.videoClose();
  }

  void _resetForNewClip() {
    _stopPlayback();
    _info = null;
    _path = null;
    _loadState = VideoLoadState.empty;
    _openErrorCode = null;
    _selectedFps = null;
    _fpsConfirmed = false;
    _cacheGeneration++;
    _cache.clear();
    _failedFrames.clear();
    _inFlight = null;
    _frameIndex = 0;
    _shownIndex = null;
    _frameBytes = null;
    _frameErrorCode = null;
    _marks = const <Offset>[];
    _calibrationFrame = null;
    _rangeStart = 0;
    _rangeEnd = 0;
    _analysisGeneration++;
    _autoState = AutoAnalysisState.idle;
    _progress = 0;
    _autoResult = null;
    _autoMeasurement = null;
    _autoErrorCode = null;
    _lastAnalysisCancelled = false;
    _releaseFrame = null;
    _arrivalFrame = null;
    _manualSignature = null;
    _manualMeasurement = null;
  }

  // ------------------------------------------------------------ capture fps

  /// Chooses a capture rate (must then be confirmed). Out-of-range values are ignored.
  void selectFps(double fps) {
    if (!isValidCaptureFps(fps) || isAnalyzing) return;
    _selectedFps = fps;
    _fpsConfirmed = false;
    _notify();
  }

  /// Confirms [selectedFps]. A different rate than the last analysis invalidates it.
  void confirmFps() {
    final double? fps = _selectedFps;
    if (fps == null || !isReady) return;
    final double? usedByAnalysis = _autoMeasurement?.fps;
    if (usedByAnalysis != null && (usedByAnalysis - fps).abs() > 0.01) _clearAutoResult();
    _fpsConfirmed = true;
    _notify();
  }

  /// Re-opens the frame-rate choice.
  void editFps() {
    if (!_fpsConfirmed || isAnalyzing) return;
    _fpsConfirmed = false;
    _notify();
  }

  // ----------------------------------------------------------------- frames

  /// Width (px) of requested frames, clamped to [minFrameWidth]..[maxFrameWidth]
  /// and rounded to 64 px. A change drops the cache.
  void setFrameMaxWidth(int px) {
    final int width = _normalizeWidth(px);
    if (width == _frameMaxWidth) return;
    _frameMaxWidth = width;
    _cacheGeneration++;
    _cache.clear();
    _failedFrames.clear();
    _inFlight = null;
    _shownIndex = null;
    _scheduleFetch();
  }

  static int _normalizeWidth(int px) => ((px.clamp(minFrameWidth, maxFrameWidth) / 64).round() * 64);

  /// Shows frame [index] (clamped). Cached frames appear at once; otherwise
  /// the previous frame stays visible until the new one arrives.
  void seek(int index) {
    if (!isReady) return;
    final int i = index.clamp(0, lastFrameIndex);
    if (i == _frameIndex && _shownIndex == i) return;
    _frameIndex = i;
    _frameErrorCode = null;
    _failedFrames.remove(i);
    final Uint8List? cached = _cache.get(i);
    if (cached != null) {
      _frameBytes = cached;
      _shownIndex = i;
    }
    _notify();
    _scheduleFetch();
  }

  void step(int delta) => seek(_frameIndex + delta);

  /// Retries the current frame after an error.
  void retryFrame() {
    if (!isReady) return;
    _failedFrames.remove(_frameIndex);
    _frameErrorCode = null;
    _notify();
    _scheduleFetch();
  }

  Duration realTimeAt(int index) => Duration(microseconds: (index / timelineFps * 1e6).round());

  /// Real seconds between two frames at the timeline rate.
  double realSecondsBetween(int from, int to) => (to - from) / timelineFps;

  int? _nextFetchIndex() {
    if (!isReady) return null;
    final List<int> offsets = isPlaying ? const <int>[0, 1, 2, 3, 4] : const <int>[0, 1, -1, 2, 3, -2];
    for (final int d in offsets) {
      final int i = _frameIndex + d;
      if (i < 0 || i > lastFrameIndex || _cache.contains(i) || _failedFrames.contains(i)) continue;
      return i;
    }
    return null;
  }

  // One request at a time: the current frame first, then neighbours. Fast
  // scrubbing therefore coalesces to the latest position.
  void _scheduleFetch() {
    if (_disposed || _inFlight != null) return;
    final int? index = _nextFetchIndex();
    if (index == null) return;
    _inFlight = index;
    unawaited(_fetchFrame(index, _cacheGeneration));
  }

  Future<void> _fetchFrame(int index, int generation) async {
    String? error;
    Uint8List? bytes;
    try {
      bytes = await _channel.videoFrame(index, maxWidth: _frameMaxWidth);
      if (bytes.isEmpty) error = 'invalidResponse';
    } on SpeedChannelException catch (e) {
      error = e.code;
    } catch (e) {
      debugPrint('VideoAnalysisController: videoFrame($index) failed: $e');
      error = VideoErrorCodes.unknown;
    }
    if (_disposed || generation != _cacheGeneration) return;
    _inFlight = null;
    if (error == null && bytes != null) {
      _cache.put(index, bytes);
      if (index == _frameIndex) {
        _frameBytes = bytes;
        _shownIndex = index;
        _frameErrorCode = null;
        _notify();
      }
    } else {
      _failedFrames.add(index);
      if (index == _frameIndex) {
        _frameErrorCode = error;
        _notify();
      }
    }
    _scheduleFetch();
  }

  // --------------------------------------------------------------- playback

  /// Plays forward at [playbackRate] of real time, waiting for each frame.
  void play() {
    if (!isReady || isPlaying) return;
    if (_frameIndex >= lastFrameIndex) seek(0);
    _startPlayTimer();
    _notify();
    _scheduleFetch();
  }

  void pause() {
    if (!isPlaying) return;
    _stopPlayback();
    _notify();
  }

  void togglePlay() => isPlaying ? pause() : play();

  void setPlaybackRate(double rate) {
    if (!rate.isFinite || rate <= 0 || rate == _playbackRate) return;
    _playbackRate = rate;
    if (isPlaying) _startPlayTimer();
    _notify();
  }

  /// 1/4 -> 1/8 -> 1/16 -> 1/4.
  void cyclePlaybackRate() {
    final int i = playbackRates.indexOf(_playbackRate);
    setPlaybackRate(playbackRates[(i + 1) % playbackRates.length]);
  }

  void _startPlayTimer() {
    _playTimer?.cancel();
    _playTimer = Timer.periodic(playbackInterval, (_) => _playTick());
  }

  void _stopPlayback() {
    _playTimer?.cancel();
    _playTimer = null;
  }

  void _playTick() {
    if (!isReady) {
      pause();
      return;
    }
    final int next = _frameIndex + 1;
    if (next > lastFrameIndex) {
      pause();
      return;
    }
    // Frame-accurate preview: hold until the next frame is decoded.
    if (!_cache.contains(next)) {
      _scheduleFetch();
      return;
    }
    seek(next);
    if (next >= lastFrameIndex) pause();
  }

  // ------------------------------------------------------------ sport & mode

  void setSport(Sport sport) {
    if (sport == _sport || isAnalyzing) return;
    _sport = sport;
    _resetPresets();
    _clearAutoResult();
    _notify();
  }

  void _resetPresets() {
    _autoPresetId = _sport.defaultPreset.id;
    _autoCustomM = _sport.presetById(DistancePreset.customId).meters;
    final DistancePreset manual = manualPresetsFor(_sport).first;
    _manualPresetId = manual.id;
    _manualCustomM = _sport.presetById(DistancePreset.customId).meters;
  }

  void setMode(VideoAnalysisMode mode) {
    if (mode == _mode || isAnalyzing) return;
    _mode = mode;
    _notify();
  }

  // ------------------------------------------------------------- auto mode

  void setAutoPreset(String presetId) {
    final DistancePreset preset = _sport.presetById(presetId);
    if (preset.id == _autoPresetId || isAnalyzing) return;
    _autoPresetId = preset.id;
    _clearAutoResult();
    _notify();
  }

  /// Distance for the custom auto preset (selects it). Invalid values are ignored.
  void setAutoCustomDistance(double meters) {
    if (!isValidDistance(meters) || isAnalyzing) return;
    _autoCustomM = meters;
    _autoPresetId = DistancePreset.customId;
    _clearAutoResult();
    _notify();
  }

  /// A tap on the frame (view-normalized): places the next ground mark, or
  /// moves the nearest one when both are set. Ignored outside auto mode and
  /// while [marksLocked].
  void tapFrame(Offset point) {
    if (!isReady || _mode != VideoAnalysisMode.auto || marksLocked) return;
    final Offset p = Offset(point.dx.clamp(0.0, 1.0), point.dy.clamp(0.0, 1.0));
    if (_marks.length < 2) {
      _marks = List<Offset>.unmodifiable(<Offset>[..._marks, p]);
      _calibrationFrame ??= _frameIndex;
    } else {
      final int nearest = (_marks[0] - p).distanceSquared <= (_marks[1] - p).distanceSquared ? 0 : 1;
      _marks = List<Offset>.unmodifiable(<Offset>[for (int i = 0; i < 2; i++) i == nearest ? p : _marks[i]]);
    }
    _calibrationChanged();
  }

  void undoMark() {
    if (_marks.isEmpty || marksLocked) return;
    _marks = List<Offset>.unmodifiable(_marks.sublist(0, _marks.length - 1));
    if (_marks.isEmpty) _calibrationFrame = null;
    _calibrationChanged();
  }

  void clearMarks() {
    if (_marks.isEmpty || marksLocked) return;
    _marks = const <Offset>[];
    _calibrationFrame = null;
    _calibrationChanged();
  }

  /// Drops the shown auto result so the marks can be changed.
  void editMarks() {
    if (isAnalyzing || _autoState != AutoAnalysisState.done) return;
    _clearAutoResult();
    _notify();
  }

  void _calibrationChanged() {
    _clearAutoResult();
    _notify();
  }

  /// First frame to analyse (keeps at least [minRangeFrames] to the end).
  void setRangeStart(int index) {
    if (!isReady || isAnalyzing) return;
    final int last = lastFrameIndex;
    int start = index.clamp(0, last);
    int end = _rangeEnd;
    if (end - start < minRangeFrames) end = math.min(last, start + minRangeFrames);
    if (end - start < minRangeFrames) start = math.max(0, end - minRangeFrames);
    _setRange(start, end);
  }

  /// Last frame to analyse (keeps at least [minRangeFrames] from the start).
  void setRangeEnd(int index) {
    if (!isReady || isAnalyzing) return;
    final int last = lastFrameIndex;
    int end = index.clamp(0, last);
    int start = _rangeStart;
    if (end - start < minRangeFrames) start = math.max(0, end - minRangeFrames);
    if (end - start < minRangeFrames) end = math.min(last, start + minRangeFrames);
    _setRange(start, end);
  }

  void resetRange() {
    if (!isReady || isAnalyzing) return;
    _setRange(0, lastFrameIndex);
  }

  void _setRange(int start, int end) {
    if (start == _rangeStart && end == _rangeEnd) return;
    _rangeStart = start;
    _rangeEnd = end;
    _clearAutoResult();
    _notify();
  }

  void _clearAutoResult() {
    if (isAnalyzing) return;
    _autoState = AutoAnalysisState.idle;
    _progress = 0;
    _autoResult = null;
    _autoMeasurement = null;
    _autoErrorCode = null;
    _lastAnalysisCancelled = false;
  }

  /// Runs the native analysis over the range. Progress arrives as
  /// [VideoProgressEvent]s; the result (or error) is kept in this controller.
  Future<void> analyze() async {
    if (!canAnalyze) return;
    _stopPlayback();
    final int generation = ++_analysisGeneration;
    _autoState = AutoAnalysisState.running;
    _progress = 0;
    _autoResult = null;
    _autoMeasurement = null;
    _autoErrorCode = null;
    _lastAnalysisCancelled = false;
    _notify();
    final Sport sport = _sport;
    VideoAnalysisResult result;
    try {
      result = await _channel.videoAnalyze(
        points: calibrationPoints,
        sport: sport,
        sensitivity: _settings.settings.sensitivity,
        ballDiameterM: _settings.settings.ballDiameterFor(sport),
        captureFps: captureFps!,
        startIndex: _rangeStart,
        endIndex: _rangeEnd,
      );
    } catch (e) {
      debugPrint('VideoAnalysisController: videoAnalyze failed: $e');
      result = VideoAnalysisResult.failure(VideoErrorCodes.unknown);
    }
    if (_disposed || generation != _analysisGeneration) return;
    if (result.cancelled) {
      _autoState = AutoAnalysisState.idle;
      _progress = 0;
      _lastAnalysisCancelled = true;
      _notify();
      return;
    }
    final Measurement? m = result.ok ? result.toMeasurement(sport: sport, playerName: _settings.currentPlayer) : null;
    if (m == null) {
      _autoState = AutoAnalysisState.failed;
      _autoErrorCode = result.ok ? VideoErrorCodes.invalidResponse : (result.error ?? VideoErrorCodes.unknown);
      _progress = 0;
      _notify();
      return;
    }
    _autoState = AutoAnalysisState.done;
    _progress = 1;
    _autoResult = result;
    _autoMeasurement = m;
    _notify();
    final int? first = result.firstFrame;
    if (first != null) seek(first);
  }

  /// Asks native to stop; the pending [analyze] then ends as cancelled.
  Future<void> cancelAnalysis() async {
    if (_autoState != AutoAnalysisState.running) return;
    _autoState = AutoAnalysisState.cancelling;
    _notify();
    await _channel.videoCancel();
  }

  void _onEvent(SpeedEvent event) {
    if (event is! VideoProgressEvent || _autoState != AutoAnalysisState.running) return;
    final double p = event.progress.clamp(0.0, 1.0);
    if (p <= _progress) return;
    _progress = p;
    _notify();
  }

  // ------------------------------------------------------------ manual mode

  void setManualPreset(String presetId) {
    final DistancePreset preset = _sport.presetById(presetId);
    if (preset.id == _manualPresetId) return;
    _manualPresetId = preset.id;
    _notify();
  }

  /// Distance for the custom manual preset (selects it). Invalid values are ignored.
  void setManualCustomDistance(double meters) {
    if (!isValidDistance(meters)) return;
    _manualCustomM = meters;
    _manualPresetId = DistancePreset.customId;
    _notify();
  }

  /// Marks [index] (default: the current frame) as the release / first event.
  void markRelease([int? index]) {
    if (!isReady) return;
    _releaseFrame = (index ?? _frameIndex).clamp(0, lastFrameIndex);
    _notify();
  }

  /// Marks [index] (default: the current frame) as the arrival / second event.
  void markArrival([int? index]) {
    if (!isReady) return;
    _arrivalFrame = (index ?? _frameIndex).clamp(0, lastFrameIndex);
    _notify();
  }

  void clearManualMarks() {
    if (_releaseFrame == null && _arrivalFrame == null) return;
    _releaseFrame = null;
    _arrivalFrame = null;
    _notify();
  }

  // ----------------------------------------------------------------- saving

  /// Adds the current result to history with the current player. Returns
  /// null when there is nothing (new) to save.
  Future<VideoSaveOutcome?> saveResult() async {
    final Measurement? m = result;
    if (_disposed || m == null || _savedIds.contains(m.id)) return null;
    _savedIds.add(m.id);
    final Measurement toSave = m.withPlayer(_settings.currentPlayer);
    final bool hadEarlier = _history.personalBest(toSave.sport,
            player: toSave.playerName, headline: _settings.headlineSpeed) !=
        null;
    _notify();
    await _history.add(toSave);
    unawaited(_settings.setLastSport(toSave.sport));
    final bool best = hadEarlier && _history.isPersonalBest(toSave, headline: _settings.headlineSpeed);
    return VideoSaveOutcome(measurement: toSave, personalBest: best);
  }

  // -------------------------------------------------------------- lifecycle

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Cancels a running analysis, closes the native video and stops timers.
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _stopPlayback();
    unawaited(_events?.cancel());
    _events = null;
    if (isAnalyzing) unawaited(_channel.videoCancel());
    unawaited(_channel.videoClose());
    _cache.clear();
    super.dispose();
  }
}
