import 'package:flutter/widgets.dart';

/// Maps between the zoomable frame viewer's viewport and frame-normalized
/// coordinates (0..1 inside the displayed upright frame, x right, y down),
/// the coordinate space used by marks, tracks and the platform channel.
///
/// The viewer lays the frame out "contain"-fitted and centred in a scene of
/// the viewport's size; an `InteractiveViewer` then applies [transform]
/// (its `TransformationController.value`) to that scene.
abstract final class FrameGeometry {
  /// The rect a frame of [aspect] (width / height) occupies when fitted
  /// inside [viewport] and centred.
  static Rect containRect(Size viewport, double aspect) {
    if (viewport.isEmpty || !aspect.isFinite || aspect <= 0) return Offset.zero & viewport;
    final double viewportAspect = viewport.width / viewport.height;
    final Size size = aspect >= viewportAspect
        ? Size(viewport.width, viewport.width / aspect)
        : Size(viewport.height * aspect, viewport.height);
    return Offset((viewport.width - size.width) / 2, (viewport.height - size.height) / 2) & size;
  }

  /// The frame-normalized position under [viewportPoint] (e.g. a tap's local
  /// position on the viewer), or null when it falls outside the frame.
  static Offset? viewportToFrame(Offset viewportPoint, Matrix4 transform, Size viewport, double aspect) {
    final Matrix4? inverse = Matrix4.tryInvert(transform);
    if (inverse == null) return null;
    final Offset scene = MatrixUtils.transformPoint(inverse, viewportPoint);
    final Rect frame = containRect(viewport, aspect);
    if (frame.isEmpty) return null;
    final Offset n = Offset((scene.dx - frame.left) / frame.width, (scene.dy - frame.top) / frame.height);
    const double epsilon = 1e-9;
    if (n.dx < -epsilon || n.dy < -epsilon || n.dx > 1 + epsilon || n.dy > 1 + epsilon) return null;
    return Offset(n.dx.clamp(0.0, 1.0), n.dy.clamp(0.0, 1.0));
  }

  /// Where the frame-normalized [point] appears in the viewport.
  static Offset frameToViewport(Offset point, Matrix4 transform, Size viewport, double aspect) {
    final Rect frame = containRect(viewport, aspect);
    final Offset scene = Offset(frame.left + point.dx * frame.width, frame.top + point.dy * frame.height);
    return MatrixUtils.transformPoint(transform, scene);
  }
}
