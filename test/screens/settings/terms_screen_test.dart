import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/screens/settings/privacy_screen.dart';
import 'package:ball_speedometer/screens/settings/terms_screen.dart';
import 'package:ball_speedometer/screens/settings/terms_strings.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_harness.dart';
import '../home/screen_test_utils.dart';

void main() {
  testWidgets('shows every section of the terms in English', (WidgetTester tester) async {
    final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true));
    addTearDown(h.dispose);
    await h.pump(tester, const TermsScreen());
    await tester.pumpAndSettle();

    const L10n l = L10n.en;
    expect(find.text(l.termsTitle), findsOneWidget);
    for (final String title in <String>[
      l.termsEstimateTitle,
      l.termsSafetyTitle,
      l.termsVideosTitle,
      l.termsLicenceTitle,
      l.termsWarrantyTitle,
      l.termsChangesTitle,
      l.termsContactTitle,
    ]) {
      await tester.scrollUntilVisible(find.text(title), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text(title), findsOneWidget);
    }
  });

  for (final AppLanguage language in AppLanguage.values) {
    testWidgets('terms and privacy fit a 360×640 phone at 1.3× text (${language.name})', (WidgetTester tester) async {
      useSmallPhone(tester);
      final TestHarness h = TestHarness(settings: AppSettings(onboardingDone: true, language: language));
      addTearDown(h.dispose);
      for (final Widget page in <Widget>[const TermsScreen(), const PrivacyScreen()]) {
        await h.pump(tester, page);
        await tester.pumpAndSettle();
        await scrollThrough(tester, find.byType(Scrollable).first, steps: 30);
        expect(tester.takeException(), isNull);
      }
    });
  }

  test('contact text names the developer once filled in, else points to Google Play', () {
    expect(L10n.en.legalContactBody(developerName: '', email: ''), contains('Google Play'));
    expect(L10n.en.legalContactBody(developerName: 'Acme', email: ''), contains('Google Play'));
    expect(L10n.en.legalContactBody(developerName: 'Acme', email: 'a@b.c'), 'Developer: Acme\nEmail: a@b.c');
    expect(L10n.bn.legalContactBody(developerName: 'Acme', email: 'a@b.c'), 'ডেভেলপার: Acme\nইমেইল: a@b.c');
  });
}
