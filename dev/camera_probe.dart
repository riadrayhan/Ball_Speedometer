// Device quick-test for the native camera + vision pipeline (developer tool, not shipped).
// Run:  flutter run -t dev/camera_probe.dart -d <device>
// Tap the base of the bowler's stumps, then the base of the batter's stumps (20.12 m), then bowl.
// Long-press anywhere to toggle the developer readout.
import 'dart:async';

import 'package:ball_speedometer/core/theme.dart';
import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/speed_event.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/services/speed_channel.dart';
import 'package:ball_speedometer/widgets/camera_preview_view.dart';
import 'package:ball_speedometer/widgets/glass_panel.dart';
import 'package:ball_speedometer/widgets/speedometer_gauge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: buildAppTheme(), home: const ProbePage()));
}

void log(String s) => debugPrint('[PROBE] $s');

const double _pitchMeters = 20.12;

class ProbePage extends StatefulWidget {
  const ProbePage({super.key});

  @override
  State<ProbePage> createState() => _ProbePageState();
}

class _ProbePageState extends State<ProbePage> {
  final SpeedChannel channel = MethodChannelSpeedChannel();
  StreamSubscription<SpeedEvent>? sub;
  Timer? hintTimer;

  bool running = false;
  String? error;
  CameraStats? stats;
  final List<Offset> taps = <Offset>[];
  bool calibrated = false;
  bool choosingDistance = false;
  List<Offset> roi = <Offset>[];
  List<Offset> track = <Offset>[];
  bool tracking = false;

  double? speedKmh;
  double? marginKmh;
  final List<double> speeds = <double>[];
  String? hint;

  bool debug = false;
  String debugText = '';

  @override
  void initState() {
    super.initState();
    sub = channel.events.listen(onEvent, onError: (Object e) => log('event error $e'));
  }

