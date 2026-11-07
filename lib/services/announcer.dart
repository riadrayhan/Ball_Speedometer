import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../core/l10n.dart';
import '../core/units.dart';
import '../models/measurement.dart';
import 'settings_store.dart';

/// Minimal text-to-speech surface used by [Announcer] (mockable in tests).
abstract class SpeechEngine {
  Future<bool> isLanguageAvailable(String languageTag);

  Future<void> setLanguage(String languageTag);

  Future<void> speak(String text);

  Future<void> stop();
}

/// [SpeechEngine] over `flutter_tts` (created lazily on first use).
class FlutterTtsSpeechEngine implements SpeechEngine {
  FlutterTts? _tts;
  bool _configured = false;

  Future<FlutterTts> _engine() async {
    final FlutterTts tts = _tts ??= FlutterTts();
    if (!_configured) {
      _configured = true;
      await tts.awaitSpeakCompletion(false);
      await tts.setSpeechRate(0.5);
      await tts.setPitch(1.0);
      await tts.setVolume(1.0);
    }
    return tts;
  }

  @override
  Future<bool> isLanguageAvailable(String languageTag) async {
    final Object? result = await (await _engine()).isLanguageAvailable(languageTag);
    return result == true || result == 1;
  }

  @override
  Future<void> setLanguage(String languageTag) async {
    await (await _engine()).setLanguage(languageTag);
  }

  @override
  Future<void> speak(String text) async {
    await (await _engine()).speak(text);
  }

  @override
  Future<void> stop() async {
    final FlutterTts? tts = _tts;
    if (tts != null) await tts.stop();
  }
}

/// Speaks each result and plays a haptic. Never throws.
///
/// English: "one hundred thirty two kilometres per hour".
/// Bangla: "ঘণ্টায় ১৩২ কিলোমিটার" with a bn-BD (or bn-IN) voice when the
/// device has one, otherwise the English phrase.
class Announcer {
  Announcer({SpeechEngine? speech, Future<void> Function()? haptic})
      : _speech = speech ?? FlutterTtsSpeechEngine(),
        _haptic = haptic ?? HapticFeedback.heavyImpact;

  static const List<String> banglaVoiceTags = <String>['bn-BD', 'bn-IN', 'bn'];
  static const List<String> englishVoiceTags = <String>['en-GB', 'en-US', 'en'];
  static const Duration _callTimeout = Duration(seconds: 3);

  final SpeechEngine _speech;
  final Future<void> Function() _haptic;
  final Map<AppLanguage, String?> _voiceTags = <AppLanguage, String?>{};
  String? _activeTag;
  bool _disposed = false;

  /// Announces [m] in [unit] / [language]. Voice and haptic can be switched off.
  Future<void> announce(
    Measurement m,
    SpeedUnit unit,
    AppLanguage language, {
    HeadlineSpeed headline = HeadlineSpeed.release,
    bool voiceEnabled = true,
    bool hapticsEnabled = true,
  }) async {
    if (_disposed) return;
    if (hapticsEnabled) await _safe('haptic', _haptic);
    if (!voiceEnabled) return;
    await speakSpeed(m.headlineKmh(headline), unit, language);
  }

  /// [announce] with the user's settings (unit, language, headline, voice, haptics).
  Future<void> announceWithSettings(Measurement m, AppSettings settings) => announce(
        m,
        settings.unit,
        settings.language,
        headline: settings.headlineSpeed,
        voiceEnabled: settings.voiceEnabled,
        hapticsEnabled: settings.hapticsEnabled,
      );

  /// Speaks a speed phrase without the haptic.
  Future<void> speakSpeed(double kmh, SpeedUnit unit, AppLanguage language) async {
    if (_disposed || !kmh.isFinite) return;
    final String? banglaTag = language == AppLanguage.bn ? await _voiceFor(AppLanguage.bn) : null;
    final bool bangla = banglaTag != null;
    final String? tag = bangla ? banglaTag : await _voiceFor(AppLanguage.en);
    await speakText(phrase(kmh, unit, bangla: bangla), languageTag: tag);
  }

