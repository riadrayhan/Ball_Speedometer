import '../../core/l10n.dart';
import '../../models/measurement.dart';
import '../../models/sport.dart';

/// Strings of the history list and the measurement detail page.
extension HistoryStrings on L10n {
  // ------------------------------------------------------------------ filters

  String get historyFilterAll => t('All', 'সব');

  /// Short chip label for a sport filter.
  String historySportFilterLabel(Sport sport) => switch (sport) {
    Sport.cricketBowling => t('Cricket bowling', 'ক্রিকেট বোলিং'),
    Sport.cricketThrow => t('Throw', 'থ্রো'),
    Sport.footballKick => t('Football', 'ফুটবল'),
    Sport.custom => t('Custom', 'কাস্টম'),
  };

  String get historySportFilterSemantics => t('Filter by sport', 'খেলা অনুযায়ী ফিল্টার');

  String get historyPlayerFilterTitle => t('Show results for', 'কার ফলাফল দেখাবেন');

  String historyPlayerFilterSemantics(String current) => t('Player filter: $current', 'খেলোয়াড় ফিল্টার: $current');

  /// `1 result`, `12 results`, `১২টি ফলাফল`.
  String historyResultCount(int n) {
    if (isBn) return '${number(n)}টি ফলাফল';
    return n == 1 ? '1 result' : '${number(n)} results';
  }

  // ------------------------------------------------------------- empty states

  String get historyEmptyTitle => t('No measurements yet', 'এখনও কোনো মাপ নেই');

  String get historyEmptyMessage => t(
    'Measure a delivery, throw or kick and it will appear here with its speed, error margin and ball track.',
    'একটি ডেলিভারি, থ্রো বা কিক মাপুন। এখানে তার গতি, ত্রুটির সীমা আর বলের ট্র্যাক দেখতে পাবেন।',
  );

  String get historyEmptyAction => t('Start measuring', 'মাপা শুরু করুন');

  String get historyNoMatchesTitle => t('Nothing matches this filter', 'এই ফিল্টারে কিছু পাওয়া যায়নি');

  String get historyNoMatchesMessage => t(
    'Pick another sport or player, or clear the filters to see every result.',
    'অন্য খেলা বা খেলোয়াড় বেছে নিন, অথবা ফিল্টার সরিয়ে সব ফলাফল দেখুন।',
  );

  String get historyClearFilters => t('Clear filters', 'ফিল্টার সরান');

  // -------------------------------------------------------------------- trend

  String historyTrendTitle(int n) => t('Last $n results', 'শেষ ${digits('$n')}টি ফলাফল');

  String get historyTrendSubtitle => t('Oldest on the left, newest on the right', 'বাঁয়ে পুরনো, ডানে নতুন');

  String get historyTrendLatest => t('Latest', 'সর্বশেষ');

  String get historyTrendAverageTag => t('avg', 'গড়');

  String historyTrendSemantics(int n, String latest, String best, String average) => t(
    'Speed trend of the last $n results. Latest $latest, best $best, average $average.',
    'শেষ ${digits('$n')}টি ফলাফলের গতির ধারা। সর্বশেষ $latest, সেরা $best, গড় $average।',
  );

  String get historyTrendHint =>
      t('Tap or drag across the chart to inspect a result', 'কোনো ফলাফল দেখতে চার্টে ট্যাপ করুন বা আঙুল টানুন');

  String get historyOpen => t('Open', 'খুলুন');

  // --------------------------------------------------------------------- list

  /// Day header summary: `3 results · best 138 km/h`.
  String historyDaySummary(int count, String best) => '${historyResultCount(count)} · ${t('best $best', 'সেরা $best')}';

  String historyConfidenceShort(String level) => t('$level confidence', 'নির্ভরযোগ্যতা $level');

  /// Compact personal-best tag on a list tile.
  String get historyPersonalBestTag => t('PB', 'সেরা');

  String get historyDeleted => t('Result deleted', 'ফলাফল মুছে ফেলা হয়েছে');

  String get historyOpenDetails => t('Open details', 'বিস্তারিত দেখুন');

  String get historyDeleteResult => t('Delete result', 'ফলাফল মুছুন');

  String get historyExportCsv => t('Export as CSV', 'CSV হিসেবে এক্সপোর্ট');

  String get historyExportFailed =>
      t('Could not export the history. Please try again.', 'ইতিহাস এক্সপোর্ট করা যায়নি। আবার চেষ্টা করুন।');

  String get historyExportSubject => t('Ball Speedometer history', 'বল স্পিডোমিটারের ইতিহাস');

  // ------------------------------------------------------------------- detail

  String get historyNotFoundTitle => t('Result not found', 'ফলাফলটি পাওয়া যায়নি');

  String get historyNotFoundMessage => t('It may have been deleted.', 'সম্ভবত এটি মুছে ফেলা হয়েছে।');

