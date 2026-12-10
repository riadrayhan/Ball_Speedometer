// Renders the Google Play phone screenshots from the real app UI.
//
// Run it through `python tools/store/build_store_assets.py`, which passes the
// defines below, flattens the PNGs to 24-bit and writes them to
// "playconsole file/". It lives outside test/ so `flutter test` skips it.
//
//   --dart-define=STORE_OUT=<dir>          where the RGBA PNGs go
//   --dart-define=FLUTTER_ROOT=<sdk>       for Roboto and the Material icons
//
// Every screen is the app's own widget tree with the app's own fonts, in Demo
// mode (the built-in simulated pitch and deliveries), so nothing is mocked up.
// Each screen is captured, then placed in a 1080×1920 frame with a caption.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ball_speedometer/app.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/theme.dart';
import 'package:ball_speedometer/models/measurement.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/screens/guide/setup_guide_screen.dart';
import 'package:ball_speedometer/screens/history/measurement_detail_screen.dart';
import 'package:ball_speedometer/screens/live/live_screen.dart';
import 'package:ball_speedometer/screens/shell/app_shell.dart';
import 'package:ball_speedometer/services/announcer.dart';
import 'package:ball_speedometer/services/fake_speed_channel.dart';
import 'package:ball_speedometer/services/settings_store.dart';
import 'package:ball_speedometer/state/history_controller.dart';
import 'package:ball_speedometer/state/settings_controller.dart';
import 'package:ball_speedometer/widgets/camera_preview_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../test/helpers/test_harness.dart';

const String _out = String.fromEnvironment('STORE_OUT', defaultValue: 'build/store_shots');
const String _flutterRoot = String.fromEnvironment('FLUTTER_ROOT');

/// Phone the screens are rendered on: 412×915 dp at 2.625 (1080×2402 px).
const Size _portrait = Size(412, 915);
const double _dpr = 2.625;
const double _statusBar = 28;
const double _navBar = 20;

// ---------------------------------------------------------------- fonts

Future<void> _loadFamily(String family, List<String> files) async {
  final FontLoader loader = FontLoader(family);
  for (final String path in files) {
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(File(path).readAsBytesSync())));
  }
  await loader.load();
}

Future<void> _loadFonts() async {
  if (_flutterRoot.isEmpty) throw StateError('Pass --dart-define=FLUTTER_ROOT=<flutter sdk>');
  const String mf = '$_flutterRoot/bin/cache/artifacts/material_fonts';
  await _loadFamily('Roboto', <String>[
    '$mf/roboto-regular.ttf',
    '$mf/roboto-medium.ttf',
    '$mf/roboto-bold.ttf',
    '$mf/roboto-italic.ttf',
  ]);
  await _loadFamily('MaterialIcons', <String>['$mf/materialicons-regular.otf']);
  await _loadFamily(AppText.displayFamily, <String>[
    for (final String w in <String>['Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/BarlowCondensed-$w.ttf',
  ]);
  await _loadFamily('NotoSansBengali', <String>[
    for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
      'tools/store/fonts/NotoSansBengali-$w.ttf',
  ]);
}

// ---------------------------------------------------------------- capture

final GlobalKey _boundary = GlobalKey();

void _useView(WidgetTester tester, Size logical, {required bool immersive}) {
  tester.view.devicePixelRatio = _dpr;
  tester.view.physicalSize = logical * _dpr;
  tester.view.padding = immersive
      ? FakeViewPadding.zero
      : const FakeViewPadding(top: _statusBar * _dpr, bottom: _navBar * _dpr);
  tester.view.viewPadding = tester.view.padding;
}

Future<void> _pumpScreen(WidgetTester tester, Widget app) =>
    tester.pumpWidget(RepaintBoundary(key: _boundary, child: app));

Future<void> _steps(WidgetTester tester, Duration total) async {
  const Duration step = Duration(milliseconds: 100);
  for (Duration t = Duration.zero; t < total; t += step) {
    await tester.pump(step);
  }
}

Future<ui.Image> _grab(WidgetTester tester, {double pixelRatio = _dpr}) async {
  final RenderRepaintBoundary b = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() => b.toImage(pixelRatio: pixelRatio)))!;
}

Future<void> _writePng(ui.Image image, String path) async {
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File f = File(path)..parent.createSync(recursive: true);
  f.writeAsBytesSync(png!.buffer.asUint8List());
}

// ---------------------------------------------------------------- data

