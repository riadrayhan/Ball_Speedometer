import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../services/share_service.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/section_header.dart';
import '../../widgets/speedometer_gauge.dart';
import '../../widgets/sport_art.dart';
import '../../widgets/stat_tile.dart';
import 'detail_editors.dart';
import 'history_strings.dart';
import 'history_tile.dart';
import 'history_undo.dart';
import 'share_card.dart';
import 'trajectory_view.dart';

/// Detail of the stored measurement [measurementId]: hero gauge with pace,
/// ± margin and confidence, every metric, the ball track, warnings, player and
/// note editing, a branded share card and delete (with Undo).
///
/// An unknown id shows a short "not found" page and returns to the previous
/// screen by itself after [missingAutoCloseDelay] (not when accessibility
/// navigation is on, where the user leaves with Back). A result deleted
/// elsewhere while open closes the page with a message.
class MeasurementDetailScreen extends StatefulWidget {
  const MeasurementDetailScreen({super.key, required this.measurementId, this.shareCardSharer});

  final String measurementId;

  /// Hands the rendered share card to the system; defaults to [shareResultCard]
  /// (temp PNG + share sheet). Tests inject a recorder.
  final ResultCardSharer? shareCardSharer;

  static const Duration missingAutoCloseDelay = Duration(milliseconds: 2500);

  @override
  State<MeasurementDetailScreen> createState() => _MeasurementDetailScreenState();
}

class _MeasurementDetailScreenState extends State<MeasurementDetailScreen> {
  final GlobalKey _shareButtonKey = GlobalKey();

  /// Last version seen, shown while the page closes after a delete.
  Measurement? _last;
  bool _leaving = false;
  bool _sharing = false;
  Timer? _autoClose;

  @override
  void dispose() {
    _autoClose?.cancel();
    super.dispose();
  }

