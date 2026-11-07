import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../models/video_info.dart';
import '../../services/announcer.dart';
import '../../services/share_service.dart';
import '../../services/speed_channel.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../../state/video_analysis_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/glass_panel.dart';
import 'video_frame_viewer.dart';
import 'video_intro.dart';
import 'video_mode_panels.dart';
import 'video_result_card.dart';
import 'video_scrubber.dart';
import 'video_setup_cards.dart';
import 'video_strings.dart';

/// Slow-motion video analysis, optionally pre-selecting [sport] (else the
/// last sport used). Portrait: a pinned zoomable frame viewer and scrubber,
/// with the guided Auto / Manual flow and the result scrolling below.
class VideoAnalysisScreen extends StatefulWidget {
  const VideoAnalysisScreen({super.key, this.sport, this.pickVideo});

  final Sport? sport;

  /// Replaces the system video picker (tests, or callers that already have a clip).
  final VideoPickFunction? pickVideo;

  @override
  State<VideoAnalysisScreen> createState() => _VideoAnalysisScreenState();
}

class _VideoAnalysisScreenState extends State<VideoAnalysisScreen> {
  late final SettingsController _settings = context.read<SettingsController>();
  late final Announcer _announcer = context.read<Announcer>();
  late final VideoAnalysisController _controller;
  final ScrollController _scroll = ScrollController();
  final GlobalKey _resultKey = GlobalKey();
  String? _announcedId;
  bool _hadResult = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoAnalysisController(
      channel: context.read<SpeedChannel>(),
      settings: _settings,
      history: context.read<HistoryController>(),
      sport: widget.sport,
      pickVideo: widget.pickVideo,
    )..addListener(_onControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Request frames at the viewer's physical width (capped by the controller).
    final double physicalWidth = MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context);
    _controller.setFrameMaxWidth(physicalWidth.round());
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onControllerChanged)
      ..dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final Measurement? auto = _controller.autoMeasurement;
    if (auto != null && auto.id != _announcedId) {
      _announcedId = auto.id;
      unawaited(_announcer.announceWithSettings(auto, _settings.settings));
    }
    final bool hasResult = _controller.result != null;
    if (hasResult && !_hadResult) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final BuildContext? target = _resultKey.currentContext;
        if (target != null && target.mounted) {
          unawaited(Scrollable.ensureVisible(target, duration: AppMotion.slow, curve: AppMotion.standard));
        }
      });
    }
    _hadResult = hasResult;
  }

  Future<bool> _confirmDiscard() async {
    if (!_controller.hasUnsavedResult) return true;
    final L10n l10n = L10n.of(context);
    final bool? discard = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.videoDiscardTitle),
        content: Text(l10n.videoDiscardMessage),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.videoKeep)),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.videoDiscard)),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _leaveIfConfirmed() async {
    if (await _confirmDiscard() && mounted) Navigator.of(context).pop();
  }

  Future<void> _pick() async {
    if (!await _confirmDiscard() || !mounted) return;
    await _controller.pickVideo();
    final String? error = _controller.pickErrorCode;
    // The intro and error states show picker errors inline; the workspace needs a SnackBar.
    if (error != null && _controller.isReady && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L10n.of(context).videoPickError(error))));
    }
  }

  Future<void> _save() async {
    final VideoSaveOutcome? outcome = await _controller.saveResult();
    if (outcome == null || !mounted) return;
    final L10n l10n = L10n.of(context);
    final String id = outcome.measurement.id;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(outcome.personalBest ? '${l10n.newPersonalBest} ${l10n.videoSavedToHistory}' : l10n.videoSavedToHistory),
        action: SnackBarAction(
          label: l10n.videoView,
          onPressed: () {
            if (mounted) unawaited(AppRoutes.openMeasurement(context, id));
          },
        ),
      ));
  }

  Future<void> _share() async {
    final Measurement? m = _controller.result;
    if (m == null) return;
    final L10n l10n = L10n.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool shared = await ShareService.shareText(
      ShareService.resultText(
        m.withPlayer(_settings.currentPlayer),
        _settings.unit,
        l10n,
        headline: _controller.mode == VideoAnalysisMode.manual ? HeadlineSpeed.average : _settings.headlineSpeed,
      ),
      subject: l10n.appName,
    );
    if (!shared && mounted) messenger.showSnackBar(SnackBar(content: Text(l10n.videoShareFailed)));
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? _) {
        final VideoAnalysisController c = _controller;
        return PopScope<Object?>(
          canPop: !c.hasUnsavedResult,
          onPopInvokedWithResult: (bool didPop, Object? result) {
            if (!didPop) unawaited(_leaveIfConfirmed());
          },
          child: Scaffold(
            // The custom-value dialogs handle the keyboard; the pinned viewer must not shrink.
            resizeToAvoidBottomInset: false,
            appBar: AppBar(
              title: Text(l10n.slowMotionVideo),
              actions: <Widget>[
                if (c.isReady)
                  IconButton(
                    tooltip: l10n.videoChooseAnother,
                    onPressed: c.isAnalyzing || c.isPicking ? null : () => unawaited(_pick()),
                    icon: const Icon(Icons.video_library_outlined),
                  ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ),
            body: SafeArea(
              top: false,
              bottom: false,
              child: AnimatedSwitcher(
                duration: AppMotion.medium,
                switchInCurve: AppMotion.standard,
                child: KeyedSubtree(
                  key: ValueKey<VideoLoadState>(c.loadState),
                  child: _body(context, l10n, c, settings),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, L10n l10n, VideoAnalysisController c, SettingsController settings) {
    switch (c.loadState) {
      case VideoLoadState.empty:
        final String? pickError = c.pickErrorCode;
        return VideoIntro(
          picking: c.isPicking,
          onPick: () => unawaited(_pick()),
          pickError: pickError == null ? null : l10n.videoPickError(pickError),
        );
      case VideoLoadState.opening:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox.square(dimension: 40, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(height: AppSpacing.md),
              Semantics(liveRegion: true, child: Text(l10n.videoOpening, style: AppText.bodyMuted)),
            ],
          ),
        );
      case VideoLoadState.unsupported:
        return EmptyState(
          icon: Icons.system_update_rounded,
          accent: AppColors.warning,
          title: l10n.videoUnsupportedTitle,
          message: l10n.videoUnsupportedMessage,
          actionLabel: l10n.videoChooseAnother,
          actionIcon: Icons.video_library_rounded,
          onAction: c.isPicking ? null : () => unawaited(_pick()),
        );
      case VideoLoadState.failed:
        final String? pickError = c.pickErrorCode;
        return EmptyState(
          icon: Icons.error_outline_rounded,
          accent: AppColors.danger,
          title: l10n.videoOpenFailedTitle,
          message: pickError == null ? l10n.videoOpenError(c.openErrorCode) : l10n.videoPickError(pickError),
          actionLabel: l10n.videoChooseAnother,
          actionIcon: Icons.video_library_rounded,
          onAction: c.isPicking ? null : () => unawaited(_pick()),
        );
      case VideoLoadState.ready:
        return _workspace(context, l10n, c, settings);
    }
  }

  Widget _workspace(BuildContext context, L10n l10n, VideoAnalysisController c, SettingsController settings) {
    final VideoInfo info = c.info!;
    final bool auto = c.mode == VideoAnalysisMode.auto;
    final Measurement? autoResult = c.autoMeasurement;
    final Measurement? result = c.result;
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth - 2 * AppSpacing.gutter;
        // 16:9 viewer, never taller than ~40 % of the body so the guidance stays visible.
        final double viewerHeight = math.max(120, math.min(width * 9 / 16, constraints.maxHeight * 0.4));
        final double viewerWidth = math.min(width, viewerHeight * 16 / 9);
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.xs, AppSpacing.gutter, 0),
              child: Center(
                child: SizedBox(
                  width: viewerWidth,
                  height: viewerHeight,
                  child: VideoFrameViewer(
                    bytes: c.frameBytes,
                    frameAspect: info.aspectRatio,
                    frameIndex: c.frameIndex,
                    loading: c.frameLoading,
                    errorText: c.frameErrorCode == null ? null : l10n.videoFrameError,
                    onRetry: c.retryFrame,
                    marks: auto ? c.markPoints : const [],
                    track: auto && autoResult != null ? autoResult.track : const <Offset>[],
                    bounceIndex: auto ? autoResult?.bounceIndex : null,
                    onTapFrame: auto && !c.marksLocked ? c.tapFrame : null,
                    badge: _FpsBadge(controller: c),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.gutter - 4, AppSpacing.xs, AppSpacing.gutter - 4, 0),
              child: VideoScrubber(controller: c, bands: _bands(c), ticks: _ticks(c)),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.md, AppSpacing.gutter, AppSpacing.xl + bottomInset),
                children: <Widget>[
                  if (!c.fpsConfirmed) ...<Widget>[
                    CaptureFpsCard(controller: c),
                    const SizedBox(height: 12),
                  ],
                  VideoSessionCard(controller: c),
                  const SizedBox(height: AppSpacing.md),
                  _ModeSelector(controller: c),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: AppMotion.medium,
                    child: auto
                        ? AutoModePanel(key: const ValueKey<String>('auto'), controller: c)
                        : ManualModePanel(key: const ValueKey<String>('manual'), controller: c),
                  ),
                  if (result != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    VideoResultCard(
                      key: _resultKey,
                      measurement: result,
                      mode: c.mode,
                      unit: settings.unit,
                      headline: settings.headlineSpeed,
                      saved: c.isResultSaved,
                      onSave: () => unawaited(_save()),
                      onShare: () => unawaited(_share()),
                      frames: auto ? null : c.manualFrameSpan,
                      firstFrame: auto ? c.autoResult?.firstFrame : null,
                      lastFrame: auto ? c.autoResult?.lastFrame : null,
                      onJump: auto
                          ? (int index) {
                              c.pause();
                              c.seek(index);
                            }
                          : null,
                      implausible: !auto && (c.manualResult?.implausible ?? false),
                      playerName: settings.currentPlayer,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static List<ScrubBand> _bands(VideoAnalysisController c) {
    if (c.mode == VideoAnalysisMode.auto) {
      return <ScrubBand>[
        if (c.hasCustomRange) ScrubBand(c.rangeStart, c.rangeEnd, AppColors.accentCyan.withValues(alpha: 0.45)),
        if (c.autoResult case final VideoAnalysisResult r when r.firstFrame != null && r.lastFrame != null)
          ScrubBand(r.firstFrame!, r.lastFrame!, AppColors.accent.withValues(alpha: 0.85)),
      ];
    }
    final int? a = c.releaseFrame;
    final int? b = c.arrivalFrame;
    return <ScrubBand>[
      if (a != null && b != null && b > a) ScrubBand(a, b, AppColors.accent.withValues(alpha: 0.6)),
    ];
  }

  static List<ScrubTick> _ticks(VideoAnalysisController c) {
    if (c.mode == VideoAnalysisMode.auto) return const <ScrubTick>[];
    return <ScrubTick>[
      if (c.releaseFrame case final int a) ScrubTick(a, AppColors.accentCyan),
      if (c.arrivalFrame case final int b) ScrubTick(b, AppColors.warning),
    ];
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.controller});

  final VideoAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          label: l10n.videoModeLabel,
          child: SegmentedButton<VideoAnalysisMode>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            segments: <ButtonSegment<VideoAnalysisMode>>[
              ButtonSegment<VideoAnalysisMode>(
                value: VideoAnalysisMode.auto,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: Text(l10n.auto),
              ),
              ButtonSegment<VideoAnalysisMode>(
                value: VideoAnalysisMode.manual,
                icon: const Icon(Icons.touch_app_outlined, size: 18),
                label: Text(l10n.manual),
              ),
            ],
            selected: <VideoAnalysisMode>{c.mode},
            onSelectionChanged:
                c.isAnalyzing ? null : (Set<VideoAnalysisMode> selection) => c.setMode(selection.first),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          c.mode == VideoAnalysisMode.auto ? l10n.videoModeAutoHint : l10n.videoModeManualHint,
          style: AppText.caption,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _FpsBadge extends StatelessWidget {
  const _FpsBadge({required this.controller});

  final VideoAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final VideoAnalysisController c = controller;
    final bool confirmed = c.fpsConfirmed;
    final String text = confirmed
        ? formatFps(c.captureFps!, l10n)
        : '${formatFps(c.timelineFps, l10n)} · ${l10n.videoFpsUnconfirmedBadge}';
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      borderRadius: AppRadii.pillRadius,
      blur: 8,
      borderColor: confirmed ? AppColors.outline : AppColors.warning.withValues(alpha: 0.6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            confirmed ? Icons.slow_motion_video_rounded : Icons.help_outline_rounded,
            size: 14,
            color: confirmed ? AppColors.accent : AppColors.warning,
          ),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text)),
        ],
      ),
    );
  }
}
