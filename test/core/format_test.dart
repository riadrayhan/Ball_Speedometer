import 'package:ball_speedometer/core/format.dart';
import 'package:ball_speedometer/core/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 7, 15, 0);

  test('relative day labels', () {
    expect(formatRelativeDay(DateTime(2026, 11, 7, 1, 5), L10n.en, now: now), 'Today');
    expect(formatRelativeDay(DateTime(2026, 11, 6, 23, 59), L10n.en, now: now), 'Yesterday');
    expect(formatRelativeDay(DateTime(2026, 11, 6, 23, 59), L10n.bn, now: now), 'গতকাল');
    expect(formatRelativeDay(DateTime(2026, 11, 3, 10), L10n.en, now: now), 'Tue, 3 Nov');
    expect(formatRelativeDay(DateTime(2026, 10, 1, 10), L10n.en, now: now), '1 Oct');
    expect(formatRelativeDay(DateTime(2025, 10, 1, 10), L10n.en, now: now), '1 Oct 2025');
    expect(formatRelativeDay(DateTime(2025, 10, 1, 10), L10n.bn, now: now), '১ অক্টোবর ২০২৫');
  });

  test('daysAgo and dayOf', () {
    expect(daysAgo(DateTime(2026, 11, 7, 23, 59), now: now), 0);
    expect(daysAgo(DateTime(2026, 11, 1), now: now), 6);
    expect(dayOf(DateTime(2026, 11, 7, 18, 30)), DateTime(2026, 11, 7));
  });

  test('time formatting', () {
    final DateTime t = DateTime(2026, 11, 7, 19, 5);
    expect(formatTime(t, L10n.en), '7:05 PM');
    expect(formatTime(t, L10n.en, use24h: true), '19:05');
    expect(formatTime(DateTime(2026, 11, 7, 0, 30), L10n.en), '12:30 AM');
    expect(formatTime(t, L10n.bn), '৭:০৫ অপরাহ্ণ');
    expect(formatDateTime(t, L10n.en, now: now), 'Today, 7:05 PM');
  });

  test('durations, distances, percent, fps', () {
    expect(formatDurationMs(523.4, L10n.en), '523 ms');
    expect(formatDurationMs(1240, L10n.en), '1.24 s');
    expect(formatDurationMs(999.7, L10n.en), '1.00 s');
    expect(formatClock(const Duration(seconds: 4, milliseconds: 250)), '0:04.250');
    expect(formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03.000');
    expect(formatClock(const Duration(seconds: 65), millis: false), '1:05');
    expect(formatDistance(20.12, L10n.en), '20.12 m');
    expect(formatDistance(20.12, L10n.bn), '২০.১২ মি');
    expect(formatPercent(0.874, L10n.en), '87%');
    expect(formatFps(60, L10n.en), '60 fps');
    expect(formatFps(59.94, L10n.en), '59.9 fps');
    expect(formatFps(0, L10n.en), '--');
  });
}
