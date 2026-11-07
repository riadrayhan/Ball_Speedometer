import '../../core/l10n.dart';

/// Strings of the accuracy and limitations screen.
extension AccuracyStrings on L10n {
  String get accuracyTitle => t('Accuracy and limitations', 'নির্ভুলতা ও সীমাবদ্ধতা');
  String get accuracyHeadline => t('How accurate is it?', 'কতটা নির্ভুল?');
  String get accuracyLead => t(
        'Every speed is an estimate. Here is how it is measured, what changes the result and how much error to expect.',
        'প্রতিটি স্পিডই একটি অনুমান। এটি কীভাবে মাপা হয়, কী কী ফলাফল বদলে দেয় এবং কতটা ত্রুটি আশা করা যায় — তা এখানে।',
      );

  // How it works.
  String get accuracyHowTitle => t('How the speed is measured', 'স্পিড কীভাবে মাপা হয়');
  String get accuracyHowCalibrate => t('Calibrate', 'ক্যালিব্রেশন');
  String get accuracyHowCalibrateBody => t(
        "Two ground marks at a known distance turn pixels into metres along the ball's path.",
        'জানা দূরত্বের দুটি মাটির চিহ্ন বলের পথ বরাবর পিক্সেলকে মিটারে রূপান্তর করে।',
      );
  String get accuracyHowDetect => t('Detect', 'শনাক্তকরণ');
  String get accuracyHowDetectBody => t(
        'Each frame is compared with the ones before it to find the small moving ball.',
        'প্রতিটি ফ্রেমকে আগের ফ্রেমগুলোর সঙ্গে তুলনা করে ছোট চলমান বলটি খুঁজে বের করা হয়।',
      );
  String get accuracyHowTime => t('Time', 'সময়');
  String get accuracyHowTimeBody => t(
        "Every ball position gets the exact capture time from the camera sensor, corrected for the sensor's line-by-line readout.",
        'বলের প্রতিটি অবস্থানের সঙ্গে ক্যামেরা সেন্সরের নিখুঁত ধারণ-সময় যুক্ত হয়, সেন্সরের সারি ধরে পড়ার (রোলিং শাটার) সংশোধনসহ।',
      );
  String get accuracyHowFit => t('Fit', 'ফিটিং');
  String get accuracyHowFitBody => t(
        'A physics model with air drag and gravity is fitted to the whole path. The release speed comes from that fit, not from a single pair of frames.',
        'বাতাসের বাধা ও মাধ্যাকর্ষণসহ একটি পদার্থবিজ্ঞানের মডেল পুরো পথের সঙ্গে মেলানো হয়। রিলিজ স্পিড আসে সেই ফিটিং থেকে, মাত্র দুটি ফ্রেম থেকে নয়।',
      );
  String get accuracyHowCheck => t('Check', 'যাচাই');
  String get accuracyHowCheckBody => t(
        'Tracks that do not move like a ball are rejected. Each reading gets a confidence level and a ± margin.',
        'বলের মতো না চললে ট্র্যাক বাতিল হয়। প্রতিটি রিডিং পায় নির্ভরযোগ্যতার মাত্রা ও ± সীমা।',
      );

  // Release vs average.
  String get accuracySpeedsTitle => t('Release vs average speed', 'রিলিজ বনাম গড় স্পিড');
  String get accuracyReleaseBody => t(
        'Release speed is the speed as the ball leaves the hand or boot. It is what radar guns and TV graphics show, and the app headlines it by default.',
        'রিলিজ স্পিড হলো হাত বা বুট থেকে বল বেরোনোর মুহূর্তের স্পিড। রাডার গান ও টিভির গ্রাফিক্সে এটাই দেখায়, অ্যাপেও এটিই ডিফল্ট প্রধান স্পিড।',
      );
  String accuracyAverageBody(String percent) => t(
        'Average speed is the tracked distance divided by the time. Air drag slows the ball all the way, so the average is lower: for a cricket delivery about $percent below release, and the bounce takes more off.',
        'গড় স্পিড হলো অনুসৃত দূরত্বকে সময় দিয়ে ভাগ। বাতাসের বাধা পুরো পথে বলকে ধীর করে, তাই গড় কম: ক্রিকেট ডেলিভারিতে রিলিজের চেয়ে প্রায় $percent কম, আর বাউন্সে আরও কমে।',
      );
  String get accuracyHeadlineSetting =>
      t('Choose the headline speed in Settings > Display.', 'প্রধান স্পিড বেছে নিন সেটিংস > প্রদর্শন থেকে।');
  String get accuracyChartRelease => t('Release', 'রিলিজ');
  String get accuracyChartAverage => t('Average', 'গড়');
  String get accuracyChartBounce => t('Bounce', 'বাউন্স');
  String get accuracyChartDistance => t('Distance along the pitch', 'পিচ বরাবর দূরত্ব');
  String get accuracyChartSpeed => t('Speed', 'স্পিড');
  String get accuracyChartCaption => t('Illustration of a typical delivery.', 'একটি সাধারণ ডেলিভারির উদাহরণ।');
  String get accuracyChartSemantics => t(
        'Chart: speed is highest at release and falls slowly along the pitch because of air drag; the average speed line sits below the release speed; the bounce takes more speed off.',
        'চার্ট: রিলিজে স্পিড সবচেয়ে বেশি, বাতাসের বাধায় পিচ বরাবর ধীরে কমে; গড় স্পিডের রেখা রিলিজ স্পিডের নিচে; বাউন্সে স্পিড আরও কমে।',
      );

