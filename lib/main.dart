import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/theme.dart';
import 'services/history_store.dart';
import 'services/settings_store.dart';
import 'state/history_controller.dart';
import 'state/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_fontLicenses);
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  SystemChrome.setSystemUIOverlayStyle(appSystemUiStyle);

  // Portrait by default; the live camera screen switches to landscape itself.
  final Future<void> orientation = SystemChrome.setPreferredOrientations(<DeviceOrientation>[DeviceOrientation.portraitUp]);
  final Future<SettingsController> settings = SettingsController.load(SharedPreferencesSettingsStore());
  final Future<HistoryController> history = HistoryController.load(FileHistoryStore());
  await orientation;

  runApp(BallSpeedometerApp(settings: await settings, history: await history));
}

Stream<LicenseEntry> _fontLicenses() async* {
  final String license = await rootBundle.loadString('assets/fonts/OFL.txt');
  yield LicenseEntryWithLineBreaks(const <String>['Barlow Condensed'], license);
}
