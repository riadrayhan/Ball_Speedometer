import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/camera_info.dart';
import '../../state/live_session_controller.dart';
import '../../widgets/glass_panel.dart';
import '../../widgets/primary_button.dart';
import 'live_strings.dart';

/// Centered card for a blocking state (permission, camera error), scrollable
/// so it fits small landscape screens at large text sizes.
class LiveMessageCard extends StatelessWidget {
  const LiveMessageCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.onPrimary,
    this.busy = false,
    this.footnote,
    this.accent = AppColors.accent,
  });

  final IconData icon;
  final String title;
  final String body;
  final String primaryLabel;
  final IconData primaryIcon;
  final VoidCallback? onPrimary;
  final bool busy;

  /// Small print under the button (e.g. an error code for support).
  final String? footnote;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: GlassPanel(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.12),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Icon(icon, size: 28, color: accent),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Semantics(header: true, child: Text(title, style: AppText.title)),
                      const SizedBox(height: AppSpacing.sm),
                      Text(body, style: AppText.bodyMuted),
                      const SizedBox(height: AppSpacing.md),
                      PrimaryButton(
                        label: primaryLabel,
                        icon: primaryIcon,
                        onPressed: onPrimary,
                        loading: busy,
                        expand: false,
                        height: 48,
                      ),
                      if (footnote != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.sm),
                        Text(footnote!, style: AppText.caption.copyWith(color: AppColors.textFaint)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Permission card: "Allow camera", or "Open settings" when permanently denied.
class LivePermissionCard extends StatelessWidget {
  const LivePermissionCard({super.key, required this.controller});

  final LiveSessionController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final bool blocked = controller.permissionStatus == CameraPermissionStatus.permanentlyDenied;
    return LiveMessageCard(
      icon: Icons.no_photography_outlined,
      title: l10n.livePermissionTitle,
      body: blocked ? l10n.livePermissionBlockedBody : l10n.livePermissionBody,
      primaryLabel: blocked ? l10n.liveOpenSettings : l10n.liveAllowCamera,
      primaryIcon: blocked ? Icons.settings_outlined : Icons.photo_camera_outlined,
      busy: controller.isRequestingPermission,
      onPrimary: blocked ? controller.openAppSettings : controller.requestPermission,
    );
  }
}

/// Camera error card with Retry and the native code for support.
class LiveCameraErrorCard extends StatelessWidget {
  const LiveCameraErrorCard({super.key, required this.controller});

  final LiveSessionController controller;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String code = controller.cameraError?.code ?? LiveCameraError.interrupted;
    return LiveMessageCard(
      icon: Icons.videocam_off_outlined,
      accent: AppColors.warning,
      title: l10n.liveCameraErrorTitle,
      body: l10n.liveCameraErrorBody(code),
      primaryLabel: l10n.retry,
      primaryIcon: Icons.refresh_rounded,
      busy: controller.isStartingCamera,
      onPrimary: controller.retry,
      footnote: l10n.liveErrorCode(code),
    );
  }
}

/// "Starting camera…" pill shown while the camera starts.
class LiveStartingIndicator extends StatelessWidget {
  const LiveStartingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Center(
      child: Semantics(
        liveRegion: true,
        label: l10n.liveStartingCamera,
        excludeSemantics: true,
        child: GlassPanel(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          borderRadius: AppRadii.pillRadius,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
              const SizedBox(width: 12),
              Flexible(child: Text(l10n.liveStartingCamera, style: AppText.bodyStrong)),
            ],
          ),
        ),
      ),
    );
  }
}
