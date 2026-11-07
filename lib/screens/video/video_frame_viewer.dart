import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/calibration.dart';
import '../../widgets/glass_panel.dart';
import '../../widgets/track_overlay.dart';
import 'frame_geometry.dart';
import 'video_strings.dart';

/// A zoomable (pinch, up to 8x) video frame with overlays.
///
/// * The frame is "contain"-fitted in the box this widget gets; taps are
///   mapped back through the zoom transform to frame-normalized coordinates
///   and reported with [onTapFrame] (null disables tapping).
/// * [marks] are drawn in screen space so they stay crisp and small at any
///   zoom; [track] is drawn on the frame and zooms with it.
/// * While [loading] the previous frame stays visible (gapless).
class VideoFrameViewer extends StatefulWidget {
  const VideoFrameViewer({
    super.key,
    required this.bytes,
    required this.frameAspect,
    required this.frameIndex,
    this.loading = false,
    this.errorText,
    this.onRetry,
    this.marks = const <CalibrationPoint>[],
    this.track = const <Offset>[],
    this.bounceIndex,
    this.onTapFrame,
    this.badge,
  });

  /// Encoded frame (JPEG / PNG); null before the first frame arrives.
  final Uint8List? bytes;

  /// Upright frame width / height.
  final double frameAspect;
  final int frameIndex;
  final bool loading;
  final String? errorText;
  final VoidCallback? onRetry;
  final List<CalibrationPoint> marks;
  final List<Offset> track;
  final int? bounceIndex;
  final ValueChanged<Offset>? onTapFrame;

  /// Small widget in the top-left corner (e.g. the frame-rate chip).
  final Widget? badge;

  @override
  State<VideoFrameViewer> createState() => _VideoFrameViewerState();
}

