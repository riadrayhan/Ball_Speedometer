import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// UI languages. [code] is the persisted value and the Material locale code.
enum AppLanguage {
  en('en'),
  bn('bn');

  const AppLanguage(this.code);

  final String code;

  Locale get locale => Locale(code);

  /// Name of the language in that language (for the language picker).
  String get nativeName => switch (this) {
        AppLanguage.en => 'English',
        AppLanguage.bn => 'বাংলা',
      };

  static AppLanguage fromCode(String? code) {
    for (final AppLanguage l in values) {
      if (l.code == code) return l;
    }
    return AppLanguage.en;
  }
}

/// Lightweight two-language localization: `l10n.t('English', 'বাংলা')`.
///
/// Get it with `L10n.of(context)`; it is provided by [L10nScope] (placed in
/// `app.dart`), which rebuilds dependents when the language setting changes.
/// Each feature adds its own strings as `extension XStrings on L10n { ... }`
/// in its own files; shared words live in [CommonStrings].
@immutable
class L10n {
  const L10n(this.language);

  static const L10n en = L10n(AppLanguage.en);
  static const L10n bn = L10n(AppLanguage.bn);

  final AppLanguage language;

  bool get isBn => language == AppLanguage.bn;

  Locale get locale => language.locale;

  /// Picks the string for the current language.
  String t(String en, String bn) => isBn ? bn : en;

  /// Replaces ASCII digits with Bangla digits in Bangla mode (running text only;
  /// the hero speed readout and gauge ticks keep Latin digits).
  String digits(String s) => isBn ? toBanglaDigits(s) : s;

  /// Formats [v] with grouping and exactly [decimals] fraction digits, in the
  /// current language's digits: `number(1234.5, decimals: 1)` -> `1,234.5` / `১,২৩৪.৫`.
  String number(num v, {int decimals = 0}) => digits(formatLatinNumber(v, decimals: decimals));

  /// The [L10n] of the nearest [L10nScope]; English when there is none (tests).
  static L10n of(BuildContext context) => L10nScope.of(context);

  static const String _banglaDigits = '০১২৩৪৫৬৭৮৯';

  /// Converts ASCII digits 0-9 to Bangla digits, leaving everything else untouched.
  static String toBanglaDigits(String s) {
    final StringBuffer out = StringBuffer();
    for (final int unit in s.codeUnits) {
      if (unit >= 0x30 && unit <= 0x39) {
        out.write(_banglaDigits[unit - 0x30]);
      } else {
        out.writeCharCode(unit);
      }
    }
    return out.toString();
  }

  static final Map<int, NumberFormat> _formats = <int, NumberFormat>{};

  /// Latin-digit number with grouping (`1,234.5`). Non-finite values render as '--'.
  static String formatLatinNumber(num v, {int decimals = 0}) {
    if (v is double && !v.isFinite) return '--';
    final int d = decimals.clamp(0, 6);
    final NumberFormat format =
        _formats[d] ??= NumberFormat.decimalPatternDigits(locale: 'en_US', decimalDigits: d);
    final String text = format.format(v);
    // Avoid "-0" after rounding tiny negatives.
    if (text.startsWith('-') && RegExp(r'^-[0.,]+$').hasMatch(text)) return text.substring(1);
    return text;
  }

  @override
  bool operator ==(Object other) => other is L10n && other.language == language;

  @override
  int get hashCode => language.hashCode;

  @override
  String toString() => 'L10n(${language.code})';
}

/// Provides the current [L10n] to the widget tree.
class L10nScope extends InheritedWidget {
  const L10nScope({super.key, required this.l10n, required super.child});

  final L10n l10n;

  static L10n of(BuildContext context) {
    final L10nScope? scope = context.dependOnInheritedWidgetOfExactType<L10nScope>();
    return scope?.l10n ?? L10n.en;
  }

  @override
  bool updateShouldNotify(L10nScope oldWidget) => oldWidget.l10n != l10n;
}

/// Words shared across features. Feature-specific strings belong in the
/// feature's own `extension XStrings on L10n`.
extension CommonStrings on L10n {
  String get appName => t('Ball Speedometer', 'বল স্পিডোমিটার');