DateTime _today(int hour, int minute) {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, hour, minute);
}

/// A believable evening of practice for History and Home.
List<Measurement> _practiceHistory() {
  final List<(Sport, double, String?, int)> rows = <(Sport, double, String?, int)>[
    (Sport.cricketBowling, 128.6, 'Nabil', 0),
    (Sport.cricketBowling, 124.1, 'Nabil', 4),
    (Sport.cricketBowling, 117.9, 'Zayan', 9),
    (Sport.footballKick, 86.4, 'Fahim', 15),
    (Sport.cricketBowling, 121.3, 'Zayan', 22),
    (Sport.cricketThrow, 96.2, 'Fahim', 30),
    (Sport.footballKick, 79.8, null, 41),
    (Sport.cricketBowling, 119.5, 'Nabil', 55),
  ];
  return <Measurement>[
    for (int i = 0; i < rows.length; i++)
      sampleMeasurement(
        id: 'h$i',
        sport: rows[i].$1,
        speedKmh: rows[i].$2,
        playerName: rows[i].$3,
        timestamp: _today(18, 50).subtract(Duration(minutes: rows[i].$4)),
        confidence: 0.82 + (i % 3) * 0.05,
      ),
  ];
}

TestHarness _harness({
  List<Measurement> history = const <Measurement>[],
  AppLanguage language = AppLanguage.en,
  bool demo = true,
}) {
  return TestHarness(
    settings: AppSettings(
      onboardingDone: true,
      demoMode: demo,
      language: language,
      players: const <String>['Nabil', 'Zayan', 'Fahim'],
    ),
    history: history,
  );
}

Future<void> _tapMark(WidgetTester tester, Offset normalized) async {
  final Rect preview = tester.getRect(find.byType(CameraPreviewView));
  await tester.tapAt(preview.topLeft + Offset(normalized.dx * preview.width, normalized.dy * preview.height));
  await tester.pump();
}

void _silencePlatform(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async => null);
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
}

// ---------------------------------------------------------------- app

