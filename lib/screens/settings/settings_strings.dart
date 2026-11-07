import '../../core/l10n.dart';

/// Strings of the settings tab.
extension SettingsStrings on L10n {
  // Sections.
  String get settingsGeneral => t('General', 'সাধারণ');
  String get settingsCamera => t('Camera', 'ক্যামেরা');
  String get settingsDisplay => t('Display', 'প্রদর্শন');
  String get settingsPlayers => t('Players', 'খেলোয়াড়');
  String get settingsData => t('Data', 'ডেটা');
  String get settingsAbout => t('About', 'অ্যাপ সম্পর্কে');

  // General.
  String get settingsLanguage => t('Language', 'ভাষা');
  String get settingsUnits => t('Speed unit', 'স্পিডের একক');
  String get settingsVoice => t('Announce results', 'ফলাফল বলে শোনানো');
  String get settingsVoiceHint => t(
        'Speaks each speed aloud. Bangla needs a Bangla voice on the phone; otherwise English is used.',
        'প্রতিটি স্পিড জোরে বলে শোনায়। বাংলার জন্য ফোনে বাংলা ভয়েস থাকতে হবে, না থাকলে ইংরেজিতে বলবে।',
      );
  String get settingsHaptics => t('Vibration', 'ভাইব্রেশন');
  String get settingsHapticsHint => t('A short buzz when a result comes in.', 'ফলাফল এলে হালকা কম্পন।');

  // Camera.
  String get settingsFrameRate => t('Frame rate', 'ফ্রেম রেট');
  String settingsFrameRateHint(int fps) => switch (fps) {
        30 => t(
            'Works on every phone, but a fast ball is seen in only a few frames: the least precise.',
            'সব ফোনেই চলে, তবে জোরে আসা বল মাত্র কয়েকটি ফ্রেমে ধরা পড়ে: নির্ভুলতা সবচেয়ে কম।',
          ),
        60 => t(
            'Twice the ball positions of 30 fps for a steadier speed. A good balance.',
            '৩০ fps-এর দ্বিগুণ অবস্থান ধরা পড়ে, তাই স্পিড আরও স্থির। ভালো ভারসাম্য।',
          ),
        120 => t(
            'The most ball positions per delivery. Needs good light; phones without it use the nearest rate.',
            'প্রতি ডেলিভারিতে সবচেয়ে বেশি অবস্থান। ভালো আলো লাগে; যেসব ফোনে নেই, সেগুলো কাছাকাছি রেট নেয়।',
          ),
        _ => t(
            'More frames per second means more ball positions and a more accurate speed. Auto uses the fastest your phone offers.',
            'প্রতি সেকেন্ডে যত বেশি ফ্রেম, বলের তত বেশি অবস্থান, স্পিডও তত নির্ভুল। স্বয়ংক্রিয় মোড ফোনের সবচেয়ে দ্রুত রেট নেয়।',
          ),
      };
  String get settingsResolution => t('Resolution', 'রেজোলিউশন');
  String settingsResolutionHint(bool fullHd) => fullHd
      ? t(
          'A sharper picture for a small ball far away, but some phones then drop to a lower frame rate.',
          'দূরের ছোট বল আরও স্পষ্ট দেখায়, তবে কিছু ফোনে তখন ফ্রেম রেট কমে যায়।',
        )
      : t(
          'Allows the highest frame rates on most phones. Recommended.',
          'বেশির ভাগ ফোনে সর্বোচ্চ ফ্রেম রেট পাওয়া যায়। প্রস্তাবিত।',
        );
  String get settingsMotionFreeze => t('Motion-freeze shutter', 'মোশন-ফ্রিজ শাটার');
  String get settingsMotionFreezeHint => t(
        'A very short exposure (about 1/1000 s) so the ball is a sharp dot, not a streak. Best in daylight; the picture may look darker.',
        'খুব অল্প এক্সপোজার (প্রায় ১/১০০০ সে), তাই বল দাগ না হয়ে স্পষ্ট বিন্দু দেখায়। দিনের আলোয় সবচেয়ে ভালো; ছবি একটু অন্ধকার লাগতে পারে।',
      );
  String get settingsMotionFreezeIndoor => t(
        'Not used indoors: lamps flicker at very short shutter speeds.',
        'ঘরের ভেতরে ব্যবহার হয় না: খুব দ্রুত শাটারে বাতির আলো কাঁপে।',
      );
  String get settingsLighting => t('Lighting', 'আলো');
  String get settingsOutdoor => t('Outdoor', 'বাইরে');
  String get settingsIndoor => t('Indoor', 'ঘরের ভেতরে');
  String settingsLightingHint(bool indoor) => indoor
      ? t(
          'Indoor nets and lamps: uses a normal shutter to avoid the flicker of mains lighting.',
          'ইনডোর নেট ও বাতির আলোয়: বিদ্যুতের বাতির কাঁপুনি এড়াতে সাধারণ শাটার ব্যবহার করে।',
        )
      : t('Daylight or bright floodlights.', 'দিনের আলো বা উজ্জ্বল ফ্লাডলাইট।');
  String get settingsSensitivity => t('Detection sensitivity', 'শনাক্তের সংবেদনশীলতা');
  String get settingsSensitivityStrict => t('Strict', 'কড়া');
  String get settingsSensitivityBalanced => t('Balanced', 'মাঝামাঝি');
  String get settingsSensitivitySensitive => t('Sensitive', 'সংবেদনশীল');
  String get settingsSensitivityHint => t(
        'Higher finds fainter or smaller balls but may react to other movement. Lower it if you get false readings.',
        'বাড়ালে ক্ষীণ বা ছোট বলও ধরা পড়ে, তবে অন্য নড়াচড়াতেও সাড়া দিতে পারে। ভুল রিডিং এলে কমিয়ে দিন।',
      );

