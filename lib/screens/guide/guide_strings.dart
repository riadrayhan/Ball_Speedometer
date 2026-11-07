import '../../core/l10n.dart';
import '../../models/sport.dart';

/// Strings of the setup guide.
extension GuideStrings on L10n {
  String get guideHeadline => t('Set up for an accurate reading', 'নির্ভুল মাপের জন্য সেটআপ');
  String get guideLead => t(
        'A few minutes of setup makes the biggest difference. Follow the diagram and tick off the checklist before you start.',
        'কয়েক মিনিটের ঠিকঠাক সেটআপই সবচেয়ে বড় পার্থক্য গড়ে। শুরুর আগে ডায়াগ্রাম মেনে চেকলিস্টটি মিলিয়ে নিন।',
      );
  String get guideSport => t('Sport', 'খেলা');
  String get guideCameraPosition => t('Camera position', 'ক্যামেরার অবস্থান');
  String get guideSideOn => t('Side-on (best)', 'পাশ থেকে (সেরা)');
  String guideConfinedMode(Sport sport) =>
      sport.isCricket ? t('Indoor nets', 'ইনডোর নেট') : t('Tight space', 'কম জায়গায়');

  /// Recommended perpendicular camera distance, per sport.
  String guideDistance(Sport sport) =>
      sport.isCricket ? t('15–25 m', '১৫–২৫ মি') : t('10–20 m', '১০–২০ মি');
  String guideDistanceValue(Sport sport) => sport.isCricket ? '15–25' : '10–20';

  String guideSideOnCaption(Sport sport) => t(
        "Phone ${guideDistance(sport)} from the ball's path, square to it, at about waist height. Both marks and the whole flight inside the frame.",
        'ফোনটি বলের পথ থেকে ${guideDistance(sport)} দূরে, পথের সঙ্গে সমকোণে, মোটামুটি কোমর-উচ্চতায়। দুটি চিহ্ন আর পুরো উড়ান ফ্রেমের ভেতরে।',
      );
  String guideConfinedCaption(Sport sport) => t(
        "Behind and to the side of the ${sport.isCricket ? "bowler's end" : 'start'}, as far back as you can, so the path runs across the screen and not straight away from you.",
        '${sport.isCricket ? 'বোলারের প্রান্তের' : 'শুরুর জায়গার'} পেছনে ও একপাশে, যতটা পারা যায় দূরে, যাতে পথটি স্ক্রিনজুড়ে আড়াআড়ি থাকে, সোজা দূরে চলে না যায়।',
      );

  // Diagram labels.
  String get guideLabelPhone => t('Phone', 'ফোন');
  String get guideLabelNet => t('Net', 'নেট');
  String get guideLabelBowler => t('Bowler', 'বোলার');
  String get guideLabelBatter => t('Batter', 'ব্যাটার');
  String get guideLabelKicker => t('Kicker', 'কিকার');
  String get guideLabelGoal => t('Goal', 'গোল');
  String get guideLabelThrower => t('Thrower', 'থ্রোয়ার');
  String get guideLabelTarget => t('Target', 'লক্ষ্য');
  String get guideLabelStart => t('Start', 'শুরু');
  String get guideLabelEnd => t('End', 'শেষ');
  String get guideLabelYourDistance => t('your distance', 'আপনার দূরত্ব');
  String guideMeters(String meters) => t('$meters m', '${digits(meters)} মি');

  // Key numbers.
  String get guideKeyDistance => t('Distance', 'দূরত্ব');
  String get guideKeyHeight => t('Height', 'উচ্চতা');
  String get guideKeyFrameRate => t('Frame rate', 'ফ্রেম রেট');

