import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../guide/guide_widgets.dart';
import 'terms_strings.dart';

/// The in-app terms and conditions: a plain-language version of docs/TERMS_OF_USE.md in English
/// and Bangla.
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  /// Date of the terms text (keep in step with docs/TERMS_OF_USE.md).
  static final DateTime lastUpdated = DateTime(2026, 11, 7);

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    const SizedBox gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.termsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, AppSpacing.xl),
        children: <Widget>[
          GuideHero(icon: Icons.gavel_rounded, title: l10n.termsHeadline, lead: l10n.termsLead),
          const SizedBox(height: AppSpacing.lg),
          InfoCard(
            icon: Icons.speed_rounded,
            color: AppColors.warning,
            title: l10n.termsEstimateTitle,
            body: l10n.termsEstimateBody,
          ),
          gap,
          InfoCard(
            icon: Icons.health_and_safety_outlined,
            color: AppColors.danger,
            title: l10n.termsSafetyTitle,
            body: l10n.termsSafetyBody,
          ),
          gap,
          InfoCard(
            icon: Icons.video_library_outlined,
            color: AppColors.accentCyan,
            title: l10n.termsVideosTitle,
            body: l10n.termsVideosBody,
          ),
          gap,
          InfoCard(icon: Icons.verified_user_outlined, title: l10n.termsLicenceTitle, body: l10n.termsLicenceBody),
          gap,
          InfoCard(
            icon: Icons.info_outline_rounded,
            color: AppColors.textMuted,
            title: l10n.termsWarrantyTitle,
            body: l10n.termsWarrantyBody,
          ),
          gap,
          InfoCard(
            icon: Icons.update_rounded,
            color: AppColors.textMuted,
            title: l10n.termsChangesTitle,
            body: l10n.termsChangesBody,
          ),
          gap,
          InfoCard(
            icon: Icons.mail_outline_rounded,
            color: AppColors.textMuted,
            title: l10n.termsContactTitle,
            body: l10n.legalContactBody(developerName: AppInfo.developerName, email: AppInfo.contactEmail),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.termsUpdated(formatDate(lastUpdated, l10n, forceYear: true)),
            textAlign: TextAlign.center,
            style: AppText.caption,
          ),
        ],
      ),
    );
  }
}