  String get ok => t('OK', 'ঠিক আছে');
  String get cancel => t('Cancel', 'বাতিল');
  String get save => t('Save', 'সংরক্ষণ');
  String get delete => t('Delete', 'মুছুন');
  String get undo => t('Undo', 'ফিরিয়ে আনুন');
  String get retry => t('Retry', 'আবার চেষ্টা করুন');
  String get close => t('Close', 'বন্ধ করুন');
  String get next => t('Next', 'পরবর্তী');
  String get back => t('Back', 'পেছনে');
  String get done => t('Done', 'সম্পন্ন');
  String get skip => t('Skip', 'এড়িয়ে যান');
  String get continueLabel => t('Continue', 'চালিয়ে যান');
  String get getStarted => t('Get started', 'শুরু করুন');
  String get start => t('Start', 'শুরু');
  String get stop => t('Stop', 'থামুন');
  String get pause => t('Pause', 'বিরতি');
  String get resume => t('Resume', 'আবার শুরু');
  String get reset => t('Reset', 'রিসেট');
  String get edit => t('Edit', 'সম্পাদনা');
  String get rename => t('Rename', 'নাম পরিবর্তন');
  String get add => t('Add', 'যোগ করুন');
  String get remove => t('Remove', 'সরান');
  String get clear => t('Clear', 'মুছে ফেলুন');
  String get clearAll => t('Clear all', 'সব মুছুন');
  String get share => t('Share', 'শেয়ার');
  String get export => t('Export', 'এক্সপোর্ট');
  String get apply => t('Apply', 'প্রয়োগ করুন');
  String get confirm => t('Confirm', 'নিশ্চিত করুন');
  String get yes => t('Yes', 'হ্যাঁ');
  String get no => t('No', 'না');
  String get on => t('On', 'চালু');
  String get off => t('Off', 'বন্ধ');
  String get auto => t('Auto', 'স্বয়ংক্রিয়');
  String get loading => t('Loading…', 'লোড হচ্ছে…');
  String get error => t('Error', 'ত্রুটি');
  String get somethingWentWrong => t('Something went wrong.', 'কিছু একটা সমস্যা হয়েছে।');
  String get learnMore => t('Learn more', 'আরও জানুন');
  String get seeAll => t('See all', 'সব দেখুন');
  String get optional => t('Optional', 'ঐচ্ছিক');
  String get notAvailable => '—';

  // Navigation / places.
  String get home => t('Home', 'হোম');
  String get measure => t('Measure', 'মাপুন');
  String get history => t('History', 'ইতিহাস');
  String get settings => t('Settings', 'সেটিংস');
  String get players => t('Players', 'খেলোয়াড়');
  String get player => t('Player', 'খেলোয়াড়');
  String get allPlayers => t('All players', 'সব খেলোয়াড়');
  String get noPlayer => t('No player', 'কোনো খেলোয়াড় নয়');
  String get allSports => t('All sports', 'সব খেলা');
  String get setupGuide => t('Setup guide', 'সেটআপ গাইড');
  String get accuracy => t('Accuracy', 'নির্ভুলতা');
  String get privacy => t('Privacy', 'গোপনীয়তা');
  String get live => t('Live', 'লাইভ');
  String get liveCamera => t('Live camera', 'লাইভ ক্যামেরা');
  String get video => t('Video', 'ভিডিও');
  String get slowMotionVideo => t('Slow-motion video', 'স্লো-মোশন ভিডিও');
  String get manual => t('Manual', 'ম্যানুয়াল');
  String get demoMode => t('Demo mode', 'ডেমো মোড');
  String get camera => t('Camera', 'ক্যামেরা');
  String get calibrate => t('Calibrate', 'ক্যালিব্রেট');
  String get calibration => t('Calibration', 'ক্যালিব্রেশন');

  // Measurement vocabulary.
  String get speed => t('Speed', 'গতি');
  String get releaseSpeed => t('Release speed', 'রিলিজ গতি');
  String get averageSpeed => t('Average speed', 'গড় গতি');
  String get endSpeed => t('End speed', 'শেষ গতি');
  String get afterBounce => t('After bounce', 'বাউন্সের পরে');
  String get best => t('Best', 'সেরা');
  String get average => t('Average', 'গড়');
  String get count => t('Count', 'সংখ্যা');
  String get total => t('Total', 'মোট');
  String get today => t('Today', 'আজ');
  String get yesterday => t('Yesterday', 'গতকাল');
  String get confidence => t('Confidence', 'নির্ভরযোগ্যতা');
  String get errorMargin => t('Error margin', 'ত্রুটির সীমা');
  String get distance => t('Distance', 'দূরত্ব');
  String get flightTime => t('Flight time', 'উড়ানের সময়');
  String get frameRate => t('Frame rate', 'ফ্রেম রেট');
  String get trackPoints => t('Track points', 'ট্র্যাক পয়েন্ট');
  String get releaseHeight => t('Release height', 'রিলিজের উচ্চতা');
  String get note => t('Note', 'নোট');
  String get personalBest => t('Personal best', 'ব্যক্তিগত সেরা');
  String get newPersonalBest => t('New personal best!', 'নতুন ব্যক্তিগত সেরা!');
  String get high => t('High', 'উচ্চ');
  String get medium => t('Medium', 'মাঝারি');
  String get low => t('Low', 'নিম্ন');

  // Units.
  String get meters => t('m', 'মি');
  String get metersLong => t('metres', 'মিটার');
  String get seconds => t('s', 'সে');
  String get milliseconds => t('ms', 'মি.সে');
  String get fps => t('fps', 'fps');
  String get kmhLabel => t('km/h', 'কিমি/ঘণ্টা');
  String get mphLabel => t('mph', 'মাইল/ঘণ্টা');
  String get mpsLabel => t('m/s', 'মি/সে');
  String get kmhName => t('Kilometres per hour', 'কিলোমিটার প্রতি ঘণ্টা');
  String get mphName => t('Miles per hour', 'মাইল প্রতি ঘণ্টা');
  String get mpsName => t('Metres per second', 'মিটার প্রতি সেকেন্ড');
}
