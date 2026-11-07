import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../widgets/sport_art.dart';
import 'history_strings.dart';
import 'trajectory_view.dart';

/// What the detail page hands to a [ResultCardSharer].
@immutable
class ResultCardPayload {
  const ResultCardPayload({
    required this.png,
    required this.fileName,
    required this.text,
    required this.subject,
    this.origin,
  });

  /// The rendered share card.
  final Uint8List png;
  final String fileName;

  /// Text line shared with the image.
  final String text;
  final String subject;

  /// Share sheet anchor (tablets).
  final Rect? origin;
}

/// Shares a rendered result card; returns false when sharing failed.
typedef ResultCardSharer = Future<bool> Function(ResultCardPayload payload);

/// File name of the share image for [m] (safe characters only).
String shareCardFileName(Measurement m) => 'ball_speed_${m.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.png';

const String _shareFilePrefix = 'ball_speed_';

/// Writes [png] as [fileName] into [directory] (default: the app's temporary
/// directory) and removes this feature's share images older than a day.
Future<File> writeShareCardFile(
  Uint8List png,
  String fileName, {
  Future<Directory> Function()? directory,
  DateTime? now,
}) async {
  final Directory dir = await (directory ?? getTemporaryDirectory)();
  final DateTime cutoff = (now ?? DateTime.now()).subtract(const Duration(days: 1));
  try {
    await for (final FileSystemEntity e in dir.list()) {
      final String name = e.uri.pathSegments.isEmpty ? '' : e.uri.pathSegments.last;
      if (e is File && name.startsWith(_shareFilePrefix) && name.endsWith('.png') && name != fileName) {
        if ((await e.lastModified()).isBefore(cutoff)) await e.delete();
      }
    }
  } on FileSystemException catch (e) {
    debugPrint('Share card cleanup skipped: $e');
  }
  final File file = File('${dir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(png, flush: true);
  return file;
}

/// Default [ResultCardSharer]: temp PNG file + the system share sheet.
Future<bool> shareResultCard(ResultCardPayload payload) async {
  try {
    final File file = await writeShareCardFile(payload.png, payload.fileName);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'image/png', name: payload.fileName)],
        text: payload.text,
        subject: payload.subject,
        sharePositionOrigin: payload.origin,
      ),
    );
    return true;
  } catch (e) {
    debugPrint('shareResultCard failed: $e');
    return false;
  }
}

