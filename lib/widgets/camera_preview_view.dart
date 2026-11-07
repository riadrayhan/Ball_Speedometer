import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../services/fake_speed_channel.dart';
import '../services/speed_channel.dart';

/// The live camera preview.
///
/// Normally an [AndroidView] (Texture Layer Hybrid Composition) hosting the
/// native CameraX PreviewView registered as
/// `com.riad.ball_speedometer/camera_preview`; [onCreated] receives the
/// platform view id once the native view exists; start the camera after it.
///
/// With [demo] (Demo mode, widget tests) it shows an animated night-pitch
/// illustration whose marks match `DemoScene` / `FakeSpeedChannel`, and calls
/// [onCreated] with `-1` after the first frame. The demo animation repeats
/// forever, so tests must use `pump(duration)` rather than `pumpAndSettle()`.
///
/// Size it with the `viewAspect` from `startCamera` (e.g. in an [AspectRatio]);
/// overlays use the same view-normalized coordinates as the channel.
class CameraPreviewView extends StatefulWidget {
  const CameraPreviewView({super.key, required this.onCreated, this.demo = false});

  final ValueChanged<int> onCreated;
  final bool demo;

  /// Platform view id passed to [onCreated] in demo mode.
  static const int demoViewId = -1;

  @override
  State<CameraPreviewView> createState() => _CameraPreviewViewState();
}

class _CameraPreviewViewState extends State<CameraPreviewView> {
  @override
  void initState() {
    super.initState();
    if (widget.demo) _announceDemo();
  }

  @override
  void didUpdateWidget(CameraPreviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.demo && !oldWidget.demo) _announceDemo();
  }

  void _announceDemo() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.demo) widget.onCreated(CameraPreviewView.demoViewId);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.demo) return const DemoPitchView();
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const ColoredBox(color: Colors.black);
    }
    return AndroidView(
      viewType: MethodChannelSpeedChannel.previewViewType,
      layoutDirection: TextDirection.ltr,
      creationParams: const <String, Object?>{},
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: widget.onCreated,
    );
  }
}

/// Animated, stylized side-on cricket pitch under floodlights (Demo mode).
class DemoPitchView extends StatefulWidget {
  const DemoPitchView({super.key});

  @override
  State<DemoPitchView> createState() => _DemoPitchViewState();
}

class _DemoPitchViewState extends State<DemoPitchView> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _DemoPitchPainter(_controller),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _DemoPitchPainter extends CustomPainter {
  _DemoPitchPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  static const double _horizon = 0.47;
  static final List<Offset> _crowd = _seededCrowd();

