import 'package:ball_speedometer/core/format.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/history/history_screen.dart';
import 'package:ball_speedometer/screens/history/history_tile.dart';
import 'package:ball_speedometer/screens/history/history_trend_chart.dart';
import 'package:ball_speedometer/screens/history/measurement_detail_screen.dart';
import 'package:ball_speedometer/state/history_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';

DateTime _at(int daysAgo, int hour) {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day - daysAgo, hour);
}

List<Measurement> _fixture() => <Measurement>[
  sampleMeasurement(id: 'a', speedKmh: 140, timestamp: _at(0, 10), playerName: 'Rahim'),
  sampleMeasurement(id: 'b', speedKmh: 120, timestamp: _at(0, 9), playerName: 'Rahim'),
  sampleMeasurement(id: 'c', sport: Sport.footballKick, speedKmh: 95, timestamp: _at(1, 18), playerName: 'Karim'),
  sampleMeasurement(
    id: 'd',
    sport: Sport.cricketThrow,
    speedKmh: 100,
    timestamp: _at(3, 8),
    source: MeasurementSource.video,
  ),
  Measurement.manual(sport: Sport.custom, speedKmh: 60, id: 'e', now: _at(10, 7)),
];

/// A tall surface so the whole fixture list is built.
void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Finder _tile(String id) => find.byKey(HistoryTile.dismissKey(id));

