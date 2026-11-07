// Helpers shared by the shell, home, onboarding, settings and guide tests.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 360×640 dp phone at [textScale] (defaults to the app's 1.3 maximum).
void useSmallPhone(WidgetTester tester, {double textScale = 1.3}) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// A tall 360 dp wide window so long pages build completely.
void useTallPhone(WidgetTester tester, {double height = 2600}) {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Pumps fixed steps instead of `pumpAndSettle` (some screens animate forever).
Future<void> pumpFor(WidgetTester tester, [Duration total = const Duration(milliseconds: 1500)]) async {
  const Duration step = Duration(milliseconds: 100);
  for (Duration t = Duration.zero; t < total; t += step) {
    await tester.pump(step);
  }
}

/// Scrolls [scrollable] to the end in steps so every item is laid out
/// (layout overflows fail the test on their own).
Future<void> scrollThrough(WidgetTester tester, Finder scrollable, {int steps = 24}) async {
  for (int i = 0; i < steps; i++) {
    await tester.drag(scrollable, const Offset(0, -260), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 120));
  }
}
