import 'dart:math' as math;

// Newer Flutter SDKs no longer re-export the Cupertino transition from material.
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Colour tokens of the dark "floodlit stadium" design system (ARCHITECTURE.md §7).
abstract final class AppColors {
  static const Color bg = Color(0xFF07090D);
  static const Color surface = Color(0xFF10151C);
  static const Color surfaceHigh = Color(0xFF171E28);
  static const Color outline = Color(0xFF243041);

  static const Color text = Color(0xFFF2F5F8);
  static const Color textMuted = Color(0xFF9AA7B6);
  static const Color textFaint = Color(0xFF5E6B7A);

  /// Volt: the primary accent.
  static const Color accent = Color(0xFFC8FF2E);
  static const Color accentCyan = Color(0xFF33D6FF);
  static const Color warning = Color(0xFFFFB020);
  static const Color danger = Color(0xFFFF4D4F);

  static const Color cricket = Color(0xFFE2453C);
  static const Color football = Color(0xFF2FD27A);

  /// Foreground on volt / cyan fills (the volt is too bright for light text).
  static const Color onAccent = Color(0xFF07090D);

  /// Glass panel fill: [surface] at 62 % opacity.
  static const Color glassFill = Color(0x9E10151C);

  /// Scrim behind dialogs / sheets.
  static const Color scrim = Color(0xB3000000);

  /// Gauge gradient stops, low to high speed: cyan -> volt -> amber -> red.
  static const List<Color> gauge = <Color>[accentCyan, accent, warning, danger];
}

/// The gauge gradient (cyan -> volt -> amber -> red) as a left-to-right linear
/// gradient, for bars, sparklines and legends. Use [gaugeSweepGradient] for arcs.
const LinearGradient gaugeGradient = LinearGradient(colors: AppColors.gauge);

/// The volt call-to-action gradient used by `PrimaryButton`.
const LinearGradient voltGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: <Color>[Color(0xFFDDFF6B), AppColors.accent, Color(0xFFA6E400)],
);

/// The gauge gradient laid along an arc that starts at [startAngle] (radians,
/// clockwise from +x, canvas convention) and spans [sweepAngle] radians.
///
/// The gradient is padded by [padAngle] on both ends so round stroke caps
/// clamp to the first / last colour instead of wrapping around the circle.
SweepGradient gaugeSweepGradient({
  required double startAngle,
  required double sweepAngle,
  double opacity = 1,
  double padAngle = 0.2,
}) {
  final double pad = padAngle.clamp(0.0, math.max(0.0, (2 * math.pi - sweepAngle) / 2));
  final double total = sweepAngle + 2 * pad;
  const List<Color> colors = AppColors.gauge;
  return SweepGradient(
    startAngle: 0,
    endAngle: total,
    colors: <Color>[for (final Color c in colors) opacity >= 1 ? c : c.withValues(alpha: opacity)],
    stops: <double>[for (int i = 0; i < colors.length; i++) (pad + sweepAngle * i / (colors.length - 1)) / total],
    transform: GradientRotation(startAngle - pad),
  );
}

/// Colour of the gauge gradient at fraction [t] (0..1, clamped).
Color gaugeColorAt(double t) {
  final double x = t.isNaN ? 0 : t.clamp(0.0, 1.0);
  const List<Color> stops = AppColors.gauge;
  final double scaled = x * (stops.length - 1);
  final int i = scaled.floor().clamp(0, stops.length - 2);
  return Color.lerp(stops[i], stops[i + 1], scaled - i)!;
}

/// Corner radii (cards 20, chips 14).
abstract final class AppRadii {
  static const double card = 20;
  static const double chip = 14;
  static const double small = 10;
  static const double pill = 999;

  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(card));
  static const BorderRadius chipRadius = BorderRadius.all(Radius.circular(chip));
  static const BorderRadius smallRadius = BorderRadius.all(Radius.circular(small));
  static const BorderRadius pillRadius = BorderRadius.all(Radius.circular(pill));
}

/// 8-pt spacing scale.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Horizontal page gutter.
  static const double gutter = 16;

  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: gutter);
  static const EdgeInsets card = EdgeInsets.all(md);
}

