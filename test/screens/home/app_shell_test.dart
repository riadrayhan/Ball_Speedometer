import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/screens/home/home_screen.dart';
import 'package:ball_speedometer/screens/shell/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import 'screen_test_utils.dart';

int stackIndex(WidgetTester tester) => tester.widget<IndexedStack>(find.byKey(AppShell.stackKey)).index!;

Finder navLabel(String label) =>
    find.descendant(of: find.byKey(AppShell.navigationBarKey), matching: find.text(label));

/// Sends the Android system back gesture.
Future<void> systemBack(WidgetTester tester) async {
  final ByteData message = const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute'));
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage('flutter/navigation', message, (_) {});
  await pumpFor(tester, const Duration(milliseconds: 600));
}

void main() {
  testWidgets('starts on Measure and switches tabs from the navigation bar', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);

    expect(stackIndex(tester), ShellTab.measure.index);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(navLabel('History'));
    await pumpFor(tester, const Duration(milliseconds: 700));
    expect(stackIndex(tester), ShellTab.history.index);

    await tester.tap(navLabel('Settings'));
    await pumpFor(tester, const Duration(milliseconds: 700));
    expect(stackIndex(tester), ShellTab.settings.index);

    await tester.tap(navLabel('Measure'));
    await pumpFor(tester, const Duration(milliseconds: 700));
    expect(stackIndex(tester), ShellTab.measure.index);
  });

  testWidgets('keeps every tab mounted (IndexedStack) and pauses hidden tickers', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);
    await tester.tap(navLabel('Settings'));
    await pumpFor(tester, const Duration(milliseconds: 700));

    // Home stays mounted while hidden, with its tickers muted.
    expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
    expect(TickerMode.of(tester.element(find.byType(HomeScreen, skipOffstage: false))), isFalse);
    await tester.tap(navLabel('Measure'));
    await pumpFor(tester, const Duration(milliseconds: 700));
    expect(TickerMode.of(tester.element(find.byType(HomeScreen))), isTrue);
  });

  testWidgets('system back on another tab returns to Measure instead of leaving', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);
    await tester.tap(navLabel('Settings'));
    await pumpFor(tester, const Duration(milliseconds: 700));
    expect(stackIndex(tester), ShellTab.settings.index);

    await systemBack(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(stackIndex(tester), ShellTab.measure.index);
  });

  testWidgets("Home's See all opens the History tab", (WidgetTester tester) async {
    useTallPhone(tester);
    final TestHarness h = TestHarness(
      history: <Measurement>[
        sampleMeasurement(id: 'a', timestamp: DateTime(2026, 11, 7, 10)),
        sampleMeasurement(id: 'b', speedKmh: 120, timestamp: DateTime(2026, 11, 6, 10)),
      ],
    );
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);

    await tester.tap(find.byKey(HomeScreen.seeAllKey));
    await pumpFor(tester, const Duration(milliseconds: 700));
    expect(stackIndex(tester), ShellTab.history.index);
  });

  testWidgets('navigation labels follow the language', (WidgetTester tester) async {
    final TestHarness h = TestHarness();
    addTearDown(h.dispose);
    await h.pump(tester, const AppShell());
    await pumpFor(tester);
    expect(navLabel('History'), findsOneWidget);

    await h.settings.setLanguage(AppLanguage.bn);
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(navLabel(L10n.bn.measure), findsOneWidget);
    expect(navLabel(L10n.bn.history), findsOneWidget);
    expect(navLabel(L10n.bn.settings), findsOneWidget);
  });
}
