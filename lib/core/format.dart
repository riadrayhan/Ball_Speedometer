import 'l10n.dart';

// Date names are built in (not intl DateFormat) so formatting works in both
// languages without asynchronous locale-data initialization.
const List<String> _monthsShortEn = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];
const List<String> _monthsBn = <String>[
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', //
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];
const List<String> _weekdaysShortEn = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _weekdaysBn = <String>[
  'সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার', 'রবিবার', //
];

/// Midnight (local) of [t]'s calendar day; use as a grouping key.
DateTime dayOf(DateTime t) {
  final DateTime local = t.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// Whole calendar days from [t]'s day to [now]'s day (0 = same day, 1 = yesterday).
int daysAgo(DateTime t, {DateTime? now}) {
  final DateTime a = dayOf(t);
  final DateTime b = dayOf(now ?? DateTime.now());
  // Use UTC dates so DST changes do not produce fractional days.
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Short date: `3 Nov` (this year) or `3 Nov 2025`; Bangla `৩ নভেম্বর`.
String formatDate(DateTime t, L10n l10n, {DateTime? now, bool forceYear = false}) {
  final DateTime d = t.toLocal();
  final bool showYear = forceYear || d.year != (now ?? DateTime.now()).toLocal().year;
  final String month = l10n.isBn ? _monthsBn[d.month - 1] : _monthsShortEn[d.month - 1];
  final String text = showYear ? '${d.day} $month ${d.year}' : '${d.day} $month';
  return l10n.digits(text);
}

/// Weekday name: `Tue` / `মঙ্গলবার`.
String formatWeekday(DateTime t, L10n l10n) {
  final int i = t.toLocal().weekday - 1;
  return l10n.isBn ? _weekdaysBn[i] : _weekdaysShortEn[i];
}

/// Relative day label for list headers: Today / Yesterday / `Tue, 3 Nov` (within
/// a week) / `3 Nov` / `3 Nov 2025`.
String formatRelativeDay(DateTime t, L10n l10n, {DateTime? now}) {
  final DateTime reference = now ?? DateTime.now();
  final int days = daysAgo(t, now: reference);
  if (days == 0) return l10n.today;
  if (days == 1) return l10n.yesterday;
  if (days > 1 && days < 7) return '${formatWeekday(t, l10n)}, ${formatDate(t, l10n, now: reference)}';
  return formatDate(t, l10n, now: reference);
}

/// Clock time: `7:05 PM` (12 h) or `19:05` (24 h); Bangla digits and
/// `পূর্বাহ্ণ` / `অপরাহ্ণ` in Bangla. Pass `MediaQuery.alwaysUse24HourFormatOf(context)`.
String formatTime(DateTime t, L10n l10n, {bool use24h = false}) {
  final DateTime d = t.toLocal();
  final String mm = d.minute.toString().padLeft(2, '0');
  if (use24h) return l10n.digits('${d.hour.toString().padLeft(2, '0')}:$mm');
  final int h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final bool pm = d.hour >= 12;
  final String suffix = l10n.isBn ? (pm ? 'অপরাহ্ণ' : 'পূর্বাহ্ণ') : (pm ? 'PM' : 'AM');
  return l10n.digits('$h12:$mm $suffix');
}

/// `Today, 7:05 PM` / `3 Nov, 7:05 PM`.
String formatDateTime(DateTime t, L10n l10n, {DateTime? now, bool use24h = false}) {
  return '${formatRelativeDay(t, l10n, now: now)}, ${formatTime(t, l10n, use24h: use24h)}';
}

/// Short duration from milliseconds: `523 ms` below one second, else `1.24 s`.
String formatDurationMs(double ms, L10n l10n) {
  if (!ms.isFinite) return '--';
  if (ms.abs() < 999.5) return '${l10n.number(ms, decimals: 0)} ${l10n.milliseconds}';
  return '${l10n.number(ms / 1000, decimals: 2)} ${l10n.seconds}';
}

/// Video position clock: `0:04.250` (m:ss.mmm) or `1:02:03.000` past an hour. Latin digits
/// unless [l10n] is given.
String formatClock(Duration d, {L10n? l10n, bool millis = true}) {
  final bool negative = d.isNegative;
  final Duration a = d.abs();
  final int hours = a.inHours;
  final int minutes = a.inMinutes.remainder(60);
  final String ss = a.inSeconds.remainder(60).toString().padLeft(2, '0');
  final String ms = a.inMilliseconds.remainder(1000).toString().padLeft(3, '0');
  final String head = hours > 0 ? '$hours:${minutes.toString().padLeft(2, '0')}' : '$minutes';
  final String text = '${negative ? '-' : ''}$head:$ss${millis ? '.$ms' : ''}';
  return l10n == null ? text : l10n.digits(text);
}

/// Distance: `20.12 m` / `২০.১২ মি`.
String formatDistance(double meters, L10n l10n, {int decimals = 2}) {
  if (!meters.isFinite) return '--';
  return '${l10n.number(meters, decimals: decimals)} ${l10n.meters}';
}

/// Fraction 0..1 as a percentage: `87%` / `৮৭%`.
String formatPercent(double fraction, L10n l10n, {int decimals = 0}) {
  if (!fraction.isFinite) return '--';
  return '${l10n.number(fraction * 100, decimals: decimals)}%';
}

/// Frame rate: `60 fps` / `৬০ fps`. Shows one decimal only for non-integer rates.
String formatFps(double fps, L10n l10n) {
  if (!fps.isFinite || fps <= 0) return '--';
  final double rounded = (fps * 10).roundToDouble() / 10;
  final int decimals = rounded == rounded.roundToDouble() ? 0 : 1;
  return '${l10n.number(rounded, decimals: decimals)} ${l10n.fps}';
}
