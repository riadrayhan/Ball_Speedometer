import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ball_speedometer/app_routes.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/history/history_strings.dart';
import 'package:ball_speedometer/screens/history/measurement_detail_screen.dart';
import 'package:ball_speedometer/screens/history/share_card.dart';
import 'package:ball_speedometer/screens/history/trajectory_view.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/widgets/confidence_badge.dart';
import 'package:ball_speedometer/widgets/speedometer_gauge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 7000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

/// Pumps a plain home page and pushes the detail page over it, so popping works.
Future<void> _openDetail(WidgetTester tester, TestHarness h, String id, {ResultCardSharer? sharer}) async {
  await h.pump(tester, const Scaffold(body: Center(child: Text('home'))));
  final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator));
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => MeasurementDetailScreen(measurementId: id, shareCardSharer: sharer),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Measurement _bare() => Measurement(
  id: 'bare',
  timestamp: DateTime(2026, 11, 2, 16, 5),
  sport: Sport.footballKick,
  source: MeasurementSource.video,
  speedKmh: 101.2,
  releaseSpeedKmh: 101.2,
  averageSpeedKmh: 97.5,
  confidence: 0.5,
  errorMarginKmh: 2.4,
  pointsUsed: 9,
  fps: 239.7,
  flightTimeMs: 1250,
  distanceM: 11,
);