/// The app theme with 'Roboto' named wherever the theme leaves the family to
/// the platform. On a phone that text is Roboto anyway; the test engine would
/// draw it with its placeholder font.
ThemeData _storeTheme() {
  TextStyle? r(TextStyle? s) => s?.copyWith(fontFamily: s.fontFamily ?? 'Roboto');
  ButtonStyle? b(ButtonStyle? style) => style?.copyWith(
        textStyle: WidgetStateProperty.resolveWith((Set<WidgetState> states) => r(style.textStyle?.resolve(states))),
      );
  final ThemeData t = buildAppTheme();
  return t.copyWith(
    chipTheme: t.chipTheme.copyWith(
      labelStyle: r(t.chipTheme.labelStyle),
      secondaryLabelStyle: r(t.chipTheme.secondaryLabelStyle),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      selectedIcon: t.segmentedButtonTheme.selectedIcon,
      style: b(t.segmentedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(style: b(t.textButtonTheme.style)),
    filledButtonTheme: FilledButtonThemeData(style: b(t.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: b(t.outlinedButtonTheme.style)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: b(t.elevatedButtonTheme.style)),
    tooltipTheme: t.tooltipTheme.copyWith(textStyle: r(t.tooltipTheme.textStyle)),
    popupMenuTheme: t.popupMenuTheme.copyWith(textStyle: r(t.popupMenuTheme.textStyle)),
    tabBarTheme: t.tabBarTheme.copyWith(
      labelStyle: r(t.tabBarTheme.labelStyle),
      unselectedLabelStyle: r(t.tabBarTheme.unselectedLabelStyle),
    ),
    inputDecorationTheme: t.inputDecorationTheme.copyWith(
      hintStyle: r(t.inputDecorationTheme.hintStyle),
      labelStyle: r(t.inputDecorationTheme.labelStyle),
      floatingLabelStyle: r(t.inputDecorationTheme.floatingLabelStyle),
      errorStyle: r(t.inputDecorationTheme.errorStyle),
    ),
  );
}

final ThemeData _theme = _storeTheme();

/// [home] inside the app's providers and MaterialApp, as BallSpeedometerApp builds them.
Widget _app(TestHarness h, Widget home) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsController>.value(value: h.settings),
      ChangeNotifierProvider<HistoryController>.value(value: h.history),
      Provider<Announcer>.value(value: h.announcer),
    ],
    child: SpeedChannelScope(
      channel: h.channel,
      child: Consumer<SettingsController>(
        builder: (BuildContext context, SettingsController s, Widget? _) => L10nScope(
          l10n: L10n(s.language),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: _theme,
            darkTheme: _theme,
            themeMode: ThemeMode.dark,
            locale: s.language.locale,
            supportedLocales: const <Locale>[Locale('en'), Locale('bn')],
            localizationsDelegates: const <LocalizationsDelegate<Object>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: home,
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- scenes

typedef Scene = Future<ui.Image> Function(WidgetTester tester);

Future<ui.Image> _home(WidgetTester tester) async {
  _useView(tester, _portrait, immersive: false);
  final TestHarness h = _harness(history: _practiceHistory(), demo: false);
  addTearDown(h.dispose);
  await _pumpScreen(tester, _app(h, const AppShell()));
  await _steps(tester, const Duration(seconds: 2));
  return _grab(tester);
}

Future<ui.Image> _history(WidgetTester tester) async {
  _useView(tester, _portrait, immersive: false);
  final TestHarness h = _harness(history: _practiceHistory());
  addTearDown(h.dispose);
  await _pumpScreen(tester, _app(h, const AppShell()));
  await _steps(tester, const Duration(milliseconds: 600));
  await tester.tap(find.text('History').last);
  await _steps(tester, const Duration(seconds: 2));
  return _grab(tester);
}

/// Live screen: calibrate on the demo marks, then either stop at the
/// confirm step or let the demo bowl one delivery.
Future<ui.Image> _live(WidgetTester tester, {required Sport sport, required bool deliver, TestHarness? keep}) async {
  _silencePlatform(tester);
  _useView(tester, Size(_portrait.height, _portrait.width), immersive: true);
  final TestHarness h = keep ?? _harness();
  if (keep == null) addTearDown(h.dispose);
  await _pumpScreen(tester, _app(h, LiveScreen(sport: sport)));
  await _steps(tester, const Duration(milliseconds: 800));
  await _tapMark(tester, DemoScene.markStart);
  await _tapMark(tester, DemoScene.markEnd);
  await _steps(tester, const Duration(milliseconds: 600));
  if (deliver) {
    await tester.tap(find.text('Confirm'));
    await _steps(tester, const Duration(milliseconds: 800));
    unawaited(h.channel.emitDemoDelivery());
    await _steps(tester, const Duration(milliseconds: 2600));
  }
  return _grab(tester);
}

Future<ui.Image> _detail(WidgetTester tester) async {
  // A delivery measured by the demo (real engine output shape, with a track).
  final TestHarness h = _harness();
  addTearDown(h.dispose);
  await _live(tester, sport: Sport.cricketBowling, deliver: true, keep: h);
  // Same session time as the History and Home shots (and the status bar clock).
  final Measurement m = h.history.items.first.copyWith(timestamp: _today(18, 50));
  await tester.pumpWidget(const SizedBox());
  final TestHarness shown = _harness(history: <Measurement>[m]);
  addTearDown(shown.dispose);
  _useView(tester, _portrait, immersive: false);
  await _pumpScreen(tester, _app(shown, MeasurementDetailScreen(measurementId: m.id)));
  await _steps(tester, const Duration(seconds: 2));
  return _grab(tester);
}

Future<ui.Image> _guide(WidgetTester tester) async {
  _useView(tester, _portrait, immersive: false);
  final TestHarness h = _harness();
  addTearDown(h.dispose);
  await _pumpScreen(tester, _app(h, const SetupGuideScreen(sport: Sport.cricketBowling)));
  await _steps(tester, const Duration(seconds: 2));
  return _grab(tester);
}

// ---------------------------------------------------------------- frames

/// One Play Store screenshot: a scene, its file name and its caption.
class Shot {
  const Shot(this.file, this.scene, {required this.title, required this.subtitle, required this.glow, this.points});

  final String file;
  final Scene scene;

  /// Headline lines; a line written as `*text*` is drawn in the accent colour.
  final List<String> title;
  final String subtitle;
  final Color glow;

  /// Feature lines under a landscape screen (icon, text).
  final List<(IconData, String)>? points;
}

const Color _volt = Color(0xFFC8FF2E);
const Color _cyan = Color(0xFF2ED3FF);
const Color _pitchGreen = Color(0xFF2BD66F);
const Color _orange = Color(0xFFFF9F2E);

// Captions follow the listing rules in "playconsole file/PLAY_CONSOLE_LISTING.md":
// no ranking words, no accuracy promises, no comparison with other devices.
final List<Shot> _shots = <Shot>[
  Shot(
    '01-live-bowling-speed',
    (WidgetTester t) => _live(t, sport: Sport.cricketBowling, deliver: true),
    title: <String>['Bowling speed', '*live*'],
    subtitle: 'Set the phone side-on and bowl. The speed appears on the gauge moments after the ball passes.',
    glow: _volt,
    points: <(IconData, String)>[
      (Icons.speed_rounded, 'Release speed in km/h or mph'),
      (Icons.straighten_rounded, '± margin and confidence on every ball'),
      (Icons.flashlight_on_rounded, 'Flash button for evening nets'),
    ],
  ),
  const Shot(
    '02-every-ball-explained',
    _detail,
    title: <String>['Every ball', '*explained*'],
    subtitle: 'Release, average and end speed, after-bounce speed and an honest ± margin.',
    glow: _orange,
  ),
  Shot(
    '03-football-shot-speed',
    (WidgetTester t) => _live(t, sport: Sport.footballKick, deliver: true),
    title: <String>['Football', '*shot speed*'],
    subtitle: 'Penalties, free kicks and long balls, measured with the same live gauge.',
    glow: _pitchGreen,
    points: <(IconData, String)>[
      (Icons.sports_soccer_rounded, 'Penalty spot to goal line preset'),
      (Icons.record_voice_over_rounded, 'Spoken result after every shot'),
      (Icons.person_rounded, 'Tag each shot with a player'),
    ],
  ),
  Shot(
    '04-calibrate-in-two-taps',
    (WidgetTester t) => _live(t, sport: Sport.cricketBowling, deliver: false),
    title: <String>['Calibrate in', '*two taps*'],
    subtitle: 'Tap the base of both sets of stumps. 20.12 m is already filled in.',
    glow: _cyan,
    points: <(IconData, String)>[
      (Icons.open_with_rounded, 'Drag the handles to fine-tune each mark'),
      (Icons.grid_4x4_rounded, 'Four-mark mode when the camera is at an angle'),
      (Icons.straighten_rounded, 'Level check before you start'),
    ],
  ),
  const Shot(
    '05-track-your-progress',
    _history,
    title: <String>['Track your', '*progress*'],
    subtitle: 'Best, average and every result for each player, saved on your phone.',
    glow: _cyan,
  ),
  const Shot(
    '06-cricket-and-football',
    _home,
    title: <String>['Cricket and', '*football*'],
    subtitle: 'Bowling, throws and kicks, with personal bests for every player.',
    glow: _volt,
  ),
  const Shot(
    '07-setup-guide',
    _guide,
    title: <String>['Set up in', '*a minute*'],
    subtitle: 'A step-by-step guide shows where to put the phone for a good reading.',
    glow: _volt,
  ),
];

const Size _frameSize = Size(1080, 1920);
const double _side = 72;
const double _rim = 14;

class _Frame extends StatelessWidget {
  const _Frame({required this.shot, required this.image});

  final Shot shot;
  final ui.Image image;

  bool get _landscape => image.width > image.height;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox.fromSize(
        size: _frameSize,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFF0E141C), Color(0xFF07090D)],
            ),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: _landscape ? const Alignment(0, -0.05) : const Alignment(0, 0.25),
                      radius: 0.9,
                      colors: <Color>[shot.glow.withValues(alpha: 0.20), shot.glow.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              Positioned(left: _side, right: _side, top: 112, child: _caption()),
              if (_landscape) ..._landscapeBody() else _portraitPhone(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _caption() {
    const TextStyle head = TextStyle(
      fontFamily: AppText.displayFamily,
      fontWeight: FontWeight.w800,
      fontSize: 112,
      height: 0.98,
      letterSpacing: 0.5,
      color: Color(0xFFF2F5F8),
    );
    final List<InlineSpan> spans = <InlineSpan>[];
    for (int i = 0; i < shot.title.length; i++) {
      final String part = shot.title[i];
      final bool accent = part.startsWith('*') && part.endsWith('*');
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      spans.add(TextSpan(
        text: (accent ? part.substring(1, part.length - 1) : part).toUpperCase(),
        style: accent ? head.copyWith(color: _volt) : head,
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 72,
          height: 10,
          decoration: BoxDecoration(color: shot.glow, borderRadius: BorderRadius.circular(5)),
        ),
        const SizedBox(height: 36),
        RichText(text: TextSpan(children: spans)),
        const SizedBox(height: 30),
        Text(
          shot.subtitle,
          style: const TextStyle(fontFamily: 'Roboto', fontSize: 40, height: 1.32, color: Color(0xFFA9B4C2)),
        ),
      ],
    );
  }

  Widget _bezel({required double width, required double height, required double radius, required Widget screen}) {
    return Container(
      width: width + 2 * _rim,
      height: height + 2 * _rim,
      padding: const EdgeInsets.all(_rim - 3),
      decoration: BoxDecoration(
        color: const Color(0xFF151A21),
        borderRadius: BorderRadius.circular(radius + _rim),
        border: Border.all(color: const Color(0xFF2B3542), width: 3),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 60, offset: const Offset(0, 24)),
          BoxShadow(color: shot.glow.withValues(alpha: 0.18), blurRadius: 90),
        ],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: screen),
    );
  }

  Widget _portraitPhone() {
    const double width = 840;
    final double height = width * image.height / image.width;
    const double dp = width / 412; // frame px per app dp (the capture is 412 dp wide)
    return Positioned(
      top: 640,
      left: (_frameSize.width - width) / 2 - _rim,
      child: _bezel(
        width: width,
        height: height,
        radius: 64,
        screen: Stack(
          children: <Widget>[
            RawImage(image: image, width: width, height: height, fit: BoxFit.fill, filterQuality: FilterQuality.high),
            const Positioned(left: 0, right: 0, top: 0, height: _statusBar * dp, child: _StatusBar(scale: dp)),
          ],
        ),
      ),
    );
  }

  List<Widget> _landscapeBody() {
    const double width = 936;
    final double height = width * image.height / image.width;
    const double top = 760;
    return <Widget>[
      Positioned(
        top: top,
        left: (_frameSize.width - width) / 2 - _rim,
        child: _bezel(
          width: width,
          height: height,
          radius: 44,
          screen: RawImage(image: image, width: width, height: height, fit: BoxFit.fill, filterQuality: FilterQuality.high),
        ),
      ),
      Positioned(
        left: _side,
        right: _side,
        top: top + height + 2 * _rim + 92,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final (IconData icon, String text) in shot.points ?? const <(IconData, String)>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 34),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: shot.glow.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: shot.glow.withValues(alpha: 0.45), width: 2),
                      ),
                      child: Icon(icon, size: 46, color: shot.glow),
                    ),
                    const SizedBox(width: 32),
                    Expanded(
                      child: Text(
                        text,
                        style: const TextStyle(
                          fontFamily: 'Roboto',
                          fontWeight: FontWeight.w500,
                          fontSize: 42,
                          height: 1.2,
                          color: Color(0xFFE6EBF0),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

/// Android-style status bar over the app's top inset (the capture leaves it empty).
class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    final double icon = 15 * scale;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 22 * scale),
      child: Row(
        children: <Widget>[
          Text(
            '6:50',
            style: TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w500, fontSize: 13.5 * scale, color: Colors.white),
          ),
          const Spacer(),
          Container(
            width: 10 * scale,
            height: 10 * scale,
            decoration: const BoxDecoration(color: Color(0xFF000000), shape: BoxShape.circle),
          ),
          const Spacer(),
          Icon(Icons.wifi_rounded, size: icon, color: Colors.white),
          SizedBox(width: 4 * scale),
          Icon(Icons.signal_cellular_alt_rounded, size: icon, color: Colors.white),
          SizedBox(width: 4 * scale),
          Icon(Icons.battery_full_rounded, size: icon, color: Colors.white),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- main

void main() {
  setUpAll(() async {
    WidgetsApp.debugAllowBannerOverride = false;
    await _loadFonts();
  });

  for (final Shot shot in _shots) {
    testWidgets(shot.file, (WidgetTester tester) async {
      addTearDown(tester.view.reset);
      final ui.Image raw = await shot.scene(tester);
      await tester.runAsync(() => _writePng(raw, '$_out/raw/${shot.file}.png'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = _frameSize;
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewPadding = FakeViewPadding.zero;
      await _pumpScreen(tester, _Frame(shot: shot, image: raw));
      await tester.pump();
      final ui.Image framed = await _grab(tester, pixelRatio: 1);
      await tester.runAsync(() => _writePng(framed, '$_out/framed/${shot.file}.png'));
      expect(framed.width, _frameSize.width.round());
      expect(framed.height, _frameSize.height.round());
      await tester.pumpWidget(const SizedBox());
    });
  }
}
