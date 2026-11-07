import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'models/sport.dart';
import 'screens/guide/accuracy_info_screen.dart';
import 'screens/guide/setup_guide_screen.dart';
import 'screens/history/measurement_detail_screen.dart';
import 'screens/live/live_screen.dart';
import 'screens/settings/players_screen.dart';
import 'screens/settings/privacy_screen.dart';
import 'screens/settings/terms_screen.dart';
import 'screens/video/video_analysis_screen.dart';

/// Navigation entry points. Every screen outside the shell's tabs is opened
/// through here so transitions and route names stay consistent.
abstract final class AppRoutes {
  static const String live = '/live';
  static const String videoAnalysis = '/video';
  static const String measurement = '/measurement';
  static const String setupGuide = '/guide/setup';
  static const String players = '/settings/players';
  static const String accuracyInfo = '/guide/accuracy';
  static const String privacy = '/settings/privacy';
  static const String terms = '/settings/terms';

  /// Live camera measurement for [sport] (the screen switches to landscape itself).
  static Future<void> openLive(BuildContext context, Sport sport) =>
      _push(context, LiveScreen(sport: sport), live);

  /// Slow-motion video analysis, optionally pre-selecting [sport].
  static Future<void> openVideoAnalysis(BuildContext context, {Sport? sport}) =>
      _push(context, VideoAnalysisScreen(sport: sport), videoAnalysis);

  /// Detail page of one stored measurement.
  static Future<void> openMeasurement(BuildContext context, String measurementId) =>
      _push(context, MeasurementDetailScreen(measurementId: measurementId), measurement);

  static Future<void> openSetupGuide(BuildContext context, {Sport? sport}) =>
      _push(context, SetupGuideScreen(sport: sport), setupGuide);

  static Future<void> openPlayers(BuildContext context) => _push(context, const PlayersScreen(), players);

  static Future<void> openAccuracyInfo(BuildContext context) =>
      _push(context, const AccuracyInfoScreen(), accuracyInfo);

  static Future<void> openPrivacy(BuildContext context) => _push(context, const PrivacyScreen(), privacy);

  static Future<void> openTerms(BuildContext context) => _push(context, const TermsScreen(), terms);

  static Future<void> _push(BuildContext context, Widget page, String name) async {
    await Navigator.of(context).push<void>(fadeSlide<void>(page, name: name));
  }

  /// The app's page transition: fade + short upward slide.
  static Route<T> fadeSlide<T>(Widget page, {String? name, bool fullscreenDialog = false}) {
    return PageRouteBuilder<T>(
      settings: RouteSettings(name: name),
      fullscreenDialog: fullscreenDialog,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (BuildContext context, Animation<double> animation, Animation<double> secondary) => page,
      transitionsBuilder: (
        BuildContext context,
        Animation<double> animation,
        Animation<double> secondaryAnimation,
        Widget child,
      ) {
        final CurvedAnimation curved =
            CurvedAnimation(parent: animation, curve: AppMotion.standard, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.035), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}