  /// Speaks arbitrary text with [languageTag] (null keeps the current voice).
  Future<void> speakText(String text, {String? languageTag}) async {
    if (_disposed || text.trim().isEmpty) return;
    await _safe('stop', _speech.stop);
    if (languageTag != null && languageTag != _activeTag) {
      final bool ok = await _safe('setLanguage', () => _speech.setLanguage(languageTag));
      if (ok) _activeTag = languageTag;
    }
    await _safe('speak', () => _speech.speak(text));
  }

  Future<void> stop() async {
    await _safe('stop', _speech.stop);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_safe('stop', _speech.stop));
  }

  /// First available voice tag for [language], cached; null if none.
  Future<String?> _voiceFor(AppLanguage language) async {
    if (_voiceTags.containsKey(language)) return _voiceTags[language];
    final List<String> candidates = language == AppLanguage.bn ? banglaVoiceTags : englishVoiceTags;
    String? found;
    for (final String tag in candidates) {
      bool available = false;
      await _safe('isLanguageAvailable', () async {
        available = await _speech.isLanguageAvailable(tag);
      });
      if (available) {
        found = tag;
        break;
      }
    }
    _voiceTags[language] = found;
    return found;
  }

  /// Runs [action] with a timeout; returns false (and logs) on any failure.
  Future<bool> _safe(String what, Future<void> Function() action) async {
    try {
      await action().timeout(_callTimeout);
      return true;
    } catch (e) {
      debugPrint('Announcer: $what failed: $e');
      return false;
    }
  }

  /// The spoken phrase for [kmh] in [unit].
  static String phrase(double kmh, SpeedUnit unit, {required bool bangla}) {
    final double value = unit.fromKmh(kmh);
    if (bangla) {
      final String n = L10n.toBanglaDigits(L10n.formatLatinNumber(value, decimals: unit.decimals).replaceAll(',', ''));
      return switch (unit) {
        SpeedUnit.kmh => 'ঘণ্টায় $n কিলোমিটার',
        SpeedUnit.mph => 'ঘণ্টায় $n মাইল',
        SpeedUnit.mps => 'সেকেন্ডে $n মিটার',
      };
    }
    final String words = spellNumberEn(value, decimals: unit.decimals);
    return switch (unit) {
      SpeedUnit.kmh => '$words kilometres per hour',
      SpeedUnit.mph => '$words miles per hour',
      SpeedUnit.mps => '$words metres per second',
    };
  }

  static const List<String> _ones = <String>[
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', //
    'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen',
  ];
  static const List<String> _tens = <String>[
    '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety', //
  ];

  /// English words for [value] rounded to [decimals]: 132 -> "one hundred thirty two",
  /// 36.7 (1 decimal) -> "thirty six point seven".
  static String spellNumberEn(num value, {int decimals = 0}) {
    if (value is double && !value.isFinite) return '';
    final String fixed = value.abs().toStringAsFixed(decimals.clamp(0, 3));
    final List<String> parts = fixed.split('.');
    final int whole = int.parse(parts[0]);
    final StringBuffer out = StringBuffer();
    final bool negative = value < 0 && (whole != 0 || (parts.length > 1 && int.parse(parts[1]) != 0));
    if (negative) out.write('minus ');
    out.write(_spellInt(whole));
    if (parts.length > 1) {
      final String fraction = parts[1].replaceFirst(RegExp(r'0+$'), '');
      if (fraction.isNotEmpty) {
        out.write(' point');
        for (final int unit in fraction.codeUnits) {
          out.write(' ${_ones[unit - 0x30]}');
        }
      }
    }
    return out.toString();
  }

  static String _spellInt(int n) {
    if (n < 20) return _ones[n];
    if (n < 100) return n % 10 == 0 ? _tens[n ~/ 10] : '${_tens[n ~/ 10]} ${_ones[n % 10]}';
    if (n < 1000) {
      final String head = '${_ones[n ~/ 100]} hundred';
      return n % 100 == 0 ? head : '$head ${_spellInt(n % 100)}';
    }
    if (n < 1000000) {
      final String head = '${_spellInt(n ~/ 1000)} thousand';
      return n % 1000 == 0 ? head : '$head ${_spellInt(n % 1000)}';
    }
    return n.toString();
  }
}
