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
/// with calibration, then a measuring view that shows only the ball track and
/// the speed meter.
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

  late final LiveSessionController _controller;
  late final bool _demo;
  final GlobalKey _previewKey = GlobalKey(debugLabel: 'livePreview');
  final GlobalKey _bannerKey = GlobalKey(debugLabel: 'calibrationBanner');
  final GlobalKey _railKey = GlobalKey(debugLabel: 'zoomRail');
  final GlobalKey _barKey = GlobalKey(debugLabel: 'calibrationBar');

  bool _previewAllowed = false;
  Timer? _orientationTimer;
  Size? _reportedBox;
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
    );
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
    _controller.dispose();
    unawaited(SystemChrome.setPreferredOrientations(const <DeviceOrientation>[DeviceOrientation.portraitUp]));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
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

  /// The session sheet shows the new name on the row, so no snack bar is needed.
  Future<void> _tagPlayer(Measurement m) async {
    final PlayerPick? pick = await showLivePlayerPicker(context, selected: m.playerName, title: L10n.of(context).liveTagPlayer);
    if (pick == null || !mounted) return;
    await _controller.tagPlayer(m.id, pick.name);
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
        onPickPlayer: () => unawaited(_pickCurrentPlayer()),
        onTag: (Measurement m) => unawaited(_tagPlayer(m)),
        // The sheet offers its own undo.
        onDiscard: (Measurement m) => unawaited(_controller.discard(m.id)),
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

  /// Screen bounds of view-normalized [points] in the preview [box], which is centred on the screen.
  static Rect _screenRect(List<Offset> points, Size screen, Size box) {
    double l = double.infinity, t = double.infinity, r = double.negativeInfinity, b = double.negativeInfinity;
    for (final Offset p in points) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
    final double dx = (screen.width - box.width) / 2;
    final double dy = (screen.height - box.height) / 2;
    return Rect.fromLTRB(dx + l * box.width, dy + t * box.height, dx + r * box.width, dy + b * box.height);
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
    final List<Offset> roi = c.calibration?.roi ?? const <Offset>[];
    final _Frame frame = _Frame(
      size: size,
      safe: safe,
      landscape: landscape,
      // Keep the meter off the detection band so the ball's track stays visible.
      avoid: showPreview && measuring && roi.length >= 3 ? _screenRect(roi, size, box) : null,
    );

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
              demo: _demo,
              // Setup feedback while placing the marks; the measuring view keeps only the meter.
              stats: calibrating ? c.stats : null,
              showSport: !measuring,
              onBack: _back,
              onOptions: cameraUi ? () => unawaited(_openOptions()) : null,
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
    final LiveSessionController c = _controller;
    final LiveNotice? notice = c.notice;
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
    // Re-placing the marks after a setup with a problem: say what to fix here, not over the meter.
    final CalibrationResult? previous = c.isRecalibrating ? c.calibration : null;
    if (previous != null && previous.warnings.isNotEmpty) return l10n.liveCalibrationWarning(previous.warnings.first);
    return c.points.isEmpty ? l10n.liveFrameTip : null;
  }

  /// The measuring view: the ball track (in the preview), the speed meter, and two
  /// icon-only controls: recalibrate and, when the camera has a problem, a warning icon.
  List<Widget> _measuringHud(BuildContext context, L10n l10n, _Frame f, AppSettings s) {
    final LiveSessionController c = _controller;
    final LivePhase phase = c.phase;
    final Rect panel = f.panelRect;
    // In portrait a meter along the bottom edge pushes the two controls above it.
    final bool meterAtBottom = !f.landscape && panel.bottom >= f.size.height - f.bottom - 1;
    final double controlsBottom = meterAtBottom ? f.size.height - panel.top + 12 : f.bottom;
    return <Widget>[
      AnimatedPositioned.fromRect(
        duration: AppMotion.slow,
        curve: Curves.easeOutCubic,
        rect: panel,
        child: LiveGaugePanel(
          sport: widget.sport,
          unit: s.unit,
          headline: s.headlineSpeed,
          result: c.lastResult,
          caption: _gaugeCaption(l10n, s),
          tracking: phase == LivePhase.tracking,
          personalBest: phase == LivePhase.result && c.lastResultIsPersonalBest,
          onTap: () => unawaited(_openSession(s.unit, s.headlineSpeed)),
        ),
      ),
      Positioned(
        left: f.left,
        bottom: controlsBottom,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            HudIconButton(
              icon: Icons.straighten_rounded,
              tooltip: l10n.liveRecalibrate,
              dot: _setupDot(c.calibration),
              onPressed: c.beginRecalibration,
            ),
            const SizedBox(width: AppSpacing.sm),
            LiveConditionBadge(stats: c.stats),
          ],
        ),
      ),
    ];
  }

  /// One or two words inside the meter: what it is doing, or the pace of the last result.
  String _gaugeCaption(L10n l10n, AppSettings s) {
    final LiveSessionController c = _controller;
    if (c.phase == LivePhase.tracking) return l10n.liveGaugeTracking;
    final LiveNotice? notice = c.notice;
    if (notice?.kind == LiveNoticeKind.rejected) return hudCaps(l10n, l10n.liveNotMeasuredShort(notice?.code));
    if (notice?.kind == LiveNoticeKind.unreadable) return hudCaps(l10n, l10n.liveNotMeasuredPrefix);
    final Measurement? result = c.lastResult;
    if (result != null) return hudCaps(l10n, widget.sport.paceCategory(result.headlineKmh(s.headlineSpeed)).label(l10n));
    return l10n.liveGaugeReady;
  }

  /// Dot on the recalibrate button when the setup makes detection unlikely (red) or harder (amber).
  static Color? _setupDot(CalibrationResult? calibration) {
    if (calibration == null) return null;
    final BallSizeVerdict verdict = BallSizeVerdict.fromPixels(calibration.ballSizePx);
    if (verdict == BallSizeVerdict.poor) return verdictColor(verdict);
    if (verdict == BallSizeVerdict.fair || calibration.warnings.isNotEmpty) return verdictColor(BallSizeVerdict.fair);
    return null;
  }
}

