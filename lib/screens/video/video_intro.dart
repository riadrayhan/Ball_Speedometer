import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../widgets/app_card.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/section_header.dart';
import 'video_panel_widgets.dart';
import 'video_strings.dart';

/// No clip yet: what this mode does, how to record a good slow-motion clip
/// with the phone's own camera, and the picker button.
class VideoIntro extends StatelessWidget {
  const VideoIntro({super.key, required this.picking, required this.onPick, this.pickError});

  final bool picking;
  final VoidCallback onPick;

  /// Localized picker error to show, if the last pick failed.
  final String? pickError;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;
    final List<(IconData, String, String)> steps = <(IconData, String, String)>[
      (Icons.slow_motion_video_rounded, l10n.videoRecordStep1Title, l10n.videoRecordStep1Body),
      (Icons.videocam_outlined, l10n.videoRecordStep2Title, l10n.videoRecordStep2Body),
      (Icons.content_cut_rounded, l10n.videoRecordStep3Title, l10n.videoRecordStep3Body),
      (Icons.video_library_outlined, l10n.videoRecordStep4Title, l10n.videoRecordStep4Body),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, AppSpacing.xl + bottom),
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[AppColors.accent.withValues(alpha: 0.12), AppColors.accentCyan.withValues(alpha: 0.04)],
          ),
          borderColor: AppColors.accent.withValues(alpha: 0.3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const ExcludeSemantics(child: SizedBox(height: 72, width: double.infinity, child: _FrameStripArt())),
              const SizedBox(height: AppSpacing.md),
              Semantics(header: true, child: Text(l10n.videoIntroTitle, style: AppText.headline)),
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.videoIntroSubtitle, style: AppText.bodyMuted),
            ],
          ),
        ),
        SectionHeader(
          title: l10n.videoHowToRecord,
          padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, 0, AppSpacing.sm),
        ),
        for (int i = 0; i < steps.length; i++)
          _RecordStep(number: i + 1, icon: steps[i].$1, title: steps[i].$2, body: steps[i].$3, last: i == steps.length - 1),
        const SizedBox(height: AppSpacing.lg),
        if (pickError case final String error) ...<Widget>[
          VideoNotice(icon: Icons.error_outline_rounded, color: AppColors.danger, text: error),
          const SizedBox(height: AppSpacing.md),
        ],
        PrimaryButton(
          label: l10n.videoChooseVideo,
          icon: Icons.video_library_rounded,
          loading: picking,
          onPressed: onPick,
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.textFaint),
            const SizedBox(width: 6),
            Flexible(
              child: Text(l10n.videoPrivacyNote, textAlign: TextAlign.center, style: AppText.caption),
            ),
          ],
        ),
      ],
    );
  }
}

class _RecordStep extends StatelessWidget {
  const _RecordStep({
    required this.number,
    required this.icon,
    required this.title,
    required this.body,
    required this.last,
  });

  final int number;
  final IconData icon;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: 40,
            child: Column(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surfaceHigh,
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Icon(icon, size: 18, color: AppColors.accent),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      color: AppColors.outline,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 6, bottom: last ? 0 : AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${l10n.digits('$number')}. $title',
                    style: AppText.bodyStrong.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(body, style: AppText.bodyMuted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small film strip: five frames with the ball moving across, the last
/// one highlighted, to illustrate frame-by-frame measuring.
class _FrameStripArt extends StatelessWidget {
  const _FrameStripArt();

  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _FrameStripPainter());
}

class _FrameStripPainter extends CustomPainter {
  const _FrameStripPainter();

  static const int _frames = 5;

  @override
  void paint(Canvas canvas, Size size) {
    const double gap = 8;
    final double frameW = (size.width - gap * (_frames - 1)) / _frames;
    final double frameH = size.height;
    final double ballR = (frameH * 0.11).clamp(3.0, 8.0);
    for (int i = 0; i < _frames; i++) {
      final Rect r = Rect.fromLTWH(i * (frameW + gap), 0, frameW, frameH);
      final bool highlight = i == _frames - 1;
      final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
      canvas.drawRRect(rr, Paint()..color = AppColors.surface.withValues(alpha: 0.9));
      // Pitch strip.
      final double groundY = r.top + frameH * 0.72;
      canvas.drawLine(
        Offset(r.left + 6, groundY),
        Offset(r.right - 6, groundY),
        Paint()
          ..strokeWidth = 2
          ..color = AppColors.football.withValues(alpha: 0.35),
      );
      // Ball moves right and drops a little frame by frame.
      final double t = i / (_frames - 1);
      final Offset ball = Offset(r.left + frameW * (0.2 + 0.6 * t), r.top + frameH * (0.35 + 0.18 * t));
      if (i > 0) {
        canvas.drawCircle(
          ball - Offset(frameW * 0.15, -frameH * 0.045),
          ballR * 0.8,
          Paint()..color = AppColors.cricket.withValues(alpha: 0.25),
        );
      }
      canvas.drawCircle(ball, ballR, Paint()..color = AppColors.cricket);
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = highlight ? 2 : 1
          ..color = highlight ? AppColors.accent : AppColors.outline,
      );
    }
  }

  @override
  bool shouldRepaint(_FrameStripPainter oldDelegate) => false;
}
