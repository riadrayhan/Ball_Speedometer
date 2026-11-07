import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/screens/settings/players_screen.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import '../home/screen_test_utils.dart';

TestHarness withPlayers(List<String> players, {String? current, List<Measurement> history = const <Measurement>[]}) {
  return TestHarness(
    settings: AppSettings(onboardingDone: true, demoMode: true, players: players, currentPlayer: current),
    history: history,
  );
}

Future<void> openMenu(WidgetTester tester, String name, String action) async {
  await tester.tap(find.byKey(PlayersScreen.menuKey(name)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adds the first player from the empty state and makes them current', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();

    expect(find.text('No players yet'), findsOneWidget);
    await tester.tap(find.text('Add player'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Taskin');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(h.settings.players, <String>['Taskin']);
    expect(h.settings.currentPlayer, 'Taskin');
    expect(h.settingsStore.stored!.players, <String>['Taskin']);
    expect(find.byKey(PlayersScreen.rowKey('Taskin')), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
  });

  testWidgets('rejects empty and duplicate names', (WidgetTester tester) async {
    final TestHarness h = withPlayers(<String>['Taskin'], current: 'Taskin');
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(PlayersScreen.addKey));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name'), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' taskin ');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('There is already a player with this name'), findsOneWidget);
    expect(h.settings.players, <String>['Taskin']);

    await tester.enterText(find.byType(TextField), 'Mustafiz');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(h.settings.players, <String>['Taskin', 'Mustafiz']);
    // A current player already exists, so the new one does not take over.
    expect(h.settings.currentPlayer, 'Taskin');
  });

  testWidgets('renames a player in settings and in past results', (WidgetTester tester) async {
    final TestHarness h = withPlayers(
      <String>['Taskin', 'Mustafiz'],
      current: 'Taskin',
      history: <Measurement>[sampleMeasurement(id: 'a', playerName: 'Taskin'), sampleMeasurement(id: 'b')],
    );
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();
    expect(find.text('1 result · best 132 km/h'), findsOneWidget);

    await openMenu(tester, 'Taskin', 'Rename');
    expect(find.text('Rename player'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Taskin'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Taskin Ahmed');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(h.settings.players, <String>['Taskin Ahmed', 'Mustafiz']);
    expect(h.settings.currentPlayer, 'Taskin Ahmed');
    expect(h.history.byId('a')!.playerName, 'Taskin Ahmed');
    expect(h.history.byId('b')!.playerName, isNull);
    expect(find.text('Renamed to Taskin Ahmed'), findsOneWidget);
  });

  testWidgets('removing a player asks first, keeps results and can be undone', (WidgetTester tester) async {
    final TestHarness h = withPlayers(
      <String>['Taskin', 'Mustafiz', 'Shoriful'],
      current: 'Mustafiz',
      history: <Measurement>[sampleMeasurement(id: 'a', playerName: 'Mustafiz')],
    );
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();

    await openMenu(tester, 'Mustafiz', 'Remove');
    expect(find.text('Remove Mustafiz?'), findsOneWidget);
    expect(find.text('Their 1 past result stays in your history under this name.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(h.settings.players, <String>['Taskin', 'Shoriful']);
    expect(h.settings.currentPlayer, isNull);
    expect(h.history.byId('a')!.playerName, 'Mustafiz');
    expect(find.text('Removed Mustafiz'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(h.settings.players, <String>['Taskin', 'Mustafiz', 'Shoriful']);
    expect(h.settings.currentPlayer, 'Mustafiz');
  });

  testWidgets('tapping a row sets the current player; No player clears it', (WidgetTester tester) async {
    final TestHarness h = withPlayers(<String>['Taskin', 'Mustafiz'], current: 'Taskin');
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mustafiz'));
    await tester.pumpAndSettle();
    expect(h.settings.currentPlayer, 'Mustafiz');
    expect(h.settingsStore.stored!.currentPlayer, 'Mustafiz');

    await tester.tap(find.byKey(PlayersScreen.noneKey));
    await tester.pumpAndSettle();
    expect(h.settings.currentPlayer, isNull);

    await openMenu(tester, 'Taskin', 'Make current');
    expect(h.settings.currentPlayer, 'Taskin');
  });

  testWidgets('drag handles reorder the players', (WidgetTester tester) async {
    final TestHarness h = withPlayers(<String>['Taskin', 'Mustafiz', 'Shoriful']);
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();

    final Finder handle = find.descendant(
      of: find.byKey(PlayersScreen.rowKey('Taskin')),
      matching: find.byIcon(Icons.drag_indicator_rounded),
    );
    final TestGesture drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 50));
    for (int i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(h.settings.players.first, isNot('Taskin'));
    expect(h.settings.players.toSet(), <String>{'Taskin', 'Mustafiz', 'Shoriful'});
  });

  testWidgets('fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
    useSmallPhone(tester);
    final TestHarness h = TestHarness(
      settings: AppSettings(
        onboardingDone: true,
        language: AppLanguage.bn,
        players: const <String>['তাসকিন আহমেদ', 'মুস্তাফিজুর রহমান', 'শরিফুল ইসলাম'],
        currentPlayer: 'তাসকিন আহমেদ',
      ),
      history: <Measurement>[sampleMeasurement(playerName: 'তাসকিন আহমেদ')],
    );
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();
    await scrollThrough(tester, find.byType(Scrollable).first, steps: 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the empty state fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
    useSmallPhone(tester);
    final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, language: AppLanguage.bn));
    addTearDown(h.dispose);
    await h.pump(tester, const PlayersScreen());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