  // Factors.
  String get accuracyFactorsTitle => t('What affects accuracy', 'নির্ভুলতায় যা প্রভাব ফেলে');
  String get accuracyBigEffect => t('Big effect', 'বড় প্রভাব');
  String get accuracySomeEffect => t('Some effect', 'কিছুটা প্রভাব');
  String get accuracyFactorMovement => t('Camera movement', 'ক্যামেরা নড়ে যাওয়া');
  String get accuracyFactorMovementBody => t(
        'If the phone moves after calibrating, every distance is wrong. Use a tripod and do not touch it.',
        'ক্যালিব্রেশনের পর ফোন নড়লে সব দূরত্বই ভুল। ট্রাইপড ব্যবহার করুন, ফোনে হাত দেবেন না।',
      );
  String get accuracyFactorTaps => t('Calibration taps', 'ক্যালিব্রেশনের ট্যাপ');
  String get accuracyFactorTapsBody => t(
        'The distance scale comes from your two taps: a tap that is 1 % off gives about 1 % off on the speed. Zoom in and tap carefully on the ground.',
        'দূরত্বের মাপ আসে আপনার দুটি ট্যাপ থেকে: ট্যাপ ১ % ভুল হলে স্পিডও প্রায় ১ % ভুল। জুম করে মাটিতে যত্ন নিয়ে ট্যাপ করুন।',
      );
  String get accuracyFactorOffset => t('Ball off the marked line', 'বল চিহ্নিত রেখা থেকে সরে গেলে');
  String get accuracyFactorOffsetBody => t(
        'Error ≈ sideways offset ÷ camera distance. A ball passing 0.3 m off the line, seen from 20 m, reads about 1.5 % off.',
        'ত্রুটি ≈ পাশের দিকে সরে যাওয়া ÷ ক্যামেরার দূরত্ব। ২০ মি দূর থেকে দেখা বল রেখা থেকে ০.৩ মি সরে গেলে প্রায় ১.৫ % ভুল আসে।',
      );
  String get accuracyFactorAngle => t('Camera not side-on', 'ক্যামেরা পাশ থেকে নয়');
  String get accuracyFactorAngleBody => t(
        'The more the path runs towards or away from the camera, the less precise the distance along it.',
        'পথটি ক্যামেরার দিকে বা ক্যামেরা থেকে দূরে যত বেশি যায়, তার বরাবর দূরত্ব তত কম নিখুঁত।',
      );
  String get accuracyFactorFps => t('Frame rate', 'ফ্রেম রেট');
  String get accuracyFactorFpsBody => t(
        'Fewer frames mean fewer ball positions for the fit. Use 60 fps or more.',
        'কম ফ্রেম মানে ফিটিংয়ের জন্য বলের কম অবস্থান। ৬০ fps বা তার বেশি ব্যবহার করুন।',
      );
  String get accuracyFactorLight => t('Light and blur', 'আলো ও ঝাপসা ভাব');
  String get accuracyFactorLightBody => t(
        'In dim light the shutter stays open longer and the ball turns into a faint streak.',
        'কম আলোয় শাটার বেশিক্ষণ খোলা থাকে, বল তখন ঝাপসা দাগ হয়ে যায়।',
      );
  String get accuracyFactorSize => t('Ball size on screen', 'স্ক্রিনে বলের আকার');
  String get accuracyFactorSizeBody => t(
        'A ball smaller than about 3 pixels is hard to find. Move the phone closer or zoom in.',
        'স্ক্রিনে প্রায় ৩ পিক্সেলের চেয়ে ছোট বল খুঁজে পাওয়া কঠিন। ফোন কাছে আনুন বা জুম করুন।',
      );

  // Error ranges.
  String get accuracyRangesTitle => t('Realistic error ranges', 'বাস্তবসম্মত ত্রুটির সীমা');
  String get accuracyRangesSetup => t('Setup', 'সেটআপ');
  String get accuracyRangesExpected => t('Expected', 'প্রত্যাশিত');
  String accuracyRangesAt(String speed) => t('At $speed', '$speed-এ');
  String get accuracyRowSlowMotion => t('Slow motion, 240 fps', 'স্লো-মোশন, ২৪০ fps');
  String get accuracyRowLive60 => t('Live, 60 fps or more, good setup', 'লাইভ, ৬০ fps বা বেশি, ভালো সেটআপ');
  String get accuracyRowLive30 => t('Live, 30 fps', 'লাইভ, ৩০ fps');
  String get accuracyRowHandHeld => t('Hand-held or not calibrated', 'হাতে ধরা বা ক্যালিব্রেশন ছাড়া');
  String get accuracyUnreliable => t('Unreliable', 'নির্ভরযোগ্য নয়');
  String get accuracyRangesNote => t(
        "Expected ranges, not a guarantee. They come from the engine's simulation tests and published studies of camera-based ball speed; your results depend on your setup. The ± margin on each result is worked out for that ball.",
        'এগুলো প্রত্যাশিত সীমা, কোনো নিশ্চয়তা নয়। এগুলো এসেছে ইঞ্জিনের সিমুলেশন পরীক্ষা ও ক্যামেরা দিয়ে বলের স্পিড মাপার প্রকাশিত গবেষণা থেকে; আপনার ফলাফল নির্ভর করে আপনার সেটআপের ওপর। প্রতিটি ফলাফলের ± সীমা সেই বলের জন্য আলাদাভাবে হিসাব করা হয়।',
      );

