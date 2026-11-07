import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../widgets/app_card.dart';
import '../../widgets/speed_text.dart';
import 'history_strings.dart';

/// Card with a sparkline of recent speeds (oldest left, newest right), the
/// average as a dashed reference line and the best result marked. Tapping or
/// dragging across the plot inspects a single result; "Open" shows it.
class HistoryTrendCard extends StatefulWidget {
  const HistoryTrendCard({
    super.key,
    required this.items,
    required this.headline,
    required this.unit,
    required this.onOpen,
  });

  /// At least two measurements, oldest first.
  final List<Measurement> items;
  final HeadlineSpeed headline;
  final SpeedUnit unit;
  final ValueChanged<Measurement> onOpen;

  @override
  State<HistoryTrendCard> createState() => _HistoryTrendCardState();
}

class _HistoryTrendCardState extends State<HistoryTrendCard> {
  int? _selected;

  static const double _chartHeight = 132;

  @override
  void didUpdateWidget(HistoryTrendCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final int? s = _selected;
    if (s != null &&
        (s >= widget.items.length ||
            oldWidget.items.length != widget.items.length ||
            oldWidget.items[s].id != widget.items[s].id)) {
      _selected = null;
    }
  }

  void _select(double dx, double width, {required bool toggle}) {
    final int n = widget.items.length;
    final double usable = math.max(1, width - TrendPainter.padLeft - TrendPainter.padRight);
    final int index = (((dx - TrendPainter.padLeft) / usable) * (n - 1)).round().clamp(0, n - 1);
    if (toggle && index == _selected) {
      setState(() => _selected = null);
      return;
    }
    if (index == _selected) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final List<Measurement> items = widget.items;
    final List<double> values = <double>[for (final Measurement m in items) m.headlineKmh(widget.headline)];
    int bestIndex = 0;
    double sum = 0;
    for (int i = 0; i < values.length; i++) {
      sum += values[i];
      if (values[i] > values[bestIndex]) bestIndex = i;
    }
    final double average = sum / values.length;
    final int focus = _selected ?? items.length - 1;
    final Measurement focused = items[focus];
    final bool use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    final String focusLabel = _selected == null
        ? '${l10n.historyTrendLatest} · ${formatDateTime(focused.timestamp, l10n, use24h: use24h)}'
        : formatDateTime(focused.timestamp, l10n, use24h: use24h);
    final String semantics = l10n.historyTrendSemantics(
      items.length,
      formatSpeed(values.last, widget.unit, l10n),
      formatSpeed(values[bestIndex], widget.unit, l10n),
      formatSpeed(average, widget.unit, l10n),
    );

    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.historyTrendTitle(items.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyStrong,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(focusLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AnimatedSwitcher(
                duration: AppMotion.fast,
                child: SpeedText(
                  values[focus],
                  key: ValueKey<int>(focus),
                  unit: widget.unit,
                  style: AppText.title,
                  color: _selected == null ? AppColors.text : AppColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            container: true,
            label: semantics,
            excludeSemantics: true,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (TapDownDetails d) => _select(d.localPosition.dx, width, toggle: true),
                  onHorizontalDragStart: (DragStartDetails d) => _select(d.localPosition.dx, width, toggle: false),
                  onHorizontalDragUpdate: (DragUpdateDetails d) => _select(d.localPosition.dx, width, toggle: false),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey<String>(items.map((Measurement m) => m.id).join('|')),
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppMotion.slow,
                    curve: AppMotion.standard,
                    builder: (BuildContext context, double reveal, Widget? _) => CustomPaint(
                      size: Size(width, _chartHeight),
                      painter: TrendPainter(
                        values: values,
                        bestIndex: bestIndex,
                        average: average,
                        selected: _selected,
                        reveal: reveal,
                        averageLabel: '${l10n.historyTrendAverageTag} ${formatSpeedValue(average, widget.unit)}',
                        bestLabel: formatSpeedValue(values[bestIndex], widget.unit),
                        labelScale: MediaQuery.textScalerOf(context).scale(11) / 11,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: AnimatedSwitcher(
              duration: AppMotion.fast,
              child: _selected == null
                  ? Align(
                      key: const ValueKey<String>('hint'),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        l10n.historyTrendHint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption.copyWith(color: AppColors.textFaint),
                      ),
                    )
                  : Row(
                      key: ValueKey<String>('sel-${focused.id}'),
                      children: <Widget>[
                        Icon(focused.sport.icon, size: 16, color: focused.sport.tint),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            <String>[focused.sport.title(l10n), ?focused.playerName].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.caption.copyWith(color: AppColors.text),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => widget.onOpen(focused),
                          icon: const Icon(Icons.chevron_right, size: 20),
                          iconAlignment: IconAlignment.end,
                          label: Text(l10n.historyOpen),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints the sparkline. Exposed for tests; padding constants are shared with
/// the hit testing in [HistoryTrendCard].
class TrendPainter extends CustomPainter {
  TrendPainter({
    required this.values,
    required this.bestIndex,
    required this.average,
    required this.selected,
    required this.reveal,
    required this.averageLabel,
    required this.bestLabel,
    this.labelScale = 1,
  });

  static const double padLeft = 8;
  static const double padRight = 8;
  static const double padTop = 22;
  static const double padBottom = 10;

  final List<double> values;
  final int bestIndex;
  final double average;
  final int? selected;

  /// 0..1 left-to-right reveal of the line on first show.
  final double reveal;
  final String averageLabel;
  final String bestLabel;
  final double labelScale;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    double lo = values.reduce(math.min);
    double hi = values.reduce(math.max);
    final double pad = math.max((hi - lo) * 0.18, 2);
    lo = math.max(0, lo - pad);
    hi = hi + pad;
    const double left = padLeft;
    final double right = size.width - padRight;
    const double top = padTop;
    final double bottom = size.height - padBottom;
    final double stepX = (right - left) / (values.length - 1);
    Offset at(int i) => Offset(left + stepX * i, bottom - (values[i] - lo) / (hi - lo) * (bottom - top));

    // Recessive baseline grid: three faint horizontal rules.
    final Paint grid = Paint()
      ..color = AppColors.outline.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (int i = 0; i <= 2; i++) {
      final double y = top + (bottom - top) * i / 2;
      canvas.drawLine(Offset(left, y), Offset(right, y), grid);
    }

    final List<Offset> points = <Offset>[for (int i = 0; i < values.length; i++) at(i)];
    final Path line = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      final Offset p0 = points[i - 1];
      final Offset p1 = points[i];
      final double mx = (p0.dx + p1.dx) / 2;
      line.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }
    final Path area = Path.from(line)
      ..lineTo(points.last.dx, bottom)
      ..lineTo(points.first.dx, bottom)
      ..close();

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, left + (right - left) * reveal + padRight, size.height));
    canvas.drawPath(
      area,
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, top), Offset(0, bottom), <Color>[
          AppColors.accentCyan.withValues(alpha: 0.16),
          AppColors.accentCyan.withValues(alpha: 0),
        ]),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.accentCyan,
    );
    canvas.restore();

    // Average reference line (dashed) with its label at the right end.
    final double avgY = bottom - (average - lo) / (hi - lo) * (bottom - top);
    final Paint dash = Paint()
      ..color = AppColors.textFaint
      ..strokeWidth = 1;
    for (double x = left; x < right; x += 8) {
      canvas.drawLine(Offset(x, avgY), Offset(math.min(x + 4, right), avgY), dash);
    }
    final TextPainter avgText = _label(averageLabel, AppColors.textMuted);
    final double avgLabelY = (avgY - avgText.height - 2).clamp(0, size.height - avgText.height);
    final Rect avgRect = Rect.fromLTWH(right - avgText.width - 6, avgLabelY - 1, avgText.width + 6, avgText.height + 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(avgRect, const Radius.circular(4)),
      Paint()..color = AppColors.surface.withValues(alpha: 0.85),
    );
    avgText.paint(canvas, Offset(avgRect.left + 3, avgLabelY));

    if (reveal < 1) return;

    // Best: neutral dot with a 2 px surface ring and its value above.
    final Offset best = points[bestIndex];
    _dot(canvas, best, AppColors.text, 4);
    final TextPainter bestText = _label(bestLabel, AppColors.text);
    final double bx = (best.dx - bestText.width / 2).clamp(0, size.width - bestText.width);
    final double by = math.max(0, best.dy - bestText.height - 6);
    if (!avgRect.overlaps(Rect.fromLTWH(bx, by, bestText.width, bestText.height))) {
      bestText.paint(canvas, Offset(bx, by));
    }

    final int? sel = selected;
    if (sel != null) {
      final Offset p = points[sel];
      canvas.drawLine(
        Offset(p.dx, top - 6),
        Offset(p.dx, bottom),
        Paint()
          ..color = AppColors.textMuted.withValues(alpha: 0.6)
          ..strokeWidth = 1,
      );
      _dot(canvas, p, AppColors.accent, 5.5);
    } else {
      _dot(canvas, points.last, AppColors.accent, 5);
    }
  }

  TextPainter _label(String text, Color color) => TextPainter(
    text: TextSpan(
      text: text,
      style: AppText.numberSmall.copyWith(fontSize: 11 * labelScale, color: color),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  void _dot(Canvas canvas, Offset c, Color color, double r) {
    canvas.drawCircle(c, r + 2, Paint()..color = AppColors.surface);
    canvas.drawCircle(c, r, Paint()..color = color);
  }

  @override
  bool shouldRepaint(TrendPainter old) =>
      old.reveal != reveal ||
      old.selected != selected ||
      old.bestIndex != bestIndex ||
      old.average != average ||
      old.averageLabel != averageLabel ||
      old.bestLabel != bestLabel ||
      old.labelScale != labelScale ||
      !_sameValues(old.values, values);

  static bool _sameValues(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
