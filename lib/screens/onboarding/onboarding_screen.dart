import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/camera_info.dart';
import '../../services/speed_channel.dart';
import '../../state/settings_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/speedometer_gauge.dart';
import '../guide/field_painting.dart';
import '../settings/privacy_strings.dart';
import '../settings/terms_strings.dart';
import '../shell/app_shell.dart';
import '../shell/shell_widgets.dart';
import 'onboarding_art.dart';
import 'onboarding_strings.dart';

/// First-run introduction: four illustrated pages (setup, calibration, the
/// result, slow-motion video), a language toggle on the first page, and a
/// camera permission request on the last. Finishing sets `onboardingDone`;
/// the app then shows the [AppShell] in its place.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  static const int pageCount = 4;

  static const Key pageViewKey = ValueKey<String>('onboarding.pages');
  static const Key nextKey = ValueKey<String>('onboarding.next');
  static const Key skipKey = ValueKey<String>('onboarding.skip');
  static const Key termsLinkKey = ValueKey<String>('onboarding.terms');
  static const Key privacyLinkKey = ValueKey<String>('onboarding.privacy');
  static const Key primaryKey = ValueKey<String>('onboarding.primary');
  static const Key secondaryKey = ValueKey<String>('onboarding.secondary');

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final PageController _pages = PageController();
  late final AnimationController _exit = AnimationController(vsync: this, duration: AppMotion.medium);
  late final SpeedChannel _channel;

  int _page = 0;
  CameraPermissionStatus? _permission;

  /// Whether the user answered the system permission dialog in this session.
  bool _asked = false;
  bool _requesting = false;
  bool _finishing = false;

  bool get _isLast => _page == OnboardingScreen.pageCount - 1;

  @override
  void initState() {
    super.initState();
    _channel = context.read<SpeedChannel>();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshPermission());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from Android settings: the user may have allowed the camera there.
    if (state == AppLifecycleState.resumed) unawaited(_refreshPermission());
  }

  Future<void> _refreshPermission() async {
    final CameraPermissionStatus status = await _channel.cameraPermissionStatus();
    if (!mounted) return;
    setState(() => _permission = status);
  }

  Future<void> _goTo(int page) async {
    if (!_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      await _pages.animateToPage(page, duration: AppMotion.slow, curve: AppMotion.emphasized);
    }
  }

  void _next() {
    if (!_isLast) unawaited(_goTo(_page + 1));
  }

  void _skip() => unawaited(_goTo(OnboardingScreen.pageCount - 1));

  Future<void> _requestCamera() async {
    if (_requesting || _finishing) return;
    setState(() => _requesting = true);
    final CameraPermissionStatus status = await _channel.requestCameraPermission();
    if (!mounted) return;
    setState(() {
      _permission = status;
      _asked = true;
      _requesting = false;
    });
    if (status.isGranted) await _finish();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final SettingsController settings = context.read<SettingsController>();
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _exit.forward().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    await settings.setOnboardingDone(true);
    // As the app's home, MaterialApp swaps this screen for the shell on the
    // next frame. When hosted anywhere else, replace it explicitly.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    unawaited(Navigator.of(context).pushReplacement(AppRoutes.fadeSlide<void>(const AppShell())));
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    return Scaffold(
      body: AbsorbPointer(
        absorbing: _finishing,
        child: FadeTransition(
          opacity: Tween<double>(begin: 1, end: 0).animate(CurvedAnimation(parent: _exit, curve: Curves.easeIn)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.75),
                radius: 1.1,
                colors: <Color>[AppColors.accent.withValues(alpha: 0.07), AppColors.accent.withValues(alpha: 0)],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: <Widget>[
                  _TopBar(
                    showLanguage: _page == 0,
                    showSkip: !_isLast,
                    language: settings.language,
                    onLanguage: (AppLanguage value) => unawaited(settings.setLanguage(value)),
                    onSkip: _skip,
                  ),
                  Expanded(
                    child: PageView(
                      key: OnboardingScreen.pageViewKey,
                      controller: _pages,
                      onPageChanged: (int page) => setState(() => _page = page),
                      children: <Widget>[
                        _OnboardingPage(
                          art: OnboardingArtAnimator(
                            active: _page == 0,
                            duration: const Duration(milliseconds: 2800),
                            builder: (BuildContext context, Animation<double> progress) => CustomPaint(
                              size: Size.infinite,
                              painter: TripodScenePainter(
                                progress: progress,
                                distanceLabel: l10n.onboardingSetupDistance,
                                textScaler: FieldPaint.diagramScaler(context),
                              ),
                            ),
                          ),
                          title: l10n.onboardingSetupTitle,
                          body: l10n.onboardingSetupBody,
                        ),
                        _OnboardingPage(
                          art: OnboardingArtAnimator(
                            active: _page == 1,
                            duration: const Duration(milliseconds: 2400),
                            builder: (BuildContext context, Animation<double> progress) => CustomPaint(
                              size: Size.infinite,
                              painter: CalibrationPainter(
                                progress: progress,
                                startLabel: l10n.onboardingCalibrateStart,
                                endLabel: l10n.onboardingCalibrateEnd,
                                textScaler: FieldPaint.diagramScaler(context),
                              ),
                            ),
                          ),
                          title: l10n.onboardingCalibrateTitle,
                          body: l10n.onboardingCalibrateBody,
                        ),
                        _OnboardingPage(
                          art: _SpeedArt(active: _page == 2, unit: settings.unit),
                          title: l10n.onboardingSpeedTitle,
                          body: l10n.onboardingSpeedBody,
                        ),
                        _OnboardingPage(
                          art: OnboardingArtAnimator(
                            active: _page == 3,
                            duration: const Duration(milliseconds: 2600),
                            builder: (BuildContext context, Animation<double> progress) => CustomPaint(
                              size: Size.infinite,
                              painter: SlowMotionPainter(
                                progress: progress,
                                fpsLabel: l10n.onboardingVideoFps,
                                textScaler: FieldPaint.diagramScaler(context),
                              ),
                            ),
                          ),
                          title: l10n.onboardingVideoTitle,
                          body: l10n.onboardingVideoBody,
                          footer: _CameraPanel(status: _permission, asked: _asked),
                        ),
                      ],
                    ),
                  ),
                  _isLast ? _buildFinishControls(l10n) : _buildNextControls(l10n),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNextControls(L10n l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
      child: Row(
        children: <Widget>[
          _PageDots(count: OnboardingScreen.pageCount, current: _page),
          const Spacer(),
          PrimaryButton(
            key: OnboardingScreen.nextKey,
            label: l10n.next,
            expand: false,
            height: 52,
            onPressed: _next,
          ),
        ],
      ),
    );
  }

  Widget _buildFinishControls(L10n l10n) {
    final CameraPermissionStatus? status = _permission;
    final bool granted = status?.isGranted ?? false;
    final bool blocked = status == CameraPermissionStatus.permanentlyDenied;
    final bool declined = _asked && status == CameraPermissionStatus.denied;
    final String primaryLabel;
    final IconData primaryIcon;
    final VoidCallback? primary;
    if (granted) {
      primaryLabel = l10n.getStarted;
      primaryIcon = Icons.arrow_forward_rounded;
      primary = _finish;
    } else if (blocked || declined) {
      primaryLabel = l10n.continueLabel;
      primaryIcon = Icons.arrow_forward_rounded;
      primary = _finish;
    } else {
      primaryLabel = l10n.onboardingAllowCamera;
      primaryIcon = Icons.photo_camera_outlined;
      primary = status == null ? null : _requestCamera;
    }

    Widget? secondary;
    if (blocked) {
      secondary = TextButton(
        key: OnboardingScreen.secondaryKey,
        onPressed: () => unawaited(_channel.openAppSettings()),
        child: Text(l10n.onboardingOpenSettings),
      );
    } else if (declined) {
      secondary = TextButton(
        key: OnboardingScreen.secondaryKey,
        onPressed: _requestCamera,
        child: Text(l10n.onboardingAllowCamera),
      );
    } else if (!granted) {
      secondary = TextButton(
        key: OnboardingScreen.secondaryKey,
        onPressed: _finish,
        style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
        child: Text(l10n.onboardingNotNow),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _PageDots(count: OnboardingScreen.pageCount, current: _page),
          const SizedBox(height: 12),
          PrimaryButton(
            key: OnboardingScreen.primaryKey,
            label: primaryLabel,
            icon: primaryIcon,
            loading: _requesting,
            onPressed: primary,
          ),
          if (secondary != null)
            SizedBox(height: 48, child: Center(child: secondary))
          else
            const SizedBox(height: AppSpacing.sm),
          const _LegalConsent(),
        ],
      ),
    );
  }
}

/// "By continuing you agree to the Terms and conditions and Privacy policy." with both links.
class _LegalConsent extends StatelessWidget {
  const _LegalConsent();

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final TextStyle text = AppText.caption.copyWith(color: AppColors.textFaint);
    final ButtonStyle link = TextButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: AppColors.textMuted,
      textStyle: AppText.caption.copyWith(fontWeight: FontWeight.w700, decoration: TextDecoration.underline),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(l10n.legalAgreePrefix, style: text),
        TextButton(
          key: OnboardingScreen.termsLinkKey,
          style: link,
          onPressed: () => AppRoutes.openTerms(context),
          child: Text(l10n.termsTitle),
        ),
        Text(l10n.legalAnd, style: text),
        TextButton(
          key: OnboardingScreen.privacyLinkKey,
          style: link,
          onPressed: () => AppRoutes.openPrivacy(context),
          child: Text(l10n.privacyTitle),
        ),
        Text(l10n.legalAgreeSuffix, style: text),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.showLanguage,
    required this.showSkip,
    required this.language,
    required this.onLanguage,
    required this.onSkip,
  });

  final bool showLanguage;
  final bool showSkip;
  final AppLanguage language;
  final ValueChanged<AppLanguage> onLanguage;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.sm, 0),
      child: SizedBox(
        height: 52,
        child: Row(
          children: <Widget>[
            Flexible(
              flex: 3,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ExcludeSemantics(
                  excluding: !showLanguage,
                  child: IgnorePointer(
                    ignoring: !showLanguage,
                    child: AnimatedOpacity(
                      duration: AppMotion.medium,
                      opacity: showLanguage ? 1 : 0,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _LanguageToggle(value: language, onChanged: onLanguage),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AnimatedOpacity(
                  duration: AppMotion.medium,
                  opacity: showSkip ? 1 : 0,
                  child: showSkip
                      ? TextButton(
                          key: OnboardingScreen.skipKey,
                          onPressed: onSkip,
                          style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
                          child: Text(l10n.skip, maxLines: 1, overflow: TextOverflow.ellipsis),
                        )
                      : const SizedBox(width: 48, height: 48),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// EN | বাংলা pill toggle.
class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle({required this.value, required this.onChanged});

  final AppLanguage value;
  final ValueChanged<AppLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Semantics(
      container: true,
      label: l10n.onboardingLanguage,
      child: Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.pillRadius,
          border: Border.all(color: AppColors.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final AppLanguage language in AppLanguage.values)
              _LanguageOption(
                label: language == AppLanguage.en ? 'EN' : language.nativeName,
                semanticLabel: language.nativeName,
                selected: language == value,
                onTap: () => onChanged(language),
              ),
          ],
        ),
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({required this.label, required this.semanticLabel, required this.selected, required this.onTap});

  final String label;
  final String semanticLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: selected ? null : onTap,
          customBorder: const StadiumBorder(),
          child: AnimatedContainer(
            duration: AppMotion.medium,
            curve: AppMotion.standard,
            constraints: const BoxConstraints(minWidth: 52),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.accent : Colors.transparent,
              borderRadius: AppRadii.pillRadius,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.onAccent : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return Semantics(
      label: l10n.onboardingPageOf(current + 1, count),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < count; i++)
            AnimatedContainer(
              duration: AppMotion.medium,
              curve: AppMotion.standard,
              width: i == current ? 24 : 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == current ? AppColors.accent : AppColors.outline,
                borderRadius: AppRadii.pillRadius,
              ),
            ),
        ],
      ),
    );
  }
}

/// One page: illustration on top, title and text below; scrolls when the
/// screen is short or the text is large.
class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.art, required this.title, required this.body, this.footer});

  final Widget art;
  final String title;
  final String body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = footer != null;
        final double artHeight =
            (constraints.maxHeight * (compact ? 0.32 : 0.52)).clamp(compact ? 110.0 : 140.0, 360.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SizedBox(height: artHeight, width: double.infinity, child: ExcludeSemantics(child: art)),
                SizedBox(height: compact ? AppSpacing.md : AppSpacing.lg),
                Semantics(
                  header: true,
                  child: Text(title, textAlign: TextAlign.center, style: scriptSafe(AppText.headline, l10n)),
                ),
                const SizedBox(height: AppSpacing.sm + 4),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: AppText.bodyLarge.copyWith(color: AppColors.textMuted),
                ),
                if (footer != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  footer!,
                ],
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Page 3 art: the real gauge sweeping to a sample delivery, with its margin.
class _SpeedArt extends StatelessWidget {
  const _SpeedArt({required this.active, required this.unit});

