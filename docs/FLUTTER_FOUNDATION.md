# Flutter foundation — public API for screen agents

This is the Dart layer every screen builds on. `docs/ARCHITECTURE.md` stays the
source of truth for physics, the native contract (§6) and the design tokens
(§7); this file documents the Dart APIs that implement them.

Toolchain: Flutter 3.38.5 / Dart 3.10.4. Packages: provider 6.1.5+1,
shared_preferences 2.5.5, path_provider 2.1.6, flutter_tts 4.2.5,
share_plus 13.3.1, image_picker 1.2.3, package_info_plus 10.2.2,
intl 0.20.2, flutter_localizations (sdk), dev: fake_async 1.3.3.
No google_fonts, no chart packages: draw charts with `CustomPainter`.

---

## 1. Rules

1. **Foundation files are read-only for screen agents**: `pubspec.yaml`,
   `analysis_options.yaml`, `lib/main.dart`, `lib/app.dart`,
   `lib/app_routes.dart`, `lib/core/**`, `lib/models/**`, `lib/services/**`,
   `lib/state/settings_controller.dart`, `lib/state/history_controller.dart`,
   `lib/widgets/**`, `test/core|models|services|state|widgets/**`,
   `test/helpers/**`, `test/app_test.dart`. If you need a change there, ask
   for it (requested change) and work around it locally meanwhile.
2. **Your feature's strings** live in your own files as
   `extension XStrings on L10n { ... }` (see §4). Never hard-code English in
   widgets.
3. **Feature tests** go under `test/screens/<feature>/` and should use
   `test/helpers/test_harness.dart`.
4. `flutter analyze` must report **zero** issues (infos included). The lint set
   adds: `prefer_single_quotes`, `prefer_const_constructors`,
   `prefer_const_declarations`, `prefer_const_literals_to_create_immutables`,
   `unawaited_futures` (warning; wrap fire-and-forget futures in
   `unawaited(...)` from `dart:async`), `always_declare_return_types`,
   `avoid_void_async`, `cancel_subscriptions`, `close_sinks`.
   `dart fix --apply <your dir>` fixes most const / import infos.
5. Native access only through `SpeedChannel` (never a raw `MethodChannel`).
6. Hero numbers / gauge ticks use **Latin digits** in the display font
   (`formatSpeedValue`, `SpeedText`, `SpeedometerGauge`); running text uses
   `l10n.digits(...)` / `l10n.number(...)` / `formatSpeed(...)`.

## 2. File ownership

| Agent | Owns (overwrite the placeholder files) |
|---|---|
| Shell / home / onboarding / settings / guide | `lib/screens/shell/app_shell.dart` (`AppShell()`), `lib/screens/home/home_screen.dart` (`HomeScreen()`), `lib/screens/onboarding/onboarding_screen.dart` (`OnboardingScreen()`), `lib/screens/settings/settings_screen.dart` (`SettingsScreen()`), `lib/screens/settings/players_screen.dart` (`PlayersScreen()`), `lib/screens/settings/privacy_screen.dart` (`PrivacyScreen()`), `lib/screens/guide/setup_guide_screen.dart` (`SetupGuideScreen({Sport? sport})`), `lib/screens/guide/accuracy_info_screen.dart` (`AccuracyInfoScreen()`), plus any new files under those folders; tests in `test/screens/shell|home|onboarding|settings|guide/` |
| History | `lib/screens/history/history_screen.dart` (`HistoryScreen()`), `lib/screens/history/measurement_detail_screen.dart` (`MeasurementDetailScreen({required String measurementId})`), new files under `lib/screens/history/`; tests in `test/screens/history/` |
| Live | `lib/screens/live/live_screen.dart` (`LiveScreen({required Sport sport})`), `lib/state/live_session_controller.dart`, new files under `lib/screens/live/`; tests in `test/screens/live/` |
| Video | `lib/screens/video/video_analysis_screen.dart` (`VideoAnalysisScreen({Sport? sport})`), `lib/state/video_analysis_controller.dart`, new files under `lib/screens/video/`; tests in `test/screens/video/` |

Keep the class names and constructor signatures above: `app.dart`,
`app_routes.dart` and `test/app_test.dart` reference them.

## 3. App wiring

`lib/main.dart`: `ensureInitialized` → registers `assets/fonts/OFL.txt` with
`LicenseRegistry` → edge-to-edge dark system bars → **portrait only** →
loads settings (`SharedPreferencesSettingsStore`) and history
(`FileHistoryStore`) → `runApp(BallSpeedometerApp(...))`.

`lib/app.dart`:

```dart
class BallSpeedometerApp extends StatelessWidget {
  const BallSpeedometerApp({super.key, required SettingsController settings,
      required HistoryController history, SpeedChannel? speedChannel, Announcer? announcer});
}
class SpeedChannelScope extends StatefulWidget {   // used by the app and the test harness
  const SpeedChannelScope({super.key, SpeedChannel? channel, required Widget child});
}
```

Providers available everywhere below `MaterialApp`:

| Read with | Type | Notes |
|---|---|---|
| `context.watch<SettingsController>()` / `context.select(...)` | `ChangeNotifier` | settings |
| `context.watch<HistoryController>()` | `ChangeNotifier` | history |
| `context.read<SpeedChannel>()` | `SpeedChannel` | `MethodChannelSpeedChannel`, or a `FakeSpeedChannel` while `settings.demoMode` (swapped live; the old fake is disposed after the frame). **Read it once in `initState` and keep it for the session.** |
| `context.read<Announcer>()` | `Announcer` | TTS + haptics |
| `L10n.of(context)` | `L10n` | from `L10nScope` above `MaterialApp`; rebuilds on language change |

`MaterialApp`: dark theme `buildAppTheme()`, `locale` en/bn,
Global Material/Widgets/Cupertino delegates, text scale clamped to 1.3,
`home: onboardingDone ? AppShell() : OnboardingScreen()` (so
`settings.setOnboardingDone(true)` swaps to the shell by itself).