void main() {
  testWidgets('empty history shows the empty state with a call to action', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();
    expect(find.text('No measurements yet'), findsOneWidget);
    expect(find.text('Start measuring'), findsOneWidget);
    expect(find.byType(HistoryTrendCard), findsNothing);
  });

  testWidgets('groups results by day with Today / Yesterday / date headers', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('YESTERDAY'), findsOneWidget);
    expect(find.text(formatRelativeDay(_at(3, 8), L10n.en).toUpperCase()), findsOneWidget);
    expect(find.text(formatRelativeDay(_at(10, 7), L10n.en).toUpperCase()), findsOneWidget);
    expect(find.text('2 results · best 140 km/h'), findsOneWidget);
    for (final String id in <String>['a', 'b', 'c', 'd', 'e']) {
      expect(_tile(id), findsOneWidget);
    }
    // Newest first: a above b above c.
    expect(tester.getTopLeft(_tile('a')).dy, lessThan(tester.getTopLeft(_tile('b')).dy));
    expect(tester.getTopLeft(_tile('b')).dy, lessThan(tester.getTopLeft(_tile('c')).dy));
    // Rahim has two bowling results: the faster one carries the PB tag.
    expect(find.descendant(of: _tile('a'), matching: find.text('PB')), findsOneWidget);
    expect(find.text('PB'), findsOneWidget);
    expect(find.byType(HistoryTrendCard), findsOneWidget);
    expect(find.text('Last 5 results'), findsOneWidget);
  });

  testWidgets('stats row shows best, average and count of the filtered set', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Best: 140 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('Average: 103 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('Count: 5'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Cricket bowling'));
    await tester.pumpAndSettle();
    expect(h.history.sportFilter, Sport.cricketBowling);
    expect(find.bySemanticsLabel('Best: 140 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('Average: 130 km/h'), findsOneWidget);
    expect(find.bySemanticsLabel('Count: 2'), findsOneWidget);
    expect(_tile('c'), findsNothing);
    expect(_tile('e'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Football'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Count: 1'), findsOneWidget);
    expect(_tile('c'), findsOneWidget);
    expect(_tile('a'), findsNothing);
    expect(find.byType(HistoryTrendCard), findsNothing, reason: 'a trend needs two results');

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    expect(h.history.sportFilter, isNull);
    expect(find.bySemanticsLabel('Count: 5'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('player filter sheet narrows the list', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('All players'));
    await tester.pumpAndSettle();
    expect(find.text('Show results for'), findsOneWidget);
    expect(find.text('No player'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Rahim'));
    await tester.pumpAndSettle();

    expect(h.history.playerFilter, 'Rahim');
    expect(_tile('a'), findsOneWidget);
    expect(_tile('b'), findsOneWidget);
    expect(_tile('c'), findsNothing);
    expect(_tile('d'), findsNothing);

    await tester.tap(find.text('Rahim').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'No player'));
    await tester.pumpAndSettle();
    expect(h.history.playerFilter, HistoryController.noPlayerFilter);
    expect(_tile('d'), findsOneWidget);
    expect(_tile('e'), findsOneWidget);
    expect(_tile('a'), findsNothing);
  });

  testWidgets('a filter without matches offers to clear the filters', (WidgetTester tester) async {
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    h.history
      ..setPlayerFilter('Karim')
      ..setSportFilter(Sport.cricketBowling);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    expect(find.text('Nothing matches this filter'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(h.history.hasFilters, isFalse);
    expect(_tile('a'), findsOneWidget);
  });

  testWidgets('swipe deletes a result and Undo restores it', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    await tester.drag(_tile('a'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(h.history.byId('a'), isNull);
    expect(h.historyStore.stored.map((Measurement m) => m.id), isNot(contains('a')));
    expect(_tile('a'), findsNothing);
    expect(find.text('Result deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(h.history.byId('a'), isNotNull);
    expect(h.historyStore.stored.map((Measurement m) => m.id), contains('a'));
    expect(_tile('a'), findsOneWidget);
  });

  testWidgets('a second delete owns the Undo; an expired snackbar drops it', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    await tester.drag(_tile('a'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    await tester.drag(_tile('c'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(find.text('Result deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(h.history.byId('c'), isNotNull);
    expect(h.history.byId('a'), isNull);

    await tester.drag(_tile('b'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(h.history.canUndo, isTrue);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Result deleted'), findsNothing);
    expect(h.history.canUndo, isFalse);
  });

  testWidgets('long-press offers delete; the semantics action deletes too', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    await tester.longPress(_tile('b'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete result'));
    await tester.pumpAndSettle();
    expect(h.history.byId('b'), isNull);

    tester.semantics.customAction(
      find.semantics.byLabel(RegExp(r'^Football kick, 95 km/h')),
      CustomSemanticsAction(label: L10n.en.delete),
    );
    await tester.pumpAndSettle();
    expect(h.history.byId('c'), isNull);
    semantics.dispose();
  });

  testWidgets('tapping a result opens its detail page', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    await tester.tap(_tile('c'));
    await tester.pumpAndSettle();
    final MeasurementDetailScreen detail = tester.widget(find.byType(MeasurementDetailScreen));
    expect(detail.measurementId, 'c');
  });

  testWidgets('the trend chart inspects a point and opens it', (WidgetTester tester) async {
    _useTallView(tester);
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    final Finder chart = find.byWidgetPredicate((Widget w) => w is CustomPaint && w.painter is TrendPainter);
    expect(chart, findsOneWidget);
    // The leftmost point is the oldest result (e).
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(4, 60));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final MeasurementDetailScreen detail = tester.widget(find.byType(MeasurementDetailScreen));
    expect(detail.measurementId, 'e');
  });

  testWidgets('Bangla mode localizes headers, chips and numbers', (WidgetTester tester) async {
    _useTallView(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final TestHarness h = TestHarness(history: _fixture());
    addTearDown(h.dispose);
    await h.settings.setLanguage(AppLanguage.bn);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();

    expect(find.text('ইতিহাস'), findsOneWidget);
    expect(find.text('আজ'), findsOneWidget);
    expect(find.text('গতকাল'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'ফুটবল'), findsOneWidget);
    expect(find.text('শেষ ৫টি ফলাফল'), findsOneWidget);
    expect(find.bySemanticsLabel('সংখ্যা: ৫'), findsOneWidget);
    expect(find.text('২টি ফলাফল · সেরা ১৪০ কিমি/ঘণ্টা'), findsOneWidget);
    semantics.dispose();
  });

  for (final AppLanguage language in AppLanguage.values) {
    testWidgets('fits a 360x640 phone at 1.3x text (${language.code})', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final TestHarness h = TestHarness(
        history: <Measurement>[
          ..._fixture(),
          sampleMeasurement(
            id: 'long',
            sport: Sport.footballKick,
            speedKmh: 188.8,
            timestamp: _at(0, 11),
            playerName: 'Mohammad Abdullah Al Mamun Chowdhury',
          ),
        ],
      );
      addTearDown(h.dispose);
      await h.settings.setLanguage(language);
      await h.pump(tester, const HistoryScreen());
      await tester.pumpAndSettle();
      await tester.fling(find.byType(CustomScrollView), const Offset(0, -1500), 3000);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a large history builds lazily and scrolls', (WidgetTester tester) async {
    final DateTime base = _at(0, 23);
    final List<Measurement> many = <Measurement>[
      for (int i = 0; i < 3000; i++)
        sampleMeasurement(
          id: 'm$i',
          sport: Sport.values[i % Sport.values.length],
          speedKmh: 60 + (i * 37 % 90),
          timestamp: base.subtract(Duration(hours: i * 3)),
          playerName: i.isEven ? 'Rahim' : null,
        ),
    ];
    final TestHarness h = TestHarness(history: many);
    addTearDown(h.dispose);
    await h.pump(tester, const HistoryScreen());
    await tester.pumpAndSettle();
    expect(find.byType(HistoryTile).evaluate().length, lessThan(30));

    for (int i = 0; i < 5; i++) {
      await tester.fling(find.byType(CustomScrollView), const Offset(0, -2000), 4000);
      await tester.pumpAndSettle();
    }
    expect(find.byType(HistoryTile).evaluate().length, lessThan(30));
    expect(find.byType(HistoryTile), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
