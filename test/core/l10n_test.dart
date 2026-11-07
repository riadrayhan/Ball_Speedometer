import 'package:ball_speedometer/core/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('L10n', () {
    test('t picks the language', () {
      expect(L10n.en.t('Hello', 'হ্যালো'), 'Hello');
      expect(L10n.bn.t('Hello', 'হ্যালো'), 'হ্যালো');
      expect(L10n.bn.isBn, isTrue);
      expect(L10n.en.isBn, isFalse);
    });

    test('digits converts only in Bangla', () {
      expect(L10n.bn.digits('0123456789'), '০১২৩৪৫৬৭৮৯');
      expect(L10n.bn.digits('132 km/h, 20.12 m'), '১৩২ km/h, ২০.১২ m');
      expect(L10n.en.digits('132'), '132');
      expect(L10n.toBanglaDigits('a1b2'), 'a১b২');
    });

    test('number groups and fixes decimals', () {
      expect(L10n.en.number(1234.5, decimals: 1), '1,234.5');
      expect(L10n.bn.number(1234.5, decimals: 1), '১,২৩৪.৫');
      expect(L10n.en.number(7), '7');
      expect(L10n.en.number(2.005, decimals: 2), anyOf('2.00', '2.01'));
      expect(L10n.en.number(-0.001, decimals: 1), '0.0');
      expect(L10n.en.number(double.nan), '--');
    });

    test('AppLanguage codes', () {
      expect(AppLanguage.fromCode('bn'), AppLanguage.bn);
      expect(AppLanguage.fromCode('xx'), AppLanguage.en);
      expect(AppLanguage.bn.locale, const Locale('bn'));
      expect(AppLanguage.bn.nativeName, 'বাংলা');
    });

    test('common strings exist in both languages', () {
      expect(L10n.en.cancel, 'Cancel');
      expect(L10n.bn.cancel, 'বাতিল');
      expect(L10n.bn.today, 'আজ');
      expect(L10n.en.kmhLabel, 'km/h');
    });

    test('equality by language', () {
      expect(const L10n(AppLanguage.bn), L10n.bn);
      expect(L10n.en == L10n.bn, isFalse);
    });
  });

  testWidgets('L10nScope provides and rebuilds on language change', (WidgetTester tester) async {
    final ValueNotifier<AppLanguage> language = ValueNotifier<AppLanguage>(AppLanguage.en);
    addTearDown(language.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<AppLanguage>(
        valueListenable: language,
        builder: (BuildContext context, AppLanguage value, Widget? _) => L10nScope(
          l10n: L10n(value),
          child: Builder(
            builder: (BuildContext context) =>
                Text(L10n.of(context).cancel, textDirection: TextDirection.ltr),
          ),
        ),
      ),
    );
    expect(find.text('Cancel'), findsOneWidget);
    language.value = AppLanguage.bn;
    await tester.pump();
    expect(find.text('বাতিল'), findsOneWidget);
  });

  testWidgets('L10n.of falls back to English without a scope', (WidgetTester tester) async {
    late L10n l10n;
    await tester.pumpWidget(Builder(builder: (BuildContext context) {
      l10n = L10n.of(context);
      return const SizedBox();
    }));
    expect(l10n, L10n.en);
  });
}