**Orientation**: the app is portrait. `LiveScreen` must switch itself to
landscape in `initState`
(`SystemChrome.setPreferredOrientations([landscapeLeft, landscapeRight])`) and
restore `[DeviceOrientation.portraitUp]` in `dispose`.

### Routes (`lib/app_routes.dart`)

```dart
abstract final class AppRoutes {
  static Future<void> openLive(BuildContext context, Sport sport);              // '/live'
  static Future<void> openVideoAnalysis(BuildContext context, {Sport? sport});  // '/video'
  static Future<void> openMeasurement(BuildContext context, String measurementId); // '/measurement'
  static Future<void> openSetupGuide(BuildContext context, {Sport? sport});     // '/guide/setup'
  static Future<void> openPlayers(BuildContext context);                        // '/settings/players'
  static Future<void> openAccuracyInfo(BuildContext context);                   // '/guide/accuracy'
  static Future<void> openPrivacy(BuildContext context);                        // '/settings/privacy'
  static Route<T> fadeSlide<T>(Widget page, {String? name, bool fullscreenDialog = false});
}
```

Fade + 3.5 % upward slide, 320 ms in / 240 ms out. Use `fadeSlide` for any
extra in-feature page. Shell tabs (home / history / settings) are not routes.

## 4. Localization (`lib/core/l10n.dart`)

```dart
enum AppLanguage { en, bn; String code; Locale locale; String nativeName; static AppLanguage fromCode(String?); }

class L10n {
  const L10n(AppLanguage language);
  static const L10n en, bn;
  final AppLanguage language;
  bool get isBn;
  Locale get locale;
  String t(String en, String bn);                 // pick by language
  String digits(String s);                        // ASCII digits -> ০-৯ in Bangla
  String number(num v, {int decimals = 0});       // grouped, localized digits: 1,234.5 / ১,২৩৪.৫
  static L10n of(BuildContext context);           // English when no L10nScope (bare tests)
  static String toBanglaDigits(String s);
  static String formatLatinNumber(num v, {int decimals = 0}); // '--' for NaN/inf
}
class L10nScope extends InheritedWidget { const L10nScope({required L10n l10n, required Widget child}); }
extension CommonStrings on L10n { ... }
```

`CommonStrings` getters: `appName, ok, cancel, save, delete, undo, retry,
close, next, back, done, skip, continueLabel, getStarted, start, stop, pause,
resume, reset, edit, rename, add, remove, clear, clearAll, share, export,
apply, confirm, yes, no, on, off, auto, loading, error, somethingWentWrong,
learnMore, seeAll, optional, notAvailable ('—'), home, measure, history,
settings, players, player, allPlayers, noPlayer, allSports, setupGuide,
accuracy, privacy, live, liveCamera, video, slowMotionVideo, manual,
demoMode, camera, calibrate, calibration, speed, releaseSpeed, averageSpeed,
endSpeed, afterBounce, best, average, count, total, today, yesterday,
confidence, errorMargin, distance, flightTime, frameRate, trackPoints,
releaseHeight, note, personalBest, newPersonalBest, high, medium, low,
meters ('m'/'মি'), metersLong, seconds, milliseconds, fps, kmhLabel,
mphLabel, mpsLabel, kmhName, mphName, mpsName`.

**Feature pattern** — every feature defines its strings next to its widgets:

```dart
// lib/screens/history/history_strings.dart
import '../../core/l10n.dart';

extension HistoryStrings on L10n {
  String get historyEmptyTitle => t('No measurements yet', 'এখনও কোনো মাপ নেই');
  String deletedCount(int n) => t('Deleted $n', '${digits('$n')}টি মুছে ফেলা হয়েছে');
}

// in a widget
final L10n l10n = L10n.of(context);
Text(l10n.historyEmptyTitle);
```

Prefix getter names with the feature (`history…`, `live…`) so extensions never
collide. Use `l10n.digits()` for any number inside a sentence.

## 5. Design system (`lib/core/theme.dart`)

```dart
abstract final class AppColors {
  bg #07090D, surface #10151C, surfaceHigh #171E28, outline #243041,
  text #F2F5F8, textMuted #9AA7B6, textFaint #5E6B7A,
  accent (volt) #C8FF2E, accentCyan #33D6FF, warning #FFB020, danger #FF4D4F,
  cricket #E2453C, football #2FD27A,
  onAccent #07090D (foreground on volt/cyan), glassFill (surface @ 62 %), scrim,
  gauge = [accentCyan, accent, warning, danger]
}
const LinearGradient gaugeGradient;   // left-to-right, for bars / legends
const LinearGradient voltGradient;    // CTA fill
SweepGradient gaugeSweepGradient({required double startAngle, required double sweepAngle,
    double opacity = 1, double padAngle = 0.2});   // padded so round caps don't wrap
Color gaugeColorAt(double t);          // 0..1 along the gauge gradient
abstract final class AppRadii { card 20, chip 14, small 10, pill 999; cardRadius, chipRadius, smallRadius, pillRadius }
abstract final class AppSpacing { xxs 2, xs 4, sm 8, md 16, lg 24, xl 32, xxl 48, gutter 16; page, card (EdgeInsets) }
abstract final class AppText {
  displayFamily = 'BarlowCondensed', tabular = [FontFeature.tabularFigures()],
  hero 96/w800, display 56/w800, headline 32/w700, title 24/w700, stat 28/w700,
  numberSmall 15/w600, overline 14/w600 letter-spaced (upper-case English yourself),
  bodyLarge 16, body 14, bodyMuted 14, bodyStrong 14/w600, caption 12, button 15/w700
}  // display styles use Barlow Condensed + tabular figures; body styles use the system font
abstract final class AppMotion { fast 150ms, medium 280ms, slow 450ms, gaugeSweep 900ms, standard easeOutCubic, emphasized }
const SystemUiOverlayStyle appSystemUiStyle;   // transparent dark bars
ThemeData buildAppTheme();
```

