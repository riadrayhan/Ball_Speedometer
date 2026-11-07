import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/services/history_store.dart';
import 'package:ball_speedometer/state/history_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_harness.dart';

void main() {
  late MemoryHistoryStore store;
  late HistoryController controller;
  late int notifications;

  final List<Measurement> seed = <Measurement>[
    sampleMeasurement(id: 'b1', speedKmh: 120, timestamp: DateTime(2026, 11, 1, 10), playerName: 'Riad'),
    sampleMeasurement(id: 'b2', speedKmh: 141, timestamp: DateTime(2026, 11, 2, 10), playerName: 'Riad'),
    sampleMeasurement(id: 'b3', speedKmh: 128, timestamp: DateTime(2026, 11, 3, 10), playerName: 'Ana'),
    sampleMeasurement(id: 'f1', sport: Sport.footballKick, speedKmh: 95, timestamp: DateTime(2026, 11, 3, 11)),
    sampleMeasurement(
      id: 'v1',
      speedKmh: 133,
      timestamp: DateTime(2026, 11, 4, 9),
      source: MeasurementSource.video,
      playerName: 'Ana',
    ),
  ];

  setUp(() {
    store = MemoryHistoryStore();
    controller = HistoryController(store: store, initial: seed);
    notifications = 0;
    controller.addListener(() => notifications++);
  });

  tearDown(() => controller.dispose());

  test('items are newest first and lookups work', () {
    expect(controller.items.map((Measurement m) => m.id), <String>['v1', 'f1', 'b3', 'b2', 'b1']);
    expect(controller.byId('b2')!.speedKmh, 141);
    expect(controller.byId('nope'), isNull);
    expect(controller.length, 5);
    expect(() => controller.items.add(sampleMeasurement()), throwsUnsupportedError);
  });

  test('load reads from the store', () async {
    final HistoryController loaded = await HistoryController.load(MemoryHistoryStore(seed));
    expect(loaded.length, 5);
    loaded.dispose();
  });

  test('add, replace by id, update persist and notify', () async {
    await controller.add(sampleMeasurement(id: 'new', timestamp: DateTime(2026, 11, 7)));
    expect(controller.items.first.id, 'new');
    expect(store.stored.first.id, 'new');
    await controller.add(sampleMeasurement(id: 'new', speedKmh: 99, timestamp: DateTime(2026, 11, 7)));
    expect(controller.length, 6);
    expect(controller.byId('new')!.speedKmh, 99);
    expect(await controller.update(controller.byId('b1')!.withNote('nice')), isTrue);
    expect(store.stored.firstWhere((Measurement m) => m.id == 'b1').note, 'nice');
    expect(await controller.update(sampleMeasurement(id: 'ghost')), isFalse);
    expect(notifications, 3);
  });

  test('remove + undo, removeMany + undo, clear + undo', () async {
    final Measurement? removed = await controller.remove('b2');
    expect(removed!.id, 'b2');
    expect(controller.byId('b2'), isNull);
    expect(controller.canUndo, isTrue);
    expect(await controller.undo(), isTrue);
    expect(controller.byId('b2'), isNotNull);
    expect(controller.canUndo, isFalse);
    expect(await controller.undo(), isFalse);

    expect(await controller.removeMany(<String>['b1', 'f1', 'zzz']), 2);
    expect(controller.length, 3);
    await controller.undo();
    expect(controller.length, 5);

    await controller.clear();
    expect(controller.isEmpty, isTrue);
    expect(store.stored, isEmpty);
    await controller.undo();
    expect(controller.items.map((Measurement m) => m.id), <String>['v1', 'f1', 'b3', 'b2', 'b1']);
    expect(store.stored.length, 5);

    expect(await controller.remove('missing'), isNull);
    await controller.remove('b1');
    controller.dropUndo();
    expect(controller.canUndo, isFalse);
  });

  test('filters by sport and player', () {
    controller.setSportFilter(Sport.cricketBowling);
    expect(controller.filteredItems.length, 4);
    controller.setPlayerFilter('Ana');
    expect(controller.filteredItems.map((Measurement m) => m.id), <String>['v1', 'b3']);
    controller.setPlayerFilter(HistoryController.noPlayerFilter);
    controller.setSportFilter(null);
    expect(controller.filteredItems.map((Measurement m) => m.id), <String>['f1']);
    expect(controller.hasFilters, isTrue);
    controller.clearFilters();
    expect(controller.filteredItems.length, 5);
    expect(notifications, 5);
    expect(controller.query(source: MeasurementSource.video).single.id, 'v1');
    expect(
      controller.query(from: DateTime(2026, 11, 2), to: DateTime(2026, 11, 3, 10, 30)).map((Measurement m) => m.id),
      <String>['b3', 'b2'],
    );
    expect(controller.playersInHistory, <String>['Ana', 'Riad']);
  });

  test('stats, personal bests and recent', () {
    final HistoryStats all = controller.stats(sport: Sport.cricketBowling);
    expect(all.count, 4);
    expect(all.bestKmh, 141);
    expect(all.best!.id, 'b2');
    expect(all.averageKmh, closeTo((120 + 141 + 128 + 133) / 4, 1e-9));
    expect(all.latest!.id, 'v1');
    final HistoryStats ana = controller.stats(sport: Sport.cricketBowling, player: 'Ana');
    expect(ana.bestKmh, 133);
    expect(controller.stats(sport: Sport.custom).isEmpty, isTrue);
    final HistoryStats avg = controller.stats(sport: Sport.footballKick, headline: HeadlineSpeed.average);
    expect(avg.bestKmh, closeTo(95 * 0.95, 1e-9));

    final Map<Sport, Measurement> pbs = controller.personalBests();
    expect(pbs[Sport.cricketBowling]!.id, 'b2');
    expect(pbs[Sport.footballKick]!.id, 'f1');
    expect(pbs.containsKey(Sport.custom), isFalse);
    expect(controller.personalBest(Sport.cricketBowling, player: 'Ana')!.id, 'v1');

    expect(controller.recent(2).map((Measurement m) => m.id), <String>['v1', 'f1']);
    expect(controller.recent(10, sport: Sport.footballKick).length, 1);
    expect(controller.recent(0), isEmpty);
  });

  test('isPersonalBest', () {
    expect(controller.isPersonalBest(controller.byId('b2')!), isTrue);
    expect(controller.isPersonalBest(controller.byId('b1')!), isFalse);
    expect(controller.isPersonalBest(controller.byId('v1')!), isTrue);
    expect(controller.isPersonalBest(controller.byId('v1')!, perPlayer: false), isFalse);
  });

  test('renamePlayer updates past results', () async {
    expect(await controller.renamePlayer('Riad', 'Riad R.'), 2);
    expect(controller.query(player: 'Riad R.').length, 2);
    expect(controller.query(player: 'Riad'), isEmpty);
    expect(await controller.renamePlayer('Nobody', 'X'), 0);
  });

  test('groupByDay', () {
    final Map<DateTime, List<Measurement>> groups = HistoryController.groupByDay(controller.items);
    expect(groups.keys.first, DateTime(2026, 11, 4));
    expect(groups[DateTime(2026, 11, 3)]!.map((Measurement m) => m.id), <String>['f1', 'b3']);
  });

  test('exportCsv escapes and converts units', () async {
    await controller.add(
      sampleMeasurement(id: 'csv', speedKmh: 160.9344, timestamp: DateTime(2026, 11, 7), playerName: 'O"Neil, Jr')
          .withNote('=SUM(A1)\nline two'),
    );
    final String csv = controller.exportCsv(items: <Measurement>[controller.byId('csv')!], unit: SpeedUnit.mph);
    final List<String> lines = csv.split('\r\n');
    expect(lines.first, startsWith('id,date,sport,source,player,speed (mph)'));
    expect(lines[1], contains('"O""Neil, Jr"'));
    expect(lines[1], contains(',100.0,'));
    expect(csv, contains('"\'=SUM(A1)\nline two"'));
    expect(controller.exportCsv().split('\r\n').where((String l) => l.isNotEmpty).length, 7);
  });

  test('storage failure keeps memory state', () async {
    store.failWith = StateError('disk');
    await controller.add(sampleMeasurement(id: 'x', timestamp: DateTime(2027)));
    expect(controller.items.first.id, 'x');
  });
}
