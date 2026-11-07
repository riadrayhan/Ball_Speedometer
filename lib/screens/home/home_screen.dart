import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';
import '../../state/history_controller.dart';
import '../../state/settings_controller.dart';
import '../../widgets/section_header.dart';
import '../shell/app_shell.dart';
import '../shell/shell_widgets.dart';
import 'home_cards.dart';
import 'home_strings.dart';
import 'personal_best_card.dart';
import 'player_picker.dart';

/// Home tab: wordmark and help, the player, the personal-best hero, the sport
/// launchers, slow-motion video, the latest results and an accuracy tip.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static const Key listKey = ValueKey<String>('home.list');
  static const Key helpKey = ValueKey<String>('home.help');
  static const Key seeAllKey = ValueKey<String>('home.seeAll');

  /// Key of the launch card for [sport].
  static Key sportCardKey(Sport sport) => ValueKey<String>('home.sport.${sport.key}');

  /// Key of the recent-result tile for [measurementId].
  static Key recentKey(String measurementId) => ValueKey<String>('home.recent.$measurementId');

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _entrance =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _entranceStarted = false;

  /// Sport picked in the personal-best switcher (null: follow the latest result).
  Sport? _heroSport;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entranceStarted) return;
    _entranceStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  /// The hero's sport: the user's pick if it still has a result, else the
  /// sport of the most recent result that has a personal best.
  Sport? _resolveHeroSport(Map<Sport, Measurement> bests, HistoryController history) {
    if (bests.isEmpty) return null;
    final Sport? picked = _heroSport;
    if (picked != null && bests.containsKey(picked)) return picked;
    for (final Measurement m in history.items) {
      if (bests.containsKey(m.sport)) return m.sport;
    }
    return bests.keys.first;
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SettingsController settings = context.watch<SettingsController>();
    final HistoryController history = context.watch<HistoryController>();
    final AppShellScope? shell = AppShellScope.maybeOf(context);
    final HeadlineSpeed headline = settings.headlineSpeed;
    final Map<Sport, Measurement> bests = history.personalBests(player: settings.currentPlayer, headline: headline);
    final List<Measurement> recent = history.recent(3);
    final List<String> tips = l10n.homeTips;
    final String tip = tips[dayOf(DateTime.now()).difference(DateTime(2026)).inDays.abs() % tips.length];

    int order = 0;
    Widget enter(Widget child) => StaggeredEntrance(animation: _entrance, index: order++, child: child);
    bool calibrated(Sport sport) => settings.calibrationFor(sport) != null;
    void live(Sport sport) => AppRoutes.openLive(context, sport);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          key: HomeScreen.listKey,
          padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.xs, AppSpacing.gutter, AppSpacing.xl),
          children: <Widget>[
            enter(_HomeHeader(onHelp: () => AppRoutes.openSetupGuide(context, sport: settings.settings.lastSport))),
            const SizedBox(height: AppSpacing.xs),
            enter(
              Row(
                children: <Widget>[
                  const Flexible(child: PlayerChip()),
                  if (settings.demoMode) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    PillBadge(
                      label: overlineText(l10n, l10n.homeDemoOn),
                      color: AppColors.accentCyan,
                      filled: false,
                      icon: Icons.science_outlined,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            enter(
              PersonalBestCard(
                bests: bests,
                sport: _resolveHeroSport(bests, history),
                onSportChanged: (Sport sport) => setState(() => _heroSport = sport),
                unit: settings.unit,
                headline: headline,
                player: settings.currentPlayer,
                reveal: _entrance,
              ),
            ),
            enter(
              SectionHeader(
                title: l10n.homeMeasureLive,
                padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, 0, 10),
              ),
            ),
            enter(
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: SportLaunchCard(
                        key: HomeScreen.sportCardKey(Sport.cricketBowling),
                        sport: Sport.cricketBowling,
                        overline: l10n.homeBowlingOverline,
                        title: l10n.homeBowlingTitle,
                        subtitle: l10n.homeBowlingSubtitle,
                        calibrated: calibrated(Sport.cricketBowling),
                        onTap: () => live(Sport.cricketBowling),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SportLaunchCard(
                        key: HomeScreen.sportCardKey(Sport.footballKick),
                        sport: Sport.footballKick,
                        overline: l10n.homeFootballOverline,
                        title: l10n.homeFootballTitle,
                        subtitle: l10n.homeFootballSubtitle,
                        calibrated: calibrated(Sport.footballKick),
                        onTap: () => live(Sport.footballKick),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            enter(
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: CompactSportCard(
                        key: HomeScreen.sportCardKey(Sport.cricketThrow),
                        sport: Sport.cricketThrow,
                        title: l10n.homeThrowTitle,
                        subtitle: l10n.homeThrowSubtitle,
                        calibrated: calibrated(Sport.cricketThrow),
                        onTap: () => live(Sport.cricketThrow),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CompactSportCard(
                        key: HomeScreen.sportCardKey(Sport.custom),
                        sport: Sport.custom,
                        title: l10n.homeCustomTitle,
                        subtitle: l10n.homeCustomSubtitle,
                        calibrated: calibrated(Sport.custom),
                        onTap: () => live(Sport.custom),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            enter(ProAccuracyCard(onTap: () => AppRoutes.openVideoAnalysis(context))),
            if (recent.isNotEmpty) ...<Widget>[
              enter(
                SectionHeader(
                  title: l10n.homeRecent,
                  padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, 0, AppSpacing.sm),
                  trailing: shell == null
                      ? null
                      : TextButton(
                          key: HomeScreen.seeAllKey,
                          onPressed: () => shell.select(ShellTab.history),
                          style: TextButton.styleFrom(
                            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          child: Text(l10n.seeAll),
                        ),
                ),
              ),
              for (final Measurement m in recent)
                enter(
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: RecentMeasurementTile(
                      key: HomeScreen.recentKey(m.id),
                      measurement: m,
                      unit: settings.unit,
                      headline: headline,
                      onTap: () => AppRoutes.openMeasurement(context, m.id),
                    ),
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.md),
            enter(
              AccuracyTipCard(
                tip: tip,
                onTap: () => AppRoutes.openSetupGuide(context, sport: settings.settings.lastSport),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onHelp});

  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    return SizedBox(
      height: 56,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              label: l10n.appName,
              excludeSemantics: true,
              child: const _Wordmark(),
            ),
          ),
          IconButton(
            key: HomeScreen.helpKey,
            tooltip: l10n.homeHelp,
            onPressed: onHelp,
            icon: const Icon(Icons.help_outline_rounded),
          ),
        ],
      ),
    );
  }
}

/// The logo mark and the app name, first word in volt.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final String name = l10n.isBn ? l10n.appName : l10n.appName.toUpperCase();
    final int split = name.indexOf(' ');
    final String first = split < 0 ? name : name.substring(0, split);
    final String rest = split < 0 ? '' : name.substring(split);
    final TextStyle style = l10n.isBn
        ? const TextStyle(fontSize: 21, height: 1.3, fontWeight: FontWeight.w800, color: AppColors.text)
        : const TextStyle(
            fontFamily: AppText.displayFamily,
            fontSize: 24,
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
            color: AppColors.text,
          );
    return Row(
      children: <Widget>[
        const LogoMark(size: 30),
        const SizedBox(width: 10),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: <InlineSpan>[
                TextSpan(text: first, style: const TextStyle(color: AppColors.accent)),
                TextSpan(text: rest),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}
