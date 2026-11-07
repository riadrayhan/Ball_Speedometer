import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Tolerant readers for maps that arrive over the platform channel or from
/// JSON: ints and doubles are interchangeable, numeric strings are accepted,
/// and missing / malformed values become null (or the given default).
abstract final class Wire {
  static double? toDouble(Object? v) {
    final double? d = switch (v) {
      final num n => n.toDouble(),
      final String s => double.tryParse(s.trim()),
      _ => null,
    };
    return d != null && d.isFinite ? d : null;
  }

  static int? toInt(Object? v) => switch (v) {
        final int n => n,
        final double d when d.isFinite => d.round(),
        final String s => int.tryParse(s.trim()) ?? toDouble(s)?.round(),
        _ => null,
      };

  static bool? toBool(Object? v) => switch (v) {
        final bool b => b,
        final num n => n != 0,
        final String s when s == 'true' || s == '1' => true,
        final String s when s == 'false' || s == '0' => false,
        _ => null,
      };

  static String? toStr(Object? v) => switch (v) {
        final String s => s,
        null => null,
        _ => v.toString(),
      };

  /// A map with string keys (platform maps arrive as `Map<Object?, Object?>`).
  static Map<String, Object?>? toMap(Object? v) {
    if (v is! Map) return null;
    final Map<String, Object?> out = <String, Object?>{};
    v.forEach((Object? key, Object? value) {
      if (key != null) out[key.toString()] = value;
    });
    return out;
  }

  static List<Object?>? toList(Object? v) => v is List ? List<Object?>.of(v) : null;

  static List<String> toStringList(Object? v) {
    final List<Object?>? list = toList(v);
    if (list == null) return const <String>[];
    return <String>[
      for (final Object? e in list)
        if (e != null && e.toString().isNotEmpty) e.toString(),
    ];
  }

  /// A point from `[x, y]` (extra elements ignored) or `{x: .., y: ..}`.
  static Offset? toOffset(Object? v) {
    if (v is List && v.length >= 2) {
      final double? x = toDouble(v[0]);
      final double? y = toDouble(v[1]);
      return x != null && y != null ? Offset(x, y) : null;
    }
    final Map<String, Object?>? m = toMap(v);
    if (m != null) {
      final double? x = toDouble(m['x'] ?? m['nx']);
      final double? y = toDouble(m['y'] ?? m['ny']);
      return x != null && y != null ? Offset(x, y) : null;
    }
    return null;
  }

  /// Points from `[[x, y], ...]`; malformed entries are skipped.
  static List<Offset> toOffsets(Object? v) {
    final List<Object?>? list = toList(v);
    if (list == null) return const <Offset>[];
    return <Offset>[
      for (final Object? e in list)
        if (toOffset(e) case final Offset o) o,
    ];
  }

  /// `[[x, y], ...]` for the wire / JSON.
  static List<List<double>> fromOffsets(Iterable<Offset> points) =>
      <List<double>>[for (final Offset p in points) <double>[p.dx, p.dy]];

  /// Structural equality for decoded wire values (nested lists / maps).
  static bool deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (int i = 0; i < a.length; i++) {
        if (!deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final Object? key in a.keys) {
        if (!b.containsKey(key) || !deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// Rounds to [decimals] places (keeps persisted tracks compact).
  static double round(double v, int decimals) {
    if (!v.isFinite) return v;
    final double f = math.pow(10, decimals.clamp(0, 12)).toDouble();
    return (v * f).roundToDouble() / f;
  }
}