`buildAppTheme()` is dark Material 3 and styles: scaffold/canvas bg,
text themes, AppBar (bg, no tint, `AppText.title`), Card (surface, 1 px
outline, radius 20, no elevation), NavigationBar (surface, volt pill
indicator), SnackBar (floating, surfaceHigh, volt action), Dialog,
BottomSheet (drag handle, radius 28 top), Slider / Switch / Checkbox / Radio
(volt), SegmentedButton (volt selected), Chip (radius 14), ListTile,
InputDecoration (filled surface, volt focus), Text/Filled/Outlined/Elevated
buttons (stadium), IconButton, FAB, progress indicators, Divider, Tooltip,
PopupMenu, TabBar, Badge, page transitions. Barlow Condensed has no Bangla
glyphs; Bangla falls back to the system font automatically.

## 6. Units and formatting

`lib/core/units.dart` — all speeds are stored in **km/h**.

```dart
enum SpeedUnit { kmh, mph, mps;
  String key; double factorFromKmh; String symbol /* 'km/h','mph','m/s' (Latin) */; int decimals /* 0,0,1 */;
  double fromKmh(double kmh); double toKmh(double v);
  String label(L10n l10n);     // 'km/h' / 'কিমি/ঘণ্টা'
  String longName(L10n l10n);  // 'Kilometres per hour'
  static SpeedUnit fromKey(String? key);
}
double convertSpeed(double kmh, SpeedUnit unit);
String formatSpeedValue(double? kmh, SpeedUnit unit, {int? decimals});      // '132' (Latin), '--' for null
String formatSpeed(double? kmh, SpeedUnit unit, L10n l10n, {int? decimals, bool withUnit = true}); // '১৩২ কিমি/ঘণ্টা'
String formatSpeedMargin(double marginKmh, SpeedUnit unit, L10n l10n, {bool withUnit = true});      // '±3 km/h'
String formatSpeedWithMargin(double kmh, double marginKmh, SpeedUnit unit, L10n l10n);             // '132 ± 3 km/h'
```

`lib/core/format.dart` (built-in month/weekday names, no async locale init):

```dart
DateTime dayOf(DateTime t);                                   // local midnight, grouping key
int daysAgo(DateTime t, {DateTime? now});
String formatDate(DateTime t, L10n l10n, {DateTime? now, bool forceYear = false}); // '3 Nov', '3 Nov 2025', '৩ নভেম্বর'
String formatWeekday(DateTime t, L10n l10n);                  // 'Tue' / 'মঙ্গলবার'
String formatRelativeDay(DateTime t, L10n l10n, {DateTime? now}); // Today / Yesterday / 'Tue, 3 Nov' / '3 Nov'
String formatTime(DateTime t, L10n l10n, {bool use24h = false}); // '7:05 PM' / '৭:০৫ অপরাহ্ণ'; pass MediaQuery.alwaysUse24HourFormatOf(context)
String formatDateTime(DateTime t, L10n l10n, {DateTime? now, bool use24h = false}); // 'Today, 7:05 PM'
String formatDurationMs(double ms, L10n l10n);                // '523 ms' / '1.24 s'
String formatClock(Duration d, {L10n? l10n, bool millis = true}); // '0:04.250' (video scrubber)
String formatDistance(double meters, L10n l10n, {int decimals = 2}); // '20.12 m'
String formatPercent(double fraction, L10n l10n, {int decimals = 0}); // '87%'
String formatFps(double fps, L10n l10n);                      // '60 fps', '59.9 fps', '--'
```

## 7. Models (`lib/models/`)

### sport.dart

```dart
enum Sport { cricketBowling('cricket_bowling'), cricketThrow('cricket_throw'), footballKick('football_kick'), custom('custom');
  String key;
  static Sport fromKey(String? key, {Sport fallback = Sport.cricketBowling}); static Sport? tryFromKey(String? key);
  bool isCricket, isFootball, allowsCustomBallDiameter;
  String title(L10n); String subtitle(L10n); IconData icon; Color tint;
  double gaugeMaxKmh;            // 180 / 160 / 160 / 200
  double defaultBallDiameterM;   // 0.072 / 0.072 / 0.22 / 0.07
  static const double minBallDiameterM = 0.02, maxBallDiameterM = 0.40;
  List<DistancePreset> presets;  DistancePreset defaultPreset;  DistancePreset presetById(String? id);
  List<PaceCategory> paceBands;  PaceCategory paceCategory(double kmh);
}
class DistancePreset { Sport sport; String id; double meters; bool isCustom;
  static const stumpsId='stumps', creasesId='creases', penaltyId='penalty', sixYardId='sixYard', customId='custom';
  String title(L10n); String description(L10n); String firstPointHint(L10n); String secondPointHint(L10n); }
class PaceCategory { String id; double lowerKmh; Color color; String label(L10n); }
```

Presets: bowling `stumps` 20.12 m (bowler's stumps base → batter's stumps
base, default), `creases` 17.68 m, `custom` (starts at 10 m); throw `custom`
10 m; football `penalty` 11.0 m (default), `sixYard` 5.5 m, `custom` 10 m;
custom `custom` 10 m. For custom presets `meters` is only the starting value
of the user's distance input. Pace bands: bowling Slow <80, Slow-medium 80,
Medium 97, Medium-fast 113, Fast 130, Express ≥145; football Soft <60, Good
60, Powerful 90, Rocket 110, Elite ≥130; throw Gentle/Solid 60/Strong
85/Bullet 105/Cannon arm 125; custom Slow/Moderate 30/Quick 60/Very fast
100/Extreme 150. Colours run cyan → red.

### measurement.dart

