import '../../core/l10n.dart';

/// Strings of the first-run introduction.
extension OnboardingStrings on L10n {
  String get onboardingLanguage => t('Language', 'ভাষা');

  String onboardingPageOf(int page, int count) =>
      t('Page $page of $count', '${digits('$count')}টির মধ্যে ${digits('$page')} নম্বর পাতা');

  String get onboardingSetupTitle => t('Measure ball speed with your camera', 'ক্যামেরা দিয়েই বলের স্পিড মাপুন');
  String get onboardingSetupBody => t(
        "Cricket bowling, throws and football shots. Put your phone on a tripod, side-on to the ball's path, and the app does the rest.",
        'ক্রিকেট বোলিং, থ্রো আর ফুটবল শট। ফোনটি ট্রাইপডে বসিয়ে বলের পথের পাশ থেকে তাক করুন, বাকিটা অ্যাপই করবে।',
      );
  String get onboardingSetupDistance => t('15–25 m', '১৫–২৫ মি');

  String get onboardingCalibrateTitle => t('Calibrate on two marks', 'দুটি চিহ্নে ক্যালিব্রেট করুন');
  String get onboardingCalibrateBody => t(
        'Tap two points on the ground whose distance you know, such as the base of both sets of stumps. That turns pixels into metres.',
        'মাটিতে যে দুটি বিন্দুর দূরত্ব জানা, সেগুলোতে ট্যাপ করুন — যেমন দুই প্রান্তের স্টাম্পের গোড়া। এতেই ছবির পিক্সেল মিটারে বদলে যায়।',
      );
  String get onboardingCalibrateStart => t('0 m', '০ মি');
  String get onboardingCalibrateEnd => t('20.12 m', '২০.১২ মি');

  String get onboardingSpeedTitle => t('Bowl. See the speed.', 'বল করুন, স্পিড দেখুন');
  String get onboardingSpeedBody => t(
        'Each result shows the release speed with its ± margin and a confidence level. Every speed is an estimate: the better the setup, the smaller the margin.',
        'প্রতিটি ফলাফলে রিলিজ স্পিডের সঙ্গে ± ত্রুটির সীমা আর নির্ভরযোগ্যতার মাত্রা থাকে। প্রতিটি স্পিডই একটি অনুমান: সেটআপ যত ভালো, সীমা তত ছোট।',
      );

  String get onboardingVideoTitle => t('Most accurate: slow motion', 'সবচেয়ে নির্ভুল: স্লো-মোশন');
  String get onboardingVideoBody => t(
        'Record a 240 fps slow-motion clip and analyse it frame by frame. Video analysis works without the live camera.',
        '২৪০ fps-এ স্লো-মোশন ভিডিও করে ফ্রেম ধরে ধরে বিশ্লেষণ করুন। ভিডিও বিশ্লেষণে লাইভ ক্যামেরা লাগে না।',
      );
  String get onboardingVideoFps => t('240 fps', '২৪০ fps');

  String get onboardingCameraTitle => t('Camera access', 'ক্যামেরার অনুমতি');
  String get onboardingCameraBody => t(
        'Needed to measure live. Frames are analysed on your phone and are never recorded or uploaded.',
        'লাইভ মাপার জন্য দরকার। ফ্রেমগুলো আপনার ফোনেই বিশ্লেষণ হয়, কখনো রেকর্ড বা আপলোড হয় না।',
      );
  String get onboardingCameraReady => t('Camera ready', 'ক্যামেরা প্রস্তুত');
  String get onboardingCameraDenied => t(
        'No camera for now. You can still analyse slow-motion videos and see your history, and allow the camera later.',
        'আপাতত ক্যামেরা ছাড়াই চলুক। স্লো-মোশন ভিডিও বিশ্লেষণ আর ইতিহাস দেখা যাবে, পরে ক্যামেরার অনুমতি দিতে পারবেন।',
      );
  String get onboardingCameraBlocked => t(
        'The camera is turned off for this app. To measure live, allow it in Android settings. Video analysis and history work without it.',
        'এই অ্যাপের জন্য ক্যামেরা বন্ধ করা আছে। লাইভ মাপতে অ্যান্ড্রয়েড সেটিংসে অনুমতি দিন। ভিডিও বিশ্লেষণ আর ইতিহাস এটি ছাড়াও চলে।',
      );
  String get onboardingAllowCamera => t('Allow camera', 'ক্যামেরার অনুমতি দিন');
  String get onboardingNotNow => t('Not now', 'এখন নয়');
  String get onboardingOpenSettings => t('Open settings', 'সেটিংস খুলুন');
}