class _VideoFrameViewerState extends State<VideoFrameViewer> {
  final TransformationController _transform = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  void _onTransform() {
    final bool zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  @override
  void didUpdateWidget(VideoFrameViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final Uint8List? previous = oldWidget.bytes;
    if (previous != null && !identical(previous, widget.bytes)) {
      // Each frame is a new MemoryImage; drop the decoded previous one once the
      // new frame is laid out so scrubbing does not fill the image cache.
      WidgetsBinding.instance.addPostFrameCallback((_) => _evict(previous));
    }
  }

  static void _evict(Uint8List bytes) => PaintingBinding.instance.imageCache.evict(MemoryImage(bytes));

  @override
  void dispose() {
    final Uint8List? bytes = widget.bytes;
    if (bytes != null) _evict(bytes);
    _transform
      ..removeListener(_onTransform)
      ..dispose();
    super.dispose();
  }

  void _resetZoom() => _transform.value = Matrix4.identity();

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Uint8List? bytes = widget.bytes;
    final ValueChanged<Offset>? onTap = widget.onTapFrame;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size viewport = constraints.biggest;
        final Rect frameRect = FrameGeometry.containRect(viewport, widget.frameAspect);
        Widget scene = SizedBox.fromSize(
          size: viewport,
          child: Stack(
            children: <Widget>[
              Positioned.fromRect(
                rect: frameRect,
                child: bytes == null
                    ? const ColoredBox(color: AppColors.surface)
                    : Image.memory(
                        bytes,
                        fit: BoxFit.fill,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.medium,
                        excludeFromSemantics: true,
                      ),
              ),
              if (widget.track.isNotEmpty)
                Positioned.fromRect(
                  rect: frameRect,
                  child: TrackOverlay(points: widget.track, bounceIndex: widget.bounceIndex),
                ),
            ],
          ),
        );
        scene = InteractiveViewer(
          transformationController: _transform,
          minScale: 1,
          maxScale: 8,
          clipBehavior: Clip.none,
          child: scene,
        );
        // Always mounted (callback only toggled) so the zoomable subtree is never re-created.
        scene = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTap == null
              ? null
              : (TapUpDetails details) {
                  final Offset? point = FrameGeometry.viewportToFrame(
                      details.localPosition, _transform.value, viewport, widget.frameAspect);
                  if (point != null) onTap(point);
                },
          child: scene,
        );
        return ClipRRect(
          borderRadius: AppRadii.cardRadius,
          child: DecoratedBox(
            decoration: const BoxDecoration(color: Colors.black),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Semantics(
                  image: true,
                  label: widget.frameIndex >= 0 ? l10n.videoFrameSemantics(widget.frameIndex) : null,
                  hint: onTap == null ? null : l10n.videoTapToMarkSemantics,
                  child: scene,
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: _MarksPainter(
                      marks: widget.marks,
                      transform: _transform,
                      frameAspect: widget.frameAspect,
                    ),
                  ),
                ),
                if (widget.badge case final Widget badge)
                  Positioned(top: AppSpacing.sm, left: AppSpacing.sm, child: IgnorePointer(child: badge)),
                if (widget.loading && widget.errorText == null)
                  const Positioned(
                    top: AppSpacing.sm,
                    right: AppSpacing.sm,
                    child: IgnorePointer(child: _LoadingDot()),
                  ),
                if (widget.errorText case final String error)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: GlassPanel(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
                        borderRadius: AppRadii.chipRadius,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(Icons.broken_image_outlined, color: AppColors.warning, size: 20),
                            const SizedBox(width: AppSpacing.sm),
                            Flexible(child: Text(error, style: AppText.body)),
                            if (widget.onRetry != null)
                              TextButton(onPressed: widget.onRetry, child: Text(l10n.retry)),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_zoomed)
                  Positioned(
                    right: AppSpacing.xs,
                    bottom: AppSpacing.xs,
                    child: IconButton(
                      tooltip: l10n.videoResetZoom,
                      onPressed: _resetZoom,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.glassFill,
                        side: const BorderSide(color: AppColors.outline),
                      ),
                      icon: const Icon(Icons.zoom_out_map_rounded, size: 20),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LoadingDot extends StatelessWidget {
  const _LoadingDot();

  @override
  Widget build(BuildContext context) {
    return const GlassPanel(
      padding: EdgeInsets.all(6),
      borderRadius: AppRadii.pillRadius,
      blur: 8,
      child: SizedBox.square(
        dimension: 14,
        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.text),
      ),
    );
  }
}

/// Calibration marks in viewport space: crosshair rings, a baseline between
/// the marks and a distance label, constant size at any zoom.
class _MarksPainter extends CustomPainter {
  _MarksPainter({required this.marks, required this.transform, required this.frameAspect})
      : super(repaint: transform);

  final List<CalibrationPoint> marks;
  final TransformationController transform;
  final double frameAspect;

  @override
  void paint(Canvas canvas, Size size) {
    if (marks.isEmpty || size.isEmpty) return;
    final List<Offset> points = <Offset>[
      for (final CalibrationPoint m in marks) FrameGeometry.frameToViewport(m.position, transform.value, size, frameAspect),
    ];
    if (points.length >= 2) {
      canvas.drawLine(
        points.first,
        points.last,
        Paint()
          ..strokeWidth = 1.5
          ..color = AppColors.text.withValues(alpha: 0.55),
      );
    }
    for (int i = 0; i < points.length; i++) {
      _paintMark(canvas, points[i], marks[i].meters);
    }
  }

  void _paintMark(Canvas canvas, Offset c, double meters) {
    const double r = 11;
    canvas.drawCircle(c, r + 2, Paint()..color = Colors.black.withValues(alpha: 0.35));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.accentCyan,
    );
    final Paint hair = Paint()
      ..strokeWidth = 1.2
      ..color = AppColors.accentCyan;
    const double gap = 3.5;
    for (final Offset dir in const <Offset>[Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
      canvas.drawLine(c + dir * gap, c + dir * (r - 2), hair);
    }
    canvas.drawCircle(c, 1.6, Paint()..color = AppColors.text);

    final TextPainter label = TextPainter(
      text: TextSpan(
        text: '${_meters(meters)} m',
        style: AppText.numberSmall.copyWith(fontSize: 13, color: AppColors.onAccent, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final Rect pill = Rect.fromCenter(
      center: c + Offset(0, r + 6 + label.height / 2 + 3),
      width: label.width + 12,
      height: label.height + 6,
    );
    canvas.drawRRect(RRect.fromRectAndRadius(pill, const Radius.circular(8)), Paint()..color = AppColors.accentCyan);
    label.paint(canvas, Offset(pill.center.dx - label.width / 2, pill.center.dy - label.height / 2));
  }

  static String _meters(double m) {
    final String text = L10n.formatLatinNumber(m, decimals: 2);
    return text.endsWith('.00') ? text.substring(0, math.max(0, text.length - 3)) : text;
  }

  @override
  bool shouldRepaint(_MarksPainter oldDelegate) =>
      !listEquals(oldDelegate.marks, marks) ||
      oldDelegate.frameAspect != frameAspect ||
      oldDelegate.transform != transform;
}