/// Text styles. Display styles use the bundled Barlow Condensed with tabular
/// figures (numbers do not jitter while counting); body styles use the system font.
abstract final class AppText {
  static const String displayFamily = 'BarlowCondensed';
  static const List<FontFeature> tabular = <FontFeature>[FontFeature.tabularFigures()];

  /// Giant hero speed readout (live result).
  static const TextStyle hero = TextStyle(
    fontFamily: displayFamily,
    fontSize: 96,
    height: 0.95,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.5,
    color: AppColors.text,
    fontFeatures: tabular,
  );

  static const TextStyle display = TextStyle(
    fontFamily: displayFamily,
    fontSize: 56,
    height: 1.0,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    color: AppColors.text,
    fontFeatures: tabular,
  );

  static const TextStyle headline = TextStyle(
    fontFamily: displayFamily,
    fontSize: 32,
    height: 1.1,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
    fontFeatures: tabular,
  );

  static const TextStyle title = TextStyle(
    fontFamily: displayFamily,
    fontSize: 24,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    color: AppColors.text,
    fontFeatures: tabular,
  );

  /// Stat values (cards, tiles).
  static const TextStyle stat = TextStyle(
    fontFamily: displayFamily,
    fontSize: 28,
    height: 1.0,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
    fontFeatures: tabular,
  );

  /// Small numbers (unit suffixes, gauge ticks, chips).
  static const TextStyle numberSmall = TextStyle(
    fontFamily: displayFamily,
    fontSize: 15,
    height: 1.1,
    fontWeight: FontWeight.w600,
    color: AppColors.textMuted,
    fontFeatures: tabular,
  );

  /// Upper-case section / overline labels (render the text with `.toUpperCase()` in English).
  static const TextStyle overline = TextStyle(
    fontFamily: displayFamily,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.6,
    color: AppColors.textMuted,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    height: 1.45,
    fontWeight: FontWeight.w400,
    color: AppColors.text,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    height: 1.45,
    fontWeight: FontWeight.w400,
    color: AppColors.text,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontSize: 14,
    height: 1.45,
    fontWeight: FontWeight.w400,
    color: AppColors.textMuted,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppColors.text,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    height: 1.35,
    fontWeight: FontWeight.w400,
    color: AppColors.textMuted,
  );

  static const TextStyle button = TextStyle(
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
  );
}

/// Animation durations and curves shared by the app.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 450);

  /// Gauge needle sweep + settle.
  static const Duration gaugeSweep = Duration(milliseconds: 900);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
}

/// Dark system bars over the app background (edge-to-edge).
const SystemUiOverlayStyle appSystemUiStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarContrastEnforced: false,
);

