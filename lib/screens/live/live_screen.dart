import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/calibration.dart';
import '../../models/camera_info.dart';
import '../../models/measurement.dart';
import '../../models/speed_event.dart';
import '../../models/sport.dart';
import '../../services/announcer.dart';
import '../../services/fake_speed_channel.dart';
import '../../services/settings_store.dart';
import '../../services/speed_channel.dart';
import '../../state/history_controller.dart';
import '../../state/live_session_controller.dart';
import '../../state/settings_controller.dart';
import '../../widgets/camera_preview_view.dart';
import '../../widgets/track_overlay.dart';
import 'calibration_controls.dart';
import 'calibration_layer.dart';
import 'live_hud.dart';
import 'live_sheets.dart';
import 'live_states.dart';
import 'live_strings.dart';

/// Live camera measurement for [sport]: an immersive landscape camera view
/// with calibration, real-time tracking and the result moment.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key, required this.sport});

  final Sport sport;

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  static const List<DeviceOrientation> _landscape = <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  /// The preview waits for landscape so the camera binds with the final view
  /// size; after this it starts in whatever shape the window has.
  static const Duration _orientationFallback = Duration(milliseconds: 1200);
  static const Duration _summaryHold = Duration(seconds: 8);

  late final LiveSessionController _controller;
  late final bool _demo;
  final GlobalKey _previewKey = GlobalKey(debugLabel: 'livePreview');
  final GlobalKey _bannerKey = GlobalKey(debugLabel: 'calibrationBanner');
  final GlobalKey _railKey = GlobalKey(debugLabel: 'zoomRail');
  final GlobalKey _barKey = GlobalKey(debugLabel: 'calibrationBar');

  bool _previewAllowed = false;
  Timer? _orientationTimer;
  Size? _reportedBox;
  int _seenCalibrationSerial = 0;
  int _seenResultSerial = 0;
  bool _summaryVisible = false;
  Timer? _summaryTimer;
  bool _panelCollapsed = false;
  bool _dragging = false;
  bool _navigating = false;

  /// Part of the preview not covered by calibration controls (preview coordinates).
  Rect? _handleBounds;
  bool _boundsScheduled = false;

  @override
  void initState() {
    super.initState();
    final SpeedChannel channel = context.read<SpeedChannel>();
    _demo = channel is FakeSpeedChannel;
    _controller = LiveSessionController(
      sport: widget.sport,
      channel: channel,
      settings: context.read<SettingsController>(),
      history: context.read<HistoryController>(),
      announcer: context.read<Announcer>(),
    )..addListener(_onControllerChanged);
    unawaited(SystemChrome.setPreferredOrientations(_landscape));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    _orientationTimer = Timer(_orientationFallback, () {
      if (mounted && !_previewAllowed) setState(() => _previewAllowed = true);
    });
    unawaited(_controller.start());
  }

  @override
  void dispose() {
    _orientationTimer?.cancel();
    _summaryTimer?.cancel();
    _controller
      ..removeListener(_onControllerChanged)
      ..dispose();
    unawaited(SystemChrome.setPreferredOrientations(const <DeviceOrientation>[DeviceOrientation.portraitUp]));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final int serial = _controller.calibrationSerial;
    final int results = _controller.resultSerial;
    if (serial != _seenCalibrationSerial) {
      _seenCalibrationSerial = serial;
      _summaryTimer?.cancel();
      _summaryTimer = Timer(_summaryHold, _hideSummary);
      setState(() => _summaryVisible = true);
    } else if (_summaryVisible && (!_controller.phase.isMeasuring || results != _seenResultSerial)) {
      // The first result takes the stage.
      _hideSummary();
    }
    _seenResultSerial = results;
  }

  void _hideSummary() {
    _summaryTimer?.cancel();
    if (mounted && _summaryVisible) setState(() => _summaryVisible = false);
  }

  // ----------------------------------------------------------------- actions

  void _back() => unawaited(Navigator.of(context).maybePop());

  Future<void> _pickCurrentPlayer() async {
    final SettingsController settings = context.read<SettingsController>();
    final PlayerPick? pick = await showLivePlayerPicker(
      context,
      selected: settings.currentPlayer,
      title: L10n.of(context).liveChoosePlayer,
    );
    if (pick == null || !mounted) return;
    await settings.setCurrentPlayer(pick.name);
  }

  Future<void> _tagPlayer(Measurement m) async {
    final L10n l10n = L10n.of(context);
    final PlayerPick? pick = await showLivePlayerPicker(context, selected: m.playerName, title: l10n.liveTagPlayer);
    if (pick == null || !mounted) return;
    await _controller.tagPlayer(m.id, pick.name);
    if (!mounted) return;
    final String? name = pick.name;
    _showSnack(name == null ? l10n.liveTagCleared : l10n.liveTaggedAs(name));
  }

  Future<void> _discard(Measurement m) async {
    final L10n l10n = L10n.of(context);
    final Measurement? removed = await _controller.discard(m.id);
    if (removed == null || !mounted) return;
    _showSnack(
      l10n.liveDiscarded,
      action: SnackBarAction(label: l10n.undo, onPressed: () => unawaited(_controller.undoDiscard())),
    );
  }

  void _showSnack(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _editDistance() async {
    final double? meters = await showCalibrationDistanceDialog(context, initialMeters: _controller.customMeters);
    if (meters != null && mounted) _controller.setCustomMeters(meters);
  }

  Future<void> _openGuide() async {
    if (_navigating) return;
    _navigating = true;
    // The camera does not need to run behind the guide.
    _controller.suspendForNavigation();
    try {
      await AppRoutes.openSetupGuide(context, sport: widget.sport);
    } finally {
      _navigating = false;
      if (mounted) _controller.resumeAfterNavigation();
    }
  }

  Future<void> _openOptions() => showLiveCameraOptions(context, controller: _controller);

  Future<void> _openSession(SpeedUnit unit, HeadlineSpeed headline) => showLiveSessionSheet(
        context,
        controller: _controller,
        unit: unit,
        headline: headline,
        onTag: (Measurement m) => unawaited(_tagPlayer(m)),
        onDiscard: (Measurement m) => unawaited(_discard(m)),
      );

  void _addPoint(Offset p, bool haptics) {
    if (_controller.addPoint(p) && haptics) unawaited(HapticFeedback.selectionClick());
  }

  // ------------------------------------------------------------------ layout

  /// The preview fills the screen unless the camera reports a different
  /// shape, in which case it is letterboxed to that shape so overlays and
  /// taps share the camera's coordinates.
  static Size _previewBox(Size screen, double? viewAspect) {
    if (screen.isEmpty) return screen;
    final double screenAspect = screen.width / screen.height;
    final double? aspect = viewAspect;
    if (aspect == null || !aspect.isFinite || aspect <= 0 || (aspect / screenAspect - 1).abs() <= 0.02) {
      return screen;
    }
    return aspect > screenAspect
        ? Size(screen.width, screen.width / aspect)
        : Size(screen.height * aspect, screen.height);
  }

  void _reportBox(Size box) {
    if (_reportedBox == box) return;
    _reportedBox = box;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.previewLayoutChanged(box);
    });
  }

  /// Measures (after layout) where the calibration controls leave the preview
  /// free, so drag handles are never placed under them.
  void _scheduleHandleBounds() {
    if (_boundsScheduled) return;
    _boundsScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _boundsScheduled = false;
      if (!mounted || _controller.phase != LivePhase.calibrating) return;
      final Rect? bounds = _measureHandleBounds();
      if (bounds != null && bounds != _handleBounds) setState(() => _handleBounds = bounds);
    });
  }

  Rect? _measureHandleBounds() {
    final RenderObject? preview = _previewKey.currentContext?.findRenderObject();
    if (preview is! RenderBox || !preview.hasSize) return null;
    final Offset origin = preview.localToGlobal(Offset.zero);
    Rect? globalRect(GlobalKey key) {
      final RenderObject? o = key.currentContext?.findRenderObject();
      return o is RenderBox && o.hasSize ? o.localToGlobal(Offset.zero) & o.size : null;
    }

    final Rect box = origin & preview.size;
    double left = box.left;
    double top = box.top;
    double bottom = box.bottom;
    final Rect? banner = globalRect(_bannerKey);
    final Rect? rail = globalRect(_railKey);
    final Rect? bar = globalRect(_barKey);
    if (banner != null) top = math.max(top, banner.bottom + 4);
    if (rail != null) left = math.max(left, rail.right + 4);
    if (bar != null) bottom = math.min(bottom, bar.top - 4);
    if (box.right <= left || bottom <= top) return null;
    final Rect r = Rect.fromLTRB(left, top, box.right, bottom).shift(-origin);
    // Whole pixels so tiny layout jitter cannot cause rebuild loops.
    return Rect.fromLTRB(r.left.roundToDouble(), r.top.roundToDouble(), r.right.roundToDouble(), r.bottom.roundToDouble());
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = context.watch<SettingsController>().settings;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appSystemUiStyle,
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, Widget? _) => LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) =>
                _buildStage(context, constraints.biggest, settings),
          ),
        ),
      ),
    );
  }

  Widget _buildStage(BuildContext context, Size size, AppSettings s) {
    final L10n l10n = L10n.of(context);
    final LiveSessionController c = _controller;
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final bool landscape = size.width >= size.height;
    if (landscape) _previewAllowed = true;
    final bool showPreview = _previewAllowed && c.permissionGranted;
    final Size box = _previewBox(size, c.viewAspect);
    if (showPreview) _reportBox(box);

    final LivePhase phase = c.phase;
    final bool calibrating = phase == LivePhase.calibrating;
    final bool measuring = phase.isMeasuring;
    final bool cameraUi = calibrating || measuring;
    final _Frame frame = _Frame(size: size, safe: safe, landscape: landscape);

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: showPreview
              ? Center(child: SizedBox.fromSize(size: box, child: _previewStack(context, s)))
              : const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.4),
                      radius: 1.2,
                      colors: <Color>[AppColors.surfaceHigh, AppColors.bg],
                    ),
                  ),
                ),
        ),
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 120,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Color(0x99000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: frame.top,
          left: frame.left,
          right: frame.right,
          child: _fadeWhileDragging(
            LiveTopBar(
              sport: widget.sport,
              playerName: s.currentPlayer,
              demo: _demo,
              stats: cameraUi ? c.stats : null,
              lighting: s.lighting,
              onBack: _back,
              onPlayer: phase == LivePhase.permission || phase == LivePhase.cameraError
                  ? null
                  : () => unawaited(_pickCurrentPlayer()),
              onOptions: cameraUi ? () => unawaited(_openOptions()) : null,
              torchOn: c.torchOn,
              onTorch: cameraUi && c.torchAvailable ? () => unawaited(c.toggleTorch()) : null,
            ),
          ),
        ),
        if (calibrating) ..._calibrationHud(l10n, frame, s),
        if (measuring) ..._measuringHud(context, l10n, frame, s),
        if (phase == LivePhase.initializing) const Positioned.fill(child: IgnorePointer(child: LiveStartingIndicator())),
        if (phase == LivePhase.permission)
          Positioned(top: frame.hudTop, left: 0, right: 0, bottom: 0, child: LivePermissionCard(controller: c)),
        if (phase == LivePhase.cameraError)
          Positioned(top: frame.hudTop, left: 0, right: 0, bottom: 0, child: LiveCameraErrorCard(controller: c)),
      ],
    );
  }

  Widget _fadeWhileDragging(Widget child) {
    return IgnorePointer(
      ignoring: _dragging,
      child: AnimatedOpacity(duration: AppMotion.fast, opacity: _dragging ? 0.12 : 1, child: child),
    );
  }

  Widget _previewStack(BuildContext context, AppSettings s) {
    final L10n l10n = L10n.of(context);
    final LiveSessionController c = _controller;
    final LivePhase phase = c.phase;
    final Measurement? result = c.lastResult;
    final bool resultTrack = phase == LivePhase.result && result != null && c.liveTrack.isEmpty;
    final List<Offset> trail = c.liveTrack.isNotEmpty
        ? c.liveTrack
        : (resultTrack ? result.track : const <Offset>[]);
    final CalibrationResult? calibration = c.calibration;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        CameraPreviewView(key: _previewKey, demo: _demo, onCreated: c.onPreviewCreated),
        if (s.showTrackOverlay && phase.isMeasuring && calibration != null)
          AnimatedOpacity(
            duration: AppMotion.slow,
            opacity: phase == LivePhase.ready ? 0.6 : 0.3,
            child: TrackOverlay(roi: calibration.roi, marks: c.activeCalibrationPoints, showMarkLabels: false),
          ),
        if (s.showTrackOverlay && phase.isMeasuring)
          _TrailLayer(
            points: trail,
            confirmed: c.liveTrack.isNotEmpty ? c.liveTrackConfirmed : true,
            bounceIndex: resultTrack ? result.bounceIndex : null,
          ),
        if (phase == LivePhase.calibrating)
          CalibrationLayer(
            points: c.points,
            markerSemantics: <String>[
              for (int i = 0; i < c.points.length; i++)
                l10n.liveMarkerSemantics(i, formatMarkDistance(c.metersForMarker(i), l10n)),
            ],
            distanceLabel: formatMarkDistance(c.calibrationDistanceM, l10n),
            tapSemantics: l10n.liveTapAreaSemantics,
            maxPoints: c.markerCount,
            enabled: !c.isSubmittingCalibration,
            onAdd: (Offset p) => _addPoint(p, s.hapticsEnabled),
            onMove: c.movePoint,
            handleBounds: _handleBounds,
            onDragChanged: (bool dragging) {
              if (mounted && dragging != _dragging) setState(() => _dragging = dragging);
            },
          ),
      ],
    );
  }

  List<Widget> _calibrationHud(L10n l10n, _Frame f, AppSettings s) {
    final LiveSessionController c = _controller;
    const double railWidth = 56;
    const double barHeight = 64;
    final double contentLeft = f.left + railWidth + 8;
    final String? error = c.calibrationError;
    final CameraStats? stats = c.stats;
    _scheduleHandleBounds();
    return <Widget>[
      Positioned(
        top: f.hudTop,
        left: contentLeft,
        right: f.right,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: _fadeWhileDragging(
              CalibrationStepBanner(
                key: _bannerKey,
                step: c.points.length,
                total: c.markerCount,
                hint: calibrationHint(l10n, c.preset, c.points.length, c.markerCount),
                secondary: _calibrationSecondary(l10n),
                errorTitle: error == null ? null : l10n.liveCalibrationErrorTitle(error),
                errorDetail: error == null ? null : CalibrationErrors.message(error, l10n),
                onTips: () => unawaited(_openGuide()),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: f.left,
        top: f.hudTop,
        bottom: f.bottom + barHeight + 8,
        child: _fadeWhileDragging(
          ZoomRail(
            key: _railKey,
            zoomLinear: c.zoomLinear,
            zoomRatio: c.zoomRatio,
            onZoom: (double v) => unawaited(c.setZoom(v)),
            rollDeg: stats?.rollDeg,
            pitchDeg: stats?.pitchDeg,
            enabled: !c.isSubmittingCalibration,
          ),
        ),
      ),
      Positioned(
        left: f.left,
        right: f.right,
        bottom: f.bottom,
        child: _fadeWhileDragging(
          CalibrationBar(key: _barKey, controller: c, onEditDistance: () => unawaited(_editDistance())),
        ),
      ),
    ];
  }

  String? _calibrationSecondary(L10n l10n) {
    final LiveNotice? notice = _controller.notice;
    if (notice != null) {
      switch (notice.kind) {
        case LiveNoticeKind.zoomChanged:
          return l10n.liveZoomCleared;
        case LiveNoticeKind.layoutChanged:
          return l10n.liveLayoutCleared;
        case LiveNoticeKind.calibrationLost:
          return l10n.liveCalibrationLost;
        case LiveNoticeKind.rejected:
        case LiveNoticeKind.unreadable:
        case LiveNoticeKind.calibrationRestored:
          break;
      }
    }
    return _controller.points.isEmpty ? l10n.liveFrameTip : null;
  }

  List<Widget> _measuringHud(BuildContext context, L10n l10n, _Frame f, AppSettings s) {
    final LiveSessionController c = _controller;
    final LivePhase phase = c.phase;
    final Measurement? result = c.lastResult;
    final Rect panel = f.panelRect;
    final bool collapsed = _panelCollapsed;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    // Area left of (landscape) or above (portrait) the panel.
    final double areaRight = collapsed || !f.landscape ? f.right : f.size.width - panel.left + 12;
    final double areaBottom = f.landscape || collapsed ? f.bottom : f.size.height - panel.top + 12;
    final (IconData icon, String text, HudTone tone) = _status(l10n, s);
    final BallSizeVerdict? verdict = c.ballSizeVerdict;
    final CalibrationResult? calibration = c.calibration;

    return <Widget>[
      if (collapsed)
        Positioned(
          top: f.hudTop,
          right: f.right,
          child: CollapsedSpeedChip(
            valueKmh: result?.headlineKmh(s.headlineSpeed),
            unit: s.unit,
            onExpand: () => setState(() => _panelCollapsed = false),
          ),
        )
      else
        Positioned.fromRect(
          rect: panel,
          child: LiveGaugePanel(
            sport: widget.sport,
            unit: s.unit,
            headline: s.headlineSpeed,
            result: result,
            armed: phase != LivePhase.tracking,
            tracking: phase == LivePhase.tracking,
            personalBest: phase == LivePhase.result && c.lastResultIsPersonalBest,
            stats: c.sessionStats,
            recent: c.recentResults,
            onCollapse: () => setState(() => _panelCollapsed = true),
            onOpenSession: c.session.isEmpty ? null : () => unawaited(_openSession(s.unit, s.headlineSpeed)),
          ),
        ),
      if (phase == LivePhase.result && result != null && !reduceMotion)
        Positioned(
          left: f.left,
          right: areaRight,
          top: f.hudTop,
          bottom: areaBottom + 112,
          child: ResultBurst(
            key: ValueKey<int>(c.resultSerial),
            serial: c.resultSerial,
            valueKmh: result.headlineKmh(s.headlineSpeed),
            unit: s.unit,
            category: widget.sport.paceCategory(result.headlineKmh(s.headlineSpeed)).label(l10n),
            categoryColor: widget.sport.paceCategory(result.headlineKmh(s.headlineSpeed)).color,
            personalBest: c.lastResultIsPersonalBest,
          ),
        ),
      if (_summaryVisible && calibration != null)
        Positioned(
          top: f.hudTop,
          left: f.left,
          right: areaRight,
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: CalibrationSummaryCard(result: calibration, onDismiss: _hideSummary),
            ),
          ),
        ),
      Positioned(
        left: f.left,
        right: areaRight,
        bottom: areaBottom,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: LiveStatusLine(icon: icon, text: text, tone: tone),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                if (phase != LivePhase.result || result == null)
                  HudActionButton(
                    icon: Icons.straighten_rounded,
                    label: l10n.liveRecalibrate,
                    dot: verdict == null ? null : verdictColor(verdict),
                    onPressed: c.beginRecalibration,
                  )
                else ...<Widget>[
                  HudActionButton(
                    icon: Icons.person_add_alt_1_rounded,
                    label: l10n.liveTagPlayer,
                    color: AppColors.accentCyan,
                    onPressed: () => unawaited(_tagPlayer(result)),
                  ),
                  HudActionButton(
                    icon: Icons.delete_outline_rounded,
                    label: l10n.liveDiscard,
                    onPressed: () => unawaited(_discard(result)),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ];
  }

  /// Status-line content for the measuring phases: a notice first, then the
  /// phase, then camera conditions.
  (IconData, String, HudTone) _status(L10n l10n, AppSettings s) {
    final LiveSessionController c = _controller;
    final LiveNotice? notice = c.notice;
    if (notice != null) {
      switch (notice.kind) {
        case LiveNoticeKind.rejected:
          final String reason = RejectedEvent(reason: notice.code ?? '', detail: '').message(l10n);
          return (Icons.info_outline_rounded, '${l10n.liveNotMeasuredPrefix}: $reason', HudTone.warning);
        case LiveNoticeKind.unreadable:
          return (Icons.info_outline_rounded, l10n.liveUnreadable, HudTone.warning);
        case LiveNoticeKind.calibrationRestored:
          return (Icons.restore_rounded, l10n.liveCalibrationRestored, HudTone.neutral);
        case LiveNoticeKind.zoomChanged:
        case LiveNoticeKind.layoutChanged:
        case LiveNoticeKind.calibrationLost:
          break;
      }
    }
    final Measurement? result = c.lastResult;
    switch (c.phase) {
      case LivePhase.tracking:
        return (Icons.track_changes_rounded, l10n.liveTracking, HudTone.good);
      case LivePhase.result when result != null:
        final String speed = formatSpeed(result.headlineKmh(s.headlineSpeed), s.unit, l10n);
        if (result.warnings.isNotEmpty) {
          return (
            Icons.warning_amber_rounded,
            '${l10n.liveSavedResult(speed)} · ${MeasurementWarnings.message(result.warnings.first, l10n)}',
            HudTone.warning,
          );
        }
        return (Icons.check_circle_rounded, l10n.liveSavedResult(speed), HudTone.good);
      case LivePhase.initializing:
      case LivePhase.permission:
      case LivePhase.cameraError:
      case LivePhase.calibrating:
      case LivePhase.ready:
      case LivePhase.result:
        break;
    }
    final CameraStats? stats = c.stats;
    if (stats != null && stats.shake) return (Icons.vibration_rounded, l10n.liveHoldStill, HudTone.danger);
    if (stats != null && stats.tooDark) return (Icons.dark_mode_outlined, l10n.liveTooDark, HudTone.warning);
    if (stats != null && stats.lowFps) return (Icons.speed_rounded, l10n.liveLowFps, HudTone.warning);
    return (widget.sport.icon, l10n.liveReady(widget.sport), HudTone.neutral);
  }
}

/// Screen insets and the speed panel's rectangle for the current shape.
class _Frame {
  _Frame({required this.size, required EdgeInsets safe, required this.landscape})
      : top = safe.top + 8,
        left = safe.left + 12,
        right = safe.right + 12,
        bottom = safe.bottom + 12 {
    hudTop = top + 48 + 8;
    if (landscape) {
      final double width = math.min(math.max(size.width * 0.36, 220.0), math.min(380.0, size.width * 0.5));
      panelRect = Rect.fromLTRB(size.width - right - width, hudTop, size.width - right, size.height - bottom);
    } else {
      final double height = math.min(math.max(size.height * 0.38, 200.0), math.min(340.0, size.height * 0.5));
      panelRect = Rect.fromLTRB(left, size.height - bottom - height, size.width - right, size.height - bottom);
    }
  }

  final Size size;
  final bool landscape;
  final double top;
  final double left;
  final double right;
  final double bottom;
  late final double hudTop;
  late final Rect panelRect;
}

/// The ball trail; when the track clears it fades out instead of vanishing.
class _TrailLayer extends StatefulWidget {
  const _TrailLayer({required this.points, required this.confirmed, required this.bounceIndex});

  final List<Offset> points;
  final bool confirmed;
  final int? bounceIndex;

  @override
  State<_TrailLayer> createState() => _TrailLayerState();
}

class _TrailLayerState extends State<_TrailLayer> {
  late List<Offset> _shown = widget.points;
  late bool _confirmed = widget.confirmed;
  late int? _bounce = widget.bounceIndex;

  @override
  void didUpdateWidget(_TrailLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.points.isNotEmpty) {
      _shown = widget.points;
      _confirmed = widget.confirmed;
      _bounce = widget.bounceIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool visible = widget.points.isNotEmpty;
    return AnimatedOpacity(
      duration: visible ? AppMotion.fast : const Duration(milliseconds: 700),
      curve: Curves.easeOut,
      opacity: visible ? 1 : 0,
      child: TrackOverlay(points: _shown, confirmed: _confirmed, bounceIndex: _bounce),
    );
  }
}