void main() {
  testWidgets('renders hero gauge, pace, margin, confidence and every metric', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement(playerName: 'Rahim')]);
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    final SpeedometerGauge gauge = tester.widget(find.byType(SpeedometerGauge));
    expect(gauge.valueKmh, 132.4);
    expect(gauge.armed, isFalse);
    expect(gauge.tracking, isFalse);
    expect(gauge.caption, 'RELEASE SPEED');
    expect(find.text('Fast'), findsOneWidget);
    expect(find.text('±3 km/h'), findsOneWidget);
    final ConfidenceBadge badge = tester.widget(find.byType(ConfidenceBadge));
    expect(badge.confidence, 0.86);
    expect(badge.errorMarginKmh, closeTo(3.31, 1e-9));
    expect(find.textContaining('Clean track over a long part of the flight'), findsOneWidget);
    expect(find.textContaining('never exact'), findsOneWidget);

    expect(find.bySemanticsLabel('Release speed: 132 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('Average speed: 126 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('End speed: 119 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('After bounce: 103 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Flight time: 51[23] ms$')), findsOneWidget);
    expect(find.bySemanticsLabel('Distance: 18.90 m'), findsOneWidget);
    expect(find.bySemanticsLabel('Frame rate: 60 fps'), findsOneWidget);
    expect(find.bySemanticsLabel('Track points: 28'), findsOneWidget);
    expect(find.bySemanticsLabel('Release height: 2.15 m'), findsOneWidget);
    expect(find.text('Shown above'), findsOneWidget);
    expect(find.text('Just before the bounce'), findsOneWidget);

    final TrajectoryPainter painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((CustomPaint p) => p.painter)
        .whereType<TrajectoryPainter>()
        .single;
    expect(painter.points, hasLength(3));
    expect(painter.progress, 1);
    expect(find.text('Camera view · 3 tracked points'), findsOneWidget);
    expect(find.text('Rahim'), findsWidgets);
    expect(find.text('WORTH CHECKING'), findsNothing);
    semantics.dispose();
  });

  testWidgets('missing optional values show a dash and the reason', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(history: <Measurement>[_bare()]);
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'bare');

    expect(find.bySemanticsLabel('End speed: —'), findsOneWidget);
    expect(find.bySemanticsLabel('After bounce: —'), findsOneWidget);
    expect(find.text('No bounce detected'), findsOneWidget);
    expect(find.bySemanticsLabel('Release height: —'), findsOneWidget);
    expect(find.bySemanticsLabel('Flight time: 1.25 s'), findsOneWidget);
    expect(find.bySemanticsLabel('Frame rate: 239.7 fps'), findsOneWidget);
    expect(find.text('No ball track was recorded for this result.'), findsOneWidget);
    expect(find.textContaining('Medium'), findsWidgets, reason: 'confidence 0.5 is medium');
    expect(find.text('Powerful'), findsOneWidget, reason: 'football 101 km/h');
    expect(find.text('No player'), findsOneWidget);
    expect(find.text('Add a note'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a manual entry shows no camera margin', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(
      history: <Measurement>[
        Measurement.manual(sport: Sport.cricketThrow, speedKmh: 88, id: 'man', now: DateTime(2026, 11, 1, 9)),
      ],
    );
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'man');

    expect(find.byType(ConfidenceBadge), findsNothing);
    expect(find.text('Entered manually'), findsOneWidget);
    expect(find.textContaining('typed in'), findsOneWidget);
    expect(find.textContaining('±'), findsNothing);
    expect(find.bySemanticsLabel('Frame rate: —'), findsOneWidget);
    expect(find.bySemanticsLabel('Track points: —'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('warnings are explained with a tip each', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(
      history: <Measurement>[
        sampleMeasurement().copyWith(warnings: <String>[MeasurementWarnings.lowFps, MeasurementWarnings.steepAxis]),
      ],
    );
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    expect(find.text('WORTH CHECKING'), findsOneWidget);
    expect(find.text(MeasurementWarnings.message(MeasurementWarnings.lowFps, L10n.en)), findsOneWidget);
    expect(find.textContaining('Choose 60 fps or higher'), findsOneWidget);
    expect(find.text(MeasurementWarnings.message(MeasurementWarnings.steepAxis, L10n.en)), findsOneWidget);
    expect(find.textContaining('at a right angle'), findsOneWidget);
    expect(find.text('Setup guide'), findsOneWidget);
  });

  testWidgets('the headline speed follows the setting', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(
      settings: AppSettings(
        onboardingDone: true,
        demoMode: true,
        headlineSpeed: HeadlineSpeed.average,
        unit: SpeedUnit.mph,
      ),
      history: <Measurement>[sampleMeasurement()],
    );
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    final SpeedometerGauge gauge = tester.widget(find.byType(SpeedometerGauge));
    expect(gauge.valueKmh, closeTo(132.4 * 0.95, 1e-9));
    expect(gauge.unit, SpeedUnit.mph);
    expect(gauge.caption, 'AVERAGE SPEED');
  });

  testWidgets('Bangla mode uses Bangla digits and units in the metrics', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement()]);
    addTearDown(h.dispose);
    await h.settings.setLanguage(AppLanguage.bn);
    await _openDetail(tester, h, 'm1');

    expect(find.bySemanticsLabel('রিলিজ গতি: ১৩২ কিমি/ঘণ্টা'), findsOneWidget);
    expect(find.bySemanticsLabel('দূরত্ব: ১৮.৯০ মি'), findsOneWidget);
    expect(find.bySemanticsLabel('ট্র্যাক পয়েন্ট: ২৮'), findsOneWidget);
    expect(find.text('দ্রুত'), findsOneWidget);
    expect(find.text('বলের ট্র্যাক'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('editing the note persists and can clear it', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement()]);
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    await tester.tap(find.widgetWithText(ListTile, 'Add a note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Wet ball, second spell ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(h.history.byId('m1')!.note, 'Wet ball, second spell');
    expect(h.historyStore.stored.single.note, 'Wet ball, second spell');
    expect(find.text('Note saved'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Wet ball, second spell'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Wet ball, second spell'));
    await tester.pumpAndSettle();
    expect(find.text('Edit note'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(h.historyStore.stored.single.note, isNull);
    expect(find.text('Note removed'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Add a note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ignored');
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(h.historyStore.stored.single.note, isNull);
  });

  testWidgets('changing the player persists and adds new names to the roster', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(
      settings: AppSettings(onboardingDone: true, demoMode: true, players: const <String>['Rahim']),
      history: <Measurement>[sampleMeasurement()],
    );
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    await tester.tap(find.widgetWithText(ListTile, 'No player'));
    await tester.pumpAndSettle();
    expect(find.text('Choose the player'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Rahim'));
    await tester.pumpAndSettle();
    expect(h.historyStore.stored.single.playerName, 'Rahim');
    expect(find.text('Player updated'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Rahim'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Shakib   Al Hasan ');
    await tester.pump();
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    expect(h.historyStore.stored.single.playerName, 'Shakib Al Hasan');
    expect(h.settings.players, <String>['Rahim', 'Shakib Al Hasan']);

    await tester.tap(find.widgetWithText(ListTile, 'Shakib Al Hasan'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(ListTile, 'No player')),
    );
    await tester.pumpAndSettle();
    expect(h.historyStore.stored.single.playerName, isNull);
  });

  testWidgets('delete asks first, closes the page and offers Undo', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement()]);
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    await tester.tap(find.text('Delete result'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this result?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(h.history.byId('m1'), isNotNull);
    expect(find.byType(MeasurementDetailScreen), findsOneWidget);

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete result').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(h.history.byId('m1'), isNull);
    expect(h.historyStore.stored, isEmpty);
    expect(find.byType(MeasurementDetailScreen), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(find.text('Result deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(h.history.byId('m1'), isNotNull);
    expect(h.historyStore.stored, hasLength(1));
  });

  testWidgets('an unknown id shows "not found" and returns by itself', (WidgetTester tester) async {
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement()]);
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'missing');

    expect(find.text('Result not found'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.pump(MeasurementDetailScreen.missingAutoCloseDelay);
    await tester.pumpAndSettle();
    expect(find.byType(MeasurementDetailScreen), findsNothing);
    expect(find.text('That result is no longer available.'), findsOneWidget);
  });

  testWidgets('AppRoutes.openMeasurement with an unknown id keeps a Back button and pops cleanly', (
    WidgetTester tester,
  ) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => unawaited(AppRoutes.openMeasurement(context, 'abc')),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MeasurementDetailScreen), findsNothing);
    // Popping cancels the auto-close timer: nothing fires later.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('That result is no longer available.'), findsNothing);
  });

  testWidgets('with accessibility navigation an unknown id waits for Back', (WidgetTester tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'missing');

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Result not found'), findsOneWidget);
    await tester.tap(find.text('Back to history'));
    await tester.pumpAndSettle();
    expect(find.byType(MeasurementDetailScreen), findsNothing);
  });

  testWidgets('a result deleted elsewhere closes the page with a message', (WidgetTester tester) async {
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement()]);
    addTearDown(h.dispose);
    await _openDetail(tester, h, 'm1');

    await h.history.remove('m1');
    await tester.pumpAndSettle();
    expect(find.byType(MeasurementDetailScreen), findsNothing);
    expect(find.text('That result is no longer available.'), findsOneWidget);
  });

  testWidgets('share renders the branded card and hands over PNG + text', (WidgetTester tester) async {
    final List<ResultCardPayload> shared = <ResultCardPayload>[];
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement(playerName: 'Rahim')]);
    addTearDown(h.dispose);
    await _openDetail(
      tester,
      h,
      'm1',
      sharer: (ResultCardPayload p) async {
        shared.add(p);
        return true;
      },
    );

    await tester.tap(find.byTooltip('Share result'));
    for (int i = 0; i < 40 && shared.isEmpty; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();

    expect(shared, hasLength(1));
    final ResultCardPayload p = shared.single;
    expect(p.png.sublist(0, 4), <int>[0x89, 0x50, 0x4E, 0x47], reason: 'PNG signature');
    expect(p.png.length, greaterThan(10000));
    expect(p.fileName, 'ball_speed_m1.png');
    expect(p.text, contains('Rahim: 132 km/h (±3 km/h)'));
    expect(p.text, contains('camera estimate'));
    expect(p.text, isNot(contains('100')));
    expect(p.subject, 'Ball Speedometer result');
    expect(find.byType(ResultShareCard), findsNothing, reason: 'the off-screen card is removed again');
    expect(find.text('Could not share this result. Please try again.'), findsNothing);
  });

  testWidgets('a failed share says so', (WidgetTester tester) async {
    bool called = false;
    final TestHarness h = TestHarness(history: <Measurement>[sampleMeasurement()]);
    addTearDown(h.dispose);
    await _openDetail(
      tester,
      h,
      'm1',
      sharer: (ResultCardPayload p) async {
        called = true;
        return false;
      },
    );

    await tester.tap(find.byTooltip('Share result'));
    for (int i = 0; i < 40 && !called; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();
    expect(called, isTrue);
    expect(find.text('Could not share this result. Please try again.'), findsOneWidget);
  });

  for (final AppLanguage language in AppLanguage.values) {
    testWidgets('share card lays out in every state (${language.code})', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.settings.setLanguage(language);
      for (final Measurement m in <Measurement>[
        sampleMeasurement(playerName: 'Mohammad Abdullah Al Mamun Chowdhury', speedKmh: 199.9),
        _bare(),
        Measurement.manual(sport: Sport.custom, speedKmh: 64, id: 'man'),
      ]) {
        await h.pump(
          tester,
          Center(
            child: ResultShareCard(measurement: m, headline: HeadlineSpeed.release, unit: SpeedUnit.mps),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      if (language == AppLanguage.en) {
        expect(find.textContaining('Entered manually'), findsOneWidget);
      }
    });
  }

  for (final AppLanguage language in AppLanguage.values) {
    testWidgets('fits a 360x640 phone at 1.3x text (${language.code})', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final TestHarness h = TestHarness(
        history: <Measurement>[
          sampleMeasurement(
            playerName: 'Mohammad Abdullah Al Mamun Chowdhury',
          ).copyWith(warnings: <String>[MeasurementWarnings.fitDisagreement, 'unknownCode']),
        ],
      );
      addTearDown(h.dispose);
      await h.settings.setLanguage(language);
      await _openDetail(tester, h, 'm1');
      for (int i = 0; i < 6; i++) {
        await tester.fling(find.byType(ListView), const Offset(0, -600), 2000);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip(L10n(language).historyMoreActions));
      await tester.pumpAndSettle();
      expect(find.text(L10n(language).historyDeleteResult), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  test('writeShareCardFile writes the PNG and prunes stale share images', () async {
    final Directory dir = await Directory.systemTemp.createTemp('history_share_test');
    addTearDown(() => dir.delete(recursive: true));
    final DateTime old = DateTime.now().subtract(const Duration(days: 3));
    final File stale = File('${dir.path}${Platform.pathSeparator}ball_speed_old.png')..writeAsBytesSync(<int>[1]);
    stale.setLastModifiedSync(old);
    final File fresh = File('${dir.path}${Platform.pathSeparator}ball_speed_recent.png')..writeAsBytesSync(<int>[2]);
    final File other = File('${dir.path}${Platform.pathSeparator}other.png')..writeAsBytesSync(<int>[3]);
    other.setLastModifiedSync(old);

    final Uint8List png = Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
    final File written = await writeShareCardFile(png, 'ball_speed_m1.png', directory: () async => dir);

    expect(written.readAsBytesSync(), png);
    expect(stale.existsSync(), isFalse);
    expect(fresh.existsSync(), isTrue);
    expect(other.existsSync(), isTrue, reason: 'files of other features are left alone');
  });

  test('share file names only contain safe characters', () {
    expect(shareCardFileName(sampleMeasurement(id: 'mi3k-0a9/..\\x')), 'ball_speed_mi3k-0a9____x.png');
  });
}
