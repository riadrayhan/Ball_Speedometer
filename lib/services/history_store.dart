import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/measurement.dart';
import '../models/wire.dart';

/// Loads and saves the measurement history.
abstract class HistoryStore {
  /// Maximum number of measurements kept (newest win).
  static const int maxEntries = 5000;

  /// Never throws; returns newest-first measurements (empty when nothing is stored).
  Future<List<Measurement>> load();

  /// Persists [measurements] (any order; the newest [maxEntries] are kept).
  /// Throws on storage failure (the controller logs it and keeps memory state).
  Future<void> save(List<Measurement> measurements);
}

/// Sort order of the history: newest first, ties broken by id (deterministic).
int compareNewestFirst(Measurement a, Measurement b) {
  final int byTime = b.timestamp.microsecondsSinceEpoch.compareTo(a.timestamp.microsecondsSinceEpoch);
  return byTime != 0 ? byTime : b.id.compareTo(a.id);
}

/// Newest-first, capped to [HistoryStore.maxEntries].
List<Measurement> normalizeHistory(Iterable<Measurement> items) {
  final List<Measurement> sorted = items.toList()..sort(compareNewestFirst);
  return sorted.length > HistoryStore.maxEntries ? sorted.sublist(0, HistoryStore.maxEntries) : sorted;
}

/// [HistoryStore] writing `measurements.json` in the app documents directory.
///
/// File format: `{"version": 1, "savedAt": <ms>, "measurements": [...]}` (a bare
/// JSON list is also accepted). Writes go to `measurements.json.tmp`, are
/// flushed, then renamed over the real file, so a crash never leaves a
/// half-written history. A file that cannot be parsed is moved aside to
/// `measurements.corrupt.json` and the last complete temp file (if any) is
/// used instead; individual malformed entries are skipped.
class FileHistoryStore implements HistoryStore {
  FileHistoryStore({Future<Directory> Function()? directory})
      : _directory = directory ?? getApplicationDocumentsDirectory;

  static const String fileName = 'measurements.json';
  static const String tempFileName = 'measurements.json.tmp';
  static const String corruptFileName = 'measurements.corrupt.json';
  static const int formatVersion = 1;

  final Future<Directory> Function() _directory;

  // Serializes saves so an older snapshot can never overwrite a newer one.
  Future<void> _pending = Future<void>.value();

  Future<File> _file(String name) async {
    final Directory dir = await _directory();
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<List<Measurement>> load() async {
    try {
      await _pending;
      final File main = await _file(fileName);
      final File temp = await _file(tempFileName);
      if (await main.exists()) {
        final List<Measurement>? parsed = await _read(main);
        if (parsed != null) return normalizeHistory(parsed);
        await _quarantine(main);
      }
      if (await temp.exists()) {
        final List<Measurement>? parsed = await _read(temp);
        if (parsed != null) {
          // A complete write that crashed before the rename: promote it.
          await temp.rename(main.path);
          return normalizeHistory(parsed);
        }
        await temp.delete();
      }
    } catch (e) {
      debugPrint('HistoryStore: could not load history ($e)');
    }
    return <Measurement>[];
  }

  @override
  Future<void> save(List<Measurement> measurements) {
    final List<Measurement> snapshot = normalizeHistory(measurements);
    final Future<void> next = _pending.catchError((Object _) {}).then((_) => _write(snapshot));
    _pending = next.catchError((Object _) {});
    return next;
  }

  Future<void> _write(List<Measurement> items) async {
    final File main = await _file(fileName);
    final File temp = await _file(tempFileName);
    await main.parent.create(recursive: true);
    final String payload = jsonEncode(<String, Object?>{
      'version': formatVersion,
      'savedAt': DateTime.now().millisecondsSinceEpoch,
      'measurements': <Map<String, Object?>>[for (final Measurement m in items) m.toJson()],
    });
    await temp.writeAsString(payload, flush: true);
    await temp.rename(main.path);
  }

  /// Parsed entries, or null if the file is not a readable history at all.
  Future<List<Measurement>?> _read(File file) async {
    final String text;
    try {
      text = await file.readAsString();
    } on FileSystemException catch (e) {
      debugPrint('HistoryStore: cannot read ${file.path}: $e');
      return null;
    }
    if (text.trim().isEmpty) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    final List<Object?>? entries = switch (decoded) {
      final List<Object?> list => list,
      final Map<String, Object?> map => Wire.toList(map['measurements']),
      _ => null,
    };
    if (entries == null) return null;
    final List<Measurement> out = <Measurement>[];
    final Set<String> seen = <String>{};
    for (final Object? entry in entries) {
      final Map<String, Object?>? json = Wire.toMap(entry);
      if (json == null) continue;
      try {
        final Measurement m = Measurement.fromJson(json);
        if (seen.add(m.id)) out.add(m);
      } on FormatException {
        // Skip a single bad entry rather than losing the whole history.
      }
    }
    return out;
  }

  Future<void> _quarantine(File file) async {
    try {
      final File target = await _file(corruptFileName);
      if (await target.exists()) await target.delete();
      await file.rename(target.path);
      debugPrint('HistoryStore: unreadable history moved to ${target.path}');
    } on FileSystemException catch (e) {
      debugPrint('HistoryStore: could not quarantine ${file.path}: $e');
    }
  }
}

/// In-memory [HistoryStore] for tests and previews.
class MemoryHistoryStore implements HistoryStore {
  MemoryHistoryStore([List<Measurement> initial = const <Measurement>[]]) : stored = normalizeHistory(initial);

  /// Last saved snapshot (newest first).
  List<Measurement> stored;

  /// Number of successful [save] calls.
  int saveCount = 0;

  /// When set, [save] throws it (to test failure handling).
  Object? failWith;

  @override
  Future<List<Measurement>> load() async => List<Measurement>.of(stored);

  @override
  Future<void> save(List<Measurement> measurements) async {
    final Object? failure = failWith;
    if (failure != null) throw failure;
    stored = normalizeHistory(measurements);
    saveCount++;
  }
}