/// The app's dark Material 3 theme, fully styled from the tokens above.
ThemeData buildAppTheme() {
  const ColorScheme scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    primaryContainer: Color(0xFF2B3A0A),
    onPrimaryContainer: AppColors.accent,
    secondary: AppColors.accentCyan,
    onSecondary: AppColors.onAccent,
    secondaryContainer: Color(0xFF0A3341),
    onSecondaryContainer: AppColors.accentCyan,
    tertiary: AppColors.warning,
    onTertiary: AppColors.onAccent,
    error: AppColors.danger,
    onError: AppColors.onAccent,
    errorContainer: Color(0xFF3D1112),
    onErrorContainer: Color(0xFFFFB3B4),
    surface: AppColors.surface,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.textMuted,
    surfaceDim: AppColors.bg,
    surfaceBright: AppColors.surfaceHigh,
    surfaceContainerLowest: AppColors.bg,
    surfaceContainerLow: Color(0xFF0C1016),
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surfaceHigh,
    surfaceContainerHighest: Color(0xFF1E2733),
    outline: AppColors.outline,
    outlineVariant: Color(0xFF1A2330),
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: AppColors.text,
    onInverseSurface: AppColors.bg,
    inversePrimary: Color(0xFF5C7A00),
    surfaceTint: Colors.transparent,
  );

  const TextTheme textTheme = TextTheme(
    displayLarge: AppText.hero,
    displayMedium: AppText.display,
    displaySmall: AppText.headline,
    headlineLarge: AppText.headline,
    headlineMedium: AppText.title,
    headlineSmall: TextStyle(
      fontFamily: AppText.displayFamily,
      fontSize: 22,
      fontWeight: FontWeight.w700,
      color: AppColors.text,
      fontFeatures: AppText.tabular,
    ),
    titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.text),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text),
    bodyLarge: AppText.bodyLarge,
    bodyMedium: AppText.body,
    bodySmall: AppText.caption,
    labelLarge: AppText.button,
    labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
      color: AppColors.textMuted,
    ),
  );

  const RoundedRectangleBorder cardShape = RoundedRectangleBorder(
    borderRadius: AppRadii.cardRadius,
    side: BorderSide(color: AppColors.outline),
  );

  const RoundedRectangleBorder sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  );

  const Size buttonMinSize = Size(64, 48);
  const EdgeInsets buttonPadding = EdgeInsets.symmetric(horizontal: 22, vertical: 14);

  OutlineInputBorder inputBorder(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: AppRadii.chipRadius,
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.bg,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    dividerColor: AppColors.outline,
    disabledColor: AppColors.textFaint,
    hintColor: AppColors.textFaint,
    iconTheme: const IconThemeData(color: AppColors.text, size: 24),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarThemeData(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: AppSpacing.gutter,
      systemOverlayStyle: appSystemUiStyle,
      titleTextStyle: AppText.title,
      iconTheme: IconThemeData(color: AppColors.text),
      actionsIconTheme: IconThemeData(color: AppColors.textMuted),
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: cardShape,
      clipBehavior: Clip.antiAlias,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: AppColors.accent.withValues(alpha: 0.16),
      indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        final bool selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? AppColors.accent : AppColors.textMuted, size: 24);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        final bool selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.text : AppColors.textMuted,
        );
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: AppText.body,
      actionTextColor: AppColors.accent,
      disabledActionTextColor: AppColors.textFaint,
      closeIconColor: AppColors.textMuted,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(AppSpacing.gutter, 0, AppSpacing.gutter, AppSpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.chipRadius,
        side: BorderSide(color: AppColors.outline.withValues(alpha: 0.9)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      barrierColor: AppColors.scrim,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
        side: BorderSide(color: AppColors.outline),
      ),
      titleTextStyle: AppText.title,
      contentTextStyle: AppText.bodyMuted,
      actionsPadding: EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      modalBackgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      modalBarrierColor: AppColors.scrim,
      shape: sheetShape,
      showDragHandle: true,
      dragHandleColor: AppColors.outline,
      dragHandleSize: Size(40, 4),
      clipBehavior: Clip.antiAlias,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: AppColors.accent,
      inactiveTrackColor: AppColors.outline,
      thumbColor: AppColors.accent,
      overlayColor: AppColors.accent.withValues(alpha: 0.14),
      valueIndicatorColor: AppColors.surfaceHigh,
      valueIndicatorTextStyle: AppText.numberSmall.copyWith(color: AppColors.text),
      activeTickMarkColor: AppColors.onAccent.withValues(alpha: 0.5),
      inactiveTickMarkColor: AppColors.textFaint,
      showValueIndicator: ShowValueIndicator.onDrag,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) return AppColors.textFaint;
        return states.contains(WidgetState.selected) ? AppColors.onAccent : AppColors.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) return AppColors.surfaceHigh;
        return states.contains(WidgetState.selected) ? AppColors.accent : AppColors.surfaceHigh;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        return states.contains(WidgetState.selected) ? Colors.transparent : AppColors.outline;
      }),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.standard,
        textStyle: const WidgetStatePropertyAll<TextStyle>(
          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) return AppColors.textFaint;
          return states.contains(WidgetState.selected) ? AppColors.onAccent : AppColors.textMuted;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          return states.contains(WidgetState.selected) ? AppColors.accent : AppColors.surface;
        }),
        side: const WidgetStatePropertyAll<BorderSide>(BorderSide(color: AppColors.outline)),
        shape: const WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(borderRadius: AppRadii.chipRadius),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.accent.withValues(alpha: 0.16),
      disabledColor: AppColors.surface,
      checkmarkColor: AppColors.accent,
      deleteIconColor: AppColors.textMuted,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text),
      secondaryLabelStyle:
          const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accent),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      side: const BorderSide(color: AppColors.outline),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.chipRadius),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
      showCheckmark: false,
      iconTheme: const IconThemeData(color: AppColors.textMuted, size: 18),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
      minVerticalPadding: 12,
      iconColor: AppColors.textMuted,
      textColor: AppColors.text,
      titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: AppColors.text),
      subtitleTextStyle: TextStyle(fontSize: 13, height: 1.35, color: AppColors.textMuted),
      leadingAndTrailingTextStyle: AppText.numberSmall,
      selectedColor: AppColors.accent,
      selectedTileColor: Color(0x14C8FF2E),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.chipRadius),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.textFaint),
      labelStyle: const TextStyle(color: AppColors.textMuted),
      floatingLabelStyle: const TextStyle(color: AppColors.accent),
      helperStyle: AppText.caption,
      errorStyle: const TextStyle(fontSize: 12, color: AppColors.danger),
      prefixIconColor: AppColors.textMuted,
      suffixIconColor: AppColors.textMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: inputBorder(AppColors.outline),
      enabledBorder: inputBorder(AppColors.outline),
      focusedBorder: inputBorder(AppColors.accent, 1.5),
      errorBorder: inputBorder(AppColors.danger),
      focusedErrorBorder: inputBorder(AppColors.danger, 1.5),
      disabledBorder: inputBorder(AppColors.outline.withValues(alpha: 0.5)),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.accent,
      selectionColor: AppColors.accent.withValues(alpha: 0.3),
      selectionHandleColor: AppColors.accent,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        disabledForegroundColor: AppColors.textFaint,
        textStyle: AppText.button,
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const StadiumBorder(),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        disabledBackgroundColor: AppColors.surfaceHigh,
        disabledForegroundColor: AppColors.textFaint,
        textStyle: AppText.button,
        minimumSize: buttonMinSize,
        padding: buttonPadding,
        shape: const StadiumBorder(),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        disabledForegroundColor: AppColors.textFaint,
        textStyle: AppText.button,
        minimumSize: buttonMinSize,
        padding: buttonPadding,
        shape: const StadiumBorder(),
        side: const BorderSide(color: AppColors.outline, width: 1.2),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.surfaceHigh,
        foregroundColor: AppColors.text,
        disabledBackgroundColor: AppColors.surface,
        disabledForegroundColor: AppColors.textFaint,
        textStyle: AppText.button,
        minimumSize: buttonMinSize,
        padding: buttonPadding,
        shape: const StadiumBorder(),
        elevation: 0,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.text,
        disabledForegroundColor: AppColors.textFaint,
        highlightColor: AppColors.accent.withValues(alpha: 0.12),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: AppColors.onAccent,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: StadiumBorder(),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.accent,
      linearTrackColor: AppColors.outline,
      circularTrackColor: Colors.transparent,
      refreshBackgroundColor: AppColors.surfaceHigh,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.outline, thickness: 1, space: 1),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: AppRadii.smallRadius,
        border: Border.fromBorderSide(BorderSide(color: AppColors.outline)),
      ),
      textStyle: TextStyle(fontSize: 12, color: AppColors.text),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.chipRadius,
        side: BorderSide(color: AppColors.outline),
      ),
      textStyle: TextStyle(fontSize: 14, color: AppColors.text),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        return states.contains(WidgetState.selected) ? AppColors.accent : Colors.transparent;
      }),
      checkColor: const WidgetStatePropertyAll<Color>(AppColors.onAccent),
      side: const BorderSide(color: AppColors.textFaint, width: 1.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(5))),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        return states.contains(WidgetState.selected) ? AppColors.accent : AppColors.textFaint;
      }),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.text,
      unselectedLabelColor: AppColors.textMuted,
      indicatorColor: AppColors.accent,
      dividerColor: AppColors.outline,
      labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
    badgeTheme: const BadgeThemeData(
      backgroundColor: AppColors.accent,
      textColor: AppColors.onAccent,
    ),
  );
}
