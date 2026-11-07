// Shared test scaffolding. Screen tests (test/screens/<feature>/) import it with
// a relative path, e.g. `import '../../helpers/test_harness.dart';`.

import 'package:ball_speedometer/app.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/theme.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/services/announcer.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/history_store.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/state/history_controller.dart';
import 'package:ball_speedometer/state/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Records what the [Announcer] would say instead of using a TTS engine.
class RecordingSpeechEngine implements SpeechEngine {
  RecordingSpeechEngine({this.availableTags = const <String>{'en-GB', 'en-US', 'bn-BD'}});

  final Set<String> availableTags;
  final List<String> spoken = <String>[];
  final List<String> languages = <String>[];
  int stops = 0;

  /// When set, every call throws it.
  Object? failWith;

  void _maybeFail() {
    final Object? failure = failWith;
    if (failure != null) throw failure;
  }

  @override
  Future<bool> isLanguageAvailable(String languageTag) async {
    _maybeFail();
    return availableTags.contains(languageTag);
  }

  @override
  Future<void> setLanguage(String languageTag) async {
    _maybeFail();
    languages.add(languageTag);
  }

  @override
  Future<void> speak(String text) async {
    _maybeFail();
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    _maybeFail();
    stops++;
  }
}

/// A plausible live measurement for tests.
Measurement sampleMeasurement({
  String id = 'm1',
  Sport sport = Sport.cricketBowling,
  double speedKmh = 132.4,
  DateTime? timestamp,
  String? playerName,
  MeasurementSource source = MeasurementSource.live,
  double confidence = 0.86,
}) {
  return Measurement(
    id: id,
    timestamp: timestamp ?? DateTime(2026, 11, 7, 18, 30),
    sport: sport,
    source: source,
    speedKmh: speedKmh,
    releaseSpeedKmh: speedKmh,
    averageSpeedKmh: speedKmh * 0.95,
    endSpeedKmh: speedKmh * 0.9,
    postBounceSpeedKmh: sport == Sport.cricketBowling ? speedKmh * 0.78 : null,
    confidence: confidence,
    errorMarginKmh: speedKmh * 0.025,
    pointsUsed: 28,
    fps: 60,
    flightTimeMs: 512.5,
    distanceM: 18.9,
    bounceIndex: sport == Sport.cricketBowling ? 21 : null,
    releaseHeightM: 2.15,
    track: const <Offset>[Offset(0.14, 0.52), Offset(0.3, 0.58), Offset(0.5, 0.64)],
    warnings: const <String>[],
    playerName: playerName,
  );
}

/// Everything a widget test needs: in-memory stores, controllers, a
/// [FakeSpeedChannel] and a silent [Announcer]. Default settings have
/// onboarding done and demo mode on. Call [dispose] at the end (or use
/// `addTearDown(harness.dispose)`).
class TestHarness {
  TestHarness({AppSettings? settings, List<Measurement> history = const <Measurement>[], FakeSpeedChannel? channel})
      : settingsStore = MemorySettingsStore(settings),
        historyStore = MemoryHistoryStore(history),
        channel = channel ?? FakeSpeedChannel(autoDeliver: false),
        speech = RecordingSpeechEngine() {
    this.settings =
        SettingsController(store: settingsStore, initial: settings ?? AppSettings(onboardingDone: true, demoMode: true));
    this.history = HistoryController(store: historyStore, initial: history);
    announcer = Announcer(speech: speech, haptic: () async => hapticCount++);
  }

  final MemorySettingsStore settingsStore;
  final MemoryHistoryStore historyStore;
  final FakeSpeedChannel channel;
  final RecordingSpeechEngine speech;
  late final SettingsController settings;
  late final HistoryController history;
  late final Announcer announcer;
  int hapticCount = 0;

  /// The whole app (onboarding / shell as `home`) on the harness state.
  Widget app() => BallSpeedometerApp(settings: settings, history: history, speedChannel: channel, announcer: announcer);

  /// [child] as the home of a themed, localized MaterialApp with all providers.
  Widget wrap(Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<HistoryController>.value(value: history),
        Provider<Announcer>.value(value: announcer),
      ],
      child: SpeedChannelScope(
        channel: channel,
        child: Consumer<SettingsController>(
          builder: (BuildContext context, SettingsController s, Widget? _) => L10nScope(
            l10n: L10n(s.language),
            child: MaterialApp(
              theme: buildAppTheme(),
              locale: s.language.locale,
              supportedLocales: const <Locale>[Locale('en'), Locale('bn')],
              localizationsDelegates: const <LocalizationsDelegate<Object>>[
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: child,
            ),
          ),
        ),
      ),
    );
  }

  /// Pumps [wrap]([child]).
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(wrap(child));

  void dispose() {
    channel.dispose();
    announcer.dispose();
  }
}
