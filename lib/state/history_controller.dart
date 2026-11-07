import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../core/units.dart';
import '../models/measurement.dart';
import '../models/sport.dart';
import '../services/history_store.dart';

/// Aggregate numbers over a set of measurements.
@immutable
class HistoryStats {
  const HistoryStats({required this.count, this.best, this.bestKmh, this.averageKmh, this.latest});

  static const HistoryStats empty = HistoryStats(count: 0);

  final int count;

  /// Fastest measurement (by the chosen headline speed).
  final Measurement? best;
  final double? bestKmh;

  /// Mean headline speed.
  final double? averageKmh;

  /// Most recent measurement.
  final Measurement? latest;

  bool get isEmpty => count == 0;

  @override
  String toString() => 'HistoryStats(count $count, best $bestKmh, average $averageKmh)';
}

/// Owns the measurement history (newest first). Every change notifies
/// immediately and persists; a storage failure is logged and memory state kept.
class HistoryController extends ChangeNotifier {
  HistoryController({required HistoryStore store, List<Measurement> initial = const <Measurement>[]})
      : _store = store,
        _items = normalizeHistory(initial);

  /// Loads the stored history. Never throws.
  static Future<HistoryController> load(HistoryStore store) async {
    final List<Measurement> items = await store.load();
    return HistoryController(store: store, initial: items);
  }

  /// [playerFilter] value that selects measurements without a player.
  static const String noPlayerFilter = '';

  final HistoryStore _store;
  List<Measurement> _items;
  List<Measurement>? _undo;
  bool _disposed = false;

  Sport? _sportFilter;
  String? _playerFilter;

  /// All measurements, newest first (unmodifiable view; the list is replaced,
  /// never mutated, on change).
  List<Measurement> get items => UnmodifiableListView<Measurement>(_items);

  int get length => _items.length;

  bool get isEmpty => _items.isEmpty;

  Measurement? byId(String id) {
    for (final Measurement m in _items) {
      if (m.id == id) return m;
    }
    return null;
  }

  // ------------------------------------------------------------------ changes

  /// Adds [m] (replaces an existing entry with the same id).
  Future<void> add(Measurement m) async {
    _items = normalizeHistory(<Measurement>[m, ..._items.where((Measurement e) => e.id != m.id)]);
    await _changed();
  }

  /// Replaces the measurement with [m]'s id; false when it does not exist.
  Future<bool> update(Measurement m) async {
    final int index = _items.indexWhere((Measurement e) => e.id == m.id);
    if (index < 0) return false;
    final List<Measurement> next = List<Measurement>.of(_items)..[index] = m;
    _items = normalizeHistory(next);
    await _changed();
    return true;
  }

  /// Removes one measurement (undoable); returns it, or null if unknown.
  Future<Measurement?> remove(String id) async {
    final Measurement? m = byId(id);
    if (m == null) return null;
    _undo = <Measurement>[m];
    _items = <Measurement>[for (final Measurement e in _items) if (e.id != id) e];
    await _changed();
    return m;
  }

  /// Removes several measurements (one undo step); returns how many were removed.
  Future<int> removeMany(Iterable<String> ids) async {
    final Set<String> set = ids.toSet();
    final List<Measurement> removed = <Measurement>[for (final Measurement e in _items) if (set.contains(e.id)) e];
    if (removed.isEmpty) return 0;
    _undo = removed;
    _items = <Measurement>[for (final Measurement e in _items) if (!set.contains(e.id)) e];
    await _changed();
    return removed.length;
  }

  /// Removes everything (undoable).
  Future<void> clear() async {
    if (_items.isEmpty) return;
    _undo = _items;
    _items = <Measurement>[];
    await _changed();
  }

  /// Whether the last remove / removeMany / clear can be undone.
  bool get canUndo => _undo != null;

  /// Restores what the last remove / removeMany / clear deleted.
  Future<bool> undo() async {
    final List<Measurement>? restore = _undo;
    if (restore == null) return false;
    _undo = null;
    final Set<String> present = <String>{for (final Measurement e in _items) e.id};
    _items = normalizeHistory(<Measurement>[..._items, ...restore.where((Measurement m) => !present.contains(m.id))]);
    await _changed();
    return true;
  }