```dart
enum MeasurementSource { live, video, manual; String key; String label(L10n); static fromKey(String?) }
enum HeadlineSpeed { release, average; String key; String label(L10n); static fromKey(String?) }
enum ConfidenceLevel { high /* >= 0.75 */, medium /* >= 0.45 */, low;
  static ConfidenceLevel fromConfidence(double c); String label(L10n); Color color; }
abstract final class MeasurementWarnings { lowFps, fewPoints, shortSpan, steepAxis, fitDisagreement;
  static String message(String code, L10n l10n); }

class Measurement {   // immutable, ==/hashCode by value
  String id; DateTime timestamp; Sport sport; MeasurementSource source;
  double speedKmh, releaseSpeedKmh, averageSpeedKmh; double? endSpeedKmh, postBounceSpeedKmh;
  double confidence /*0..1*/, errorMarginKmh; int pointsUsed; double fps, flightTimeMs, distanceM;
  int? bounceIndex; double? releaseHeightM; List<Offset> track /* view-normalized, unmodifiable */;
  List<String> warnings; String? playerName, note;
  factory Measurement.fromNative(Map<Object?, Object?> data, {required Sport sport,
      required MeasurementSource source, String? playerName, DateTime? now, String? id}); // FormatException if no speed
  factory Measurement.manual({required Sport sport, required double speedKmh, double distanceM = 0,
      double flightTimeMs = 0, String? playerName, String? note, DateTime? now, String? id});
  factory Measurement.fromJson(Map<String, Object?> json);   // FormatException when incomplete
  Map<String, Object?> toJson();                             // exact round trip (timestamp as µs)
  Measurement copyWith({...every field...});                 // cannot clear nullable fields
  Measurement withPlayer(String? name);  Measurement withNote(String? note);  // null/blank clears
  double headlineKmh(HeadlineSpeed h);  ConfidenceLevel get confidenceLevel;  bool get hasBounce;
  static String newId();
}
```

`fromNative` accepts ints or doubles anywhere, ignores extra keys, clamps
confidence to 0..1, rounds track points to 4 decimals, falls back
`speedKmh → releaseSpeedKmh` and `averageSpeedKmh → release`.

### calibration.dart

```dart
class CalibrationPoint { const CalibrationPoint(Offset position /* view-normalized */, double meters);
  List<double> toWire(); Map<String, Object?> toJson(); static CalibrationPoint? tryParse(Object?); copyWith(...) }
abstract final class CalibrationErrors { tooFewPoints, pointsTooClose, duplicateDistance, nonMonotonic,
  axisTooVertical, noFrame; static String message(String code, L10n l10n); }
abstract final class CalibrationWarnings { ballTooSmall, steepAxis, shortBaseline; static String message(String, L10n); }
class CalibrationResult { bool ok; String? error; List<Offset> roi; double ballSizePx, pixelsPerMeter, axisAngleDeg;
  List<String> warnings; factory fromMap(Object?); factory failure(String code);
  bool hasWarning(String code); String? errorMessage(L10n l10n); }
class SavedCalibration { Sport sport; String presetId; List<CalibrationPoint> points; double zoomLinear; DateTime savedAt;
  DistancePreset get preset; Map toJson(); factory fromJson(Map); static SavedCalibration? tryFromJson(Object?); }
```

### camera_info.dart

```dart
enum CameraPermissionStatus { granted, denied, permanentlyDenied; String wire; bool isGranted; static fromWire(Object?) }
enum CameraState { starting, running, stopped, error; static fromWire(Object?) }
class CameraConfig { const CameraConfig({int targetFps = 0, String resolution = '720p', bool motionFreeze = true,
  String lighting = 'outdoor'}); resolution720p/1080p, lightingOutdoor/Indoor, fpsOptions [0,30,60,120];
  Map<String, Object?> toWire(); copyWith(...) }
class FpsRange { int min, max; bool isFixed; }
class CameraStartResult { int fps; String resolution; bool manualExposureSupported; List<FpsRange> fpsRanges;
  double viewAspect /* upright w/h — size the preview with it */; int maxFixedFps; factory fromMap(Object?) }
class CameraStats { double fps, processingMs, brightness /* mean luma 0..255 */; double? exposureUs; int? iso;
  bool motionFreeze, shake, tracking; double? rollDeg, pitchDeg;
  bool lowFps /* < 45 */, tooDark /* < 45/255 */; String? shutterLabel(L10n) /* '1/1000 s' */; factory fromMap(Object?) }
```

### video_info.dart

```dart
enum CaptureFpsSource { android, samsung, platform; static CaptureFpsSource? fromWire(Object?) }
class VideoInfo { int frameCount; double durationMs; int width, height /* upright */, rotation;
  double? captureFps /* null: ASK the user, never assume */; CaptureFpsSource? captureFpsSource; double fileFps;
  bool timeStretched, supported /* API >= 28 */;
  bool needsCaptureFpsInput, likelyInterpolated /* > 480 */; double aspectRatio; Duration duration;
  double realSecondsBetween(int from, int to, double effectiveCaptureFps);
  static const interpolationSuspectFps = 480, commonCaptureRates = [30, 60, 120, 240, 480, 960]; factory fromMap(Object?) }
abstract final class VideoAnalysisErrors { noBallFound, cancelled, decodeError, calibrationPrefix = 'calibration:';
  static String message(String code, L10n l10n); }   // calibration:<code> -> CalibrationErrors.message
class VideoAnalysisResult { bool ok; Map<String, Object?>? measurementData; int? firstFrame, lastFrame; String? error, detail;
  bool cancelled, isCalibrationError; String? calibrationErrorCode; String? errorMessage(L10n);
  Measurement? toMeasurement({required Sport sport, String? playerName, DateTime? now, String? id}); // source = video
  factory fromMap(Object?); factory failure(String error, {String? detail}); }
```

### speed_event.dart