  // Confidence.
  String get accuracyConfidenceTitle => t('Confidence and the ± margin', 'নির্ভরযোগ্যতা ও ± সীমা');
  String get accuracyConfidenceBody => t(
        'Each result shows a range that the true speed is likely (about 95 %) to fall in, and a confidence level:',
        'প্রতিটি ফলাফলে একটি সীমা দেখানো হয়, যার মধ্যে আসল স্পিড থাকার সম্ভাবনা প্রায় ৯৫ %, সঙ্গে নির্ভরযোগ্যতার মাত্রা:',
      );
  String get accuracyConfidenceHigh => t('A clean track and a good fit.', 'পরিষ্কার ট্র্যাক, ভালো ফিটিং।');
  String get accuracyConfidenceMedium => t('Usable, but check the setup.', 'চলে, তবে সেটআপ যাচাই করুন।');
  String get accuracyConfidenceLow =>
      t('Treat with care: something limited the measurement.', 'সতর্কভাবে দেখুন: কিছু একটা মাপকে সীমিত করেছে।');
  String get accuracyWarnings => t(
        'Warnings on a result, such as a low frame rate, tell you what to improve.',
        'ফলাফলের সতর্কবার্তা (যেমন কম ফ্রেম রেট) বলে দেয় কী উন্নত করতে হবে।',
      );

  // Radar.
  String get accuracyRadarTitle => t('Check it against a radar', 'রাডারের সঙ্গে মিলিয়ে দেখুন');
  String get accuracyRadarStep1 => t('Place the radar in line', 'রাডার একই লাইনে রাখুন');
  String get accuracyRadarStep1Body => t(
        "Directly behind the bowler's stumps (or behind the kicker), aimed along the ball's path at about release height. A radar off the line reads low.",
        'বোলারের স্টাম্পের ঠিক পেছনে (বা কিকারের পেছনে), রিলিজের উচ্চতায় বলের পথ বরাবর তাক করে। লাইন থেকে সরে থাকলে রাডার কম দেখায়।',
      );
  String get accuracyRadarStep2 => t('Set up and calibrate the phone', 'ফোন সেট করে ক্যালিব্রেট করুন');
  String get accuracyRadarStep2Body =>
      t('As in the setup guide: side-on, on a tripod.', 'সেটআপ গাইডের মতো: পাশ থেকে, ট্রাইপডে।');
  String get accuracyRadarStep3 => t('Measure at least 20 balls', 'অন্তত ২০টি বল মাপুন');
  String get accuracyRadarStep3Body => t(
        'Write down both numbers for every ball, including the ones the app missed.',
        'প্রতিটি বলের দুটি সংখ্যাই লিখে রাখুন, অ্যাপ যেগুলো ধরতে পারেনি সেগুলোও।',
      );
  String get accuracyRadarStep4 => t('Compare release speeds', 'রিলিজ স্পিড মেলান');
  String get accuracyRadarStep4Body => t(
        "Compare the radar with the app's release speed (not the average). Look at the average difference and how much it spreads.",
        'রাডারকে অ্যাপের রিলিজ স্পিডের সঙ্গে মেলান (গড়ের সঙ্গে নয়)। গড় পার্থক্য আর তা কতটা ছড়ায় দেখুন।',
      );
  String get accuracyRadarStep5 => t("Allow for the radar's own error", 'রাডারের নিজের ত্রুটিও ধরুন');
  String get accuracyRadarStep5Body => t(
        'Sports radars are typically rated at about ±1 mph (about ±1.6 km/h) and can read a little high. Agreement within a few km/h is a good result.',
        'খেলার রাডার সাধারণত প্রায় ±১ মাইল/ঘণ্টা (প্রায় ±১.৬ কিমি/ঘণ্টা) নির্ভুল ধরা হয়, আর একটু বেশিও দেখাতে পারে। কয়েক কিমি/ঘণ্টার মধ্যে মিললে সেটা ভালো ফল।',
      );

  String get accuracyHonesty => t(
        'No camera app or radar is 100 % accurate. Ball Speedometer is a training aid, not a certified measuring instrument.',
        'কোনো ক্যামেরা অ্যাপ বা রাডারই ১০০ % নির্ভুল নয়। বল স্পিডোমিটার একটি অনুশীলন-সহায়ক, কোনো প্রত্যয়িত পরিমাপ যন্ত্র নয়।',
      );
}
