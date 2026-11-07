import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_routes.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../models/sport.dart';
import '../../state/settings_controller.dart';
import '../../widgets/app_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/sport_art.dart';
import '../../widgets/stat_tile.dart';
import '../shell/shell_widgets.dart';
import 'accuracy_figures.dart';
import 'guide_strings.dart';
import 'guide_widgets.dart';
import 'setup_diagram.dart';

/// Camera setup guide for [sport] (default: the last sport used): a top-down
/// diagram, key numbers, a checklist, indoor advice, frame rate vs accuracy
/// and the slow-motion method.
class SetupGuideScreen extends StatefulWidget {
  const SetupGuideScreen({super.key, this.sport});

  final Sport? sport;

  static const Key placementKey = ValueKey<String>('guide.placement');
  static const Key diagramKey = ValueKey<String>('guide.diagram');
  static const Key checklistProgressKey = ValueKey<String>('guide.checklist.progress');
  static const Key accuracyLinkKey = ValueKey<String>('guide.accuracyLink');

  /// Key of the sport chip for [sport].
  static Key sportKey(Sport sport) => ValueKey<String>('guide.sport.${sport.key}');

  /// Key of checklist item [index].
  static Key checkKey(int index) => ValueKey<String>('guide.check.$index');

  @override
  State<SetupGuideScreen> createState() => _SetupGuideScreenState();
}

class _SetupGuideScreenState extends State<SetupGuideScreen> {
  late Sport _sport;
  CameraPlacement _placement = CameraPlacement.sideOn;
  final Set<int> _checked = <int>{};

  @override
  void initState() {
    super.initState();
    _sport = widget.sport ?? context.read<SettingsController>().settings.lastSport;
  }

  SetupDiagramLabels _labels(L10n l10n) {
    final DistancePreset preset = _sport.defaultPreset;
    final (String startName, String endName) = switch (_sport) {
      Sport.cricketBowling => (l10n.guideLabelBowler, l10n.guideLabelBatter),
      Sport.cricketThrow => (l10n.guideLabelThrower, l10n.guideLabelTarget),
      Sport.footballKick => (l10n.guideLabelKicker, l10n.guideLabelGoal),
      Sport.custom => (l10n.guideLabelStart, l10n.guideLabelEnd),
    };
    return SetupDiagramLabels(
      startMark: l10n.guideMeters('0'),
      endMark: preset.isCustom ? l10n.guideLabelYourDistance : formatDistance(preset.meters, l10n, decimals: preset.meters == preset.meters.roundToDouble() ? 0 : 2),
      startName: startName,
      endName: endName,
      distance: l10n.guideDistance(_sport),
      phone: l10n.guideLabelPhone,
      net: l10n.guideLabelNet,
    );
  }