```dart
sealed class SpeedEvent { static SpeedEvent? fromMap(Object? raw); }   // null for unknown types / non-maps
final class CameraStateEvent  { CameraState state; String? message; int? fps; String? resolution; bool? manualExposure; }
final class StatsEvent        { CameraStats stats; }
final class TrackEvent        { List<Offset> points; bool confirmed; bool isClear /* points empty: clear overlay */; }
final class MeasurementEvent  { Map<String, Object?> data;
  Measurement? toMeasurement({required Sport sport, MeasurementSource source = live, String? playerName, DateTime? now, String? id}); }
final class RejectedEvent     { String reason; String detail; String message(L10n);
  static const tooFewPoints, tooSlow, tooFast, poorFit, shortSpan, wrongDirection; }
final class VideoProgressEvent { double progress /* 0..1 */; }
```

Switch exhaustively: `switch (event) { case CameraStateEvent(): … case StatsEvent(:final stats): … }`.

### wire.dart

`abstract final class Wire` — tolerant readers used by every model:
`toDouble, toInt, toBool, toStr, toMap, toList, toStringList, toOffset,
toOffsets, fromOffsets, deepEquals, round`. Use them for any platform map.

## 8. Native access: `SpeedChannel` (`lib/services/speed_channel.dart`)

```dart
class SpeedChannelException implements Exception { final String code; final String? message; final Object? details; }

abstract class SpeedChannel {
  Stream<SpeedEvent> get events;                       // broadcast, any number of listeners
  Future<CameraPermissionStatus> cameraPermissionStatus();   // never throws (failure -> denied)
  Future<CameraPermissionStatus> requestCameraPermission();  // never throws
  Future<void> openAppSettings();                            // best effort
  Future<CameraStartResult> startCamera(CameraConfig config);  // throws SpeedChannelException
  Future<void> stopCamera();                                 // best effort
  Future<void> configureEngine({required Sport sport, required double sensitivity, double? ballDiameterM});
  Future<CalibrationResult> setCalibration(List<CalibrationPoint> points);  // never throws (ok:false + code)
  Future<void> clearCalibration();
  Future<void> setDetectionEnabled(bool enabled);
  Future<double> setZoom(double linear);                     // returns zoomRatio
  Future<void> focusAt(Offset point);                        // best effort, view-normalized
  Future<void> remeter();                                    // best effort
  Future<VideoInfo> videoOpen(String path);                  // throws SpeedChannelException
  Future<Uint8List> videoFrame(int index, {required int maxWidth});   // throws
  Future<VideoAnalysisResult> videoAnalyze({required List<CalibrationPoint> points, required Sport sport,
      required double sensitivity, double? ballDiameterM, required double captureFps,
      required int startIndex, required int endIndex});      // never throws (ok:false + code)
  Future<void> videoCancel();  Future<void> videoClose();    // best effort
  void dispose();
}
class MethodChannelSpeedChannel implements SpeedChannel {
  static const methodChannelName = 'com.riad.ball_speedometer/speed';
  static const eventChannelName = 'com.riad.ball_speedometer/speed_events';
  static const previewViewType = 'com.riad.ball_speedometer/camera_preview';
}
```

Exact §6 method names and argument keys; sensitivity / zoom / focus are
clamped to 0..1; `ballDiameterM` is omitted when null. `PlatformException`
→ `SpeedChannelException(code, message)`; `MissingPluginException` → code
`unavailable`; malformed replies → `invalidResponse`. An error on the native
event stream arrives as `CameraStateEvent(state: error, message: …)`.

### FakeSpeedChannel (`lib/services/fake_speed_channel.dart`) — Demo mode and tests

```dart
class FakeSpeedChannel implements SpeedChannel {
  FakeSpeedChannel({int seed = 42, CameraPermissionStatus permission = granted, bool grantOnRequest = true,
      bool autoDeliver = true, Duration statsInterval = 500ms,
      Duration firstAutoDeliveryDelay = 2500ms, Duration autoDeliveryInterval = 7s});
  CameraPermissionStatus permission; bool grantOnRequest; final List<String> calls;  // method log
  bool cameraRunning, calibrated, detectionEnabled, isTracking, isDisposed; Sport sport; double sensitivity;
  double? ballDiameterM; double zoomLinear; CameraConfig cameraConfig; List<CalibrationPoint>? calibrationPoints;
  VideoInfo? openVideo; int deliveries;
  Future<Map<String, Object?>?> emitDemoDelivery();   // null if interrupted
  void emitDemoRejection({String reason = RejectedEvent.tooSlow, String detail = 'demo'});
  static Offset? demoBallAt(int frameIndex);
  static const demoFrameCount = 480, demoCaptureFps = 240.0, demoFlightFirstFrame = 150, demoFlightLastFrame = 330;
}
abstract final class DemoScene { static const Offset markStart = (0.14, 0.70), markEnd = (0.86, 0.70);
  static const viewWidthPx = 1280, viewHeightPx = 720;
  static List<CalibrationPoint> calibrationPoints(Sport sport); }   // matches the demo illustration
```

Deterministic per seed and call/time sequence. Behaviour:
- Permission granted by default; `startCamera` throws `permissionDenied` when not granted.
- `startCamera` → `cameraState` starting, running (60 fps; 30 if 30 requested; `1280x720`/`1920x1080`), stats every 500 ms (`fps≈60`, brightness 112–134, `tracking` while a delivery is in flight). `viewAspect` 16/9.
- `setCalibration` validates like native (`noFrame` while stopped, `tooFewPoints`, `pointsTooClose` (<40 px at 1280×720), `duplicateDistance`, `nonMonotonic`, `axisTooVertical` >70°) and returns a 4-point ROI band above the path plus `ballTooSmall` / `steepAxis` / `shortBaseline` warnings.
- Running + calibrated + detection enabled (+ `autoDeliver`): first delivery after 2.5 s, then every 7 s. A delivery = ~30 Hz growing `TrackEvent`s along the calibrated path (confirmed from 5 points) → `MeasurementEvent` (bowling 112–146 km/h with bounce + post-bounce speed; throw 78–118; football 68–122; custom 45–115; `lowFps` warning at 30 fps) → `TrackEvent(points: [])`. Stopping the camera, disabling detection or changing calibration interrupts it.
- Video: `videoOpen` → 480 frames, 1280×720, capture 240 fps (`android`), file 30 fps, time-stretched, supported. `videoFrame` → **generated PNG** frames (`Image.memory` decodes them) of a pitch with a ball in flight over frames 150–330. `videoAnalyze` → 24 `VideoProgressEvent`s over 1.2 s, then a measurement whose average speed = marked distance / ((330−150) / captureFps); `videoCancel` → `cancelled`; range outside 150–330 → `noBallFound`; bad points → `calibration:<code>`; no open video → `decodeError`. Nothing throws `UnsupportedError`.
- `dispose()` cancels every timer and closes `events`.