/// Screen insets and the speed meter's rectangle for the current shape.
class _Frame {
  _Frame({required this.size, required EdgeInsets safe, required this.landscape, Rect? avoid})
      : top = safe.top + 8,
        left = safe.left + 12,
        right = safe.right + 12,
        bottom = safe.bottom + 12 {
    hudTop = top + 48 + 8;
    final Rect area = Rect.fromLTRB(
      left,
      hudTop,
      math.max(left, size.width - right),
      math.max(hudTop, size.height - bottom),
    );
    if (landscape) {
      // A square meter on the right, as large as the height allows, leaving most of the view to the camera.
      final double side = math.min(math.min(area.height, size.width * 0.42), _maxMeter);
      panelRect = _place(area, side, const <Alignment>[Alignment.centerRight, Alignment.bottomRight, Alignment.topRight], avoid);
    } else {
      final double side = math.min(math.min(area.width, area.height * 0.55), _maxMeter);
      panelRect = _place(area, side, const <Alignment>[Alignment.bottomCenter, Alignment.topCenter], avoid);
    }
  }

  static const double _maxMeter = 420;
  static const double _minMeter = 160;

  /// The largest square meter (down to 60%) at one of [anchors] that stays clear of [avoid];
  /// when none does, the placement that covers the least of it.
  static Rect _place(Rect area, double maxSide, List<Alignment> anchors, Rect? avoid) {
    Rect at(Alignment anchor, double side) => anchor.inscribe(Size.square(side), area);
    if (avoid == null || maxSide <= 0) return at(anchors.first, maxSide);
    final Rect band = avoid.inflate(8);
    final double minSide = math.min(maxSide, math.max(_minMeter, maxSide * 0.6));
    Rect best = at(anchors.first, maxSide);
    double bestCovered = double.infinity;
    for (double side = maxSide; ; side = math.max(minSide, side - 12)) {
      for (final Alignment anchor in anchors) {
        final Rect rect = at(anchor, side);
        final Rect hit = rect.intersect(band);
        final double covered = hit.width > 0 && hit.height > 0 ? hit.width * hit.height : 0;
        if (covered == 0) return rect;
        if (covered < bestCovered) {
          best = rect;
          bestCovered = covered;
        }
      }
      if (side <= minSide) return best;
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