  // Display.
  String get settingsTrack => t('Show ball track', 'বলের পথ দেখান');
  String get settingsTrackHint =>
      t('Draws the tracked path over the camera picture.', 'ক্যামেরার ছবির ওপর বলের অনুসৃত পথ আঁকে।');
  String get settingsHeadline => t('Headline speed', 'প্রধান স্পিড');
  String settingsHeadlineHint(bool average) => average
      ? t(
          'Distance divided by time over the tracked flight. Air drag slows the ball, so it is always a little below release speed.',
          'অনুসৃত উড়ানের দূরত্বকে সময় দিয়ে ভাগ। বাতাসের বাধায় বল ধীর হয়, তাই এটি সবসময় রিলিজ স্পিডের চেয়ে একটু কম।',
        )
      : t(
          'The speed as the ball leaves the hand or boot: what radar guns and TV graphics show.',
          'হাত বা বুট থেকে বল বেরোনোর মুহূর্তের স্পিড: রাডার গান ও টিভির গ্রাফিক্সে যা দেখায়।',
        );
  String get settingsRelease => t('Release', 'রিলিজ');
  String get settingsAverage => t('Average', 'গড়');

  // Players.
  String settingsPlayersSummary(int count, String? current) {
    if (count == 0) {
      return t("Add players to track each person's bests", 'প্রত্যেকের সেরা আলাদা রাখতে খেলোয়াড় যোগ করুন');
    }
    final String players = t(count == 1 ? '1 player' : '$count players', '${digits('$count')} জন খেলোয়াড়');
    return current == null ? players : t('$players · current: $current', '$players · বর্তমান: $current');
  }