## 9. Other services

### settings_store.dart

```dart
class AppSettings {   // immutable, value equality, JSON (version 1)
  AppSettings({AppLanguage language = en, SpeedUnit unit = kmh, bool voiceEnabled = true, bool hapticsEnabled = true,
    int targetFps = 0 /* 0 auto|30|60|120 */, String resolution = '720p', bool motionFreeze = true,
    String lighting = 'outdoor', double sensitivity = 0.5, bool showTrackOverlay = true,
    HeadlineSpeed headlineSpeed = release, bool onboardingDone = false, bool demoMode = false,
    List<String> players = const [], String? currentPlayer, Map<String, SavedCalibration> savedCalibrations = const {},
    Sport lastSport = cricketBowling, double customBallDiameterM = 0.07});   // invalid values are sanitized
  L10n get l10n; CameraConfig get cameraConfig; SavedCalibration? calibrationFor(Sport);
  double? ballDiameterFor(Sport)   // custom diameter for Sport.custom, else null — pass to configureEngine / videoAnalyze
  AppSettings copyWith({...}); AppSettings withCurrentPlayer(String? player);
  Map<String, Object?> toJson(); factory AppSettings.fromJson(Map<String, Object?> json, {AppSettings? defaults});
}
abstract class SettingsStore { Future<AppSettings> load() /* never throws */; Future<void> save(AppSettings); }
class SharedPreferencesSettingsStore implements SettingsStore {   // key 'app_settings_v1'
  SharedPreferencesSettingsStore({Future<SharedPreferences> Function()? preferences, AppLanguage? deviceLanguage}); }
class MemorySettingsStore implements SettingsStore { AppSettings? stored; int saveCount; Object? failWith; }
```

First run defaults to Bangla when the device language is Bangla.
`lastSport` and `customBallDiameterM` are additions beyond the spec.

### history_store.dart

```dart
abstract class HistoryStore { static const int maxEntries = 5000;
  Future<List<Measurement>> load() /* never throws, newest first */; Future<void> save(List<Measurement>); }
class FileHistoryStore implements HistoryStore { FileHistoryStore({Future<Directory> Function()? directory});
  static const fileName = 'measurements.json', tempFileName = 'measurements.json.tmp',
  corruptFileName = 'measurements.corrupt.json', formatVersion = 1; }
class MemoryHistoryStore implements HistoryStore { MemoryHistoryStore([List<Measurement> initial]);
  List<Measurement> stored; int saveCount; Object? failWith; }
int compareNewestFirst(Measurement a, Measurement b);
List<Measurement> normalizeHistory(Iterable<Measurement> items);   // newest first, capped
```

`{"version":1,"savedAt":ms,"measurements":[...]}` in the app documents dir;
writes go to the temp file (flushed) then rename over the real file; saves
are serialized; an unparseable file is moved to `measurements.corrupt.json`
(a complete leftover temp file is promoted instead if present); single bad
entries and duplicate ids are skipped.

### announcer.dart

```dart
abstract class SpeechEngine { Future<bool> isLanguageAvailable(String tag); Future<void> setLanguage(String tag);
  Future<void> speak(String text); Future<void> stop(); }
class FlutterTtsSpeechEngine implements SpeechEngine {}   // lazy FlutterTts, rate 0.5
class Announcer {   // never throws; every engine call has a 3 s timeout
  Announcer({SpeechEngine? speech, Future<void> Function()? haptic /* default HapticFeedback.heavyImpact */});
  Future<void> announce(Measurement m, SpeedUnit unit, AppLanguage language,
      {HeadlineSpeed headline = release, bool voiceEnabled = true, bool hapticsEnabled = true});
  Future<void> announceWithSettings(Measurement m, AppSettings settings);   // use this one
  Future<void> speakSpeed(double kmh, SpeedUnit unit, AppLanguage language);
  Future<void> speakText(String text, {String? languageTag});
  Future<void> stop(); void dispose();
  static String phrase(double kmh, SpeedUnit unit, {required bool bangla});
  static String spellNumberEn(num value, {int decimals = 0});
}
```

English: "one hundred thirty two kilometres per hour" / "miles per hour" /
"thirty six point seven metres per second". Bangla (`bn-BD`, then `bn-IN`,
`bn` voice): "ঘণ্টায় ১৩২ কিলোমিটার" / "ঘণ্টায় ৮২ মাইল" /
"সেকেন্ডে ৩৬.৭ মিটার"; English phrase when no Bangla voice exists.

### share_service.dart, video_picker.dart, app_info.dart (extras)

```dart
abstract final class ShareService {   // never throws; false on failure
  static Future<bool> shareText(String text, {String? subject, Rect? origin});
  static Future<bool> shareCsv(String csv, {String fileName = 'ball_speedometer_history.csv', String? subject});
  static String resultText(Measurement m, SpeedUnit unit, L10n l10n, {HeadlineSpeed headline = release});
}
class VideoPicker { VideoPicker({ImagePicker? picker}); Future<VideoPickResult> pick(); }   // never throws
class VideoPickResult { String? path; String? error; bool isPicked, isCancelled; }
class AppInfo { String appName, version, buildNumber; String versionLabel /* '1.0.0 (1)' */;
  static Future<AppInfo> load() /* never throws */; static const AppInfo fallback; }
```

