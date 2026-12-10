import 'dart:async';
import 'dart:math' as math;

import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/speed_event.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/live/live_hud.dart';
import 'package:ball_speedometer/screens/live/live_screen.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/widgets/camera_preview_view.dart';
import 'package:ball_speedometer/widgets/track_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';

/// Short pumps: the demo pitch and the armed gauge animate forever, so
/// `pumpAndSettle` would time out.
Future<void> _settle(WidgetTester tester, [Duration total = const Duration(milliseconds: 600)]) async {
  const int steps = 6;
  for (int i = 0; i < steps; i++) {
    await tester.pump(total ~/ steps);
  }
}

Future<void> _tapMark(WidgetTester tester, Offset normalized) async {
  final Rect preview = tester.getRect(find.byType(CameraPreviewView));
  await tester.tapAt(preview.topLeft + Offset(normalized.dx * preview.width, normalized.dy * preview.height));
  await tester.pump();
}

/// Records SystemChrome calls (orientation, immersive mode).
List<MethodCall> _recordPlatformCalls(WidgetTester tester) {
  final List<MethodCall> calls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
    calls.add(call);
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}

Future<void> _calibrate(WidgetTester tester, {String confirm = 'Confirm'}) async {
  await _tapMark(tester, DemoScene.markStart);
  await _tapMark(tester, DemoScene.markEnd);
  await tester.tap(find.text(confirm));
  await _settle(tester);
}

/// Opens the session sheet by tapping the speed meter.
Future<void> _openSession(WidgetTester tester) async {
  await tester.tap(find.byType(LiveGaugePanel));
  await _settle(tester);
}

Future<Map<String, Object?>?> _deliver(WidgetTester tester, FakeSpeedChannel channel) async {
  final Future<Map<String, Object?>?> delivery = channel.emitDemoDelivery();
  await _settle(tester, const Duration(seconds: 2));
  return delivery;
}

