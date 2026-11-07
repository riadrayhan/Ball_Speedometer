import 'package:flutter/foundation.dart';

import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../state/history_controller.dart';

/// One row of the flattened history list: a day header or a measurement.
@immutable
sealed class HistoryRow {
  const HistoryRow();
}

/// Header above the results of one local calendar day.
final class HistoryDayRow extends HistoryRow {
  const HistoryDayRow({required this.day, required this.count, required this.bestKmh});

  /// Local midnight (`dayOf`).
  final DateTime day;

  /// Results on that day (after filtering).
  final int count;

  /// Fastest headline speed of the day (km/h).
  final double bestKmh;
}

/// A single measurement row.
final class HistoryItemRow extends HistoryRow {
  const HistoryItemRow({required this.measurement, required this.personalBest, required this.lastOfDay});

  final Measurement measurement;

  /// Fastest result of its sport for its player (only flagged when that
  /// player has at least two results of the sport, so a first result is not
  /// called a "best").
  final bool personalBest;

  /// Last row before the next day header (gets extra bottom spacing).
  final bool lastOfDay;
}

/// Everything the history screen shows, derived in one O(n) pass from the
/// controller so the list itself only builds the rows that are visible.
@immutable
class HistoryViewData {
  const HistoryViewData._({
    required this.rows,
    required this.rowIndexById,
    required this.rowIndexByDay,
    required this.stats,
    required this.trend,
    required this.personalBestIds,
  });

  /// Builds the view for [filtered] (newest first). Personal bests are judged
  /// against [all] results so a filter never invents a new "best".
  factory HistoryViewData.build({
    required List<Measurement> all,
    required List<Measurement> filtered,
    required HeadlineSpeed headline,
    int trendLength = defaultTrendLength,
  }) {
    final Set<String> bests = personalBestIdsOf(all, headline: headline);
    final List<HistoryRow> rows = <HistoryRow>[];
    final Map<String, int> index = <String, int>{};
    final Map<DateTime, int> dayIndex = <DateTime, int>{};
    final Map<DateTime, List<Measurement>> groups = HistoryController.groupByDay(filtered);
    for (final MapEntry<DateTime, List<Measurement>> group in groups.entries) {
      double best = 0;
      for (final Measurement m in group.value) {
        final double v = m.headlineKmh(headline);
        if (v > best) best = v;
      }
      dayIndex[group.key] = rows.length;
      rows.add(HistoryDayRow(day: group.key, count: group.value.length, bestKmh: best));
      for (int i = 0; i < group.value.length; i++) {
        final Measurement m = group.value[i];
        index[m.id] = rows.length;
        rows.add(
          HistoryItemRow(measurement: m, personalBest: bests.contains(m.id), lastOfDay: i == group.value.length - 1),
        );
      }
    }
    final int n = filtered.length < trendLength ? filtered.length : trendLength;
    return HistoryViewData._(
      rows: List<HistoryRow>.unmodifiable(rows),
      rowIndexById: Map<String, int>.unmodifiable(index),
      rowIndexByDay: Map<DateTime, int>.unmodifiable(dayIndex),
      stats: HistoryController.statsOf(filtered, headline: headline),
      trend: List<Measurement>.unmodifiable(filtered.sublist(0, n).reversed),
      personalBestIds: bests,
    );
  }

  /// How many recent results the trend chart shows.
  static const int defaultTrendLength = 20;

  /// Day headers and measurements, newest first.
  final List<HistoryRow> rows;

  /// Row index of each listed measurement (for `findChildIndexCallback`).
  final Map<String, int> rowIndexById;

  /// Row index of each day header.
  final Map<DateTime, int> rowIndexByDay;

  /// Best / average / count of the filtered results.
  final HistoryStats stats;

  /// The most recent results for the trend chart, oldest first.
  final List<Measurement> trend;

  final Set<String> personalBestIds;

  bool get isEmpty => rows.isEmpty;

  /// Ids of the fastest result per (sport, player) among groups with at least
  /// two results. Ties go to the earliest result that reached the speed.
  static Set<String> personalBestIdsOf(Iterable<Measurement> items, {required HeadlineSpeed headline}) {
    final Map<(Sport, String?), Measurement> best = <(Sport, String?), Measurement>{};
    final Map<(Sport, String?), int> counts = <(Sport, String?), int>{};
    for (final Measurement m in items) {
      final (Sport, String?) key = (m.sport, m.playerName);
      counts[key] = (counts[key] ?? 0) + 1;
      final Measurement? current = best[key];
      final double v = m.headlineKmh(headline);
      if (current == null) {
        best[key] = m;
        continue;
      }
      final double c = current.headlineKmh(headline);
      if (v > c || (v == c && m.timestamp.isBefore(current.timestamp))) best[key] = m;
    }
    return <String>{
      for (final MapEntry<(Sport, String?), Measurement> e in best.entries)
        if ((counts[e.key] ?? 0) >= 2) e.value.id,
    };
  }
}
