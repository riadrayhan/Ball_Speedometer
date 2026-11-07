import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/screens/onboarding/onboarding_screen.dart';
import 'package:ball_speedometer/screens/onboarding/onboarding_strings.dart';
import 'package:ball_speedometer/screens/settings/privacy_screen.dart';
import 'package:ball_speedometer/screens/settings/terms_screen.dart';
import 'package:ball_speedometer/screens/shell/app_shell.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import '../home/screen_test_utils.dart';

/// A first-run harness (onboarding not done) with a fake camera permission.
TestHarness firstRun({
  CameraPermissionStatus permission = CameraPermissionStatus.granted,
  bool grantOnRequest = true,
  AppLanguage language = AppLanguage.en,
}) {
  return TestHarness(
    settings: AppSettings(language: language),
    channel: FakeSpeedChannel(autoDeliver: false, permission: permission, grantOnRequest: grantOnRequest),
  );
}

Future<void> goToLastPage(WidgetTester tester) async {
  for (int i = 0; i < OnboardingScreen.pageCount - 1; i++) {
    await tester.tap(find.byKey(OnboardingScreen.nextKey));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('first page offers the language toggle and switches to Bangla', (WidgetTester tester) async {
    final TestHarness h = firstRun();
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();

    expect(find.text(L10n.en.onboardingSetupTitle), findsOneWidget);
    expect(find.bySemanticsLabel('বাংলা'), findsOneWidget);
    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();

    expect(h.settings.language, AppLanguage.bn);
    expect(h.settingsStore.stored!.language, AppLanguage.bn);
    expect(find.text(L10n.bn.onboardingSetupTitle), findsOneWidget);
    expect(find.text(L10n.bn.next), findsOneWidget);
  });

  testWidgets('Next walks through four pages; the last asks for the camera', (WidgetTester tester) async {
    final TestHarness h = firstRun(permission: CameraPermissionStatus.denied);
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Page 1 of 4'), findsOneWidget);
    await tester.tap(find.byKey(OnboardingScreen.nextKey));
    await tester.pumpAndSettle();
    expect(find.text(L10n.en.onboardingCalibrateTitle), findsOneWidget);
    await tester.tap(find.byKey(OnboardingScreen.nextKey));
    await tester.pumpAndSettle();
    expect(find.text(L10n.en.onboardingSpeedTitle), findsOneWidget);
    await tester.tap(find.byKey(OnboardingScreen.nextKey));
    await tester.pumpAndSettle();
    expect(find.text(L10n.en.onboardingVideoTitle), findsOneWidget);
    expect(find.bySemanticsLabel('Page 4 of 4'), findsOneWidget);
    expect(find.byKey(OnboardingScreen.nextKey), findsNothing);
    expect(find.byKey(OnboardingScreen.skipKey), findsNothing);
    expect(find.text('Allow camera'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('allowing the camera finishes onboarding and opens the shell', (WidgetTester tester) async {
    final TestHarness h = firstRun(permission: CameraPermissionStatus.denied);
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();
    await goToLastPage(tester);

    await tester.tap(find.byKey(OnboardingScreen.primaryKey));
    await pumpFor(tester);

    expect(h.channel.calls, contains('requestCameraPermission'));
    expect(h.settings.onboardingDone, isTrue);
    expect(h.settingsStore.stored!.onboardingDone, isTrue);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('a denied camera is handled gracefully and onboarding can still finish', (WidgetTester tester) async {
    final TestHarness h = firstRun(permission: CameraPermissionStatus.denied, grantOnRequest: false);
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();
    await goToLastPage(tester);

    await tester.tap(find.byKey(OnboardingScreen.primaryKey));
    await tester.pumpAndSettle();
    expect(h.settings.onboardingDone, isFalse);
    expect(find.text(L10n.en.onboardingCameraDenied), findsOneWidget);
    expect(find.text(L10n.en.continueLabel), findsOneWidget);
    // The user may ask again.
    expect(find.descendant(of: find.byKey(OnboardingScreen.secondaryKey), matching: find.text('Allow camera')),
        findsOneWidget);

    await tester.tap(find.byKey(OnboardingScreen.primaryKey));
    await pumpFor(tester);
    expect(h.settings.onboardingDone, isTrue);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('a blocked camera offers Android settings', (WidgetTester tester) async {
    final TestHarness h = firstRun(permission: CameraPermissionStatus.permanentlyDenied);
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();
    await goToLastPage(tester);

    expect(find.text(L10n.en.onboardingCameraBlocked), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(h.channel.calls, contains('openAppSettings'));
    expect(h.channel.calls, isNot(contains('requestCameraPermission')));

    // Allowed in Android settings, then back in the app.
    h.channel.permission = CameraPermissionStatus.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(L10n.en.onboardingCameraReady), findsOneWidget);
    expect(find.text(L10n.en.getStarted), findsOneWidget);
  });

  testWidgets('the last page links the terms and the privacy policy', (WidgetTester tester) async {
    final TestHarness h = firstRun();
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(OnboardingScreen.skipKey));
    await tester.pumpAndSettle();

    final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    for (final (Key key, Type page) in <(Key, Type)>[
      (OnboardingScreen.termsLinkKey, TermsScreen),
      (OnboardingScreen.privacyLinkKey, PrivacyScreen),
    ]) {
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
    }
    expect(h.settings.onboardingDone, isFalse, reason: 'reading the terms does not finish onboarding');
  });

  testWidgets('Skip jumps to the last page; Not now finishes without asking', (WidgetTester tester) async {
    final TestHarness h = firstRun(permission: CameraPermissionStatus.denied);
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(OnboardingScreen.skipKey));
    await tester.pumpAndSettle();
    expect(find.text(L10n.en.onboardingVideoTitle), findsOneWidget);

    await tester.tap(find.text('Not now'));
    await pumpFor(tester);
    expect(h.channel.calls, isNot(contains('requestCameraPermission')));
    expect(h.settings.onboardingDone, isTrue);
  });

  testWidgets('in the app, finishing swaps the home to the shell', (WidgetTester tester) async {
    final TestHarness h = firstRun();
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);

    await tester.tap(find.byKey(OnboardingScreen.skipKey));
    await tester.pumpAndSettle();
    expect(find.text(L10n.en.getStarted), findsOneWidget);
    await tester.tap(find.byKey(OnboardingScreen.primaryKey));
    await pumpFor(tester);

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(h.settingsStore.stored!.onboardingDone, isTrue);
    // Only one shell: the app swapped its home, nothing was pushed on top.
    expect(find.byType(AppShell, skipOffstage: false), findsOneWidget);
  });

  testWidgets('every page fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
    useSmallPhone(tester);
    final TestHarness h = firstRun(permission: CameraPermissionStatus.permanentlyDenied, language: AppLanguage.bn);
    addTearDown(h.dispose);
    await h.pump(tester, const OnboardingScreen());
    await tester.pumpAndSettle();
    for (int i = 0; i < OnboardingScreen.pageCount - 1; i++) {
      await tester.tap(find.byKey(OnboardingScreen.nextKey));
      await tester.pumpAndSettle();
    }
    expect(find.text(L10n.bn.onboardingCameraBlocked), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