/// Renders [card] at [size] (logical px) into a PNG without showing it: the
/// card is laid out in an off-screen overlay entry for one frame, captured
/// through a [RepaintBoundary] and removed again. Text scaling is disabled
/// so the branded layout is identical on every device.
Future<Uint8List> renderShareCardPng(
  BuildContext context,
  Widget card, {
  Size size = ResultShareCard.size,
  double pixelRatio = 3,
}) async {
  final OverlayState overlay = Overlay.of(context, rootOverlay: true);
  final GlobalKey boundaryKey = GlobalKey();
  final OverlayEntry entry = OverlayEntry(
    builder: (BuildContext context) => Positioned(
      // Far outside the screen: painted (so it can be captured) but never visible.
      left: -size.width - 4096,
      top: 0,
      width: size.width,
      height: size.height,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: MediaQuery.withNoTextScaling(
            child: RepaintBoundary(key: boundaryKey, child: card),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    RenderRepaintBoundary? boundary;
    for (int attempt = 0; attempt < 4; attempt++) {
      await WidgetsBinding.instance.endOfFrame;
      final RenderObject? object = boundaryKey.currentContext?.findRenderObject();
      if (object is RenderRepaintBoundary && object.hasSize && !_needsPaint(object)) {
        boundary = object;
        break;
      }
      WidgetsBinding.instance.scheduleFrame();
    }
    if (boundary == null) throw StateError('Share card was not painted');
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('PNG encoding failed');
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    entry.remove();
    entry.dispose();
  }
}

bool _needsPaint(RenderObject object) {
  bool dirty = false;
  // debugNeedsPaint only exists in debug builds; release frames are always painted.
  assert(() {
    dirty = object.debugNeedsPaint;
    return true;
  }());
  return dirty;
}

/// Branded, fixed-size result card for sharing: sport, big speed with its ±
/// margin, pace category, confidence, mini ball track, player and date.
class ResultShareCard extends StatelessWidget {
  const ResultShareCard({super.key, required this.measurement, required this.headline, required this.unit});

  /// Logical size; rendered at 3x (1080 x 1440 px).
  static const Size size = Size(360, 480);

  final Measurement measurement;
  final HeadlineSpeed headline;
  final SpeedUnit unit;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final Measurement m = measurement;
    final Sport sport = m.sport;
    final double kmh = m.headlineKmh(headline);
    final PaceCategory pace = sport.paceCategory(kmh);
    final bool manual = m.source == MeasurementSource.manual;
    final bool hasMargin = !manual && m.errorMarginKmh > 0;
    final String margin = formatSpeedMargin(m.errorMarginKmh, unit, l10n);
    final ConfidenceLevel level = m.confidenceLevel;
    final String headlineLabel = headline.label(l10n);
    final String footer = manual
        ? '${l10n.historyManualTitle} · ${l10n.historyShareCardMeasuredWith}'
        : hasMargin
        ? '${l10n.historyShareCardEstimate(margin)} · ${l10n.historyShareCardMeasuredWith}'
        : l10n.historyShareCardMeasuredWith;

    // Material gives the card a proper DefaultTextStyle: it is rendered in an
    // overlay entry, outside any page's Material.
    return SizedBox.fromSize(
      size: size,
      child: Material(
        type: MaterialType.transparency,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFF111A24), AppColors.bg],
            ),
          ),
          child: Stack(
            children: <Widget>[
              Positioned(
                right: -90,
                top: -110,
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[sport.tint.withValues(alpha: 0.30), sport.tint.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(height: 4, decoration: const BoxDecoration(gradient: gaugeGradient)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: voltGradient),
                          child: const Icon(Icons.speed, size: 19, color: AppColors.onAccent),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              l10n.isBn ? l10n.appName : l10n.appName.toUpperCase(),
                              maxLines: 1,
                              style: AppText.overline.copyWith(color: AppColors.text, fontSize: 15),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l10n.isBn ? headlineLabel : headlineLabel.toUpperCase(),
                      style: AppText.overline.copyWith(fontSize: 13),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(text: formatSpeedValue(kmh, unit), style: AppText.hero.copyWith(fontSize: 104)),
                            TextSpan(
                              text: ' ${unit.symbol}',
                              style: AppText.title.copyWith(color: AppColors.textMuted, fontSize: 26),
                            ),
                          ],
                        ),
                        maxLines: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        _CardPill(
                          color: sport.tint,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(sport.icon, size: 14, color: sport.tint),
                              const SizedBox(width: 5),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 200),
                                child: Text(
                                  sport.title(l10n),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (hasMargin)
                          _CardPill(
                            color: AppColors.accentCyan,
                            child: Text(
                              margin,
                              style: AppText.numberSmall.copyWith(color: AppColors.text, fontSize: 14),
                            ),
                          ),
                        _CardPill(
                          color: pace.color,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              _Dot(color: pace.color),
                              const SizedBox(width: 6),
                              Text(
                                pace.label(l10n),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: m.track.length >= 2
                          ? Center(
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: ClipRRect(
                                  borderRadius: AppRadii.chipRadius,
                                  child: DecoratedBox(
                                    position: DecorationPosition.foreground,
                                    decoration: BoxDecoration(
                                      borderRadius: AppRadii.chipRadius,
                                      border: Border.all(color: AppColors.outline),
                                    ),
                                    child: CustomPaint(
                                      painter: TrajectoryPainter(points: m.track, bounceIndex: m.bounceIndex),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : Center(child: SportArt(sport: sport, size: 110)),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (m.playerName != null)
                                Text(
                                  m.playerName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.bodyStrong.copyWith(fontSize: 15),
                                ),
                              Text(formatDate(m.timestamp, l10n, forceYear: true), maxLines: 1, style: AppText.caption),
                            ],
                          ),
                        ),
                        if (!manual)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              _Dot(color: level.color),
                              const SizedBox(width: 6),
                              Text(
                                '${l10n.confidence}: ${level.label(l10n)}',
                                style: AppText.caption.copyWith(color: AppColors.text),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      footer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(color: AppColors.textFaint, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardPill extends StatelessWidget {
  const _CardPill({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AppRadii.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: child,
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: <BoxShadow>[BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6)],
      ),
    );
  }
}
