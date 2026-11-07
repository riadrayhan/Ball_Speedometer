import '../../core/l10n.dart';
import '../../models/sport.dart';

/// Strings of the home (Measure) tab.
extension HomeStrings on L10n {
  String get homeHelp => t('Setup guide', 'সেটআপ গাইড');
  String get homeDemoOn => t('Demo mode', 'ডেমো মোড');

  // Personal best hero.
  String get homePersonalBest => t('Personal best', 'ব্যক্তিগত সেরা');
  String homePersonalBestOf(String player) => t('Personal best · $player', 'ব্যক্তিগত সেরা · $player');
  String get homeEmptyTitle => t('Bowl your first ball', 'আপনার প্রথম বলটি করুন');
  String get homeEmptyMessage => t(
        'Set the phone side-on on a tripod, calibrate on two ground marks and bowl. Your fastest ball shows up here.',
        'ফোনটি ট্রাইপডে বসিয়ে বলের পথের পাশে রাখুন, মাটির দুটি চিহ্নে ক্যালিব্রেট করে বল করুন। আপনার সবচেয়ে জোরে বলটি এখানে দেখাবে।',
      );
  String homeEmptyPlayerMessage(String player) => t(
        'No results for $player yet. Pick a sport below and start measuring.',
        '$player-এর এখনও কোনো ফলাফল নেই। নিচে একটি খেলা বেছে নিয়ে মাপা শুরু করুন।',
      );
  String get homeStartBowling => t('Start bowling', 'বোলিং শুরু করুন');
  String get homeHowToSetUp => t('How to set up', 'কীভাবে সেট করবেন');
  String homePersonalBestSemantics(String sport, String speed, String margin) => t(
        'Personal best, $sport: $speed, $margin. Opens the details.',
        'ব্যক্তিগত সেরা, $sport: $speed, $margin। বিস্তারিত খুলবে।',
      );
  String homeSportBestSemantics(String sport) => t('Show the best $sport result', '$sport-এর সেরা ফলাফল দেখুন');

  // Sport cards.
  String get homeMeasureLive => t('Measure live', 'লাইভ মাপুন');
  String get homeBowlingOverline => t('Cricket', 'ক্রিকেট');
  String get homeBowlingTitle => t('Bowling speed', 'বোলিং স্পিড');
  String get homeBowlingSubtitle => t('Release speed, stumps to stumps', 'রিলিজ স্পিড, স্টাম্প থেকে স্টাম্প');
  String get homeFootballOverline => t('Football', 'ফুটবল');
  String get homeFootballTitle => t('Shot speed', 'শটের স্পিড');
  String get homeFootballSubtitle => t('Penalty spot to goal line', 'পেনাল্টি স্পট থেকে গোললাইন');
  String get homeThrowTitle => t('Cricket throw', 'ক্রিকেট থ্রো');
  String get homeThrowSubtitle => t('Fielding throws', 'ফিল্ডিং থ্রো');
  String get homeCustomTitle => t('Custom ball', 'কাস্টম বল');
  String get homeCustomSubtitle => t('Any ball, your distance', 'যেকোনো বল, নিজের দূরত্ব');
  String get homeLive => t('Live', 'লাইভ');
  String get homeCalibrated => t('Calibrated', 'ক্যালিব্রেটেড');
  String homeSportCardSemantics(String title, String subtitle, bool calibrated) => t(
        '$title. $subtitle. ${calibrated ? 'Calibration saved. ' : ''}Opens the live camera.',
        '$title। $subtitle। ${calibrated ? 'ক্যালিব্রেশন সংরক্ষিত। ' : ''}লাইভ ক্যামেরা খুলবে।',
      );

  /// Short sport names for the personal-best switcher.
  String homeSportShort(Sport sport) => switch (sport) {
        Sport.cricketBowling => t('Bowling', 'বোলিং'),
        Sport.cricketThrow => t('Throw', 'থ্রো'),
        Sport.footballKick => t('Shot', 'শট'),
        Sport.custom => t('Custom', 'কাস্টম'),
      };

