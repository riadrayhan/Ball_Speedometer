import 'package:ball_speedometer/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('design tokens match ARCHITECTURE.md §7', () {
    expect(AppColors.bg, const Color(0xFF07090D));
    expect(AppColors.surface, const Color(0xFF10151C));
    expect(AppColors.surfaceHigh, const Color(0xFF171E28));
    expect(AppColors.outline, const Color(0xFF243041));
    expect(AppColors.text, const Color(0xFFF2F5F8));
    expect(AppColors.textMuted, const Color(0xFF9AA7B6));
    expect(AppColors.textFaint, const Color(0xFF5E6B7A));
    expect(AppColors.accent, const Color(0xFFC8FF2E));
    expect(AppColors.accentCyan, const Color(0xFF33D6FF));
    expect(AppColors.warning, const Color(0xFFFFB020));
    expect(AppColors.danger, const Color(0xFFFF4D4F));
    expect(AppColors.cricket, const Color(0xFFE2453C));
    expect(AppColors.football, const Color(0xFF2FD27A));
    expect(AppColors.gauge, <Color>[AppColors.accentCyan, AppColors.accent, AppColors.warning, AppColors.danger]);
    expect(AppColors.glassFill.a, closeTo(0.62, 0.005));
    expect(AppRadii.card, 20);
    expect(AppRadii.chip, 14);
  });

  test('gaugeColorAt interpolates the gradient', () {
    expect(gaugeColorAt(0), AppColors.accentCyan);
    expect(gaugeColorAt(1), AppColors.danger);
    expect(gaugeColorAt(-3), AppColors.accentCyan);
    expect(gaugeColorAt(double.nan), AppColors.accentCyan);
    expect(gaugeColorAt(1 / 3), AppColors.accent);
  });

  test('buildAppTheme is a dark Material 3 theme from the tokens', () {
    final ThemeData theme = buildAppTheme();
    expect(theme.useMaterial3, isTrue);
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppColors.bg);
    expect(theme.colorScheme.primary, AppColors.accent);
    expect(theme.colorScheme.error, AppColors.danger);
    expect(theme.cardTheme.color, AppColors.surface);
    expect(theme.navigationBarTheme.backgroundColor, AppColors.surface);
    expect(AppText.hero.fontFamily, AppText.displayFamily);
    expect(AppText.hero.fontFeatures, AppText.tabular);
  });
}