  String get historyNotFoundReturning => t('Taking you back to your history…', 'আপনাকে ইতিহাসে ফিরিয়ে নেওয়া হচ্ছে…');

  String get historyBackToHistory => t('Back to history', 'ইতিহাসে ফিরুন');

  String get historyNoLongerAvailable => t('That result is no longer available.', 'ফলাফলটি আর পাওয়া যাচ্ছে না।');

  String get historyMoreActions => t('More actions', 'আরও অপশন');

  String get historyPaceCategory => t('Pace category', 'গতির ধরন');

  String get historyHowAccurate => t('How accurate is this?', 'এটি কতটা নির্ভুল?');

  /// Plain-language meaning of a confidence level.
  String historyConfidenceExplanation(ConfidenceLevel level) => switch (level) {
    ConfidenceLevel.high => t(
      'Clean track over a long part of the flight. The true speed is very likely inside the ± margin.',
      'বলের উড়ানের বড় অংশ পরিষ্কারভাবে ট্র্যাক হয়েছে। আসল গতি খুব সম্ভবত ± সীমার মধ্যেই।',
    ),
    ConfidenceLevel.medium => t(
      'A usable result, but the track was shorter or noisier than ideal. Read it as a good estimate within the ± margin.',
      'ফলাফলটি কাজে লাগবে, তবে ট্র্যাক কিছুটা ছোট বা অস্পষ্ট ছিল। এটিকে ± সীমার মধ্যে একটি ভালো আনুমানিক মাপ হিসেবে দেখুন।',
    ),
    ConfidenceLevel.low => t(
      'Only a few or noisy ball positions were seen. Use it as a rough guide; a better setup gives a tighter margin.',
      'বলের অল্প কয়েকটি বা অস্পষ্ট অবস্থান পাওয়া গেছে। এটিকে মোটামুটি ধারণা হিসেবে নিন; ভালো সেটআপে ত্রুটির সীমা আরও কমে।',
    ),
  };

  String get historyEstimateNote => t(
    'Camera speeds are estimates, never exact. The ± margin is the range the true speed most likely falls in.',
    'ক্যামেরায় মাপা গতি আনুমানিক, একদম নিখুঁত নয়। ± সীমা হলো সেই পরিসর, যার মধ্যে আসল গতি থাকার সম্ভাবনা সবচেয়ে বেশি।',
  );

  String get historyManualTitle => t('Entered manually', 'হাতে লেখা ফলাফল');

  String get historyManualExplanation => t(
    'This speed was typed in, so there is no camera error margin. It is only as accurate as the timing and distance it came from.',
    'এই গতি হাতে লেখা, তাই ক্যামেরার কোনো ত্রুটির সীমা নেই। এর নির্ভুলতা নির্ভর করে যে সময় ও দূরত্ব থেকে এটি হিসাব করা হয়েছে তার উপর।',
  );

  String get historyDetailsTitle => t('Details', 'বিস্তারিত');

  String get historyShownAbove => t('Shown above', 'উপরে দেখানো');

  String get historyNotMeasured => t('Not measured', 'মাপা হয়নি');

  String get historyNoBounce => t('No bounce detected', 'বাউন্স পাওয়া যায়নি');

  String get historyBeforeBounce => t('Just before the bounce', 'বাউন্সের ঠিক আগে');

  String get historyAtLastPoint => t('At the last tracked point', 'শেষ ট্র্যাক করা বিন্দুতে');

  String get historyAboveGround => t('Above the ground', 'মাটি থেকে');

  // ---------------------------------------------------------------- trajectory

  String get historyTrackTitle => t('Ball track', 'বলের ট্র্যাক');

  String get historyTrackStart => t('Start', 'শুরু');

  String get historyTrackEnd => t('End', 'শেষ');

  String get historyTrackBounce => t('Bounce', 'বাউন্স');

  String historyTrackCaption(int points) =>
      t('Camera view · $points tracked points', 'ক্যামেরার দৃশ্য · ${digits('$points')}টি ট্র্যাক পয়েন্ট');

  String get historyTrackEmpty =>
      t('No ball track was recorded for this result.', 'এই ফলাফলের জন্য বলের কোনো ট্র্যাক রেকর্ড হয়নি।');

  String historyTrackSemantics(int points, {required bool bounce}) => t(
    'Ball track drawn from $points points${bounce ? ', with a bounce' : ''}.',
    'বলের ট্র্যাক, ${digits('$points')}টি পয়েন্ট থেকে আঁকা${bounce ? ', বাউন্সসহ' : ''}।',
  );

  // ----------------------------------------------------------------- warnings

  String get historyWarningsTitle => t('Worth checking', 'যা খেয়াল করবেন');