  static const double sampleKmh = 138;
  static const double sampleMarginKmh = 3.6;
  static const double sampleConfidence = 0.86;

  final bool active;
  final SpeedUnit unit;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double gauge = math.max(110.0, math.min(constraints.maxWidth, constraints.maxHeight - 40));
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SpeedometerGauge(
              valueKmh: active ? sampleKmh : null,
              maxKmh: 180,
              unit: unit,
              size: gauge,
              caption: overlineText(l10n, l10n.releaseSpeed),
            ),
            const SizedBox(height: AppSpacing.xs),
            AnimatedOpacity(
              duration: AppMotion.slow,
              opacity: active ? 1 : 0,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConfidenceBadge(confidence: sampleConfidence, errorMarginKmh: sampleMarginKmh, unit: unit),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What the camera is used for, and the current permission state.
class _CameraPanel extends StatelessWidget {
  const _CameraPanel({required this.status, required this.asked});

  final CameraPermissionStatus? status;
  final bool asked;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final bool granted = status?.isGranted ?? false;
    final bool blocked = status == CameraPermissionStatus.permanentlyDenied;
    final bool declined = asked && status == CameraPermissionStatus.denied;
    final Color color = granted
        ? AppColors.accent
        : blocked || declined
            ? AppColors.warning
            : AppColors.accentCyan;
    final String title = granted ? l10n.onboardingCameraReady : l10n.onboardingCameraTitle;
    final String message = blocked
        ? l10n.onboardingCameraBlocked
        : declined
            ? l10n.onboardingCameraDenied
            : l10n.onboardingCameraBody;
    return AppCard(
      color: AppColors.surfaceHigh,
      borderColor: color.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(14),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TintIcon(
              icon: granted
                  ? Icons.check_rounded
                  : blocked || declined
                      ? Icons.no_photography_outlined
                      : Icons.photo_camera_outlined,
              color: color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppMotion.medium,
                layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
                  alignment: Alignment.topLeft,
                  children: <Widget>[...previous, ?current],
                ),
                child: Column(
                  key: ValueKey<String>('$title|$message'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: AppText.bodyStrong),
                    const SizedBox(height: 2),
                    Text(message, style: AppText.caption.copyWith(fontSize: 13)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
