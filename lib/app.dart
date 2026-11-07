import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/l10n.dart';
import 'core/theme.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/shell/app_shell.dart';
import 'services/announcer.dart';
import 'services/fake_speed_channel.dart';
import 'services/speed_channel.dart';
import 'state/history_controller.dart';
import 'state/settings_controller.dart';

/// Root widget. Provides (read with `context.read<T>()` / `watch<T>()`):
/// * [SettingsController], [HistoryController] (ChangeNotifiers),
/// * [SpeedChannel]: [MethodChannelSpeedChannel], or a [FakeSpeedChannel]
///   while `settings.demoMode` is on (swapped live when the setting changes),
/// * [Announcer],
/// plus [L10nScope] for `L10n.of(context)`.
class BallSpeedometerApp extends StatelessWidget {
  const BallSpeedometerApp({
    super.key,
    required this.settings,
    required this.history,
    this.speedChannel,
    this.announcer,
  });

  final SettingsController settings;
  final HistoryController history;

  /// Fixed channel (tests); when null the app picks real / fake by demo mode.
  final SpeedChannel? speedChannel;

  /// Announcer to use (tests); when null one is created and disposed with the app.
  final Announcer? announcer;

  @override
  Widget build(BuildContext context) {
    final Announcer? injectedAnnouncer = announcer;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<HistoryController>.value(value: history),
        if (injectedAnnouncer != null)
          Provider<Announcer>.value(value: injectedAnnouncer)
        else
          Provider<Announcer>(create: (_) => Announcer(), dispose: (_, Announcer a) => a.dispose()),
      ],
      child: SpeedChannelScope(channel: speedChannel, child: const _AppView()),
    );
  }
}

/// Provides the [SpeedChannel]: [channel] if given, else the real channel,
/// or a [FakeSpeedChannel] while demo mode is on. Owns and disposes the
/// channels it creates.
class SpeedChannelScope extends StatefulWidget {
  const SpeedChannelScope({super.key, this.channel, required this.child});

  /// Fixed channel (not owned: never disposed here).
  final SpeedChannel? channel;
  final Widget child;

  @override
  State<SpeedChannelScope> createState() => _SpeedChannelScopeState();
}

class _SpeedChannelScopeState extends State<SpeedChannelScope> {
  MethodChannelSpeedChannel? _real;
  FakeSpeedChannel? _fake;

  @override
  void dispose() {
    _fake?.dispose();
    _real?.dispose();
    super.dispose();
  }

  SpeedChannel _channelFor(bool demo) {
    if (demo) return _fake ??= FakeSpeedChannel(seed: DateTime.now().millisecondsSinceEpoch);
    final FakeSpeedChannel? fake = _fake;
    if (fake != null) {
      _fake = null;
      // Dispose after this frame so widgets still holding it can unsubscribe first.
      WidgetsBinding.instance.addPostFrameCallback((_) => fake.dispose());
    }
    return _real ??= MethodChannelSpeedChannel();
  }

  @override
  Widget build(BuildContext context) {
    final SpeedChannel channel = widget.channel ??
        _channelFor(context.select<SettingsController, bool>((SettingsController s) => s.demoMode));
    return Provider<SpeedChannel>.value(value: channel, child: widget.child);
  }
}

class _AppView extends StatelessWidget {
  const _AppView();

  static final ThemeData _theme = buildAppTheme();

  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('bn')];

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.select<SettingsController, AppLanguage>((SettingsController s) => s.language);
    final bool onboardingDone = context.select<SettingsController, bool>((SettingsController s) => s.onboardingDone);
    return L10nScope(
      l10n: L10n(language),
      child: MaterialApp(
        title: 'Ball Speedometer',
        onGenerateTitle: (BuildContext context) => L10n.of(context).appName,
        debugShowCheckedModeBanner: false,
        theme: _theme,
        darkTheme: _theme,
        themeMode: ThemeMode.dark,
        locale: language.locale,
        supportedLocales: supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (BuildContext context, Widget? child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: appSystemUiStyle,
          child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child ?? const SizedBox.shrink()),
        ),
        home: onboardingDone ? const AppShell() : const OnboardingScreen(),
      ),
    );
  }
}