  /// What the user can do about a warning, in plain language.
  String historyWarningTip(String code) => switch (code) {
    MeasurementWarnings.lowFps => t(
      'Choose 60 fps or higher in Settings, or record a slow-motion video for sharper timing.',
      'সেটিংসে ৬০ fps বা তার বেশি বেছে নিন, অথবা আরও নিখুঁত সময়ের জন্য স্লো-মোশন ভিডিও রেকর্ড করুন।',
    ),
    MeasurementWarnings.fewPoints => t(
      'Keep the whole flight in frame and avoid moving people or trees behind the ball path.',
      'বলের পুরো উড়ান ফ্রেমে রাখুন, আর বলের পথের পেছনে চলাফেরা করা মানুষ বা গাছপালা এড়িয়ে চলুন।',
    ),
    MeasurementWarnings.shortSpan => t(
      'Frame the camera so it sees most of the path between your two marks.',
      'ক্যামেরা এমনভাবে রাখুন যাতে দুই চিহ্নের মাঝের পথের বেশিরভাগটা দেখা যায়।',
    ),
    MeasurementWarnings.steepAxis => t(
      'Place the phone level with the middle of the path, at a right angle to it.',
      'ফোনটি পথের মাঝ বরাবর, পথের সাথে সমকোণে এবং সোজা করে রাখুন।',
    ),
    MeasurementWarnings.fitDisagreement => t(
      'Something disturbed the track, such as a deflection, a shadow or camera shake. Measure again to confirm.',
      'কিছু একটা ট্র্যাকে বাধা দিয়েছে, যেমন বল দিক বদলানো, ছায়া বা ক্যামেরা কেঁপে যাওয়া। নিশ্চিত হতে আবার মাপুন।',
    ),
    _ => t('The setup guide has tips for a cleaner measurement.', 'আরও পরিষ্কার মাপের জন্য সেটআপ গাইডে পরামর্শ আছে।'),
  };

  // -------------------------------------------------------------- player/note

  String get historyPlayerNoteTitle => t('Player & note', 'খেলোয়াড় ও নোট');

  String get historyAddNote => t('Add a note', 'নোট যোগ করুন');

  String get historyEditNote => t('Edit note', 'নোট সম্পাদনা');

  String get historyNoteHint =>
      t('e.g. new run-up, wet ball, second spell', 'যেমন: নতুন রান-আপ, ভেজা বল, দ্বিতীয় স্পেল');

  String get historyChangePlayer => t('Change player', 'খেলোয়াড় বদলান');

  String get historyChoosePlayer => t('Choose the player', 'খেলোয়াড় বেছে নিন');

  String get historyNewPlayer => t('New player', 'নতুন খেলোয়াড়');

  String get historyNewPlayerHint => t('Type a name', 'নাম লিখুন');

  String get historyPlayerSaved => t('Player updated', 'খেলোয়াড় হালনাগাদ হয়েছে');

  String get historyNoteSaved => t('Note saved', 'নোট সংরক্ষণ করা হয়েছে');

  String get historyNoteRemoved => t('Note removed', 'নোট সরানো হয়েছে');

  // ------------------------------------------------------------------- delete

  String get historyDeleteTitle => t('Delete this result?', 'ফলাফলটি মুছে ফেলবেন?');

  String get historyDeleteMessage => t(
    'It will be removed from your history and stats. You can undo it right after.',
    'এটি আপনার ইতিহাস ও পরিসংখ্যান থেকে সরে যাবে। ঠিক পরেই চাইলে ফিরিয়ে আনতে পারবেন।',
  );

  // -------------------------------------------------------------------- share

  String get historyShareResult => t('Share result', 'ফলাফল শেয়ার করুন');

  String get historyShareFailed =>
      t('Could not share this result. Please try again.', 'ফলাফলটি শেয়ার করা যায়নি। আবার চেষ্টা করুন।');

  String get historyShareSubject => t('Ball Speedometer result', 'বল স্পিডোমিটারের ফলাফল');

  /// Footer of the share card: `Camera estimate ±3 km/h`.
  String historyShareCardEstimate(String margin) => t('Camera estimate $margin', 'ক্যামেরায় আনুমানিক $margin');

  String get historyShareCardMeasuredWith => t('Measured with Ball Speedometer', 'বল স্পিডোমিটারে মাপা');

  /// One line that travels with the shared image. Never claims an exact speed.
  String historyShareText({
    required String? player,
    required String speed,
    required String? margin,
    required String sport,
    required String pace,
  }) {
    final String who = player == null ? '' : '$player: ';
    if (margin == null) {
      return t(
        '$who$speed - $sport, $pace. Entered manually in Ball Speedometer.',
        '$who$speed - $sport, $pace। বল স্পিডোমিটারে হাতে লেখা ফলাফল।',
      );
    }
    return t(
      '$who$speed ($margin) - $sport, $pace. Measured with Ball Speedometer (camera estimate).',
      '$who$speed ($margin) - $sport, $pace। বল স্পিডোমিটারে মাপা (ক্যামেরায় আনুমানিক)।',
    );
  }
}
