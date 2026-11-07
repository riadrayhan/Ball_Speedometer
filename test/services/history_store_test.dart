import 'dart:convert';
import 'dart:io';

import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/services/history_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_harness.dart';

void main() {
  late Directory dir;
  late FileHistoryStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bs_history_test');
    store = FileHistoryStore(directory: () async => dir);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  File file(String name) => File('${dir.path}${Platform.pathSeparator}$name');

  test('empty directory loads an empty history', () async {
    expect(await store.load(), isEmpty);
  });

  test('save then load round-trips newest first, with no temp file left', () async {
    final List<Measurement> items = <Measurement>[
      sampleMeasurement(id: 'old', timestamp: DateTime(2026, 1, 1)),
      sampleMeasurement(id: 'new', timestamp: DateTime(2026, 6, 1), playerName: 'Riad'),
      sampleMeasurement(id: 'mid', timestamp: DateTime(2026, 3, 1), sport: Sport.footballKick),
    ];
    await store.save(items);
    expect(await file(FileHistoryStore.fileName).exists(), isTrue);
    expect(await file(FileHistoryStore.tempFileName).exists(), isFalse);

    final List<Measurement> loaded = await FileHistoryStore(directory: () async => dir).load();
    expect(loaded.map((Measurement m) => m.id), <String>['new', 'mid', 'old']);
    expect(loaded.first, items[1]);

    final Map<String, Object?> json =
        jsonDecode(await file(FileHistoryStore.fileName).readAsString()) as Map<String, Object?>;
    expect(json['version'], FileHistoryStore.formatVersion);
    expect((json['measurements']! as List<Object?>).length, 3);
  });

  test('overwrites atomically on repeated saves', () async {
    await store.save(<Measurement>[sampleMeasurement(id: 'a')]);
    await store.save(<Measurement>[sampleMeasurement(id: 'b'), sampleMeasurement(id: 'c', timestamp: DateTime(2020))]);
    final List<Measurement> loaded = await store.load();
    expect(loaded.map((Measurement m) => m.id), <String>['b', 'c']);
  });

  test('concurrent saves apply in call order', () async {
    final List<Future<void>> saves = <Future<void>>[
      for (int i = 0; i < 10; i++) store.save(<Measurement>[sampleMeasurement(id: 'v$i')]),
    ];
    await Future.wait(saves);
    expect((await store.load()).single.id, 'v9');
  });

  test('corrupted file is quarantined and history starts empty', () async {
    await file(FileHistoryStore.fileName).writeAsString('{"version": 1, "measurements": [ {broken');
    expect(await store.load(), isEmpty);
    expect(await file(FileHistoryStore.corruptFileName).exists(), isTrue);
    expect(await file(FileHistoryStore.fileName).exists(), isFalse);
    await store.save(<Measurement>[sampleMeasurement(id: 'fresh')]);
    expect((await store.load()).single.id, 'fresh');
  });

  test('corrupted main file falls back to a complete temp file', () async {
    await file(FileHistoryStore.fileName).writeAsString('not json');
    final String temp = jsonEncode(<String, Object?>{
      'version': 1,
      'measurements': <Object?>[sampleMeasurement(id: 'rescued').toJson()],
    });
    await file(FileHistoryStore.tempFileName).writeAsString(temp);
    final List<Measurement> loaded = await store.load();
    expect(loaded.single.id, 'rescued');
    expect(await file(FileHistoryStore.fileName).exists(), isTrue);
    expect(await file(FileHistoryStore.tempFileName).exists(), isFalse);
  });

  test('bad entries are skipped, duplicates dropped, bare lists accepted', () async {
    await file(FileHistoryStore.fileName).writeAsString(jsonEncode(<Object?>[
      sampleMeasurement(id: 'ok1').toJson(),
      <String, Object?>{'id': 'broken'},
      42,
      sampleMeasurement(id: 'ok1').toJson(),
      sampleMeasurement(id: 'ok2', timestamp: DateTime(2020)).toJson(),
    ]));
    final List<Measurement> loaded = await store.load();
    expect(loaded.map((Measurement m) => m.id), <String>['ok1', 'ok2']);
  });

  test('caps the history at the newest 5000 entries', () async {
    final DateTime base = DateTime(2026, 1, 1);
    final List<Measurement> many = <Measurement>[
      for (int i = 0; i < HistoryStore.maxEntries + 25; i++)
        sampleMeasurement(id: 'm$i', timestamp: base.add(Duration(minutes: i))),
    ];
    await store.save(many);
    final List<Measurement> loaded = await store.load();
    expect(loaded.length, HistoryStore.maxEntries);
    expect(loaded.first.id, 'm${HistoryStore.maxEntries + 24}');
    expect(loaded.any((Measurement m) => m.id == 'm0'), isFalse);
  });

  test('MemoryHistoryStore records saves and can fail', () async {
    final MemoryHistoryStore memory = MemoryHistoryStore();
    await memory.save(<Measurement>[sampleMeasurement()]);
    expect(memory.saveCount, 1);
    expect((await memory.load()).single.id, 'm1');
    memory.failWith = StateError('disk full');
    expect(() => memory.save(const <Measurement>[]), throwsStateError);
  });
}