## 10. Controllers (`lib/state/`)

```dart
class SettingsController extends ChangeNotifier {
  SettingsController({required SettingsStore store, AppSettings? initial});
  static Future<SettingsController> load(SettingsStore store);
  AppSettings get settings; AppLanguage language; L10n l10n; SpeedUnit unit; bool demoMode, onboardingDone;
  List<String> players; String? currentPlayer; HeadlineSpeed headlineSpeed;
  Future<void> replace(AppSettings next); Future<void> update(AppSettings Function(AppSettings) change);
  setLanguage, setUnit, setVoiceEnabled, setHapticsEnabled, setTargetFps, setResolution, setMotionFreeze,
  setLighting, setSensitivity, setShowTrackOverlay, setHeadlineSpeed, setOnboardingDone, setDemoMode,
  setLastSport, setCustomBallDiameterM   // all Future<void>
  Future<void> resetPreferences();       // keeps language, onboarding, players, calibrations, last sport
  static const int maxPlayerNameLength = 40; static String? normalizePlayerName(String name);
  bool hasPlayer(String name);
  Future<bool> addPlayer(String name, {bool makeCurrent = false});   // false: empty / duplicate (case-insensitive)
  Future<bool> renamePlayer(String from, String to);   // also call HistoryController.renamePlayer
  Future<void> removePlayer(String name); Future<void> reorderPlayer(int oldIndex, int newIndex);
  Future<void> setCurrentPlayer(String? name);   // unknown names ignored
  SavedCalibration? calibrationFor(Sport); Future<void> saveCalibration(SavedCalibration); Future<void> clearCalibration(Sport);
}

class HistoryStats { int count; Measurement? best; double? bestKmh, averageKmh; Measurement? latest; bool isEmpty; static const empty; }
class HistoryController extends ChangeNotifier {
  HistoryController({required HistoryStore store, List<Measurement> initial = const []});
  static Future<HistoryController> load(HistoryStore store);
  static const String noPlayerFilter = '';   // playerFilter value: results without a player
  List<Measurement> items /* newest first, unmodifiable */; int length; bool isEmpty; Measurement? byId(String id);
  Future<void> add(Measurement m);           // replaces same id
  Future<bool> update(Measurement m);
  Future<Measurement?> remove(String id); Future<int> removeMany(Iterable<String> ids); Future<void> clear();
  bool canUndo; Future<bool> undo(); void dropUndo();     // one undo step for remove / removeMany / clear
  Future<int> renamePlayer(String from, String to);
  Sport? sportFilter; String? playerFilter; bool hasFilters; void setSportFilter(Sport?); void setPlayerFilter(String?);
  void clearFilters(); List<Measurement> filteredItems;
  List<Measurement> query({Sport? sport, String? player, MeasurementSource? source, DateTime? from, DateTime? to});
  List<Measurement> recent(int n, {Sport? sport, String? player}); List<String> playersInHistory;
  HistoryStats stats({Sport? sport, String? player, HeadlineSpeed headline = release});
  static HistoryStats statsOf(Iterable<Measurement> items, {HeadlineSpeed headline = release});
  Map<Sport, Measurement> personalBests({String? player, HeadlineSpeed headline = release});
  Measurement? personalBest(Sport sport, {String? player, HeadlineSpeed headline = release});
  bool isPersonalBest(Measurement m, {HeadlineSpeed headline = release, bool perPlayer = true});
  static Map<DateTime, List<Measurement>> groupByDay(Iterable<Measurement> items);   // keys = dayOf()
  String exportCsv({Iterable<Measurement>? items, SpeedUnit unit = SpeedUnit.kmh});  // RFC 4180, CRLF, formula-safe
}
```

Every mutator notifies first, then persists; storage failures are logged and
the in-memory state is kept. Filters are not persisted.

## 11. Widgets (`lib/widgets/`)

```dart
SpeedometerGauge({double? valueKmh, required double maxKmh, SpeedUnit unit = kmh, bool armed = false,
    bool tracking = false, double size = 280, String? caption, Color? accent})
// 240° dial (start 150°), gradient progress arc with glow, major/minor ticks labelled in `unit`
// (≤ 9 majors), glowing pointer needle, centre hero readout (Latin, Barlow) + unit + caption.
// New value: sweep +4 % past, settle in 900 ms, number counts up in sync and never shows more than
// the value. null -> '--' and needle back to 0. armed -> slow pulsing ring; tracking -> shimmer.
// Semantics label 'Speed: 132 km/h'.

GlassPanel({required Widget child, EdgeInsetsGeometry padding = 16, BorderRadius borderRadius = cardRadius,
    double blur = 18, Color fill = AppColors.glassFill, Color borderColor = AppColors.outline})
AppCard({required Widget child, EdgeInsetsGeometry padding = AppSpacing.card, VoidCallback? onTap, VoidCallback? onLongPress,
    Color color = surface, Gradient? gradient, Color borderColor = outline, Color? glowColor,
    BorderRadius borderRadius = cardRadius, String? semanticLabel})
PrimaryButton({required String label, required VoidCallback? onPressed, IconData? icon, bool loading = false,
    bool expand = true, double height = 56})     // volt pill; null onPressed = disabled
StatTile({required String label, required String value, String? unit, IconData? icon, Color? accent,
    String? footnote, VoidCallback? onTap, bool dense = false})
SpeedText(double? kmh, {SpeedUnit unit = kmh, TextStyle style = AppText.stat, TextStyle? unitStyle,
    int? decimals, bool showUnit = true, Color? color, TextAlign? textAlign})   // '132 km/h', '--'
ConfidenceBadge({required double confidence, double? errorMarginKmh, SpeedUnit unit = kmh, bool compact = false})
SectionHeader({required String title, String? actionLabel, VoidCallback? onAction, Widget? trailing, EdgeInsetsGeometry padding})
EmptyState({IconData icon = Icons.speed, Widget? art, required String title, String? message,
    String? actionLabel, VoidCallback? onAction, IconData? actionIcon, Color accent = AppColors.accent})
CricketBallArt({double size = 64, double rotation = -0.45}); FootballArt({double size = 64, double rotation = 0});
GenericBallArt({double size = 64, Color color = accentCyan}); SportArt({required Sport sport, double size = 64});
SportBadge({required Sport sport, double size = 48})
TrackOverlay({List<Offset> points = const [], bool confirmed = true, int? bounceIndex, List<Offset> roi = const [],
    List<CalibrationPoint> marks = const [], bool showMarkLabels = true, Color? color})
// view-normalized; place in a Stack exactly over the preview / frame; ignores pointers.
CameraPreviewView({required ValueChanged<int> onCreated, bool demo = false})
// AndroidView 'com.riad.ball_speedometer/camera_preview' (StandardMessageCodec, TLHC). onCreated(viewId)
// when the native view exists -> then call startCamera. demo: animated night-pitch (DemoPitchView) whose
// marks are DemoScene.markStart/markEnd; onCreated(CameraPreviewView.demoViewId == -1) after the first frame.
DemoPitchView()
```