  void showHint(String text) {
    hintTimer?.cancel();
    setState(() => hint = text);
    hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => hint = null);
    });
  }

  void onEvent(SpeedEvent e) {
    switch (e) {
      case CameraStateEvent(:final state, :final message):
        log('cameraState $state $message');
        setState(() {
          running = state == CameraState.running;
          if (state == CameraState.error) error = message ?? 'Camera error';
        });
      case StatsEvent(:final stats):
        setState(() {
          this.stats = stats;
          tracking = stats.tracking;
          debugText = 'fps ${stats.fps.toStringAsFixed(1)}  proc ${stats.processingMs.toStringAsFixed(1)} ms  '
              'luma ${stats.brightness.toStringAsFixed(0)}  1/${stats.exposureUs == null ? '-' : (1e6 / stats.exposureUs!).round()} s  '
              'ISO ${stats.iso ?? '-'}  freeze ${stats.motionFreeze}  note ${stats.exposureNote ?? '-'}  '
              'roll ${stats.rollDeg?.toStringAsFixed(1)}  pitch ${stats.pitchDeg?.toStringAsFixed(1)}';
        });
      case TrackEvent(:final points):
        setState(() => track = points);
      case MeasurementEvent(:final data):
        log('MEASUREMENT $data');
        final double? v = (data['speedKmh'] as num?)?.toDouble();
        if (v == null) return;
        HapticFeedback.heavyImpact();
        setState(() {
          speedKmh = v;
          marginKmh = (data['errorMarginKmh'] as num?)?.toDouble();
          speeds.add(v);
        });
      case RejectedEvent(:final reason, :final detail):
        log('rejected $reason $detail');
        showHint(switch (reason) {
          'lowConfidence' || 'poorFit' => 'No clear reading — keep the whole pitch in view, side-on',
          'tooSlow' => 'Too slow to be a delivery',
          'tooFast' => 'Not a ball (moved impossibly fast)',
          'wrongDirection' => 'Ball moved the wrong way — bowl from the first marker',
          'tooFewPoints' || 'shortSpan' => 'Ball seen too briefly — check light and framing',
          _ => 'No clear reading',
        });
      case VideoProgressEvent():
        break;
    }
  }

  Future<void> onCreated(int id) async {
    try {
      CameraPermissionStatus p = await channel.cameraPermissionStatus();
      if (p != CameraPermissionStatus.granted) p = await channel.requestCameraPermission();
      if (p != CameraPermissionStatus.granted) {
        setState(() => error = 'Camera permission is needed');
        return;
      }
      await channel.configureEngine(sport: Sport.cricketBowling, sensitivity: 0.5);
      final CameraStartResult r = await channel.startCamera(const CameraConfig());
      log('startCamera fps ${r.fps} ${r.resolution} manual ${r.manualExposureSupported}');
    } catch (e) {
      log('start failed $e');
      setState(() => error = 'Camera failed to start: $e');
    }
  }

  Future<void> onTap(TapUpDetails d, Size size) async {
    if (calibrated || choosingDistance) return;
    final Offset n = Offset(d.localPosition.dx / size.width, d.localPosition.dy / size.height);
    setState(() => taps.add(n));
    if (taps.length == 2) setState(() => choosingDistance = true);
  }

  Future<void> askCustomDistance() async {
    final TextEditingController c = TextEditingController();
    final double? m = await showDialog<double>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Distance between the two points'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'm', hintText: 'e.g. 5'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(c.text.replaceAll(',', '.'))),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (m != null && m >= 1.0 && m <= 60.0) await calibrate(m);
  }

  Future<void> calibrate(double meters) async {
    setState(() => choosingDistance = false);
    // A pitch distance means a delivery (≥ 30 km/h, bowler → batter only); any other distance is a
    // general test (≥ 10 km/h, either direction), e.g. a ball thrown across a room.
    final bool pitch = meters == _pitchMeters || meters == 17.68;
    await channel.configureEngine(
      sport: pitch ? Sport.cricketBowling : Sport.custom,
      sensitivity: 0.5,
      ballDiameterM: pitch ? null : 0.07,
    );
    try {
      final CalibrationResult r = await channel.setCalibration(<CalibrationPoint>[
        CalibrationPoint(taps[0], 0),
        CalibrationPoint(taps[1], meters),
      ]);
      log('calibration ok=${r.ok} err=${r.error} ball=${r.ballSizePx} warn=${r.warnings}');
      if (!r.ok) {
        setState(taps.clear);
        showHint(switch (r.error) {
          'axisTooVertical' => 'Move the phone to the side of the pitch, then tap again',
          'pointsTooClose' => 'Points too close — zoom out or move closer, then tap again',
          _ => 'Calibration failed (${r.error}) — tap again',
        });
        return;
      }
      setState(() {
        calibrated = true;
        roi = r.roi;
      });
      if (r.warnings.contains('ballTooSmall')) {
        showHint('Ball will look tiny (${r.ballSizePx.toStringAsFixed(1)} px) — move closer or zoom in');
      } else {
        showHint('Ready — bowl!');
      }
    } catch (e) {
      setState(taps.clear);
      showHint('Calibration failed: $e');
    }
  }

  Future<void> recalibrate() async {
    await channel.clearCalibration();
    setState(() {
      calibrated = false;
      choosingDistance = false;
      taps.clear();
      roi = <Offset>[];
      track = <Offset>[];
    });
  }

  @override
  void dispose() {
    hintTimer?.cancel();
    sub?.cancel();
    channel.stopCamera();
    super.dispose();
  }

  String get instruction {
    if (error != null) return error!;
    if (!running) return 'Starting camera…';
    if (!calibrated) {
      if (choosingDistance) return 'How far apart are the two points?';
      return taps.isEmpty
          ? 'Tap where the ball starts (bowler\'s stumps)'
          : 'Now tap where it ends (batter\'s stumps)';
    }
    if (tracking) return 'Tracking ball…';
    return 'Ready — bowl when set';
  }

  @override
  Widget build(BuildContext context) {
    final CameraStats? s = stats;
    final double? best = speeds.isEmpty ? null : speeds.reduce((double a, double b) => a > b ? a : b);
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
        final Size size = c.biggest;
        final double gaugeSize = (size.height * 0.62).clamp(160.0, 300.0);
        return Stack(children: <Widget>[
          Positioned.fill(child: CameraPreviewView(onCreated: onCreated)),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (TapUpDetails d) => onTap(d, size),
              onLongPress: () => setState(() => debug = !debug),
              child: CustomPaint(painter: _Overlay(taps, calibrated ? roi : const <Offset>[], track)),
            ),
          ),
          // Status line.
          Positioned(
            left: 16,
            top: 12,
            child: GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                Icon(
                  tracking ? Icons.radar : (calibrated ? Icons.check_circle : Icons.touch_app),
                  size: 18,
                  color: tracking ? AppColors.accentCyan : (calibrated ? AppColors.accent : AppColors.warning),
                ),
                const SizedBox(width: 8),
                Text(instruction, style: const TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                if (s != null && (s.tooDark || s.lowLight)) ...<Widget>[
                  const SizedBox(width: 10),
                  Icon(Icons.wb_twilight, size: 16, color: s.tooDarkForFastBalls ? AppColors.danger : AppColors.warning),
                  const SizedBox(width: 4),
                  Text(
                    s.tooDarkForFastBalls ? 'Too dark for fast balls' : 'Low light',
                    style: TextStyle(color: s.tooDarkForFastBalls ? AppColors.danger : AppColors.warning, fontSize: 13),
                  ),
                ],
              ]),
            ),
          ),
          if (calibrated)
            Positioned(
              left: 16,
              bottom: 16,
              child: TextButton.icon(
                onPressed: recalibrate,
                icon: const Icon(Icons.refresh),
                label: const Text('Re-calibrate'),
              ),
            ),
          // Speed panel.
          Positioned(
            right: 16,
            top: 12,
            bottom: 12,
            child: Center(
              child: GlassPanel(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  SpeedometerGauge(
                    valueKmh: speedKmh,
                    maxKmh: 180,
                    armed: calibrated && !tracking,
                    tracking: tracking,
                    size: gaugeSize,
                    caption: marginKmh == null ? null : '± ${marginKmh!.toStringAsFixed(1)} km/h',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    best == null ? 'Bowl to measure' : 'Best ${best.toStringAsFixed(1)}   •   Balls ${speeds.length}',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
            ),
          ),
          if (choosingDistance)
            Positioned(
              left: 16,
              top: 72,
              child: GlassPanel(
                padding: const EdgeInsets.all(12),
                child: Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                  FilledButton.tonal(onPressed: () => calibrate(_pitchMeters), child: const Text('Stumps to stumps  20.12 m')),
                  FilledButton.tonal(onPressed: () => calibrate(17.68), child: const Text('Crease to crease  17.68 m')),
                  FilledButton.tonal(onPressed: askCustomDistance, child: const Text('Other distance…')),
                  TextButton(onPressed: recalibrate, child: const Text('Re-tap')),
                ]),
              ),
            ),
          if (hint != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 20,
              child: Center(
                child: GlassPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(hint!, style: const TextStyle(color: AppColors.text, fontSize: 15)),
                ),
              ),
            ),
          if (debug)
            Positioned(
              left: 16,
              top: 64,
              child: Container(
                color: const Color(0xAA000000),
                padding: const EdgeInsets.all(6),
                child: Text(debugText, style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
        ]);
      }),
    );
  }
}

class _Overlay extends CustomPainter {
  _Overlay(this.taps, this.roi, this.track);
  final List<Offset> taps;
  final List<Offset> roi;
  final List<Offset> track;

  @override
  void paint(Canvas canvas, Size size) {
    Offset p(Offset n) => Offset(n.dx * size.width, n.dy * size.height);
    if (roi.length > 2) {
      canvas.drawPath(
        Path()..addPolygon(roi.map(p).toList(), true),
        Paint()
          ..color = const Color(0x3333D6FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    if (taps.length == 2) {
      canvas.drawLine(p(taps[0]), p(taps[1]), Paint()
        ..color = const Color(0x99C8FF2E)
        ..strokeWidth = 2);
    }
    for (final Offset t in taps) {
      canvas.drawCircle(p(t), 9, Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5);
      canvas.drawCircle(p(t), 2.5, Paint()..color = AppColors.accent);
    }
    for (int i = 0; i < track.length; i++) {
      final double a = (i + 1) / track.length;
      canvas.drawCircle(p(track[i]), 3 + 3 * a, Paint()..color = AppColors.danger.withValues(alpha: 0.35 + 0.65 * a));
    }
  }

  @override
  bool shouldRepaint(covariant _Overlay old) => true;
}