  static List<Offset> _seededCrowd() {
    final math.Random random = math.Random(7);
    return <Offset>[
      for (int i = 0; i < 260; i++) Offset(random.nextDouble(), 0.38 + random.nextDouble() * 0.085),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double t = animation.value;
    final Rect full = Offset.zero & size;

    // Night sky.
    canvas.drawRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF03050A), Color(0xFF0A1322), Color(0xFF13243B)],
          stops: <double>[0, 0.32, _horizon],
        ).createShader(full),
    );

    // Floodlights: towers, lamp banks, glow and beams.
    for (final double x in <double>[0.08, 0.36, 0.64, 0.92]) {
      final double flicker = 0.85 + 0.15 * math.sin((t * 2 + x * 3) * 2 * math.pi);
      final Offset lamp = Offset(x * w, h * 0.12);
      canvas.drawLine(
        Offset(x * w, h * _horizon * 0.86),
        lamp,
        Paint()
          ..color = const Color(0xFF1B2636)
          ..strokeWidth = math.max(1.5, w * 0.004),
      );
      canvas.drawCircle(
        lamp,
        w * 0.11,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              const Color(0xFFE8F6FF).withValues(alpha: 0.30 * flicker),
              const Color(0xFF33D6FF).withValues(alpha: 0.06 * flicker),
              Colors.transparent,
            ],
            stops: const <double>[0, 0.4, 1],
          ).createShader(Rect.fromCircle(center: lamp, radius: w * 0.11)),
      );
      final RRect bank = RRect.fromRectAndRadius(
        Rect.fromCenter(center: lamp, width: w * 0.04, height: h * 0.022),
        const Radius.circular(2),
      );
      canvas.drawRRect(bank, Paint()..color = const Color(0xFFF4FBFF).withValues(alpha: 0.9 * flicker));
      final Path beam = Path()
        ..moveTo(lamp.dx - w * 0.015, lamp.dy)
        ..lineTo(lamp.dx + w * 0.015, lamp.dy)
        ..lineTo(w * 0.5 + (x - 0.5) * w * 0.3 + w * 0.12, h * 0.95)
        ..lineTo(w * 0.5 + (x - 0.5) * w * 0.3 - w * 0.12, h * 0.95)
        ..close();
      canvas.drawPath(beam, Paint()..color = const Color(0xFFDFF4FF).withValues(alpha: 0.025 * flicker));
    }

    // Stands with a faint crowd.
    canvas.drawRect(
      Rect.fromLTRB(0, h * 0.37, w, h * _horizon),
      Paint()..color = const Color(0xFF0A0F17),
    );
    final Paint crowd = Paint();
    for (int i = 0; i < _crowd.length; i++) {
      final Offset p = _crowd[i];
      final double twinkle = 0.35 + 0.25 * math.sin((t * 3 + i * 0.37) * 2 * math.pi);
      crowd.color = (i % 5 == 0 ? AppColors.accentCyan : const Color(0xFF9AA7B6)).withValues(alpha: 0.12 * twinkle);
      canvas.drawCircle(Offset(p.dx * w, p.dy * h), math.max(0.8, w * 0.0018), crowd);
    }

    // Outfield with mowing stripes.
    final Rect field = Rect.fromLTRB(0, h * _horizon, w, h);
    canvas.drawRect(
      field,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF14512F), Color(0xFF0D3A22), Color(0xFF07241A)],
        ).createShader(field),
    );
    final Paint stripe = Paint()..color = Colors.white.withValues(alpha: 0.025);
    for (int i = -2; i < 12; i++) {
      final double x0 = i * w * 0.12;
      final Path band = Path()
        ..moveTo(x0, h * _horizon)
        ..lineTo(x0 + w * 0.06, h * _horizon)
        ..lineTo(x0 + w * 0.06 - w * 0.10, h)
        ..lineTo(x0 - w * 0.10, h)
        ..close();
      canvas.drawPath(band, stripe);
    }

    // Pitch strip (side-on: a thin band) with creases.
    const Offset a = DemoScene.markStart;
    const Offset b = DemoScene.markEnd;
    final double groundY = a.dy * h;
    final double pxPerM = (b.dx - a.dx) * w / 20.12;
    final Rect strip = Rect.fromLTRB((a.dx - 0.05) * w, groundY - h * 0.03, (b.dx + 0.05) * w, groundY + h * 0.04);
    canvas.drawRRect(
      RRect.fromRectAndRadius(strip, Radius.circular(h * 0.01)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFA89A6C), Color(0xFF7E7250)],
        ).createShader(strip),
    );
    final Paint crease = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = math.max(1, h * 0.003);
    for (final double x in <double>[a.dx * w, b.dx * w]) {
      canvas.drawLine(Offset(x, strip.top + 1), Offset(x, strip.bottom - 1), crease);
    }
    for (final double x in <double>[a.dx * w + 1.22 * pxPerM, b.dx * w - 1.22 * pxPerM]) {
      canvas.drawLine(Offset(x - h * 0.012, strip.top + 1), Offset(x + h * 0.012, strip.bottom - 1), crease);
    }

    // Stumps at both marks (0.71 m tall), with bails.
    final double stumpH = 0.71 * pxPerM;
    final Paint stump = Paint()
      ..color = const Color(0xFFF2E6C9)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.4, w * 0.0028);
    for (final double x in <double>[a.dx * w, b.dx * w]) {
      for (final double dx in <double>[-0.09, 0, 0.09]) {
        final double sx = x + dx * pxPerM;
        canvas.drawLine(Offset(sx, groundY), Offset(sx, groundY - stumpH), stump);
      }
      canvas.drawLine(
        Offset(x - 0.11 * pxPerM, groundY - stumpH - 1.5),
        Offset(x + 0.11 * pxPerM, groundY - stumpH - 1.5),
        stump,
      );
      canvas.drawCircle(
        Offset(x, groundY),
        pxPerM * 0.5,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.25)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, pxPerM * 0.3),
      );
    }

    // Drifting haze.
    final double hazeX = (t * 1.4 - 0.2) * w;
    canvas.drawRect(
      full,
      Paint()
        ..shader = RadialGradient(
          center: Alignment((hazeX / w) * 2 - 1, -0.1),
          radius: 0.9,
          colors: <Color>[Colors.white.withValues(alpha: 0.035), Colors.transparent],
        ).createShader(full),
    );

    // Vignette.
    canvas.drawRect(
      full,
      Paint()
        ..shader = RadialGradient(
          radius: 1.1,
          colors: <Color>[Colors.transparent, Colors.black.withValues(alpha: 0.55)],
          stops: const <double>[0.55, 1],
        ).createShader(full),
    );
  }

  @override
  bool shouldRepaint(_DemoPitchPainter oldDelegate) => oldDelegate.animation != animation;
}
