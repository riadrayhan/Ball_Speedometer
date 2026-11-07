import 'package:ball_speedometer/core/theme.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/widgets/speedometer_gauge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(theme: buildAppTheme(), home: Scaffold(body: Center(child: child)));

String? readout(WidgetTester tester) {
  final Iterable<Text> texts = tester.widgetList<Text>(find.descendant(
    of: find.byType(SpeedometerGauge),
    matching: find.byType(Text),
  ));
  return texts.first.data;
}

void main() {
  testWidgets('null value shows -- and settles', (WidgetTester tester) async {
    await tester.pumpWidget(host(const SpeedometerGauge(maxKmh: 180)));
    await tester.pumpAndSettle();
    expect(find.text('– –'), findsOneWidget);
    expect(find.text('km/h'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sweeps, counts up without overshooting the number, then settles', (WidgetTester tester) async {
    await tester.pumpWidget(host(const SpeedometerGauge(maxKmh: 180, caption: 'RELEASE')));
    await tester.pumpWidget(host(const SpeedometerGauge(valueKmh: 132.4, maxKmh: 180, caption: 'RELEASE')));
    final List<int> seen = <int>[];
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      seen.add(int.parse(readout(tester)!));
    }
    for (int i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
    }
    expect(seen.every((int v) => v <= 132), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('132'), findsOneWidget);
    expect(find.text('RELEASE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('value changes down and back to null animate cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(host(const SpeedometerGauge(valueKmh: 150, maxKmh: 180)));
    await tester.pumpAndSettle();
    expect(find.text('150'), findsOneWidget);
    await tester.pumpWidget(host(const SpeedometerGauge(valueKmh: 90, maxKmh: 180)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(int.parse(readout(tester)!), greaterThanOrEqualTo(90));
    await tester.pumpAndSettle();
    expect(find.text('90'), findsOneWidget);
    await tester.pumpWidget(host(const SpeedometerGauge(maxKmh: 180)));
    await tester.pumpAndSettle();
    expect(find.text('– –'), findsOneWidget);
  });

  testWidgets('units, armed pulse and tracking shimmer render', (WidgetTester tester) async {
    await tester.pumpWidget(host(const SpeedometerGauge(
      valueKmh: 360,
      maxKmh: 200,
      unit: SpeedUnit.mps,
      armed: true,
      tracking: true,
      size: 220,
      accent: AppColors.accentCyan,
    )));
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('m/s'), findsOneWidget);
    // 360 km/h is beyond the 200 km/h dial: the readout still shows the true value.
    expect(find.text('100.0'), findsOneWidget);
    await tester.pumpWidget(host(const SpeedometerGauge(valueKmh: 100, maxKmh: 200, unit: SpeedUnit.mph)));
    await tester.pumpAndSettle();
    expect(find.text('62'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics describe the reading', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(host(const SpeedometerGauge(valueKmh: 120, maxKmh: 180)));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Speed: 120 km/h'), findsOneWidget);
    handle.dispose();
  });
}