  // Checklist.
  String get guideChecklist => t('Before you start', 'শুরুর আগে');
  String guideChecklistProgress(int done, int total) => done >= total
      ? t('All set. Good luck!', 'সব প্রস্তুত। শুভকামনা!')
      : t('$done of $total ready', '${digits('$total')}টির মধ্যে ${digits('$done')}টি প্রস্তুত');
  String get guideCheckTripod => t('Tripod or a firm stand', 'ট্রাইপড বা শক্ত কোনো স্ট্যান্ড');
  String get guideCheckTripodBody => t(
        'The phone must not move at all. If it shifts after calibrating, every distance is wrong.',
        'ফোন একটুও নড়বে না। ক্যালিব্রেশনের পর সরে গেলে সব দূরত্বই ভুল হয়ে যায়।',
      );
  String get guideCheckLandscape => t('Landscape', 'আড়াআড়ি (ল্যান্ডস্কেপ)');
  String get guideCheckLandscapeBody =>
      t('Turn the phone sideways so the whole flight fits across the screen.', 'ফোনটি আড়াআড়ি ঘোরান, যাতে পুরো উড়ান স্ক্রিনজুড়ে আঁটে।');
  String get guideCheckLevel => t('Level, not tilted', 'সোজা, কাত নয়');
  String get guideCheckLevelBody => t(
        'Keep the horizon straight. The live screen shows a level indicator.',
        'দিগন্তরেখা সোজা রাখুন। লাইভ স্ক্রিনে লেভেল নির্দেশক দেখায়।',
      );
  String get guideCheckPath => t('Whole path in view', 'পুরো পথ ফ্রেমে');
  String get guideCheckPathBody => t(
        'From release to the far mark, with a little room on both sides.',
        'রিলিজ থেকে দূরের চিহ্ন পর্যন্ত, দুই পাশে একটু বাড়তি জায়গাসহ।',
      );
  String get guideCheckLight => t('Good light', 'ভালো আলো');
  String get guideCheckLightBody => t(
        'Daylight or bright floodlights. Do not film into the sun.',
        'দিনের আলো বা উজ্জ্বল ফ্লাডলাইট। সূর্যের দিকে মুখ করে ভিডিও করবেন না।',
      );
  String get guideCheckBackground => t('Calm background', 'শান্ত পটভূমি');
  String get guideCheckBackgroundBody => t(
        "Avoid people walking or trees moving right behind the ball's path.",
        'বলের পথের ঠিক পেছনে লোকজনের হাঁটাচলা বা গাছের নড়াচড়া এড়িয়ে চলুন।',
      );
  String get guideCheckCalibrate => t('Calibrate on ground points', 'মাটির বিন্দুতে ক্যালিব্রেট');
  String guideCheckCalibrateBody(String marks) => t(
        "Tap points on the ground right on the ball's line: $marks.",
        'বলের লাইনের ঠিক ওপরে মাটির বিন্দুতে ট্যাপ করুন: $marks।',
      );
  String get guideCheckFarther => t('Stand farther, zoom in', 'দূরে বসান, জুম করুন');
  String get guideCheckFartherBody => t(
        'From farther away, a ball passing off the marked line causes less error. Zoom in to fill the frame.',
        'দূর থেকে মাপলে বল চিহ্নিত রেখা থেকে সরে গেলেও ত্রুটি কম হয়। জুম করে ফ্রেম ভরিয়ে নিন।',
      );

  // Indoor nets.
  String guideConfinedTitle(Sport sport) =>
      sport.isCricket ? t('Indoor nets', 'ইনডোর নেট') : t('Indoors or tight spaces', 'ঘরের ভেতরে বা কম জায়গায়');
  String guideNetsPosition(Sport sport) => sport.isCricket
      ? t(
          "Nets are narrow: put the phone behind and to the side of the bowler's end, as far back as the net allows, so the pitch runs across the screen.",
          'নেট সরু: ফোনটি বোলারের প্রান্তের পেছনে ও একপাশে, নেট যতটা দেয় ততটা দূরে রাখুন, যাতে পিচ স্ক্রিনজুড়ে আড়াআড়ি থাকে।',
        )
      : t(
          'Without room to stand side-on, put the phone behind and to the side of the start, as far back as you can, so the path runs across the screen.',
          'পাশে দাঁড়ানোর জায়গা না থাকলে ফোনটি শুরুর জায়গার পেছনে ও একপাশে, যতটা পারা যায় দূরে রাখুন, যাতে পথটি স্ক্রিনজুড়ে আড়াআড়ি থাকে।',
        );
  String get guideNetsAngle => t(
        'Keep the path within about 35° of horizontal on screen; the app warns you when it is steeper.',
        'স্ক্রিনে বলের পথ আনুভূমিক থেকে মোটামুটি ৩৫°-এর মধ্যে রাখুন; বেশি খাড়া হলে অ্যাপ সতর্ক করে দেবে।',
      );
  String get guideNetsLighting => t(
        'Choose Indoor lighting in Settings: lamps flicker, and a very short shutter would make the picture pulse.',
        'সেটিংসে ঘরের ভেতরের আলো বেছে নিন: বাতি কাঁপে, খুব দ্রুত শাটারে ছবি দপদপ করবে।',
      );
  String get guideNetsMesh => t(
        'Film from outside the net if you can. Mesh close to the lens confuses the ball detection.',
        'সম্ভব হলে নেটের বাইরে থেকে ভিডিও করুন। লেন্সের কাছে জাল থাকলে বল শনাক্তে সমস্যা হয়।',
      );
  String get guideNetsExpect => t(
        'Expect a wider margin than side-on outdoors. For a precise number, use slow-motion video.',
        'বাইরে পাশ থেকে মাপার চেয়ে ত্রুটির সীমা বড় হতে পারে। নিখুঁত মাপের জন্য স্লো-মোশন ভিডিও ব্যবহার করুন।',
      );