  // Pro accuracy card.
  String get homeProOverline => t('Pro accuracy', 'প্রো নির্ভুলতা');
  String get homeProBadge => t('Most accurate', 'সবচেয়ে নির্ভুল');
  String get homeProTitle => t('Slow-motion video', 'স্লো-মোশন ভিডিও');
  String get homeProBody => t(
        'Film at 240 fps and mark the flight frame by frame. Our most precise method.',
        '২৪০ fps-এ ভিডিও করে ফ্রেম ধরে ধরে বলের উড়ান চিহ্নিত করুন। আমাদের সবচেয়ে নিখুঁত পদ্ধতি।',
      );
  String get homeProSemantics => t(
        'Pro accuracy, most accurate: slow-motion video analysis. Opens video analysis.',
        'প্রো নির্ভুলতা, সবচেয়ে নির্ভুল: স্লো-মোশন ভিডিও বিশ্লেষণ। ভিডিও বিশ্লেষণ খুলবে।',
      );

  // Recent.
  String get homeRecent => t('Recent', 'সাম্প্রতিক');
  String homeRecentSemantics(String sport, String speed, String when, String? player, String confidence) => t(
        '$sport, $speed, $when${player == null ? '' : ', $player'}, confidence $confidence. Opens the details.',
        '$sport, $speed, $when${player == null ? '' : ', $player'}, নির্ভরযোগ্যতা $confidence। বিস্তারিত খুলবে।',
      );

  // Tip.
  String get homeTipOverline => t('Accuracy tip', 'নির্ভুলতার টিপস');
  String get homeTipAction => t('Open the setup guide', 'সেটআপ গাইড খুলুন');
  List<String> get homeTips => <String>[
        t(
          'Put the phone on a tripod, side-on to the ball\'s path. If it moves after calibrating, every distance is off.',
          'ফোনটি ট্রাইপডে বলের পথের পাশে রাখুন। ক্যালিব্রেশনের পরে ফোন নড়লে সব দূরত্বই ভুল হয়ে যায়।',
        ),
        t(
          'Stand farther back and zoom in a little: a ball that passes off the marked line then causes less error.',
          'একটু দূরে দাঁড়িয়ে সামান্য জুম করুন: বল চিহ্নিত রেখা থেকে সরে গেলেও তখন ত্রুটি কম হয়।',
        ),
        t(
          'Calibrate on points on the ground right on the ball\'s line, such as the base of both sets of stumps.',
          'বলের লাইনের ঠিক ওপরে মাটির বিন্দুতে ক্যালিব্রেট করুন, যেমন দুই প্রান্তের স্টাম্পের গোড়া।',
        ),
        t(
          'Use 60 fps or more. At 30 fps a fast ball is seen in only a handful of frames.',
          '৬০ fps বা তার বেশি ব্যবহার করুন। ৩০ fps-এ জোরে আসা বল মাত্র কয়েকটি ফ্রেমে ধরা পড়ে।',
        ),
        t(
          'For the most precise number, record a 240 fps slow-motion clip and analyse it frame by frame.',
          'সবচেয়ে নিখুঁত মাপের জন্য ২৪০ fps স্লো-মোশন ভিডিও করে ফ্রেম ধরে ধরে বিশ্লেষণ করুন।',
        ),
        t(
          'Bright, even light helps. Avoid filming into the sun and keep a plain background behind the ball.',
          'উজ্জ্বল, সমান আলো সাহায্য করে। সূর্যের দিকে মুখ করে ভিডিও করবেন না, বলের পেছনের পটভূমি সাদামাটা রাখুন।',
        ),
        t(
          'Keep the phone level and in landscape so the whole flight, from release to the far mark, is in view.',
          'ফোন সোজা রেখে আড়াআড়ি ধরুন, যাতে রিলিজ থেকে দূরের চিহ্ন পর্যন্ত পুরো উড়ান দেখা যায়।',
        ),
      ];

  // Player chip and picker.
  String get homeAddPlayer => t('Add player', 'খেলোয়াড় যোগ করুন');
  String get homeChoosePlayer => t('Who is playing?', 'কে খেলছে?');
  String get homeChoosePlayerHint =>
      t('New results are saved for this player.', 'নতুন ফলাফল এই খেলোয়াড়ের নামে সংরক্ষিত হবে।');
  String get homeNoPlayerHint =>
      t('Results are saved without a name', 'ফলাফল কোনো নাম ছাড়াই সংরক্ষিত হবে');
  String get homeManagePlayers => t('Manage', 'পরিচালনা');
  String homePlayerChipSemantics(String? player) => player == null
      ? t('Player: none. Choose a player.', 'খেলোয়াড়: কেউ নয়। খেলোয়াড় বেছে নিন।')
      : t('Player: $player. Change the player.', 'খেলোয়াড়: $player। খেলোয়াড় বদলান।');
}