  List<(IconData, String, String)> _checklist(L10n l10n) {
    final String marks = _sport.defaultPreset.description(l10n);
    final String marksInSentence = l10n.isBn ? marks : '${marks[0].toLowerCase()}${marks.substring(1)}';
    return <(IconData, String, String)>[
      (Icons.camera_outlined, l10n.guideCheckTripod, l10n.guideCheckTripodBody),
      (Icons.screen_rotation_rounded, l10n.guideCheckLandscape, l10n.guideCheckLandscapeBody),
      (Icons.straighten_rounded, l10n.guideCheckLevel, l10n.guideCheckLevelBody),
      (Icons.crop_free_rounded, l10n.guideCheckPath, l10n.guideCheckPathBody),
      (Icons.wb_sunny_outlined, l10n.guideCheckLight, l10n.guideCheckLightBody),
      (Icons.texture_rounded, l10n.guideCheckBackground, l10n.guideCheckBackgroundBody),
      (Icons.touch_app_outlined, l10n.guideCheckCalibrate, l10n.guideCheckCalibrateBody(marksInSentence)),
      (Icons.zoom_in_rounded, l10n.guideCheckFarther, l10n.guideCheckFartherBody),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final L10n l10n = L10n.of(context);
    final SpeedUnit unit = context.select<SettingsController, SpeedUnit>((SettingsController s) => s.unit);
    final List<(IconData, String, String)> checklist = _checklist(l10n);
    final TypicalFlight flight = TypicalFlight.of(_sport);
    final bool sideOn = _placement == CameraPlacement.sideOn;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.setupGuide)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.gutter, AppSpacing.sm, AppSpacing.gutter, AppSpacing.xl),
        children: <Widget>[
          GuideHero(icon: Icons.photo_camera_outlined, title: l10n.guideHeadline, lead: l10n.guideLead),
          SectionHeader(title: l10n.guideSport, padding: _sectionPadding),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final Sport sport in Sport.values)
                ChoiceChip(
                  key: SetupGuideScreen.sportKey(sport),
                  avatar: SportArt(sport: sport, size: 18),
                  label: Text(sport.title(l10n)),
                  selected: sport == _sport,
                  selectedColor: sport.tint.withValues(alpha: 0.22),
                  side: BorderSide(color: sport == _sport ? sport.tint.withValues(alpha: 0.6) : AppColors.outline),
                  onSelected: (_) => setState(() => _sport = sport),
                ),
            ],
          ),
          SectionHeader(title: l10n.guideCameraPosition, padding: _sectionPadding),
          SegmentedButton<CameraPlacement>(
            key: SetupGuideScreen.placementKey,
            segments: <ButtonSegment<CameraPlacement>>[
              ButtonSegment<CameraPlacement>(
                value: CameraPlacement.sideOn,
                label: Text(l10n.guideSideOn, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              ButtonSegment<CameraPlacement>(
                value: CameraPlacement.confined,
                label: Text(l10n.guideConfinedMode(_sport), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
            selected: <CameraPlacement>{_placement},
            onSelectionChanged: (Set<CameraPlacement> s) => setState(() => _placement = s.first),
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Semantics(
                  image: true,
                  label: sideOn ? l10n.guideSideOnCaption(_sport) : l10n.guideConfinedCaption(_sport),
                  child: ExcludeSemantics(
                    child: AnimatedSwitcher(
                      duration: AppMotion.medium,
                      child: SetupDiagram(
                        key: ValueKey<String>('${_sport.key}/${_placement.name}'),
                        sport: _sport,
                        placement: _placement,
                        labels: _labels(l10n),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: ExcludeSemantics(
                    child: Text(
                      sideOn ? l10n.guideSideOnCaption(_sport) : l10n.guideConfinedCaption(_sport),
                      key: SetupGuideScreen.diagramKey,
                      style: AppText.bodyMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: StatTile(
                  dense: true,
                  label: l10n.guideKeyDistance,
                  value: l10n.guideDistanceValue(_sport),
                  unit: l10n.meters,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatTile(
                  dense: true,
                  label: l10n.guideKeyHeight,
                  value: '1–1.5',
                  unit: l10n.meters,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatTile(
                  dense: true,
                  accent: AppColors.accent,
                  label: l10n.guideKeyFrameRate,
                  value: '60+',
                  unit: l10n.fps,
                ),
              ),
            ],
          ),
          SectionHeader(
            title: l10n.guideChecklist,
            padding: _sectionPadding,
            // SectionHeader places [trailing] directly in its Row, so Flexible
            // lets a long (Bangla, large-text) count wrap instead of overflowing.
            trailing: Flexible(
              child: Text(
                l10n.guideChecklistProgress(_checked.length, checklist.length),
                key: SetupGuideScreen.checklistProgressKey,
                textAlign: TextAlign.end,
                style: AppText.caption.copyWith(
                  fontWeight: FontWeight.w700,
                  color: _checked.length >= checklist.length ? AppColors.accent : AppColors.textMuted,
                ),
              ),
            ),
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                for (int i = 0; i < checklist.length; i++) ...<Widget>[
                  if (i > 0) const Divider(height: 1, indent: 68, endIndent: AppSpacing.md),
                  CheckboxListTile(
                    key: SetupGuideScreen.checkKey(i),
                    value: _checked.contains(i),
                    onChanged: (bool? on) => setState(() => on == true ? _checked.add(i) : _checked.remove(i)),
                    shape: const RoundedRectangleBorder(),
                    contentPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 4, 8, 4),
                    secondary: TintIcon(icon: checklist[i].$1, size: 36),
                    title: Text(checklist[i].$2, style: AppText.bodyStrong.copyWith(fontSize: 15)),
                    subtitle: Text(checklist[i].$3, style: AppText.bodyMuted.copyWith(fontSize: 13)),
                  ),
                ],
              ],
            ),
          ),
          SectionHeader(title: l10n.guideConfinedTitle(_sport), padding: _sectionPadding),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                BulletLine(text: l10n.guideNetsPosition(_sport), icon: Icons.videocam_outlined),
                BulletLine(text: l10n.guideNetsAngle, icon: Icons.architecture_rounded),
                BulletLine(text: l10n.guideNetsLighting, icon: Icons.light_outlined, color: AppColors.warning),
                BulletLine(text: l10n.guideNetsMesh, icon: Icons.grid_on_rounded),
                BulletLine(text: l10n.guideNetsExpect, icon: Icons.info_outline_rounded, color: AppColors.accentCyan),
              ],
            ),
          ),
          SectionHeader(title: l10n.guideFpsTitle, padding: _sectionPadding),
          InfoTable(
            columns: <String>[l10n.guideFpsMethod, l10n.guideFpsSeen, l10n.guideFpsExpected],
            highlight: 2,
            rows: <List<String>>[
              <String>[l10n.guideFpsLive(30), l10n.guideFrames(flight.framesAt(30)), AccuracyFigures.live30.percent(l10n)],
              <String>[l10n.guideFpsLive(60), l10n.guideFrames(flight.framesAt(60)), AccuracyFigures.live60.percent(l10n)],
              <String>[
                l10n.guideFpsSlowMotion(240),
                l10n.guideFrames(flight.framesAt(240)),
                AccuracyFigures.slowMotion240.percent(l10n),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.guideFpsNote(
              formatDistance(flight.meters, l10n, decimals: flight.meters == flight.meters.roundToDouble() ? 0 : 2),
              formatSpeed(flight.kmh, unit, l10n),
            ),
            style: AppText.caption,
          ),
          SectionHeader(title: l10n.guideSlowMotionTitle, padding: _sectionPadding),
          AppCard(
            child: NumberedSteps(
              steps: <GuideStep>[
                GuideStep(l10n.guideSlowStep1, l10n.guideSlowStep1Body),
                GuideStep(l10n.guideSlowStep2, l10n.guideSlowStep2Body),
                GuideStep(l10n.guideSlowStep3, l10n.guideSlowStep3Body),
                GuideStep(l10n.guideSlowStep4, l10n.guideSlowStep4Body),
                GuideStep(l10n.guideSlowStep5, l10n.guideSlowStep5Body),
                GuideStep(l10n.guideSlowStep6, l10n.guideSlowStep6Body),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            key: SetupGuideScreen.accuracyLinkKey,
            onTap: () => AppRoutes.openAccuracyInfo(context),
            semanticLabel: '${l10n.guideAccuracyLink}. ${l10n.guideAccuracyLinkBody}',
            child: ExcludeSemantics(
              child: Row(
                children: <Widget>[
                  const TintIcon(icon: Icons.verified_outlined, color: AppColors.accentCyan),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(l10n.guideAccuracyLink, style: AppText.bodyStrong.copyWith(fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(l10n.guideAccuracyLinkBody, style: AppText.bodyMuted),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const EdgeInsets _sectionPadding = EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.lg, 0, 10);