  /// Closes this page (even if it is not the top route) and shows [message].
  void _leave(String message) {
    if (_leaving) return;
    _leaving = true;
    _autoClose?.cancel();
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
    final NavigatorState navigator = Navigator.of(context);
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route == null || !navigator.canPop()) {
      // Nowhere to go back to: stay here on the "not found" page.
      setState(() => _last = null);
      return;
    }
    if (route.isCurrent) {
      navigator.pop();
    } else if (route.isActive) {
      navigator.removeRoute(route);
    }
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleMissing({required bool wasShown}) {
    final L10n l10n = L10n.of(context);
    if (wasShown) {
      // Deleted elsewhere while this page was open.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _current() == null) _leave(l10n.historyNoLongerAvailable);
      });
      return;
    }
    if (_autoClose != null || MediaQuery.accessibleNavigationOf(context)) return;
    _autoClose = Timer(MeasurementDetailScreen.missingAutoCloseDelay, () {
      _autoClose = null;
      if (mounted && _current() == null) _leave(l10n.historyNoLongerAvailable);
    });
  }

  Measurement? _current() => context.read<HistoryController>().byId(widget.measurementId);

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ------------------------------------------------------------------ editing

  Future<void> _editNote() async {
    final Measurement? m = _current();
    if (m == null) return;
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => NoteEditorDialog(initial: m.note ?? ''),
    );
    if (text == null || !mounted) return;
    final L10n l10n = L10n.of(context);
    final Measurement? latest = _current();
    if (latest == null) {
      _toast(l10n.historyNoLongerAvailable);
      return;
    }
    final Measurement updated = latest.withNote(text);
    if (updated == latest) return;
    final bool ok = await context.read<HistoryController>().update(updated);
    if (!mounted) return;
    _toast(
      !ok ? l10n.historyNoLongerAvailable : (updated.note == null ? l10n.historyNoteRemoved : l10n.historyNoteSaved),
    );
  }

  Future<void> _editPlayer() async {
    final Measurement? m = _current();
    if (m == null) return;
    final SettingsController settings = context.read<SettingsController>();
    final HistoryController history = context.read<HistoryController>();
    final List<String> players = <String>[...settings.players];
    for (final String p in history.playersInHistory) {
      if (!players.any((String e) => e.toLowerCase() == p.toLowerCase())) players.add(p);
    }
    final PlayerPick? pick = await showModalBottomSheet<PlayerPick>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => PlayerPickerSheet(players: players, current: m.playerName),
    );
    if (pick == null || !mounted) return;
    final L10n l10n = L10n.of(context);
    final Measurement? latest = _current();
    if (latest == null) {
      _toast(l10n.historyNoLongerAvailable);
      return;
    }
    final String? name = pick.name;
    if (name == latest.playerName) return;
    // A newly typed name joins the roster so it can be picked when measuring.
    if (name != null && !settings.hasPlayer(name) && !history.playersInHistory.contains(name)) {
      await settings.addPlayer(name);
      if (!mounted) return;
    }
    final bool ok = await history.update(latest.withPlayer(name));
    if (!mounted) return;
    _toast(ok ? l10n.historyPlayerSaved : l10n.historyNoLongerAvailable);
  }

  Future<void> _confirmDelete() async {
    final L10n l10n = L10n.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        icon: const Icon(Icons.delete_outline, color: AppColors.danger),
        title: Text(l10n.historyDeleteTitle),
        content: Text(l10n.historyDeleteMessage),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: AppColors.onAccent),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final HistoryController history = context.read<HistoryController>();
    if (history.byId(widget.measurementId) == null) {
      _leave(l10n.historyNoLongerAvailable);
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool persist = MediaQuery.accessibleNavigationOf(context);
    final NavigatorState navigator = Navigator.of(context);
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    setState(() => _leaving = true);
    unawaited(history.remove(widget.measurementId));
    if (route != null && route.isCurrent && navigator.canPop()) {
      navigator.pop();
    } else {
      setState(() => _last = null);
    }
    HistoryUndoSnackBar.show(messenger, history: history, l10n: l10n, message: l10n.historyDeleted, persist: persist);
  }

  // -------------------------------------------------------------------- share

  Rect? _shareOrigin() {
    final RenderObject? box = _shareButtonKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _share(Measurement m, HeadlineSpeed headline, SpeedUnit unit) async {
    if (_sharing) return;
    final L10n l10n = L10n.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final double kmh = m.headlineKmh(headline);
    final bool manual = m.source == MeasurementSource.manual;
    final String text = l10n.historyShareText(
      player: m.playerName,
      speed: formatSpeed(kmh, unit, l10n),
      margin: manual || m.errorMarginKmh <= 0 ? null : formatSpeedMargin(m.errorMarginKmh, unit, l10n),
      sport: m.sport.title(l10n),
      pace: m.sport.paceCategory(kmh).label(l10n),
    );
    final Rect? origin = _shareOrigin();
    setState(() => _sharing = true);
    bool ok;
    Uint8List? png;
    try {
      png = await renderShareCardPng(context, ResultShareCard(measurement: m, headline: headline, unit: unit));
    } catch (e) {
      debugPrint('MeasurementDetailScreen: share card rendering failed: $e');
    }
    if (png != null) {
      ok = await (widget.shareCardSharer ?? shareResultCard)(
        ResultCardPayload(
          png: png,
          fileName: shareCardFileName(m),
          text: text,
          subject: l10n.historyShareSubject,
          origin: origin,
        ),
      );
    } else {
      ok = await ShareService.shareText(text, subject: l10n.historyShareSubject, origin: origin);
    }
    if (!mounted) return;
    setState(() => _sharing = false);
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(l10n.historyShareFailed)));
  }

  // -------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement? live = context.select<HistoryController, Measurement?>(
      (HistoryController h) => h.byId(widget.measurementId),
    );
    final SpeedUnit unit = context.select<SettingsController, SpeedUnit>((SettingsController s) => s.unit);
    final HeadlineSpeed headline = context.select<SettingsController, HeadlineSpeed>(
      (SettingsController s) => s.headlineSpeed,
    );
    final bool wasShown = _last != null;
    if (live != null) _last = live;
    // Keep showing the last version while the page closes (deleted here or elsewhere).
    final Measurement? m = live ?? _last;
    if (live == null && !_leaving) _handleMissing(wasShown: wasShown);

    if (m == null) {
      final bool autoClose = !MediaQuery.accessibleNavigationOf(context);
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.search_off,
          accent: AppColors.accentCyan,
          title: l10n.historyNotFoundTitle,
          message: autoClose
              ? '${l10n.historyNotFoundMessage} ${l10n.historyNotFoundReturning}'
              : l10n.historyNotFoundMessage,
          actionLabel: l10n.historyBackToHistory,
          actionIcon: Icons.arrow_back,
          onAction: () => unawaited(Navigator.of(context).maybePop()),
        ),
      );
    }

    final bool bottomInset = MediaQuery.paddingOf(context).bottom > 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(m.sport.title(l10n)),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.historyShareResult,
            onPressed: _sharing || _leaving ? null : () => _share(m, headline, unit),
            icon: const Icon(Icons.ios_share),
          ),
          PopupMenuButton<_DetailAction>(
            tooltip: l10n.historyMoreActions,
            enabled: !_leaving,
            onSelected: (_DetailAction action) => switch (action) {
              _DetailAction.player => unawaited(_editPlayer()),
              _DetailAction.note => unawaited(_editNote()),
              _DetailAction.delete => unawaited(_confirmDelete()),
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<_DetailAction>>[
              PopupMenuItem<_DetailAction>(
                value: _DetailAction.player,
                child: _MenuRow(icon: Icons.person_outline, label: l10n.historyChangePlayer),
              ),
              PopupMenuItem<_DetailAction>(
                value: _DetailAction.note,
                child: _MenuRow(
                  icon: Icons.sticky_note_2_outlined,
                  label: m.note == null ? l10n.historyAddNote : l10n.historyEditNote,
                ),
              ),
              PopupMenuItem<_DetailAction>(
                value: _DetailAction.delete,
                child: _MenuRow(icon: Icons.delete_outline, label: l10n.historyDeleteResult, color: AppColors.danger),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          AppSpacing.sm,
          AppSpacing.gutter,
          AppSpacing.xl + (bottomInset ? MediaQuery.paddingOf(context).bottom : 0),
        ),
        children: <Widget>[
          _HeroCard(measurement: m, headline: headline, unit: unit),
          _DetailSection(title: l10n.historyDetailsTitle),
          _MetricsGrid(measurement: m, headline: headline, unit: unit),
          _DetailSection(title: l10n.historyTrackTitle),
          TrajectoryCard(measurement: m),
          if (m.warnings.isNotEmpty) ...<Widget>[
            _DetailSection(title: l10n.historyWarningsTitle),
            _WarningsCard(measurement: m),
          ],
          _DetailSection(title: l10n.historyPlayerNoteTitle),
          _PlayerNoteCard(
            measurement: m,
            onEditPlayer: _leaving ? null : () => unawaited(_editPlayer()),
            onEditNote: _leaving ? null : () => unawaited(_editNote()),
          ),
          const SizedBox(height: AppSpacing.xl),
          KeyedSubtree(
            key: _shareButtonKey,
            child: PrimaryButton(
              label: l10n.historyShareResult,
              icon: Icons.ios_share,
              loading: _sharing,
              onPressed: _leaving ? null : () => _share(m, headline, unit),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: TextButton.icon(
              onPressed: _leaving ? null : () => unawaited(_confirmDelete()),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger, minimumSize: const Size(48, 48)),
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.historyDeleteResult),
            ),
          ),
        ],
      ),
    );
  }
}

