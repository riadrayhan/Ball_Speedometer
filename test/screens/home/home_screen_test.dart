import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/guide/setup_guide_screen.dart';
import 'package:ball_speedometer/screens/history/measurement_detail_screen.dart';
import 'package:ball_speedometer/screens/home/home_screen.dart';
import 'package:ball_speedometer/screens/home/home_strings.dart';
import 'package:ball_speedometer/screens/home/personal_best_card.dart';
import 'package:ball_speedometer/screens/home/player_picker.dart';
import 'package:ball_speedometer/screens/live/live_screen.dart';
import 'package:ball_speedometer/screens/shell/app_shell.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/widgets/speed_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import 'screen_test_utils.dart';

/// Five results, newest first: bowling 128 (Taskin), football 96, bowling 141.7
/// (Taskin), throw 104, bowling 119.
List<Measurement> fiveResults() => <Measurement>[
      sampleMeasurement(id: 'm1', speedKmh: 128.4, timestamp: DateTime(2026, 11, 7, 18), playerName: 'Taskin'),
      sampleMeasurement(id: 'm2', sport: Sport.footballKick, speedKmh: 96.2, timestamp: DateTime(2026, 11, 7, 12)),
      sampleMeasurement(id: 'm3', speedKmh: 141.7, timestamp: DateTime(2026, 11, 6, 17), playerName: 'Taskin'),
      sampleMeasurement(id: 'm4', sport: Sport.cricketThrow, speedKmh: 104, timestamp: DateTime(2026, 11, 5, 9)),
      sampleMeasurement(id: 'm5', speedKmh: 119, timestamp: DateTime(2026, 11, 4, 9)),
    ];

Finder heroSpeed(double kmh) => find.descendant(
      of: find.byKey(PersonalBestCard.cardKey),
      matching: find.byWidgetPredicate((Widget w) => w is SpeedText && w.kmh == kmh),
    );