void main() {
  testWidgets('demo mode: calibrate on the marks, measure a delivery, discard and undo', (WidgetTester tester) async {
    final List<MethodCall> platform = _recordPlatformCalls(tester);
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);

    expect(
      platform.any((MethodCall c) =>
          c.method == 'SystemChrome.setPreferredOrientations' &&
          (c.arguments as List<Object?>).contains('DeviceOrientation.landscapeLeft')),
      isTrue,
    );
    expect(h.channel.cameraRunning, isTrue);
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('STEP 1 OF 2'), findsOneWidget);
    expect(find.text("Tap the base of the bowler's stumps"), findsOneWidget);
    expect(find.text('Stumps to stumps · 20.12 m'), findsOneWidget);

    await _tapMark(tester, DemoScene.markStart);
    expect(find.text("Tap the base of the batter's stumps"), findsOneWidget);
    await _tapMark(tester, DemoScene.markEnd);
    expect(find.text('CHECK AND CONFIRM'), findsOneWidget);

    await tester.tap(find.text('Confirm'));
    await _settle(tester);
    expect(h.channel.detectionEnabled, isTrue);
    expect(h.channel.calibrationPoints, hasLength(2));
    // The measuring view is the meter, the track and two icons: no instructions, no setup text.
    expect(find.byType(LiveGaugePanel), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
    expect(find.byTooltip('Recalibrate'), findsOneWidget);
    expect(find.text("Tap the base of the batter's stumps"), findsNothing);
    expect(find.text('Cricket bowling'), findsNothing);
    expect(find.byType(LiveStatusPill), findsNothing);

    final Future<Map<String, Object?>?> delivery = h.channel.emitDemoDelivery();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('TRACKING'), findsOneWidget);
    await _settle(tester, const Duration(seconds: 2));
    expect(await delivery, isNotNull);
    await tester.pump();

    expect(h.history.length, 1);
    final Measurement m = h.history.items.single;
    expect(h.speech.spoken, hasLength(1));
    expect(find.bySemanticsLabel(RegExp('^Speed: [0-9]')), findsOneWidget);
    expect(find.text('READY'), findsNothing, reason: 'the meter names the pace of the result');

    // Tag and discard live behind the meter, in the session sheet.
    await _openSession(tester);
    expect(find.text('This session'), findsOneWidget);
    expect(find.byTooltip('Tag player'), findsOneWidget);
    await tester.tap(find.byTooltip('Discard'));
    await _settle(tester);
    expect(h.history.isEmpty, isTrue);
    expect(find.text('Result discarded'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(h.history.byId(m.id), isNotNull);
    Navigator.of(tester.element(find.text('This session'))).pop();
    await _settle(tester);

    // After the result moment the meter is armed again and keeps the last value.
    await _settle(tester, const Duration(seconds: 5));
    expect(find.text('TRACKING'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^Speed: [0-9]')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    expect(h.channel.cameraRunning, isFalse);
    expect(
      platform.lastWhere((MethodCall c) => c.method == 'SystemChrome.setPreferredOrientations').arguments,
      <String>['DeviceOrientation.portraitUp'],
    );
  });

  testWidgets('permanently denied permission offers Open settings', (WidgetTester tester) async {
    final TestHarness h = TestHarness(
      channel: FakeSpeedChannel(autoDeliver: false, permission: CameraPermissionStatus.permanentlyDenied),
    );
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.footballKick));
    await _settle(tester);
    expect(find.text('Camera access needed'), findsOneWidget);
    expect(find.byType(CameraPreviewView), findsNothing);
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(h.channel.calls, contains('openAppSettings'));
    expect(h.channel.calls, isNot(contains('startCamera')));
  });

  testWidgets('fits a 640×360 phone in Bangla at 1.3× text through calibration and a result', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final TestHarness h = TestHarness(
      settings: AppSettings(onboardingDone: true, demoMode: true, language: AppLanguage.bn),
    );
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('বোলারের প্রান্তের স্টাম্পের গোড়ায় ট্যাপ করুন'), findsOneWidget);

    await _calibrate(tester, confirm: 'নিশ্চিত করুন');
    expect(tester.takeException(), isNull);
    expect(find.text('প্রস্তুত'), findsOneWidget);

    await _deliver(tester, h.channel);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(h.history.length, 1);
    await _openSession(tester);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('বাদ দিন'), findsOneWidget);
    Navigator.of(tester.element(find.text('এই সেশন'))).pop();

    await _settle(tester, const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the sport title once (football)', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.footballKick));
    await _settle(tester);
    expect(find.text('Football kick'), findsOneWidget);
    expect(find.text('Penalty spot to goal line · 11 m'), findsOneWidget);
    expect(find.text('Tap the penalty spot'), findsOneWidget);
  });

  testWidgets('leaving during startup leaves nothing running', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const SizedBox());
    final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const LiveScreen(sport: Sport.cricketThrow))));
    await tester.pump();
    navigator.pop();
    await tester.pump();
    await _settle(tester, const Duration(seconds: 1));
    expect(find.byType(LiveScreen), findsNothing);
    expect(h.channel.cameraRunning, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('camera options change the frame rate and restart the camera', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    final int starts = h.channel.calls.where((String c) => c == 'startCamera').length;

    await tester.tap(find.byTooltip('Camera options'));
    await _settle(tester);
    expect(find.text('Motion-freeze shutter'), findsOneWidget);
    final Finder fps120 = find.widgetWithText(SegmentedButton<int>, '120');
    expect(fps120, findsOneWidget);
    await tester.tap(find.text('30'));
    await _settle(tester);
    expect(h.settings.settings.targetFps, 30);
    expect(h.channel.calls.where((String c) => c == 'startCamera').length, starts + 1);
    expect(h.channel.cameraConfig.targetFps, 30);
  });

  testWidgets('the session sheet picks or adds the current player', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    await _calibrate(tester);
    await _openSession(tester);
    expect(find.text('No results yet'), findsOneWidget);
    await tester.tap(find.text('Player'));
    await _settle(tester);
    expect(find.text('Choose player'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Shakib');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await _settle(tester);
    expect(h.settings.players, <String>['Shakib']);
    expect(h.settings.currentPlayer, 'Shakib');
    expect(find.text('Shakib'), findsOneWidget, reason: 'the sheet shows the new current player');
  });

  testWidgets('dragging a handle moves its mark without the finger covering it', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    await _tapMark(tester, DemoScene.markStart);
    await _tapMark(tester, DemoScene.markEnd);
    await _settle(tester, const Duration(milliseconds: 200));

    final Rect preview = tester.getRect(find.byType(CameraPreviewView));
    final Offset mark = preview.topLeft + Offset(DemoScene.markEnd.dx * preview.width, DemoScene.markEnd.dy * preview.height);
    final Offset handle = tester.getCenter(find.bySemanticsLabel(RegExp('^Mark 2')));
    expect((handle - mark).distance, closeTo(64, 0.5), reason: 'the handle sits beside the mark');
    // It is not under the bottom bar.
    final Rect bar = tester.getRect(find.ancestor(of: find.text('Confirm'), matching: find.byType(Row)).last);
    expect(handle.dy, lessThan(bar.top));

    final TestGesture drag = await tester.startGesture(handle);
    await drag.moveBy(const Offset(-20, 0));
    await tester.pump();
    await drag.moveBy(const Offset(-20, 6));
    await tester.pump();
    await drag.up();
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await _settle(tester);

    final Offset moved = h.channel.calibrationPoints!.last.position;
    expect(moved.dx, closeTo(DemoScene.markEnd.dx - 40 / preview.width, 1e-6));
    expect(moved.dy, closeTo(DemoScene.markEnd.dy + 6 / preview.height, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the meter moves off the detection band so the ball track stays visible', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    await _calibrate(tester);

    final Rect preview = tester.getRect(find.byType(CameraPreviewView));
    final List<Offset> roi = tester
        .widget<TrackOverlay>(find.byWidgetPredicate((Widget w) => w is TrackOverlay && w.roi.isNotEmpty))
        .roi;
    final Rect band = Rect.fromPoints(
      preview.topLeft + Offset(roi.map((Offset p) => p.dx).reduce(math.min) * preview.width, roi.map((Offset p) => p.dy).reduce(math.min) * preview.height),
      preview.topLeft + Offset(roi.map((Offset p) => p.dx).reduce(math.max) * preview.width, roi.map((Offset p) => p.dy).reduce(math.max) * preview.height),
    );
    final Rect meter = tester.getRect(find.byType(LiveGaugePanel));
    expect(meter.overlaps(band), isFalse, reason: 'meter $meter covers the band $band');
    expect(meter.width, greaterThanOrEqualTo(160));
  });

  testWidgets('a rejected track names the reason in the meter for a moment', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    await _calibrate(tester);

    h.channel.emitDemoRejection();
    await _settle(tester);
    expect(find.text('TOO SLOW'), findsOneWidget);
    expect(find.textContaining('ball in play'), findsNothing, reason: 'no explanations over the camera');
    await _settle(tester, const Duration(seconds: 5));
    expect(find.text('READY'), findsOneWidget);

    h.channel.emitDemoRejection(reason: RejectedEvent.wrongDirection);
    await _settle(tester);
    expect(find.text('WRONG WAY'), findsOneWidget);
    await _settle(tester, const Duration(seconds: 5));

    h.channel.emitDemoRejection(reason: 'somethingNew');
    await _settle(tester);
    expect(find.text('NOT MEASURED'), findsOneWidget);
  });

  testWidgets('recalibrating after a setup with a warning names the problem in the setup banner', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const LiveScreen(sport: Sport.cricketBowling));
    await _settle(tester);
    // Marks close together: the fake reports the ball as small and the baseline as short.
    await _tapMark(tester, const Offset(0.45, 0.7));
    await _tapMark(tester, const Offset(0.55, 0.7));
    await tester.tap(find.text('Confirm'));
    await _settle(tester);
    expect(find.byType(LiveGaugePanel), findsOneWidget);

    await tester.tap(find.byTooltip('Recalibrate'));
    await _settle(tester);
    expect(find.byType(LiveGaugePanel), findsNothing);
    expect(find.textContaining('zoom in'), findsOneWidget);
  });
}
