import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/guide/accuracy_figures.dart';
import 'package:ball_speedometer/screens/guide/accuracy_info_screen.dart';
import 'package:ball_speedometer/screens/guide/accuracy_strings.dart';
import 'package:ball_speedometer/screens/guide/guide_strings.dart';
import 'package:ball_speedometer/screens/guide/setup_diagram.dart';
import 'package:ball_speedometer/screens/guide/setup_guide_screen.dart';
import 'package:ball_speedometer/screens/settings/privacy_screen.dart';
import 'package:ball_speedometer/screens/settings/privacy_strings.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import '../home/screen_test_utils.dart';

bool chipSelected(WidgetTester tester, Sport sport) =>
    tester.widget<ChoiceChip>(find.byKey(SetupGuideScreen.sportKey(sport))).selected;

SetupDiagram diagram(WidgetTester tester) => tester.widget<SetupDiagram>(find.byType(SetupDiagram).last);

void main() {
  group('SetupGuideScreen', () {
    testWidgets('shows the guide for the requested sport', (WidgetTester tester) async {
      useTallPhone(tester, height: 7000);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.pump(tester, const SetupGuideScreen(sport: Sport.footballKick));
      await tester.pumpAndSettle();

      expect(chipSelected(tester, Sport.footballKick), isTrue);
      expect(diagram(tester).sport, Sport.footballKick);
      expect(diagram(tester).labels.endMark, '11 m');
      expect(find.textContaining('Phone 10–20 m from the ball'), findsOneWidget);
      // 11 m at 100 km/h is 0.40 s: 12 frames at 30 fps, 24 at 60, 95 at 240.
      expect(find.text('≈ 12 frames'), findsOneWidget);
      expect(find.text('≈ 24 frames'), findsOneWidget);
      expect(find.text('≈ 95 frames'), findsOneWidget);
      expect(find.text(AccuracyFigures.slowMotion240.percent(L10n.en)), findsOneWidget);
      expect(find.textContaining('not a guarantee'), findsOneWidget);
      expect(find.text('INDOORS OR TIGHT SPACES'), findsOneWidget);
      expect(find.textContaining('penalty spot to the goal line'), findsOneWidget);
    });

    testWidgets('defaults to the last sport and switches sport and camera position', (WidgetTester tester) async {
      useTallPhone(tester, height: 4000);
      final TestHarness h = TestHarness(
        settings: AppSettings(onboardingDone: true, demoMode: true, lastSport: Sport.cricketThrow),
      );
      addTearDown(h.dispose);
      await h.pump(tester, const SetupGuideScreen());
      await tester.pumpAndSettle();
      expect(chipSelected(tester, Sport.cricketThrow), isTrue);
      expect(diagram(tester).labels.endMark, 'your distance');

      await tester.tap(find.byKey(SetupGuideScreen.sportKey(Sport.cricketBowling)));
      await tester.pumpAndSettle();
      expect(diagram(tester).sport, Sport.cricketBowling);
      expect(diagram(tester).labels.endMark, '20.12 m');
      expect(find.text('≈ 17 frames'), findsOneWidget);
      expect(find.text('≈ 134 frames'), findsOneWidget);

      await tester.tap(find.descendant(of: find.byKey(SetupGuideScreen.placementKey), matching: find.text('Indoor nets')));
      await tester.pumpAndSettle();
      expect(diagram(tester).placement, CameraPlacement.confined);
      expect(find.textContaining("Behind and to the side of the bowler's end"), findsOneWidget);
    });

    testWidgets('the checklist counts what is ready', (WidgetTester tester) async {
      useTallPhone(tester, height: 4000);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.pump(tester, const SetupGuideScreen(sport: Sport.cricketBowling));
      await tester.pumpAndSettle();
      Text progress() => tester.widget<Text>(find.byKey(SetupGuideScreen.checklistProgressKey));

      expect(progress().data, '0 of 8 ready');
      await tester.tap(find.byKey(SetupGuideScreen.checkKey(0)));
      await tester.tap(find.byKey(SetupGuideScreen.checkKey(3)));
      await tester.pumpAndSettle();
      expect(progress().data, '2 of 8 ready');

      await tester.tap(find.byKey(SetupGuideScreen.checkKey(3)));
      await tester.pumpAndSettle();
      expect(progress().data, '1 of 8 ready');

      for (int i = 1; i < 8; i++) {
        await tester.tap(find.byKey(SetupGuideScreen.checkKey(i)));
      }
      await tester.pumpAndSettle();
      expect(progress().data, 'All set. Good luck!');
    });

    testWidgets('links to the accuracy page', (WidgetTester tester) async {
      useTallPhone(tester, height: 4000);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.pump(tester, const SetupGuideScreen());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(SetupGuideScreen.accuracyLinkKey), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(SetupGuideScreen.accuracyLinkKey));
      await tester.pumpAndSettle();
      expect(find.byType(AccuracyInfoScreen), findsOneWidget);
    });

    testWidgets('fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
      useSmallPhone(tester);
      final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, language: AppLanguage.bn));
      addTearDown(h.dispose);
      for (final Sport sport in Sport.values) {
        await h.pump(tester, SetupGuideScreen(key: ValueKey<Sport>(sport), sport: sport));
        await tester.pumpAndSettle();
        await scrollThrough(tester, find.byType(Scrollable).first, steps: 30);
      }
      expect(tester.takeException(), isNull);
      expect(find.text(L10n.bn.guideSlowStep6), findsOneWidget);
    });
  });

  group('AccuracyInfoScreen', () {
    testWidgets('explains the method, the two speeds, the ranges and radar checks', (WidgetTester tester) async {
      useTallPhone(tester, height: 9000);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.pump(tester, const AccuracyInfoScreen());
      await tester.pumpAndSettle();

      expect(find.text(L10n.en.accuracyHowTitle.toUpperCase()), findsOneWidget);
      expect(find.text(L10n.en.accuracySpeedsTitle.toUpperCase()), findsOneWidget);
      expect(find.byKey(AccuracyInfoScreen.chartKey), findsOneWidget);
      expect(find.textContaining('about 4–6 % below release'), findsOneWidget);
      expect(find.text('±2–4 %'), findsOneWidget);
      expect(find.text('±3–5 km/h'), findsOneWidget);
      expect(find.text('At 130 km/h'), findsOneWidget);
      expect(find.text('Unreliable'), findsOneWidget);
      expect(find.text(L10n.en.accuracyRadarStep1), findsOneWidget);
      expect(find.text(L10n.en.accuracyHonesty), findsOneWidget);
    });

    testWidgets('example margins follow the speed unit', (WidgetTester tester) async {
      useTallPhone(tester, height: 9000);
      final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, unit: SpeedUnit.mph));
      addTearDown(h.dispose);
      await h.pump(tester, const AccuracyInfoScreen());
      await tester.pumpAndSettle();
      expect(find.text('At 81 mph'), findsOneWidget);
      expect(find.text('±2–3 mph'), findsOneWidget);
    });

    testWidgets('never claims to be exact', (WidgetTester tester) async {
      useTallPhone(tester, height: 9000);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.pump(tester, const AccuracyInfoScreen());
      await tester.pumpAndSettle();
      for (final Text text in tester.widgetList<Text>(find.byType(Text))) {
        final String value = text.data ?? '';
        if (value.contains('100 %') || value.contains('100%')) {
          expect(value, startsWith('No '), reason: 'only a denial may mention 100 %');
        }
      }
    });

    testWidgets('fits a 360×640 phone in Bangla at 1.3× text', (WidgetTester tester) async {
      useSmallPhone(tester);
      final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, language: AppLanguage.bn));
      addTearDown(h.dispose);
      await h.pump(tester, const AccuracyInfoScreen());
      await tester.pumpAndSettle();
      await scrollThrough(tester, find.byType(Scrollable).first, steps: 50);
      expect(tester.takeException(), isNull);
      expect(find.text(L10n.bn.accuracyHonesty), findsOneWidget);
    });
  });

  group('PrivacyScreen', () {
    testWidgets('states on-device processing, no uploads and no internet', (WidgetTester tester) async {
      useTallPhone(tester, height: 4000);
      final TestHarness h = TestHarness();
      addTearDown(h.dispose);
      await h.pump(tester, const PrivacyScreen());
      await tester.pumpAndSettle();

      expect(find.text(L10n.en.privacyHeadline), findsOneWidget);
      expect(find.text(L10n.en.privacyOnDeviceTitle), findsOneWidget);
      expect(find.text(L10n.en.privacyNothingUploadedTitle), findsOneWidget);
      expect(find.text(L10n.en.privacyNoInternetTitle), findsOneWidget);
      expect(find.text(L10n.en.privacyLocalTitle), findsOneWidget);
      expect(find.text(L10n.en.privacyContactTitle), findsOneWidget);
      expect(find.text('Last updated: 7 Nov 2026'), findsOneWidget);
    });

    testWidgets('is fully translated to Bangla and fits a small phone', (WidgetTester tester) async {
      useSmallPhone(tester);
      final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, language: AppLanguage.bn));
      addTearDown(h.dispose);
      await h.pump(tester, const PrivacyScreen());
      await tester.pumpAndSettle();
      expect(find.text(L10n.bn.privacyHeadline), findsOneWidget);
      await scrollThrough(tester, find.byType(Scrollable).first, steps: 20);
      expect(find.text('সর্বশেষ হালনাগাদ: ৭ নভেম্বর ২০২৬'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