  // Frame rate table.
  String get guideFpsTitle => t('Frame rate and accuracy', 'ফ্রেম রেট ও নির্ভুলতা');
  String get guideFpsMethod => t('Method', 'পদ্ধতি');
  String get guideFpsSeen => t('Ball seen in', 'বল ধরা পড়ে');
  String get guideFpsExpected => t('Expected', 'প্রত্যাশিত');
  String guideFpsLive(int fps) => t('Live, $fps fps', 'লাইভ, ${digits('$fps')} fps');
  String guideFpsSlowMotion(int fps) => t('Slow motion, $fps fps', 'স্লো-মোশন, ${digits('$fps')} fps');
  String guideFrames(int n) => t('≈ $n frames', '≈ ${digits('$n')} ফ্রেম');
  String guideFpsNote(String distance, String speed) => t(
        'Frames while the ball covers $distance at $speed. Expected ranges assume a good side-on tripod setup; they come from simulation tests and published studies, not a guarantee. Every result shows its own ± margin.',
        '$speed স্পিডে $distance পেরোতে বল যতগুলো ফ্রেমে ধরা পড়ে। প্রত্যাশিত সীমা ধরে নেয় পাশ থেকে ট্রাইপডে ভালো সেটআপ; এগুলো সিমুলেশন পরীক্ষা ও প্রকাশিত গবেষণা থেকে নেওয়া, কোনো নিশ্চয়তা নয়। প্রতিটি ফলাফলে তার নিজের ± সীমা দেখানো হয়।',
      );

  // Slow-motion method.
  String get guideSlowMotionTitle => t('The slow-motion method', 'স্লো-মোশন পদ্ধতি');
  String get guideSlowStep1 => t('Set up as for live', 'লাইভের মতোই সেটআপ');
  String get guideSlowStep1Body => t('Tripod, side-on, both marks in view.', 'ট্রাইপড, পাশ থেকে, দুটি চিহ্নই ফ্রেমে।');
  String get guideSlowStep2 => t('Record in slow motion', 'স্লো-মোশনে রেকর্ড করুন');
  String get guideSlowStep2Body => t(
        "Use your camera app's Slow motion mode at 240 fps, or the highest real rate it offers.",
        'ক্যামেরা অ্যাপের স্লো-মোশন মোডে ২৪০ fps-এ, বা সর্বোচ্চ আসল রেটে রেকর্ড করুন।',
      );
  String get guideSlowStep3 => t('Pick the clip', 'ক্লিপ বেছে নিন');
  String get guideSlowStep3Body => t(
        'Open Slow-motion video on the home screen and choose the recording.',
        'হোম স্ক্রিনে স্লো-মোশন ভিডিও খুলে রেকর্ডিংটি বেছে নিন।',
      );
  String get guideSlowStep4 => t('Check the frame rate', 'ফ্রেম রেট যাচাই করুন');
  String get guideSlowStep4Body => t(
        'The app reads it from the video, or asks you when the file does not say.',
        'অ্যাপটি ভিডিও থেকে তা পড়ে নেয়; ফাইলে না থাকলে আপনাকে জিজ্ঞেস করে।',
      );
  String get guideSlowStep5 => t('Mark and choose frames', 'চিহ্ন দিন, ফ্রেম বাছুন');
  String get guideSlowStep5Body => t(
        'Tap the two ground marks on a frame, then pick the frames from release to the far mark.',
        'একটি ফ্রেমে মাটির দুটি চিহ্নে ট্যাপ করুন, তারপর রিলিজ থেকে দূরের চিহ্ন পর্যন্ত ফ্রেম বেছে নিন।',
      );
  String get guideSlowStep6 => t('Analyse', 'বিশ্লেষণ করুন');
  String get guideSlowStep6Body => t(
        'The ball is tracked frame by frame and the speed is shown with its ± margin.',
        'বলটি ফ্রেম ধরে ধরে ট্র্যাক করা হয় এবং স্পিড তার ± সীমাসহ দেখানো হয়।',
      );

  String get guideAccuracyLink => t('Accuracy and limitations', 'নির্ভুলতা ও সীমাবদ্ধতা');
  String get guideAccuracyLinkBody => t(
        'How the speed is measured, what affects it and how to check it against a radar.',
        'স্পিড কীভাবে মাপা হয়, কী তাতে প্রভাব ফেলে এবং রাডারের সঙ্গে কীভাবে মিলিয়ে দেখবেন।',
      );
}