  /// Forgets the pending undo (e.g. when the snackbar closes).
  void dropUndo() => _undo = null;

  /// Renames the player on past results; returns how many changed.
  Future<int> renamePlayer(String from, String to) async {
    final String target = to.trim();
    if (target.isEmpty || from == target) return 0;
    int changed = 0;
    final List<Measurement> next = <Measurement>[];
    for (final Measurement m in _items) {
      if (m.playerName == from) {
        next.add(m.withPlayer(target));
        changed++;
      } else {
        next.add(m);
      }
    }
    if (changed == 0) return 0;
    _items = next;
    await _changed();
    return changed;
  }

  Future<void> _changed() async {
    if (!_disposed) notifyListeners();
    try {
      await _store.save(_items);
    } catch (e) {
      debugPrint('HistoryController: saving history failed: $e');
    }
  }

  // ------------------------------------------------------------------ filters

  /// Sport shown by [filteredItems] (null = all).
  Sport? get sportFilter => _sportFilter;

  /// Player shown by [filteredItems] (null = all, [noPlayerFilter] = none).
  String? get playerFilter => _playerFilter;

  bool get hasFilters => _sportFilter != null || _playerFilter != null;

  void setSportFilter(Sport? sport) {
    if (_sportFilter == sport) return;
    _sportFilter = sport;
    if (!_disposed) notifyListeners();
  }

  void setPlayerFilter(String? player) {
    if (_playerFilter == player) return;
    _playerFilter = player;
    if (!_disposed) notifyListeners();
  }

  void clearFilters() {
    if (!hasFilters) return;
    _sportFilter = null;
    _playerFilter = null;
    if (!_disposed) notifyListeners();
  }

  /// [items] restricted by [sportFilter] and [playerFilter].
  List<Measurement> get filteredItems => query(sport: _sportFilter, player: _playerFilter);

  /// Newest-first measurements matching every given criterion. [player]:
  /// null = any, [noPlayerFilter] = without a player. [from] inclusive, [to] exclusive.
  List<Measurement> query({
    Sport? sport,
    String? player,
    MeasurementSource? source,
    DateTime? from,
    DateTime? to,
  }) {
    return <Measurement>[
      for (final Measurement m in _items)
        if ((sport == null || m.sport == sport) &&
            _matchesPlayer(m, player) &&
            (source == null || m.source == source) &&
            (from == null || !m.timestamp.isBefore(from)) &&
            (to == null || m.timestamp.isBefore(to)))
          m,
    ];
  }

  static bool _matchesPlayer(Measurement m, String? player) {
    if (player == null) return true;
    if (player == noPlayerFilter) return m.playerName == null;
    return m.playerName == player;
  }

  /// The newest [n] measurements, optionally filtered.
  List<Measurement> recent(int n, {Sport? sport, String? player}) {
    final List<Measurement> list = query(sport: sport, player: player);
    return list.length <= n ? list : list.sublist(0, n < 0 ? 0 : n);
  }