  // Data.
  String get settingsExport => t('Export history (CSV)', 'ইতিহাস এক্সপোর্ট (CSV)');
  String settingsExportHint(int count, String unit) => count == 0
      ? t('No measurements to export yet', 'এক্সপোর্ট করার মতো কোনো মাপ এখনও নেই')
      : t(
          count == 1 ? '1 measurement, speeds in $unit' : '$count measurements, speeds in $unit',
          '${digits('$count')}টি মাপ, স্পিড $unit এককে',
        );
  String get settingsExportSubject => t('Ball Speedometer history', 'বল স্পিডোমিটারের ইতিহাস');
  String get settingsExportFailed => t('Could not open the share sheet.', 'শেয়ার করার অপশন খোলা গেল না।');
  String get settingsClearHistory => t('Clear history', 'ইতিহাস মুছুন');
  String get settingsClearHistoryHint =>
      t('Deletes every measurement on this phone', 'এই ফোনের সব মাপ মুছে ফেলে');
  String settingsClearTitle(int count) => t(
        count == 1 ? 'Delete 1 measurement?' : 'Delete all $count measurements?',
        '${digits('$count')}টি মাপই মুছবেন?',
      );
  String get settingsClearMessage => t(
        'Players, calibrations and settings are kept.',
        'খেলোয়াড়, ক্যালিব্রেশন ও সেটিংস থেকে যাবে।',
      );
  String get settingsClearConfirm => t('Delete all', 'সব মুছুন');
  String get settingsCleared => t('History cleared', 'ইতিহাস মুছে ফেলা হয়েছে');
  String get settingsReset => t('Restore default settings', 'ডিফল্ট সেটিংস ফিরিয়ে আনুন');
  String get settingsResetHint => t(
        'Camera, display, sound and unit choices. Players, history and calibrations stay.',
        'ক্যামেরা, প্রদর্শন, শব্দ ও এককের পছন্দ। খেলোয়াড়, ইতিহাস ও ক্যালিব্রেশন থাকবে।',
      );
  String get settingsResetTitle => t('Restore default settings?', 'ডিফল্ট সেটিংস ফিরিয়ে আনবেন?');
  String get settingsResetConfirm => t('Restore', 'ফিরিয়ে আনুন');
  String get settingsResetDone => t('Settings restored to defaults', 'সেটিংস ডিফল্টে ফিরিয়ে আনা হয়েছে');

  // About.
  String get settingsVersion => t('Version', 'সংস্করণ');
  String get settingsAccuracyInfo => t('Accuracy and limitations', 'নির্ভুলতা ও সীমাবদ্ধতা');
  String get settingsAccuracyInfoHint =>
      t('How the speed is measured and how far to trust it', 'স্পিড কীভাবে মাপা হয় এবং কতটা ভরসা করবেন');
  String get settingsSetupGuideHint =>
      t('Camera position, calibration and a checklist', 'ক্যামেরার অবস্থান, ক্যালিব্রেশন ও চেকলিস্ট');
  String get settingsPrivacy => t('Privacy policy', 'গোপনীয়তা নীতি');
  String get settingsPrivacyHint =>
      t('Everything stays on your phone', 'সবকিছু আপনার ফোনেই থাকে');
  String get settingsTerms => t('Terms and conditions', 'শর্তাবলি');
  String get settingsTermsHint =>
      t('Speeds are estimates; keep the phone out of play', 'স্পিড একটি অনুমান; ফোন খেলার লাইনের বাইরে রাখুন');
  String get settingsLicences => t('Open-source licences', 'ওপেন-সোর্স লাইসেন্স');
  String get settingsDemo => t('Demo mode', 'ডেমো মোড');
  String get settingsDemoHint =>
      t('Try without a camera: simulated deliveries on a demo pitch.', 'ক্যামেরা ছাড়াই চেষ্টা করুন: ডেমো পিচে কৃত্রিম ডেলিভারি।');
  String get settingsDemoOn => t('Demo mode on: the camera is simulated.', 'ডেমো মোড চালু: ক্যামেরা কৃত্রিম।');
  String get settingsDemoOff => t('Demo mode off: using the real camera.', 'ডেমো মোড বন্ধ: আসল ক্যামেরা ব্যবহার হচ্ছে।');
  String get settingsFooter => t(
        'Every speed is an estimate. Each result shows its own ± margin.',
        'প্রতিটি স্পিডই একটি অনুমান। প্রতিটি ফলাফলে তার নিজের ± ত্রুটির সীমা দেখানো হয়।',
      );
}
