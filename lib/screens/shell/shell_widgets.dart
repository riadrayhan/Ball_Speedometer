import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';

/// Small building blocks shared by the shell, home, onboarding, settings and
/// guide screens.

/// Overline text: upper-cased in English, untouched in Bangla (no letter case).
String overlineText(L10n l10n, String text) => l10n.isBn ? text : text.toUpperCase();

/// [style] adjusted for Bangla: enough line height for vowel signs above and
/// below the letters (the display styles' tight heights would clip them) and
/// no wide letter spacing (it pulls conjuncts and vowel signs apart).
TextStyle scriptSafe(TextStyle style, L10n l10n) {
  if (!l10n.isBn) return style;
  final double spacing = style.letterSpacing ?? 0;
  return style.copyWith(height: math.max(style.height ?? 1.2, 1.32), letterSpacing: spacing > 0.4 ? 0.2 : spacing);
}

/// Fades and slides [child] in as part of a staggered entrance driven by
/// [animation] (0..1). Item [index] starts `index * step` into the animation
/// and runs for [span] of it.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.animation,
    required this.index,
    required this.child,
    this.step = 0.07,
    this.span = 0.42,
    this.offset = 24,
  });

  final Animation<double> animation;
  final int index;
  final Widget child;
  final double step;
  final double span;

  /// Start offset of the upward slide (logical pixels).
  final double offset;

  @override
  Widget build(BuildContext context) {
    final double start = math.min(index * step, 1 - span);
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: Interval(start, math.min(1, start + span), curve: AppMotion.standard),
    );
    return AnimatedBuilder(
      animation: curved,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final double t = curved.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, (1 - t) * offset), child: child),
        );
      },
    );
  }
}

/// A tinted rounded-square icon used as the leading element of rows.
class TintIcon extends StatelessWidget {
  const TintIcon({super.key, required this.icon, this.color = AppColors.accent, this.size = 40});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// A small filled label ("MOST ACCURATE").
class PillBadge extends StatelessWidget {
  const PillBadge({super.key, required this.label, this.color = AppColors.accent, this.filled = true, this.icon});

  final String label;
  final Color color;
  final bool filled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Color foreground = filled ? AppColors.onAccent : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: AppRadii.pillRadius,
        border: filled ? null : Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The app's mark: a 240° gauge arc in the gauge gradient with a needle and a ball.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(dimension: size, child: const CustomPaint(painter: _LogoMarkPainter())),
    );
  }
}

class _LogoMarkPainter extends CustomPainter {
  const _LogoMarkPainter();

  static const double _start = 5 * math.pi / 6;
  static const double _sweep = 4 * math.pi / 3;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final Offset c = size.center(Offset.zero);
    final double r = s * 0.40;
    final double stroke = s * 0.11;
    final Rect arcRect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      arcRect,
      _start,
      _sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = AppColors.outline,
    );
    canvas.drawArc(
      arcRect,
      _start,
      _sweep * 0.78,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..shader = gaugeSweepGradient(startAngle: _start, sweepAngle: _sweep).createShader(arcRect),
    );
    const double needleAngle = _start + _sweep * 0.78;
    final Offset tip = c + Offset(math.cos(needleAngle), math.sin(needleAngle)) * (r * 0.78);
    canvas.drawLine(
      c,
      tip,
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = s * 0.075
        ..color = AppColors.text,
    );
    canvas.drawCircle(c, s * 0.085, Paint()..color = AppColors.text);
    canvas.drawCircle(c, s * 0.04, Paint()..color = AppColors.bg);
  }

  @override
  bool shouldRepaint(_LogoMarkPainter oldDelegate) => false;
}

/// Shows a confirmation dialog; resolves to true only when [confirmLabel] was tapped.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final L10n l10n = L10n.of(context);
  final bool? result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: AppColors.onAccent)
              : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Shows a short floating message, replacing any visible one.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? showAppSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return null;
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      action: actionLabel != null && onAction != null ? SnackBarAction(label: actionLabel, onPressed: onAction) : null,
    ),
  );
}