Size the preview with `AspectRatio(aspectRatio: startResult.viewAspect)` (or
16/9 before the camera starts) and stack `TrackOverlay` + tap layers on top of
the same box so view-normalized coordinates line up.

## 12. Testing

`test/helpers/test_harness.dart`:

```dart
class TestHarness {
  TestHarness({AppSettings? settings /* default: onboardingDone + demoMode true */, List<Measurement> history = const [],
      FakeSpeedChannel? channel /* default: FakeSpeedChannel(autoDeliver: false) */});
  MemorySettingsStore settingsStore; MemoryHistoryStore historyStore; FakeSpeedChannel channel;
  RecordingSpeechEngine speech /* .spoken, .languages */; SettingsController settings; HistoryController history;
  Announcer announcer; int hapticCount;
  Widget app();                 // whole BallSpeedometerApp
  Widget wrap(Widget child);    // providers + L10nScope + themed localized MaterialApp(home: child)
  Future<void> pump(WidgetTester tester, Widget child);
  void dispose();               // addTearDown(harness.dispose)
}
class RecordingSpeechEngine implements SpeechEngine { ... }
Measurement sampleMeasurement({String id = 'm1', Sport sport = cricketBowling, double speedKmh = 132.4,
    DateTime? timestamp, String? playerName, MeasurementSource source = live, double confidence = 0.86});
```

```dart
import '../../helpers/test_harness.dart';

testWidgets('shows the empty state', (WidgetTester tester) async {
  final TestHarness h = TestHarness();
  addTearDown(h.dispose);
  await h.pump(tester, const HistoryScreen());
  expect(find.text('No measurements yet'), findsOneWidget);
});
```

Pitfalls:
- `SpeedometerGauge(armed: true | tracking: true)` and `CameraPreviewView(demo: true)`
  animate forever: use `tester.pump(duration)`, not `pumpAndSettle()`.
- A non-demo `CameraPreviewView` creates a real platform view, which widget
  tests cannot host. Decide the preview mode from the channel:
  `demo: channel is FakeSpeedChannel` (true in Demo mode and in every
  harness test).
- Drive `FakeSpeedChannel` timers with `tester.pump(duration)` or `fake_async`;
  dispose it (the harness does) so no timer outlives the test.
- `FakeSpeedChannel.setCalibration` returns `noFrame` until `startCamera` was called.

## 13. Recipes

Live session (owned by the live agent, outline only):
1. `channel = context.read<SpeedChannel>()`; subscribe to `channel.events`.
2. Permission: `cameraPermissionStatus()` → `requestCameraPermission()`; on
   `permanentlyDenied` offer `openAppSettings()`.
3. `CameraPreviewView(demo: channel is FakeSpeedChannel, onCreated: (_) => start())`;
   `start()` = `startCamera(settings.cameraConfig)` then
   `configureEngine(sport:, sensitivity: settings.sensitivity, ballDiameterM: settings.ballDiameterFor(sport))`.
4. Calibrate: collect taps as `CalibrationPoint(viewNormalized, meters)` using
   `sport.presets` hints; `setCalibration(points)`; on success
   `settings.saveCalibration(SavedCalibration(...zoomLinear...))`, show
   `TrackOverlay(roi:, marks:)`, `setDetectionEnabled(true)`. A zoom change
   invalidates the calibration (`clearCalibration`).
5. `MeasurementEvent` → `event.toMeasurement(sport:, playerName: settings.currentPlayer)`
   → `history.add(m)` → `announcer.announceWithSettings(m, settings.settings)` →
   gauge `valueKmh: m.headlineKmh(settings.headlineSpeed)`;
   `history.isPersonalBest(m)` → celebrate.
6. `stopCamera()` in `dispose` (and on `AppLifecycleState.paused`).

Video: `VideoPicker().pick()` → `videoOpen(path)` → ask for the capture rate
when `info.needsCaptureFpsInput` (offer `VideoInfo.commonCaptureRates`) →
`videoFrame(i, maxWidth:)` for the scrubber → mark points on a frame →
`videoAnalyze(...)` with progress from `VideoProgressEvent` → `result.toMeasurement(...)`
→ `history.add` → `videoClose()` on exit.

History: `history.filteredItems` + `HistoryController.groupByDay` +
`formatRelativeDay`; delete with `remove(id)` + SnackBar `undo()`;
export `ShareService.shareCsv(history.exportCsv(unit: settings.unit))`;
detail page `history.byId(id)` (handle null: deleted), edit with
`update(m.withNote(...))` / `update(m.withPlayer(...))`.
