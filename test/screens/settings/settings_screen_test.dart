import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/camera_info.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/screens/guide/accuracy_info_screen.dart';
import 'package:ball_speedometer/screens/guide/setup_guide_screen.dart';
import 'package:ball_speedometer/screens/settings/players_screen.dart';
import 'package:ball_speedometer/screens/settings/privacy_screen.dart';
import 'package:ball_speedometer/screens/settings/settings_screen.dart';
import 'package:ball_speedometer/screens/settings/terms_screen.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../helpers/test_harness.dart';
import '../home/screen_test_utils.dart';

Finder inTile(Key tile, Finder matching) => find.descendant(of: find.byKey(tile), matching: matching);

Future<TestHarness> pumpSettings(WidgetTester tester, {List<Measurement> history = const <Measurement>[]}) async {
  useTallPhone(tester, height: 4200);
  final TestHarness h = TestHarness(history: history);
  addTearDown(h.dispose);
  await h.pump(tester, const SettingsScreen());
  await tester.pumpAndSettle();
  return h;
}

void main() {
  testWidgets('general settings persist through the SettingsController', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(tester);

    await tester.tap(find.byKey(SettingsScreen.voiceKey));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.voiceEnabled, isFalse);

    await tester.tap(find.byKey(SettingsScreen.hapticsKey));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.hapticsEnabled, isFalse);

    await tester.tap(inTile(SettingsScreen.unitKey, find.text('mph')));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.unit, SpeedUnit.mph);
    expect(inTile(SettingsScreen.unitKey, find.text('Miles per hour')), findsOneWidget);

    await tester.tap(inTile(SettingsScreen.languageKey, find.text('বাংলা')));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.language, AppLanguage.bn);
    expect(find.text(L10n.bn.settings), findsOneWidget);
  });

  testWidgets('camera settings persist and explain themselves', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(tester);

    await tester.tap(inTile(SettingsScreen.frameRateKey, find.text('60')));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.targetFps, 60);
    expect(inTile(SettingsScreen.frameRateKey, find.textContaining('Twice the ball positions')), findsOneWidget);

    await tester.tap(inTile(SettingsScreen.resolutionKey, find.text('1080p')));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.resolution, CameraConfig.resolution1080p);

    await tester.tap(find.byKey(SettingsScreen.motionFreezeKey));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.motionFreeze, isFalse);

    // Indoor lighting disables the motion-freeze shutter.
    await tester.tap(inTile(SettingsScreen.lightingKey, find.text('Indoor')));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.lighting, CameraConfig.lightingIndoor);
    expect(tester.widget<SwitchListTile>(inTile(SettingsScreen.motionFreezeKey, find.byType(SwitchListTile))).onChanged,
        isNull);
    expect(find.textContaining('Not used indoors'), findsOneWidget);
    expect(h.settings.settings.cameraConfig.lighting, CameraConfig.lightingIndoor);
  });

  testWidgets('the sensitivity slider saves when released', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(tester);
    final int savesBefore = h.settingsStore.saveCount;
    final Finder slider = inTile(SettingsScreen.sensitivityKey, find.byType(Slider));

    await tester.drag(slider, const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.sensitivity, 1.0);
    expect(h.settingsStore.saveCount, savesBefore + 1, reason: 'one save per drag, not per tick');
    expect(inTile(SettingsScreen.sensitivityKey, find.text('Sensitive')), findsWidgets);
  });

  testWidgets('display settings persist', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(tester);

    await tester.tap(find.byKey(SettingsScreen.trackKey));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.showTrackOverlay, isFalse);

    await tester.tap(inTile(SettingsScreen.headlineKey, find.text('Average')));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.headlineSpeed, HeadlineSpeed.average);
    expect(inTile(SettingsScreen.headlineKey, find.textContaining('a little below release speed')), findsOneWidget);
  });

  testWidgets('demo mode toggles and confirms', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(tester);
    expect(h.settings.demoMode, isTrue);

    await tester.tap(find.byKey(SettingsScreen.demoKey));
    await tester.pumpAndSettle();
    expect(h.settingsStore.stored!.demoMode, isFalse);
    expect(find.text('Demo mode off: using the real camera.'), findsOneWidget);
  });

  testWidgets('restoring defaults keeps players and language', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(tester);
    await h.settings.setUnit(SpeedUnit.mps);
    await h.settings.addPlayer('Taskin', makeCurrent: true);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(SettingsScreen.resetKey));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
    await tester.pumpAndSettle();
    expect(h.settings.unit, SpeedUnit.kmh);
    expect(h.settings.players, <String>['Taskin']);
    expect(h.settings.currentPlayer, 'Taskin');
    expect(find.text('Settings restored to defaults'), findsOneWidget);
  });

  testWidgets('data actions are disabled without history', (WidgetTester tester) async {
    await pumpSettings(tester);
    expect(tester.widget<ListTile>(inTile(SettingsScreen.exportKey, find.byType(ListTile))).enabled, isFalse);
    expect(tester.widget<ListTile>(inTile(SettingsScreen.clearKey, find.byType(ListTile))).enabled, isFalse);
    expect(find.text('No measurements to export yet'), findsOneWidget);
  });

  testWidgets('clear history asks first and can be undone', (WidgetTester tester) async {
    final TestHarness h = await pumpSettings(
      tester,
      history: <Measurement>[sampleMeasurement(id: 'a'), sampleMeasurement(id: 'b', speedKmh: 110)],
    );
    expect(find.text('2 measurements, speeds in km/h'), findsOneWidget);

    await tester.tap(find.byKey(SettingsScreen.clearKey));
    await tester.pumpAndSettle();
    expect(find.text('Delete all 2 measurements?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(h.history.length, 2);

    await tester.tap(find.byKey(SettingsScreen.clearKey));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete all'));
    await tester.pumpAndSettle();
    expect(h.history.isEmpty, isTrue);
    expect(h.historyStore.stored, isEmpty);
    expect(find.text('History cleared'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(h.history.length, 2);
  });

  testWidgets('export reports when sharing is unavailable', (WidgetTester tester) async {
    await pumpSettings(tester, history: <Measurement>[sampleMeasurement()]);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(SettingsScreen.exportKey));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    // No share_plus / path_provider plugins in widget tests: the failure is shown, not thrown.
    expect(find.text('Could not open the share sheet.'), findsOneWidget);
  });

  testWidgets('shows the app version from package info', (WidgetTester tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Ball Speedometer',
      packageName: 'com.riad.ball_speedometer',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    await pumpSettings(tester);
    expect(inTile(SettingsScreen.versionKey, find.text('1.2.3 (45)')), findsOneWidget);
    expect(find.text('Ball Speedometer 1.2.3 (45)'), findsOneWidget);
  });

  testWidgets('about rows open their pages', (WidgetTester tester) async {
    await pumpSettings(tester);
    final NavigatorState navigator = tester.state<NavigatorState>(find.byType(Navigator).first);

    for (final (Key key, Type page) in <(Key, Type)>[
      (SettingsScreen.playersKey, PlayersScreen),
      (SettingsScreen.accuracyKey, AccuracyInfoScreen),
      (SettingsScreen.guideKey, SetupGuideScreen),
      (SettingsScreen.privacyKey, PrivacyScreen),
      (SettingsScreen.termsKey, TermsScreen),
      (SettingsScreen.licencesKey, LicensePage),
    ]) {
      await tester.scrollUntilVisible(find.byKey(key), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget, reason: '$key opens $page');
      navigator.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
    useSmallPhone(tester);
    final TestHarness h = TestHarness(
      settings: AppSettings(onboardingDone: true, demoMode: true, language: AppLanguage.bn, lighting: 'indoor'),
      history: <Measurement>[sampleMeasurement()],
    );
    addTearDown(h.dispose);
    await h.pump(tester, const SettingsScreen());
    await tester.pumpAndSettle();
    await scrollThrough(tester, find.byKey(SettingsScreen.listKey), steps: 40);
    expect(tester.takeException(), isNull);
  });
}
