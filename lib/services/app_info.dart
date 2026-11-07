import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// App name / version for the settings "About" row.
@immutable
class AppInfo {
  const AppInfo({required this.appName, required this.version, required this.buildNumber});

  static const AppInfo fallback = AppInfo(appName: 'Ball Speedometer', version: '', buildNumber: '');

  final String appName;
  final String version;
  final String buildNumber;

  /// `1.0.0 (1)`, or empty when unknown.
  String get versionLabel {
    if (version.isEmpty) return '';
    return buildNumber.isEmpty ? version : '$version ($buildNumber)';
  }

  /// Reads the platform package info; [fallback] on failure. Never throws.
  static Future<AppInfo> load() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      return AppInfo(
        appName: info.appName.isEmpty ? fallback.appName : info.appName,
        version: info.version,
        buildNumber: info.buildNumber,
      );
    } catch (e) {
      debugPrint('AppInfo: $e');
      return fallback;
    }
  }
}