enum _DetailAction { player, note, delete }

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: color ?? AppColors.textMuted),
        const SizedBox(width: 12),
        Flexible(
          child: Text(label, style: TextStyle(color: color ?? AppColors.text)),
        ),
      ],
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) =>
      SectionHeader(title: title, padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, 0, AppSpacing.sm));
}

// ---------------------------------------------------------------------- hero

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.measurement, required this.headline, required this.unit});

  final Measurement measurement;
  final HeadlineSpeed headline;
  final SpeedUnit unit;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement m = measurement;
    final Sport sport = m.sport;
    final double kmh = m.headlineKmh(headline);
    final PaceCategory pace = sport.paceCategory(kmh);
    final bool manual = m.source == MeasurementSource.manual;
    final bool hasMargin = !manual && m.errorMarginKmh > 0;
    final ConfidenceLevel level = m.confidenceLevel;
    final double gaugeMax = math.max(sport.gaugeMaxKmh, (kmh * 1.1 / 20).ceil() * 20.0);
    final String when = formatDateTime(m.timestamp, l10n, use24h: MediaQuery.alwaysUse24HourFormatOf(context));
    final String caption = headline.label(l10n);

    return AppCard(
      glowColor: sport.tint,
      gradient: RadialGradient(
        center: const Alignment(0.9, -1.1),
        radius: 1.3,
        colors: <Color>[sport.tint.withValues(alpha: 0.16), sport.tint.withValues(alpha: 0)],
      ),
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MergeSemantics(
            child: Row(
              children: <Widget>[
                SportBadge(sport: sport, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        m.playerName ?? sport.title(l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.bodyStrong.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: <Widget>[
                          Icon(historySourceIcon(m.source), size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$when · ${m.source.label(l10n)}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.caption,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double size = math.min(300, constraints.maxWidth);
              return Semantics(
                container: true,
                child: Center(
                  child: SpeedometerGauge(
                    valueKmh: kmh,
                    maxKmh: gaugeMax,
                    unit: unit,
                    size: size,
                    caption: l10n.isBn ? caption : caption.toUpperCase(),
                  ),
                ),
              );
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              Semantics(
                container: true,
                label: '${l10n.historyPaceCategory}: ${pace.label(l10n)}',
                excludeSemantics: true,
                child: _Pill(
                  color: pace.color,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.local_fire_department, size: 16, color: pace.color),
                      const SizedBox(width: 6),
                      Text(pace.label(l10n), style: AppText.bodyStrong),
                    ],
                  ),
                ),
              ),
              if (hasMargin)
                Semantics(
                  container: true,
                  label: '${l10n.errorMargin}: ${formatSpeedMargin(m.errorMarginKmh, unit, l10n)}',
                  excludeSemantics: true,
                  child: _Pill(
                    color: AppColors.accentCyan,
                    child: Text(formatSpeedMargin(m.errorMarginKmh, unit, l10n), style: AppText.bodyStrong),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          MergeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.bg.withValues(alpha: 0.45),
                borderRadius: AppRadii.chipRadius,
                border: Border.all(color: AppColors.outline),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (manual)
                      Row(
                        children: <Widget>[
                          const Icon(Icons.edit_note, size: 20, color: AppColors.accentCyan),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: Text(l10n.historyManualTitle, style: AppText.bodyStrong)),
                        ],
                      )
                    else
                      // The badge does not wrap; scale it down rather than overflow on narrow screens.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: ConfidenceBadge(
                          confidence: m.confidence,
                          errorMarginKmh: hasMargin ? m.errorMarginKmh : null,
                          unit: unit,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      manual ? l10n.historyManualExplanation : l10n.historyConfidenceExplanation(level),
                      style: AppText.bodyMuted,
                    ),
                    if (!manual) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      Text(l10n.historyEstimateNote, style: AppText.caption.copyWith(color: AppColors.textFaint)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => unawaited(AppRoutes.openAccuracyInfo(context)),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: const Icon(Icons.info_outline, size: 18),
              label: Text(l10n.historyHowAccurate),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: child,
    );
  }
}

// ------------------------------------------------------------------- metrics

class _Metric {
  const _Metric({required this.label, required this.value, this.unit, this.footnote, required this.icon, this.accent});

  final String label;
  final String value;
  final String? unit;
  final String? footnote;
  final IconData icon;
  final Color? accent;
}

/// Every number of the result, localized (Bangla digits in Bangla mode).
class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.measurement, required this.headline, required this.unit});

  final Measurement measurement;
  final HeadlineSpeed headline;
  final SpeedUnit unit;

  List<_Metric> _metrics(L10n l10n) {
    final Measurement m = measurement;
    final String na = l10n.notAvailable;
    _Metric speed(String label, double? kmh, IconData icon, {String? footnote, bool isHeadline = false}) {
      if (kmh == null || !kmh.isFinite || kmh <= 0) {
        return _Metric(label: label, value: na, footnote: footnote ?? l10n.historyNotMeasured, icon: icon);
      }
      return _Metric(
        label: label,
        value: formatSpeed(kmh, unit, l10n, withUnit: false),
        unit: unit.label(l10n),
        footnote: isHeadline ? l10n.historyShownAbove : footnote,
        icon: icon,
        accent: isHeadline ? AppColors.accent : null,
      );
    }

    final double flight = m.flightTimeMs;
    final bool flightInSeconds = flight >= 999.5;
    return <_Metric>[
      speed(
        l10n.releaseSpeed,
        m.releaseSpeedKmh,
        Icons.rocket_launch_outlined,
        isHeadline: headline == HeadlineSpeed.release,
      ),
      speed(l10n.averageSpeed, m.averageSpeedKmh, Icons.show_chart, isHeadline: headline == HeadlineSpeed.average),
      speed(
        l10n.endSpeed,
        m.endSpeedKmh,
        Icons.south_east,
        footnote: m.endSpeedKmh == null ? null : (m.hasBounce ? l10n.historyBeforeBounce : l10n.historyAtLastPoint),
      ),
      speed(
        l10n.afterBounce,
        m.postBounceSpeedKmh,
        Icons.call_made,
        footnote: m.postBounceSpeedKmh != null ? null : (m.hasBounce ? l10n.historyNotMeasured : l10n.historyNoBounce),
      ),
      if (flight > 0 && flight.isFinite)
        _Metric(
          label: l10n.flightTime,
          value: flightInSeconds ? l10n.number(flight / 1000, decimals: 2) : l10n.number(flight),
          unit: flightInSeconds ? l10n.seconds : l10n.milliseconds,
          icon: Icons.timer_outlined,
        )
      else
        _Metric(label: l10n.flightTime, value: na, footnote: l10n.historyNotMeasured, icon: Icons.timer_outlined),
      if (m.distanceM > 0 && m.distanceM.isFinite)
        _Metric(
          label: l10n.distance,
          value: l10n.number(m.distanceM, decimals: 2),
          unit: l10n.meters,
          icon: Icons.straighten,
        )
      else
        _Metric(label: l10n.distance, value: na, footnote: l10n.historyNotMeasured, icon: Icons.straighten),
      if (m.fps > 0 && m.fps.isFinite)
        _Metric(label: l10n.frameRate, value: _fpsValue(m.fps, l10n), unit: l10n.fps, icon: Icons.slow_motion_video)
      else
        _Metric(label: l10n.frameRate, value: na, footnote: l10n.historyNotMeasured, icon: Icons.slow_motion_video),
      if (m.pointsUsed > 0)
        _Metric(label: l10n.trackPoints, value: l10n.number(m.pointsUsed), icon: Icons.scatter_plot_outlined)
      else
        _Metric(
          label: l10n.trackPoints,
          value: na,
          footnote: l10n.historyNotMeasured,
          icon: Icons.scatter_plot_outlined,
        ),
      if (m.releaseHeightM != null && m.releaseHeightM!.isFinite)
        _Metric(
          label: l10n.releaseHeight,
          value: l10n.number(m.releaseHeightM!, decimals: 2),
          unit: l10n.meters,
          footnote: l10n.historyAboveGround,
          icon: Icons.height,
        )
      else
        _Metric(label: l10n.releaseHeight, value: na, footnote: l10n.historyNotMeasured, icon: Icons.height),
    ];
  }

  static String _fpsValue(double fps, L10n l10n) {
    final double rounded = (fps * 10).roundToDouble() / 10;
    return l10n.number(rounded, decimals: rounded == rounded.roundToDouble() ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final List<_Metric> metrics = _metrics(L10n.of(context));
    Widget tile(_Metric metric) => Semantics(
      container: true,
      child: StatTile(
        label: metric.label,
        value: metric.value,
        unit: metric.unit,
        icon: metric.icon,
        accent: metric.accent,
        footnote: metric.footnote,
        dense: true,
      ),
    );
    return Column(
      children: <Widget>[
        for (int i = 0; i < metrics.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < metrics.length ? AppSpacing.sm : 0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: tile(metrics[i])),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: i + 1 < metrics.length ? tile(metrics[i + 1]) : const SizedBox.shrink()),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ warnings

class _WarningsCard extends StatelessWidget {
  const _WarningsCard({required this.measurement});

  final Measurement measurement;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return AppCard(
      borderColor: AppColors.warning.withValues(alpha: 0.45),
      color: Color.alphaBlend(AppColors.warning.withValues(alpha: 0.06), AppColors.surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final String code in measurement.warnings.toSet()) ...<Widget>[
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.warning_amber_rounded, size: 20, color: AppColors.warning),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(MeasurementWarnings.message(code, l10n), style: AppText.bodyStrong),
                        const SizedBox(height: 2),
                        Text(l10n.historyWarningTip(code), style: AppText.bodyMuted),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          TextButton.icon(
            onPressed: () => unawaited(AppRoutes.openSetupGuide(context, sport: measurement.sport)),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: Text(l10n.setupGuide),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- player/note

class _PlayerNoteCard extends StatelessWidget {
  const _PlayerNoteCard({required this.measurement, required this.onEditPlayer, required this.onEditNote});

  final Measurement measurement;
  final VoidCallback? onEditPlayer;
  final VoidCallback? onEditNote;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String? player = measurement.playerName;
    final String? note = measurement.note;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: <Widget>[
          ListTile(
            onTap: onEditPlayer,
            leading: const Icon(Icons.person_outline),
            title: Text(player ?? l10n.noPlayer, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(l10n.player),
            trailing: Tooltip(
              message: l10n.historyChangePlayer,
              child: const Icon(Icons.edit_outlined, size: 20, color: AppColors.textMuted),
            ),
          ),
          const Divider(indent: AppSpacing.md, endIndent: AppSpacing.md),
          ListTile(
            onTap: onEditNote,
            leading: const Icon(Icons.sticky_note_2_outlined),
            title: Text(
              note ?? l10n.historyAddNote,
              style: note == null ? const TextStyle(color: AppColors.textMuted) : null,
            ),
            subtitle: note == null ? null : Text(l10n.note),
            trailing: Tooltip(
              message: note == null ? l10n.historyAddNote : l10n.historyEditNote,
              child: Icon(note == null ? Icons.add : Icons.edit_outlined, size: 20, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
