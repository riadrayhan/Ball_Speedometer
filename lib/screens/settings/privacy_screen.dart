import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../guide/guide_widgets.dart';
import 'privacy_strings.dart';
import 'terms_strings.dart';

/// The in-app privacy policy: a plain-language summary of
/// docs/PRIVACY_POLICY.md in English and Bangla.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  /// Date of the policy text (keep in step with docs/PRIVACY_POLICY.md).
  static final DateTime lastUpdated = DateTime(2026, 11, 7);

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    const SizedBox gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.privacyTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, AppSpacing.xl),
        children: <Widget>[
          GuideHero(
            icon: Icons.shield_outlined,
            title: l10n.privacyHeadline,
            lead: l10n.privacyLead,
          ),
          const SizedBox(height: AppSpacing.lg),
          InfoCard(
            icon: Icons.memory_rounded,
            title: l10n.privacyOnDeviceTitle,
            body: l10n.privacyOnDeviceBody,
          ),
          gap,
          InfoCard(
            icon: Icons.cloud_off_outlined,
            color: AppColors.accentCyan,
            title: l10n.privacyNothingUploadedTitle,
            body: l10n.privacyNothingUploadedBody,
          ),
          gap,
          InfoCard(
            icon: Icons.wifi_off_rounded,
            color: AppColors.accentCyan,
            title: l10n.privacyNoInternetTitle,
            body: l10n.privacyNoInternetBody,
          ),
          gap,
          InfoCard(
            icon: Icons.phone_android_rounded,
            title: l10n.privacyLocalTitle,
            body: l10n.privacyLocalBody,
          ),
          gap,
          InfoCard(
            icon: Icons.delete_sweep_outlined,
            color: AppColors.warning,
            title: l10n.privacyDeleteTitle,
            body: l10n.privacyDeleteBody,
          ),
          gap,
          InfoCard(
            icon: Icons.record_voice_over_outlined,
            color: AppColors.warning,
            title: l10n.privacyVoiceTitle,
            body: l10n.privacyVoiceBody,
          ),
          gap,
          InfoCard(
            icon: Icons.mail_outline_rounded,
            color: AppColors.textMuted,
            title: l10n.privacyContactTitle,
            body: l10n.legalContactBody(developerName: AppInfo.developerName, email: AppInfo.contactEmail),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.privacyUpdated(formatDate(lastUpdated, l10n, forceYear: true)),
            textAlign: TextAlign.center,
            style: AppText.caption,
          ),
        ],
      ),
    );
  }
}