  /// Player names that appear in the history (sorted).
  List<String> get playersInHistory {
    final Set<String> names = <String>{
      for (final Measurement m in _items)
        if (m.playerName != null) m.playerName!,
    };
    return names.toList()..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  // -------------------------------------------------------------------- stats

  HistoryStats stats({Sport? sport, String? player, HeadlineSpeed headline = HeadlineSpeed.release}) =>
      statsOf(query(sport: sport, player: player), headline: headline);

  /// Stats over any list of measurements.
  static HistoryStats statsOf(Iterable<Measurement> items, {HeadlineSpeed headline = HeadlineSpeed.release}) {
    int count = 0;
    double sum = 0;
    Measurement? best;
    Measurement? latest;
    for (final Measurement m in items) {
      final double v = m.headlineKmh(headline);
      count++;
      sum += v;
      if (best == null || v > best.headlineKmh(headline)) best = m;
      if (latest == null || m.timestamp.isAfter(latest.timestamp)) latest = m;
    }
    if (count == 0) return HistoryStats.empty;
    return HistoryStats(
      count: count,
      best: best,
      bestKmh: best!.headlineKmh(headline),
      averageKmh: sum / count,
      latest: latest,
    );
  }

  /// Fastest measurement per sport (sports without results are absent).
  Map<Sport, Measurement> personalBests({String? player, HeadlineSpeed headline = HeadlineSpeed.release}) {
    final Map<Sport, Measurement> out = <Sport, Measurement>{};
    for (final Measurement m in query(player: player)) {
      final Measurement? current = out[m.sport];
      if (current == null || m.headlineKmh(headline) > current.headlineKmh(headline)) out[m.sport] = m;
    }
    return out;
  }

  Measurement? personalBest(Sport sport, {String? player, HeadlineSpeed headline = HeadlineSpeed.release}) =>
      personalBests(player: player, headline: headline)[sport];

  /// True when no other stored measurement of the same sport (and the same
  /// player, if [perPlayer]) is at least as fast as [m]. Use after [add] to
  /// celebrate a new personal best.
  bool isPersonalBest(Measurement m, {HeadlineSpeed headline = HeadlineSpeed.release, bool perPlayer = true}) {
    final double v = m.headlineKmh(headline);
    for (final Measurement e in _items) {
      if (e.id == m.id || e.sport != m.sport) continue;
      if (perPlayer && e.playerName != m.playerName) continue;
      if (e.headlineKmh(headline) >= v) return false;
    }
    return true;
  }

  /// Groups newest-first [items] by local calendar day (keys newest first).
  static Map<DateTime, List<Measurement>> groupByDay(Iterable<Measurement> items) {
    final Map<DateTime, List<Measurement>> out = <DateTime, List<Measurement>>{};
    for (final Measurement m in items) {
      (out[dayOf(m.timestamp)] ??= <Measurement>[]).add(m);
    }
    return out;
  }

  // ------------------------------------------------------------------- export

  /// CSV (RFC 4180, CRLF) of [items] (default: all), speeds in [unit].
  String exportCsv({Iterable<Measurement>? items, SpeedUnit unit = SpeedUnit.kmh}) {
    final String u = unit.symbol;
    final StringBuffer out = StringBuffer();
    void row(List<Object?> cells) {
      out
        ..write(cells.map(_csvCell).join(','))
        ..write('\r\n');
    }

    String speed(double? kmh) => kmh == null ? '' : unit.fromKmh(kmh).toStringAsFixed(unit.decimals + 1);

    row(<Object?>[
      'id', 'date', 'sport', 'source', 'player', //
      'speed ($u)', 'release speed ($u)', 'average speed ($u)', 'end speed ($u)', 'after bounce ($u)',
      'error margin ($u)', 'confidence', 'points', 'fps', 'flight time (ms)', 'distance (m)',
      'release height (m)', 'warnings', 'note',
    ]);
    for (final Measurement m in items ?? _items) {
      row(<Object?>[
        m.id,
        m.timestamp.toLocal().toIso8601String(),
        m.sport.key,
        m.source.key,
        m.playerName,
        speed(m.speedKmh),
        speed(m.releaseSpeedKmh),
        speed(m.averageSpeedKmh),
        speed(m.endSpeedKmh),
        speed(m.postBounceSpeedKmh),
        speed(m.errorMarginKmh),
        m.confidence.toStringAsFixed(2),
        m.pointsUsed,
        m.fps.toStringAsFixed(1),
        m.flightTimeMs.toStringAsFixed(1),
        m.distanceM.toStringAsFixed(2),
        m.releaseHeightM?.toStringAsFixed(2),
        m.warnings.join(';'),
        m.note,
      ]);
    }
    return out.toString();
  }

  static String _csvCell(Object? value) {
    final String s = value?.toString() ?? '';
    // Quote fields with separators / quotes / newlines; neutralize spreadsheet formulas.
    final bool formula = s.isNotEmpty && '=+-@'.contains(s[0]) && double.tryParse(s) == null;
    final String text = formula ? "'$s" : s;
    if (text.contains(RegExp(r'[",\r\n]'))) return '"${text.replaceAll('"', '""')}"';
    return text;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
