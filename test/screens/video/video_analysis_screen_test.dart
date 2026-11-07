import 'dart:async';
import 'dart:math' as math;

import 'package:ball_speedometer/app_routes.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/models/video_info.dart';
import 'package:ball_speedometer/screens/video/video_analysis_screen.dart';
import 'package:ball_speedometer/screens/video/video_frame_viewer.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/services/video_picker.dart';
import 'package:ball_speedometer/state/video_analysis_controller.dart';
import 'package:ball_speedometer/widgets/track_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import 'video_test_support.dart';

Future<VideoPickResult> _pickClip() async => const VideoPickResult.picked('/storage/clip.mp4');

Future<void> _pumpScreen(WidgetTester tester, TestHarness h, {VideoPickFunction pick = _pickClip}) async {
  await h.pump(tester, VideoAnalysisScreen(sport: Sport.cricketBowling, pickVideo: pick));
  await tester.pump();
}

Future<void> _settle(WidgetTester tester, {int steps = 6}) async {
  for (int i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls the page's list until [finder] is built and on screen.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  final Finder list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
  if (finder.evaluate().isEmpty) {
    try {
      await tester.scrollUntilVisible(finder, 120, scrollable: list, maxScrolls: 60);
    } on StateError {
      await tester.scrollUntilVisible(finder, -120, scrollable: list, maxScrolls: 60);
    }
  }
  await tester.ensureVisible(finder);
  await tester.pump();
}

/// Taps "Choose a video" and waits for the workspace.
Future<void> _openClip(WidgetTester tester, {String label = 'Choose a video'}) async {
  await _reveal(tester, find.text(label));
  await tester.tap(find.text(label));
  await _settle(tester);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _tapFrameAt(WidgetTester tester, Offset normalized) async {
  final Rect r = tester.getRect(find.byType(VideoFrameViewer));
  await tester.tapAt(r.topLeft + Offset(r.width * normalized.dx, r.height * normalized.dy));
  await tester.pump();
}

/// Lays out the whole scrolling panel step by step, failing on any overflow.
Future<void> _walkList(WidgetTester tester) async {
  final Finder list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
  // Re-read the position each step: a Scrollable may replace it when dependencies change.
  ScrollPosition position() => tester.state<ScrollableState>(list).position;
  position().jumpTo(0);
  await tester.pump(const Duration(milliseconds: 50));
  expect(tester.takeException(), isNull);
  for (int i = 0; i < 80 && position().pixels < position().maxScrollExtent; i++) {
    final ScrollPosition p = position();
    p.jumpTo(math.min(p.pixels + 140, p.maxScrollExtent));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
  }
}

/// Manual mode on the open clip: release at frame 0, arrival at [frames].
Future<void> _markManual(WidgetTester tester, {required int frames}) async {
  await _tapVisible(tester, find.text('Manual'));
  await _settle(tester, steps: 4);
  await _tapVisible(tester, find.text('Mark this frame').first);
  for (int i = 0; i < frames ~/ 10; i++) {
    await tester.tap(find.byTooltip('Forward 10 frames'));
    await tester.pump();
  }
  for (int i = 0; i < frames % 10; i++) {
    await tester.tap(find.byTooltip('Next frame (hold to repeat)'));
    await tester.pump();
  }
  await _tapVisible(tester, find.text('Mark this frame').last);
  await _settle(tester, steps: 10);
}

void main() {
  testWidgets('empty state explains recording, then opens a clip and confirms its frame rate',
      (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);

    expect(find.text('Slow-motion video'), findsOneWidget);
    expect(find.text('Measure from a slow-motion video'), findsOneWidget);
    expect(find.text('HOW TO RECORD'), findsOneWidget);
    expect(find.text("1. Use your camera's Slow-motion mode"), findsOneWidget);
    expect(find.text('3. Keep the original clip'), findsOneWidget);

    await _openClip(tester);
    expect(h.channel.calls, contains('videoOpen'));
    expect(find.byType(VideoFrameViewer), findsOneWidget);
    expect(find.text('Recording frame rate'), findsOneWidget);
    expect(find.text('Found in the video: 240 fps (Android camera data).'), findsOneWidget);
    expect(find.text('Frame 0 / 479'), findsOneWidget);
    expect(find.text('240 fps · Check fps'), findsOneWidget);

    await _tapVisible(tester, find.text('Use 240 fps'));
    await _settle(tester, steps: 3);
    expect(find.text('Recording frame rate', skipOffstage: false), findsNothing);
    await _reveal(tester, find.text('240 fps · from the video'));
    expect(find.text('240 fps · from the video'), findsOneWidget);

    await tester.tap(find.byTooltip('Forward 10 frames'));
    await tester.pump();
    expect(find.text('Frame 10 / 479'), findsOneWidget);
    expect(find.textContaining('0:00.041'), findsOneWidget); // 10 frames at 240 fps
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto: tap two ground marks, analyse with progress, see the track, save', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);
    await _openClip(tester);
    await _tapVisible(tester, find.text('Use 240 fps'));
    await _settle(tester, steps: 3);

    expect(find.text("Tap the base of the bowler's stumps"), findsOneWidget);
    await _tapFrameAt(tester, DemoScene.markStart);
    expect(find.text("Tap the base of the batter's stumps"), findsOneWidget);
    await _tapFrameAt(tester, DemoScene.markEnd);
    expect(find.text('Both marks are set. Tap near a mark to move it.'), findsOneWidget);

    await _tapVisible(tester, find.text('Analyse video'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Analysing…'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await _settle(tester, steps: 20);

    expect(find.text('RESULT'), findsOneWidget);
    expect(find.text('Auto analysis'), findsOneWidget);
    expect(find.byType(TrackOverlay), findsOneWidget);
    expect(find.text('Frame 150 / 479'), findsOneWidget, reason: 'jumps to the first tracked frame');
    expect(find.text('First tracked frame · 150'), findsOneWidget);
    expect(h.speech.spoken, isNotEmpty, reason: 'the auto result is announced');

    await _tapVisible(tester, find.text('Save'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.history.length, 1);
    expect(h.history.items.single.source, MeasurementSource.video);
    expect(find.text('Saved to history'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual: mark release and arrival frames, speed with ± margin', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);
    await _openClip(tester);
    await _tapVisible(tester, find.text('Use 240 fps'));
    await _settle(tester, steps: 3);

    await _markManual(tester, frames: 109);
    expect(find.text('Manual marking'), findsOneWidget);
    // 17.68 m over 109 frames at 240 fps = 140.1 km/h, ±2.6 km/h.
    expect(find.text('140 ± 3 km/h'), findsOneWidget);
    expect(find.textContaining('109 frames apart', skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no overflow on a 360x640 phone at 1.3x text, in English and Bangla', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, demoMode: true));
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);
    await _walkList(tester);

    await _openClip(tester);
    await _walkList(tester); // with the frame-rate card
    await _tapVisible(tester, find.text('Use 240 fps'));
    await _settle(tester, steps: 3);

    // Auto result: gauge, every stat tile, jump buttons.
    await _tapFrameAt(tester, DemoScene.markStart);
    await _tapFrameAt(tester, DemoScene.markEnd);
    await _tapVisible(tester, find.text('Analyse video'));
    await _settle(tester, steps: 20);
    expect(find.text('Auto analysis', skipOffstage: false), findsOneWidget);
    await _walkList(tester);

    await _markManual(tester, frames: 12);
    expect(find.text('Manual marking', skipOffstage: false), findsOneWidget);
    await _walkList(tester);

    await h.settings.setLanguage(AppLanguage.bn);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('স্লো-মোশন ভিডিও'), findsOneWidget);
    expect(find.text('ম্যানুয়াল চিহ্ন', skipOffstage: false), findsOneWidget);
    await _walkList(tester);

    await _tapVisible(tester, find.text('স্বয়ংক্রিয়'));
    await tester.pump(const Duration(milliseconds: 400));
    await _walkList(tester);
    expect(find.text('অটো বিশ্লেষণ', skipOffstage: false), findsOneWidget);
  });

  testWidgets('Bangla intro and error states fit a small phone', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final TestHarness h = TestHarness(
      settings: AppSettings(onboardingDone: true, demoMode: true, language: AppLanguage.bn),
      channel: ConfigurableVideoChannel(info: reencodedInfo),
    );
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);
    expect(find.text('স্লো-মোশন ভিডিও থেকে গতি মাপুন'), findsOneWidget);
    await _walkList(tester);
    await _openClip(tester, label: 'ভিডিও বেছে নিন');
    expect(find.text('রেকর্ডিংয়ের ফ্রেম রেট'), findsOneWidget);
    await _walkList(tester);
  });

  testWidgets('unsupported devices are told Android 9 is needed', (WidgetTester tester) async {
    final TestHarness h = TestHarness(
      channel: ConfigurableVideoChannel(
        info: const VideoInfo(
          frameCount: 300,
          durationMs: 10000,
          width: 1280,
          height: 720,
          rotation: 0,
          fileFps: 30,
          timeStretched: false,
          supported: false,
        ),
      ),
    );
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);
    await _openClip(tester);
    expect(find.text('Android 9 or newer needed'), findsOneWidget);
    expect(find.text('Choose another video'), findsOneWidget);
  });

  testWidgets('a re-encoded clip asks for the rate and warns', (WidgetTester tester) async {
    final TestHarness h = TestHarness(channel: ConfigurableVideoChannel(info: reencodedInfo));
    addTearDown(h.dispose);
    await _pumpScreen(tester, h);
    await _openClip(tester);
    expect(find.text("The video doesn't say which frame rate it was recorded at. Choose the rate you used."),
        findsOneWidget);
    expect(find.textContaining('may have been trimmed, edited or sent through a messenger'), findsOneWidget);
    expect(find.text('Choose a frame rate'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '120 fps'));
    await tester.pump();
    expect(find.text('Use 120 fps'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picker errors are explained', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    VideoPickResult next = const VideoPickResult.failed('photo_access_denied');
    await _pumpScreen(tester, h, pick: () async => next);
    await _openClip(tester);
    expect(find.text('Allow access to your videos to choose a clip.'), findsOneWidget);
    expect(h.channel.calls, isNot(contains('videoOpen')));

    next = const VideoPickResult.picked('/clip.mp4');
    await _openClip(tester);
    expect(find.byType(VideoFrameViewer), findsOneWidget);
    next = const VideoPickResult.failed('unknown');
    await tester.tap(find.byTooltip('Choose another video'));
    await _settle(tester, steps: 3);
    expect(find.text('The gallery could not be opened. Please try again.'), findsOneWidget);
    expect(find.byType(VideoFrameViewer), findsOneWidget, reason: 'the open clip stays');
  });

  testWidgets('leaving with an unsaved result asks first, and leaving closes the video', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(
      tester,
      Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute<void>(
                builder: (_) => const VideoAnalysisScreen(sport: Sport.cricketBowling, pickVideo: _pickClip),
              )),
              child: const Text('open screen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open screen'));
    await _settle(tester, steps: 6);
    await _openClip(tester);
    await _tapVisible(tester, find.text('Use 240 fps'));
    await _settle(tester, steps: 3);
    await _markManual(tester, frames: 20);
    expect(find.text('Manual marking'), findsOneWidget);

    await tester.pageBack();
    await _settle(tester, steps: 4);
    expect(find.text('Discard this result?'), findsOneWidget);
    await tester.tap(find.text('Keep'));
    await _settle(tester, steps: 4);
    expect(find.byType(VideoAnalysisScreen), findsOneWidget);

    await tester.pageBack();
    await _settle(tester, steps: 4);
    await tester.tap(find.text('Discard'));
    await _settle(tester, steps: 8);
    expect(find.byType(VideoAnalysisScreen), findsNothing);
    expect(h.channel.calls.last, 'videoClose');
    expect(h.channel.openVideo, isNull);
    expect(h.history.isEmpty, isTrue);
  });
  testWidgets('opens through AppRoutes, settles, and closes the video when popped', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const Scaffold(body: SizedBox.expand()));
    final BuildContext context = tester.element(find.byType(Scaffold));
    unawaited(AppRoutes.openVideoAnalysis(context, sport: Sport.footballKick));
    await tester.pumpAndSettle();
    expect(find.byType(VideoAnalysisScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(find.byType(VideoAnalysisScreen), findsNothing);
    expect(h.channel.calls, contains('videoClose'));
  });
}
