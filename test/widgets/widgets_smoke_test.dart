import 'package:ball_speedometer/core/l10n.dart';
import 'package:ball_speedometer/core/theme.dart';
import 'package:ball_speedometer/core/units.dart';
import 'package:ball_speedometer/models/calibration.dart';
import 'package:ball_speedometer/models/sport.dart';
import 'package:ball_speedometer/widgets/app_card.dart';
import 'package:ball_speedometer/widgets/camera_preview_view.dart';
import 'package:ball_speedometer/widgets/confidence_badge.dart';
import 'package:ball_speedometer/widgets/empty_state.dart';
import 'package:ball_speedometer/widgets/glass_panel.dart';
import 'package:ball_speedometer/widgets/primary_button.dart';
import 'package:ball_speedometer/widgets/section_header.dart';
import 'package:ball_speedometer/widgets/speed_text.dart';
import 'package:ball_speedometer/widgets/sport_art.dart';
import 'package:ball_speedometer/widgets/stat_tile.dart';
import 'package:ball_speedometer/widgets/track_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child, {L10n l10n = L10n.en}) => L10nScope(
      l10n: l10n,
      child: MaterialApp(theme: buildAppTheme(), home: Scaffold(body: child)),
    );

void main() {
  testWidgets('building blocks render', (WidgetTester tester) async {
    int taps = 0;
    await tester.pumpWidget(host(SingleChildScrollView(
      child: Column(children: <Widget>[
        const GlassPanel(child: Text('glass')),
        AppCard(onTap: () => taps++, glowColor: AppColors.cricket, child: const Text('card')),
        PrimaryButton(label: 'Measure', icon: Icons.play_arrow, onPressed: () => taps++),
        const PrimaryButton(label: 'Busy', onPressed: null, loading: true),
        const StatTile(label: 'Best', value: '141', unit: 'km/h', icon: Icons.emoji_events, footnote: 'today'),
        const SpeedText(132.4, unit: SpeedUnit.kmh),
        const SpeedText(null),
        const ConfidenceBadge(confidence: 0.86, errorMarginKmh: 3.2),
        const ConfidenceBadge(confidence: 0.3, compact: true),
        SectionHeader(title: 'Recent', actionLabel: 'See all', onAction: () => taps++),
        Row(children: <Widget>[for (final Sport s in Sport.values) SportBadge(sport: s)]),
        const Row(children: <Widget>[CricketBallArt(size: 40), FootballArt(size: 40), GenericBallArt(size: 40)]),
        const SizedBox(height: 300, child: EmptyState(title: 'No results yet', message: 'Measure your first ball')),
      ]),
    )));
    await tester.pump();
    expect(find.text('glass'), findsOneWidget);
    expect(find.text('RECENT'), findsOneWidget);
    expect(find.text('High · ±3 km/h'), findsOneWidget);
    expect(find.text('Low'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Busy'), findsNothing);

    await tester.tap(find.text('card'));
    await tester.tap(find.text('Measure'));
    await tester.tap(find.text('See all'));
    expect(taps, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SpeedText shows number and unit', (WidgetTester tester) async {
    await tester.pumpWidget(host(const Center(child: SpeedText(132.4))));
    expect(find.textContaining('132'), findsOneWidget);
    expect(find.textContaining('km/h'), findsOneWidget);
  });

  testWidgets('Bangla section headers are not upper-cased', (WidgetTester tester) async {
    await tester.pumpWidget(host(const SectionHeader(title: 'সাম্প্রতিক'), l10n: L10n.bn));
    expect(find.text('সাম্প্রতিক'), findsOneWidget);
  });

  testWidgets('TrackOverlay paints tracks, ROI and marks', (WidgetTester tester) async {
    await tester.pumpWidget(host(const SizedBox(
      width: 640,
      height: 360,
      child: Stack(children: <Widget>[
        TrackOverlay(
          points: <Offset>[Offset(0.14, 0.5), Offset(0.4, 0.6), Offset(0.7, 0.69), Offset(0.8, 0.66)],
          bounceIndex: 2,
          roi: <Offset>[Offset(0.1, 0.72), Offset(0.9, 0.72), Offset(0.9, 0.3), Offset(0.1, 0.3)],
          marks: <CalibrationPoint>[
            CalibrationPoint(Offset(0.14, 0.7), 0),
            CalibrationPoint(Offset(0.86, 0.7), 20.12),
          ],
        ),
        TrackOverlay(points: <Offset>[Offset(0.5, 0.5)], confirmed: false),
        TrackOverlay(),
      ]),
    )));
    expect(find.byType(TrackOverlay), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('CameraPreviewView demo animates and reports id -1', (WidgetTester tester) async {
    final List<int> ids = <int>[];
    await tester.pumpWidget(host(SizedBox(
      width: 640,
      height: 360,
      child: CameraPreviewView(demo: true, onCreated: ids.add),
    )));
    await tester.pump(const Duration(milliseconds: 16));
    expect(ids, <int>[CameraPreviewView.demoViewId]);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(DemoPitchView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
