import 'package:ball_speedometer/core/format.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/history/history_view_data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';

DateTime _at(int daysAgo, int hour) {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day - daysAgo, hour);
}

void main() {
  final List<Measurement> items = <Measurement>[
    sampleMeasurement(id: 'a', speedKmh: 140, timestamp: _at(0, 10), playerName: 'Rahim'),
    sampleMeasurement(id: 'b', speedKmh: 120, timestamp: _at(0, 9), playerName: 'Rahim'),
    sampleMeasurement(id: 'c', sport: Sport.footballKick, speedKmh: 95, timestamp: _at(1, 18), playerName: 'Karim'),
    sampleMeasurement(id: 'd', sport: Sport.cricketThrow, speedKmh: 100, timestamp: _at(3, 8)),
    sampleMeasurement(id: 'e', speedKmh: 150, timestamp: _at(10, 7), playerName: 'Rahim'),
  ];

  test('flattens newest-first results into day headers and rows', () {
    final HistoryViewData data = HistoryViewData.build(all: items, filtered: items, headline: HeadlineSpeed.release);
    final List<String> shape = <String>[
      for (final HistoryRow r in data.rows)
        switch (r) {
          HistoryDayRow(:final int count) => 'day$count',
          HistoryItemRow(:final Measurement measurement) => measurement.id,
        },
    ];
    expect(shape, <String>['day2', 'a', 'b', 'day1', 'c', 'day1', 'd', 'day1', 'e']);
    final HistoryDayRow first = data.rows.first as HistoryDayRow;
    expect(first.day, dayOf(_at(0, 10)));
    expect(first.bestKmh, 140);
    expect((data.rows[2] as HistoryItemRow).lastOfDay, isTrue);
    expect((data.rows[1] as HistoryItemRow).lastOfDay, isFalse);
    expect(data.rowIndexById['c'], 4);
    expect(data.rowIndexByDay[dayOf(_at(1, 18))], 3);
  });

  test('stats and trend follow the filtered set and the headline speed', () {
    final List<Measurement> bowling = items.where((Measurement m) => m.sport == Sport.cricketBowling).toList();
    final HistoryViewData release = HistoryViewData.build(
      all: items,
      filtered: bowling,
      headline: HeadlineSpeed.release,
    );
    expect(release.stats.count, 3);
    expect(release.stats.bestKmh, 150);
    expect(release.stats.averageKmh, closeTo((140 + 120 + 150) / 3, 1e-9));
    expect(release.trend.map((Measurement m) => m.id), <String>['e', 'b', 'a'], reason: 'oldest first');

    final HistoryViewData average = HistoryViewData.build(
      all: items,
      filtered: bowling,
      headline: HeadlineSpeed.average,
    );
    expect(average.stats.bestKmh, closeTo(150 * 0.95, 1e-9));
  });

  test('trend keeps only the most recent results', () {
    final List<Measurement> many = <Measurement>[
      for (int i = 0; i < 30; i++)
        sampleMeasurement(
          id: 'm$i',
          speedKmh: 100.0 + i,
          timestamp: _at(0, 0).subtract(Duration(minutes: i)),
        ),
    ];
    final HistoryViewData data = HistoryViewData.build(all: many, filtered: many, headline: HeadlineSpeed.release);
    expect(data.trend, hasLength(HistoryViewData.defaultTrendLength));
    expect(data.trend.last.id, 'm0');
    expect(data.trend.first.id, 'm19');
  });

  test('personal bests are per sport and player and need two results', () {
    final Set<String> bests = HistoryViewData.personalBestIdsOf(items, headline: HeadlineSpeed.release);
    // Rahim bowling: a 140, b 120, e 150 -> e. Karim football and the
    // no-player throw have a single result each -> no badge.
    expect(bests, <String>{'e'});

    final List<Measurement> ties = <Measurement>[
      sampleMeasurement(id: 'new', speedKmh: 130, timestamp: _at(0, 12)),
      sampleMeasurement(id: 'old', speedKmh: 130, timestamp: _at(2, 12)),
    ];
    expect(
      HistoryViewData.personalBestIdsOf(ties, headline: HeadlineSpeed.release),
      <String>{'old'},
      reason: 'the first to reach the speed keeps the best',
    );
  });

  test('empty input gives an empty view', () {
    final HistoryViewData data = HistoryViewData.build(
      all: const <Measurement>[],
      filtered: const <Measurement>[],
      headline: HeadlineSpeed.release,
    );
    expect(data.isEmpty, isTrue);
    expect(data.stats.count, 0);
    expect(data.trend, isEmpty);
  });
}
