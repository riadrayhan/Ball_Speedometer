import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/l10n.dart';
import '../core/units.dart';
import '../models/measurement.dart';

/// Sharing through the system share sheet (`share_plus`). Never throws;
/// each method returns false when sharing failed or was unavailable.
abstract final class ShareService {
  /// Shares plain [text] (e.g. a result summary from [resultText]).
  static Future<bool> shareText(String text, {String? subject, Rect? origin}) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text, subject: subject, sharePositionOrigin: origin));
      return true;
    } catch (e) {
      debugPrint('ShareService.shareText failed: $e');
      return false;
    }
  }

  /// Writes [csv] to a temporary `.csv` file and shares it.
  static Future<bool> shareCsv(String csv, {String fileName = 'ball_speedometer_history.csv', String? subject}) async {
    try {
      final Directory dir = await getTemporaryDirectory();
      final File file = File('${dir.path}${Platform.pathSeparator}$fileName');
      // UTF-8 BOM so spreadsheet apps detect the encoding (Bangla names).
      await file.writeAsString('﻿$csv', flush: true);
      await SharePlus.instance.share(ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'text/csv', name: fileName)],
        subject: subject,
      ));
      return true;
    } catch (e) {
      debugPrint('ShareService.shareCsv failed: $e');
      return false;
    }
  }

  /// A one-paragraph, localized summary of [m] for sharing.
  static String resultText(Measurement m, SpeedUnit unit, L10n l10n, {HeadlineSpeed headline = HeadlineSpeed.release}) {
    final String speed = formatSpeed(m.headlineKmh(headline), unit, l10n);
    final String margin = formatSpeedMargin(m.errorMarginKmh, unit, l10n);
    final String who = m.playerName == null ? '' : '${m.playerName}: ';
    return l10n.t(
      '$who$speed ($margin) - ${m.sport.title(l10n)}, measured with Ball Speedometer.',
      '$who$speed ($margin) - ${m.sport.title(l10n)}, বল স্পিডোমিটার দিয়ে মাপা।',
    );
  }
}
