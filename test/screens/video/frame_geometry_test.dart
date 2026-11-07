import 'package:ball_speedometer/screens/video/frame_geometry.dart';
import 'package:ball_speedometer/screens/video/video_panel_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FrameGeometry', () {
    test('contain-fits wide and tall frames, centred', () {
      const Size viewport = Size(320, 180);
      expect(FrameGeometry.containRect(viewport, 16 / 9), const Rect.fromLTWH(0, 0, 320, 180));
      // Portrait clip in a 16:9 box: pillar-boxed.
      final Rect tall = FrameGeometry.containRect(viewport, 9 / 16);
      expect(tall.height, 180);
      expect(tall.width, closeTo(101.25, 1e-9));
      expect(tall.left, closeTo((320 - 101.25) / 2, 1e-9));
      // Wider than the box: letter-boxed.
      final Rect wide = FrameGeometry.containRect(viewport, 2.4);
      expect(wide.width, 320);
      expect(wide.top, closeTo((180 - 320 / 2.4) / 2, 1e-9));
    });

    test('maps taps through the zoom transform and back', () {
      const Size viewport = Size(320, 180);
      final Matrix4 identity = Matrix4.identity();
      expect(FrameGeometry.viewportToFrame(const Offset(160, 90), identity, viewport, 16 / 9), const Offset(0.5, 0.5));

      // 4x zoom, panned so the scene point (240, 120) sits at the viewport centre.
      final Matrix4 zoom = Matrix4.identity()
        ..translateByDouble(160 - 240 * 4.0, 90 - 120 * 4.0, 0, 1)
        ..scaleByDouble(4.0, 4.0, 1, 1);
      final Offset? hit = FrameGeometry.viewportToFrame(const Offset(160, 90), zoom, viewport, 16 / 9);
      expect(hit!.dx, closeTo(240 / 320, 1e-9));
      expect(hit.dy, closeTo(120 / 180, 1e-9));

      for (final Offset p in const <Offset>[Offset(0.14, 0.7), Offset(0.86, 0.7), Offset(0.3, 0.2)]) {
        final Offset onScreen = FrameGeometry.frameToViewport(p, zoom, viewport, 16 / 9);
        final Offset back = FrameGeometry.viewportToFrame(onScreen, zoom, viewport, 16 / 9)!;
        expect(back.dx, closeTo(p.dx, 1e-9));
        expect(back.dy, closeTo(p.dy, 1e-9));
      }
    });

    test('taps on the letterbox are ignored', () {
      const Size viewport = Size(320, 180);
      expect(FrameGeometry.viewportToFrame(const Offset(10, 90), Matrix4.identity(), viewport, 9 / 16), isNull);
      final Offset? edge = FrameGeometry.viewportToFrame(const Offset(160, 0), Matrix4.identity(), viewport, 9 / 16);
      expect(edge, const Offset(0.5, 0));
    });
  });

  test('parseLocalizedNumber accepts Bangla digits and decimal commas', () {
    expect(parseLocalizedNumber('17.68'), 17.68);
    expect(parseLocalizedNumber(' ১৭.৬৮ '), 17.68);
    expect(parseLocalizedNumber('২৪০'), 240);
    expect(parseLocalizedNumber('20,12'), 20.12);
    expect(parseLocalizedNumber(''), isNull);
    expect(parseLocalizedNumber('abc'), isNull);
  });
}
