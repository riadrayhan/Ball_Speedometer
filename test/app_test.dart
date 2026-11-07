import 'dart:async';

import 'package:ball_speedometer/app.dart';
import 'package:ball_speedometer/app_routes.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/live/live_screen.dart';
import 'package:ball_speedometer/screens/onboarding/onboarding_screen.dart';
import 'package:ball_speedometer/screens/shell/app_shell.dart';
import 'package:ball_speedometer/services/announcer.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/history_store.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/services/speed_channel.dart';
import 'package:ball_speedometer/state/history_controller.dart';
import 'package:ball_speedometer/state/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'helpers/test_harness.dart';

void main() {
  testWidgets('boots to onboarding with a FakeSpeedChannel, then into the shell', (WidgetTester tester) async {
    final TestHarness harness = TestHarness(settings: AppSettings());
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    final BuildContext context = tester.element(find.byType(OnboardingScreen));
    expect(context.read<SpeedChannel>(), same(harness.channel));
    expect(context.read<Announcer>(), same(harness.announcer));

    // Four pages: Skip jumps to the last (camera permission) page, which has "Get started".
    await tester.tap(find.byKey(OnboardingScreen.skipKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text(L10n.en.getStarted));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(harness.settingsStore.stored!.onboardingDone, isTrue);
  });

  testWidgets('switches language live', (WidgetTester tester) async {
    final TestHarness harness = TestHarness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(find.text('History'), findsWidgets);
    await harness.settings.setLanguage(AppLanguage.bn);
    await tester.pumpAndSettle();
    expect(find.text('ইতিহাস'), findsWidgets);
  });

  testWidgets('demo mode swaps in a FakeSpeedChannel', (WidgetTester tester) async {
    final SettingsController settings =
        SettingsController(store: MemorySettingsStore(), initial: AppSettings(onboardingDone: true));
    final HistoryController history = HistoryController(store: MemoryHistoryStore());
    final Announcer announcer = Announcer(speech: RecordingSpeechEngine(), haptic: () async {});
    addTearDown(announcer.dispose);
    await tester.pumpWidget(BallSpeedometerApp(settings: settings, history: history, announcer: announcer));
    await tester.pumpAndSettle();
    BuildContext context() => tester.element(find.byType(AppShell));
    expect(context().read<SpeedChannel>(), isA<MethodChannelSpeedChannel>());

    await settings.setDemoMode(true);
    await tester.pump();
    final SpeedChannel demo = context().read<SpeedChannel>();
    expect(demo, isA<FakeSpeedChannel>());

    await settings.setDemoMode(false);
    await tester.pump();
    await tester.pump();
    expect(context().read<SpeedChannel>(), isA<MethodChannelSpeedChannel>());
    expect((demo as FakeSpeedChannel).isDisposed, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('routes open their screens with a transition', (WidgetTester tester) async {
    final TestHarness harness = TestHarness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final BuildContext context = tester.element(find.byType(AppShell));
    unawaited(AppRoutes.openLive(context, Sport.footballKick));
    // The live screen's demo pitch and armed gauge animate forever: pump fixed frames, never settle.
    Future<void> pumpFrames() async {
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await pumpFrames();
    expect(find.byType(LiveScreen), findsOneWidget);
    expect(find.text('Football kick'), findsOneWidget);
    final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.pop();
    await pumpFrames();
    await tester.pumpAndSettle();
    expect(find.byType(LiveScreen), findsNothing);

    for (final Future<void> Function() open in <Future<void> Function()>[
      () => AppRoutes.openVideoAnalysis(context, sport: Sport.cricketBowling),
      () => AppRoutes.openMeasurement(context, 'abc'),
      () => AppRoutes.openSetupGuide(context),
      () => AppRoutes.openPlayers(context),
      () => AppRoutes.openAccuracyInfo(context),
      () => AppRoutes.openPrivacy(context),
      () => AppRoutes.openTerms(context),
    ]) {
      unawaited(open());
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
    }
  });
}