void main() {
  testWidgets('empty history invites the first ball and hides Recent', (WidgetTester tester) async {
    useTallPhone(tester);
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await tester.pumpAndSettle();

    expect(find.byKey(PersonalBestCard.emptyKey), findsOneWidget);
    expect(find.text('Bowl your first ball'), findsOneWidget);
    expect(find.byKey(PersonalBestCard.cardKey), findsNothing);
    expect(find.text('RECENT'), findsNothing);
    // The launchers and the pro-accuracy card are always there.
    for (final Sport sport in Sport.values) {
      expect(find.byKey(HomeScreen.sportCardKey(sport)), findsOneWidget);
    }
    expect(find.text('MOST ACCURATE'), findsOneWidget);
    expect(find.text('Add player'), findsOneWidget);
  });

  testWidgets('shows the personal best of the latest sport and the 3 newest results', (WidgetTester tester) async {
    useTallPhone(tester);
    final TestHarness h = TestHarness(history: fiveResults());
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);

    // Latest result is bowling: the hero shows the bowling best (141.7).
    expect(heroSpeed(141.7), findsOneWidget);
    expect(find.byKey(HomeScreen.recentKey('m1')), findsOneWidget);
    expect(find.byKey(HomeScreen.recentKey('m2')), findsOneWidget);
    expect(find.byKey(HomeScreen.recentKey('m3')), findsOneWidget);
    expect(find.byKey(HomeScreen.recentKey('m4')), findsNothing);
    expect(find.byKey(HomeScreen.seeAllKey), findsOneWidget);

    // Switch the hero to football.
    await tester.tap(find.byKey(const ValueKey<String>('home.personalBest.sport.football_kick')));
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(heroSpeed(96.2), findsOneWidget);
    expect(heroSpeed(141.7), findsNothing);
  });

  testWidgets('the hero follows the current player and the headline setting', (WidgetTester tester) async {
    useTallPhone(tester);
    final TestHarness h = TestHarness(
      history: fiveResults(),
      settings: AppSettings(
        onboardingDone: true,
        demoMode: true,
        players: const <String>['Taskin', 'Mustafiz'],
        currentPlayer: 'Taskin',
      ),
    );
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await pumpFor(tester);
    expect(find.text('PERSONAL BEST · TASKIN'), findsOneWidget);
    expect(heroSpeed(141.7), findsOneWidget);

    await h.settings.setCurrentPlayer('Mustafiz');
    await pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.byKey(PersonalBestCard.emptyKey), findsOneWidget);
    expect(find.textContaining('No results for Mustafiz yet'), findsOneWidget);

    await h.settings.setCurrentPlayer('Taskin');
    await h.settings.setHeadlineSpeed(HeadlineSpeed.average);
    await pumpFor(tester, const Duration(milliseconds: 400));
    // sampleMeasurement's average speed is 95 % of release.
    expect(heroSpeed(141.7 * 0.95), findsOneWidget);
  });

  testWidgets('a recent result opens its detail page', (WidgetTester tester) async {
    useTallPhone(tester);
    final TestHarness h = TestHarness(history: fiveResults());
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await pumpFor(tester);

    await tester.tap(find.byKey(HomeScreen.recentKey('m2')));
    await pumpFor(tester, const Duration(milliseconds: 800));
    final MeasurementDetailScreen detail = tester.widget(find.byType(MeasurementDetailScreen));
    expect(detail.measurementId, 'm2');
  });

  testWidgets('a sport card opens the live camera for that sport', (WidgetTester tester) async {
    useTallPhone(tester);
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await pumpFor(tester);

    await tester.tap(find.byKey(HomeScreen.sportCardKey(Sport.footballKick)));
    await pumpFor(tester, const Duration(milliseconds: 800));
    expect(tester.widget<LiveScreen>(find.byType(LiveScreen)).sport, Sport.footballKick);

    Navigator.of(tester.element(find.byType(LiveScreen))).pop();
    await pumpFor(tester, const Duration(milliseconds: 800));
    expect(find.byType(LiveScreen), findsNothing);
  });

  testWidgets('help opens the setup guide for the last sport', (WidgetTester tester) async {
    final TestHarness h = TestHarness(
      settings: AppSettings(onboardingDone: true, demoMode: true, lastSport: Sport.footballKick),
    );
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await pumpFor(tester);

    await tester.tap(find.byKey(HomeScreen.helpKey));
    await tester.pumpAndSettle();
    expect(tester.widget<SetupGuideScreen>(find.byType(SetupGuideScreen)).sport, Sport.footballKick);
  });

  testWidgets('the player chip adds the first player and makes them current', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(PlayerChip.chipKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Riad  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(h.settings.players, <String>['Riad']);
    expect(h.settings.currentPlayer, 'Riad');
    expect(h.settingsStore.stored!.currentPlayer, 'Riad');
    expect(find.text('Riad'), findsOneWidget);
  });

  testWidgets('the player picker switches the current player', (WidgetTester tester) async {
    final TestHarness h = TestHarness(
      history: fiveResults(),
      settings: AppSettings(
        onboardingDone: true,
        demoMode: true,
        players: const <String>['Taskin', 'Mustafiz'],
        currentPlayer: 'Taskin',
      ),
    );
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(PlayerChip.chipKey));
    await tester.pumpAndSettle();
    expect(find.text('Who is playing?'), findsOneWidget);
    expect(find.text('2 results · best 142 km/h'), findsOneWidget);

    await tester.tap(find.text('Mustafiz'));
    await tester.pumpAndSettle();
    expect(h.settings.currentPlayer, 'Mustafiz');
    expect(find.text('Who is playing?'), findsNothing);

    await tester.tap(find.byKey(PlayerChip.chipKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No player').last);
    await tester.pumpAndSettle();
    expect(h.settings.currentPlayer, isNull);
  });

  testWidgets('fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
    useSmallPhone(tester);
    final TestHarness h = TestHarness(
      history: fiveResults(),
      settings: AppSettings(
        onboardingDone: true,
        demoMode: true,
        language: AppLanguage.bn,
        players: const <String>['তাসকিন আহমেদ'],
        currentPlayer: 'তাসকিন আহমেদ',
      ),
    );
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);
    await scrollThrough(tester, find.byKey(HomeScreen.listKey));
    expect(tester.takeException(), isNull);
    expect(find.text(L10n.bn.homeTipAction), findsOneWidget);
  });

  testWidgets('fits a 360×640 phone with an empty history at 1.3× text', (WidgetTester tester) async {
    useSmallPhone(tester);
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const HomeScreen());
    await pumpFor(tester);
    await scrollThrough(tester, find.byKey(HomeScreen.listKey));
    expect(tester.takeException(), isNull);
  });
}
