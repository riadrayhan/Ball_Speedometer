import '../../core/l10n.dart';
import '../../models/sport.dart';
import '../../models/video_info.dart';
import '../../state/video_analysis_controller.dart';

/// Strings of the slow-motion video analysis feature.
extension VideoStrings on L10n {
  // ------------------------------------------------------------------ intro
  String get videoIntroTitle => t('Measure from a slow-motion video', 'স্লো-মোশন ভিডিও থেকে গতি মাপুন');

  String get videoIntroSubtitle => t(
        'The most accurate mode. With a 240 fps clip and careful marking, expect about ±1–2 %.',
        'সবচেয়ে নির্ভুল মোড। ২৪০ fps-এর ক্লিপে সাবধানে চিহ্ন দিলে প্রায় ±১–২ % এর মধ্যে ফল আশা করতে পারেন।',
      );

  String get videoHowToRecord => t('How to record', 'কীভাবে রেকর্ড করবেন');

  String get videoRecordStep1Title => t("Use your camera's Slow-motion mode", 'ক্যামেরার স্লো-মোশন মোড চালু করুন');

  String get videoRecordStep1Body => t(
        'Choose the highest rate your phone offers: 240 fps is ideal, 120 fps is good.',
        'ফোনে সবচেয়ে বেশি যত fps আছে সেটি বেছে নিন: ২৪০ fps সবচেয়ে ভালো, ১২০ fps-ও চলবে।',
      );

  String get videoRecordStep2Title => t('Keep the phone still, side-on', 'ফোন স্থির রাখুন, পাশ থেকে');

  String get videoRecordStep2Body => t(
        "Use a tripod or prop the phone up so the ball's path runs across the screen and both creases or marks are in view.",
        'ট্রাইপড ব্যবহার করুন বা ফোনটি কোথাও স্থির করে রাখুন, যাতে বলের পথ স্ক্রিনের এপাশ-ওপাশ জুড়ে থাকে আর দুই ক্রিজ বা চিহ্নই দেখা যায়।',
      );

  String get videoRecordStep3Title => t('Keep the original clip', 'আসল ক্লিপটিই রাখুন');

  String get videoRecordStep3Body => t(
        'Trimming, editing or sending the clip on WhatsApp or Messenger can remove its slow-motion information.',
        'ক্লিপ কাটলে, এডিট করলে বা হোয়াটসঅ্যাপ/মেসেঞ্জারে পাঠালে এর স্লো-মোশনের তথ্য মুছে যেতে পারে।',
      );

  String get videoRecordStep4Title => t('Choose it here', 'এখানে বেছে নিন');

  String get videoRecordStep4Body => t(
        'Confirm the frame rate, then let the app find the ball or mark the frames yourself.',
        'ফ্রেম রেট নিশ্চিত করুন, তারপর অ্যাপকে বল খুঁজতে দিন অথবা নিজেই ফ্রেম চিহ্নিত করুন।',
      );

  String get videoChooseVideo => t('Choose a video', 'ভিডিও বেছে নিন');

  String get videoChooseAnother => t('Choose another video', 'অন্য ভিডিও বেছে নিন');

  String get videoPrivacyNote => t(
        'The video stays on your phone. Nothing is uploaded.',
        'ভিডিওটি আপনার ফোনেই থাকে। কিছুই আপলোড হয় না।',
      );

  String get videoOpening => t('Opening the video…', 'ভিডিও খোলা হচ্ছে…');

  String videoPickError(String code) => switch (code) {
        'photo_access_denied' || 'video_access_denied' => t(
            'Allow access to your videos to choose a clip.',
            'ক্লিপ বেছে নিতে ভিডিও দেখার অনুমতি দিন।',
          ),
        _ => t('The gallery could not be opened. Please try again.', 'গ্যালারি খোলা যায়নি। আবার চেষ্টা করুন।'),
      };

  String get videoOpenFailedTitle => t("Couldn't open the video", 'ভিডিও খোলা যায়নি');

  String videoOpenError(String? code) => switch (code) {
        'unavailable' => t(
            'Video analysis is not available on this device.',
            'এই ডিভাইসে ভিডিও বিশ্লেষণ করা যাচ্ছে না।',
          ),
        VideoErrorCodes.tooShort => t('This clip is too short to analyse.', 'ক্লিপটি বিশ্লেষণের জন্য খুব ছোট।'),
        _ => t(
            'Try the original clip from your camera app.',
            'ক্যামেরা অ্যাপের আসল ক্লিপটি দিয়ে চেষ্টা করুন।',
          ),
      };

  String get videoUnsupportedTitle => t('Android 9 or newer needed', 'Android 9 বা নতুন সংস্করণ প্রয়োজন');

  String get videoUnsupportedMessage => t(
        'Frame-by-frame video analysis needs Android 9 (Pie) or newer. You can still measure with the live camera.',
        'ফ্রেম ধরে ধরে ভিডিও বিশ্লেষণের জন্য Android 9 (Pie) বা নতুন সংস্করণ লাগে। তবে লাইভ ক্যামেরা দিয়ে এখনও মাপতে পারবেন।',
      );

  // ----------------------------------------------------------------- viewer
  String videoFrameSemantics(int index) => t('Video frame $index', 'ভিডিও ফ্রেম ${digits('$index')}');

  String get videoTapToMarkSemantics => t('Tap to place a ground mark', 'মাটির চিহ্ন বসাতে ট্যাপ করুন');

  String get videoFrameError => t("This frame couldn't be loaded.", 'এই ফ্রেমটি লোড করা যায়নি।');

  String get videoResetZoom => t('Reset zoom', 'জুম আগের মতো করুন');

  String get videoFpsUnconfirmedBadge => t('Check fps', 'fps দেখুন');

  // --------------------------------------------------------------- scrubber
  String videoFrameOf(int index, int last) =>
      t('Frame $index / $last', 'ফ্রেম ${digits('$index')} / ${digits('$last')}');

  String get videoRealTime => t('Real time', 'আসল সময়');

  String get videoScrubberLabel => t('Frame position', 'ফ্রেমের অবস্থান');

  String get videoBack10 => t('Back 10 frames', '১০ ফ্রেম পেছনে');

  String get videoPreviousFrame => t('Previous frame (hold to repeat)', 'আগের ফ্রেম (ধরে রাখলে চলতে থাকবে)');

  String get videoNextFrame => t('Next frame (hold to repeat)', 'পরের ফ্রেম (ধরে রাখলে চলতে থাকবে)');

  String get videoForward10 => t('Forward 10 frames', '১০ ফ্রেম সামনে');

  String get videoPlaySlowly => t('Play slowly', 'ধীরে চালান');

  String get videoPausePreview => t('Pause', 'থামান');

  String videoPlaybackRate(String rate) => t('Preview speed: $rate of real time', 'প্রিভিউয়ের গতি: আসল সময়ের $rate');

  String videoRateLabel(double rate) {
    final int denominator = (1 / rate).round();
    return digits('1/$denominator×');
  }

  // ------------------------------------------------------------ capture fps
  String get videoFpsTitle => t('Recording frame rate', 'রেকর্ডিংয়ের ফ্রেম রেট');

  String get videoFpsWhy => t(
        'The speed depends directly on this number: a wrong rate gives a wrong speed.',
        'গতি সরাসরি এই সংখ্যার ওপর নির্ভর করে: রেট ভুল হলে গতিও ভুল আসবে।',
      );

  String videoFpsFound(String fps, CaptureFpsSource? source) => t(
        'Found in the video: $fps (${videoFpsSourceLabel(source)}).',
        'ভিডিওতে পাওয়া গেছে: $fps (${videoFpsSourceLabel(source)})।',
      );

  String videoFpsSourceLabel(CaptureFpsSource? source) => switch (source) {
        CaptureFpsSource.android => t('Android camera data', 'অ্যান্ড্রয়েড ক্যামেরার তথ্য'),
        CaptureFpsSource.samsung => t('Samsung slow-motion data', 'স্যামসাং স্লো-মোশনের তথ্য'),
        CaptureFpsSource.platform || null => t('video metadata', 'ভিডিওর মেটাডেটা'),
      };

  String get videoFpsNotFound => t(
        "The video doesn't say which frame rate it was recorded at. Choose the rate you used.",
        'ভিডিওতে রেকর্ডিংয়ের ফ্রেম রেট লেখা নেই। আপনি যে রেটে রেকর্ড করেছিলেন সেটি বেছে নিন।',
      );

  String videoFileInfo(int frames, String fileFps) => t(
        'File: $frames frames, plays at $fileFps.',
        'ফাইল: ${digits('$frames')}টি ফ্রেম, $fileFps-এ চলে।',
      );

  String get videoFpsOther => t('Other…', 'অন্য…');

  String get videoFpsCustomHint => t('Frames per second, e.g. 240', 'প্রতি সেকেন্ডে ফ্রেম, যেমন ২৪০');

  String get videoFpsCustomError => t('Enter a number from 10 to 2000.', '১০ থেকে ২০০০-এর মধ্যে একটি সংখ্যা দিন।');

  String videoFpsUse(String fps) => t('Use $fps', '$fps ব্যবহার করুন');

  String get videoFpsChoose => t('Choose a frame rate', 'একটি ফ্রেম রেট বেছে নিন');

  String get videoFpsFromVideo => t('from the video', 'ভিডিও থেকে');

  String get videoFpsSetByYou => t('set by you', 'আপনার দেওয়া');

  String get videoFpsDetected => t('Detected', 'শনাক্ত');

  String videoFpsWarning(CaptureFpsWarning warning, String fileFps) => switch (warning) {
        CaptureFpsWarning.noMetadata => videoFpsNotFound,
        CaptureFpsWarning.likelyReencoded => t(
            'This clip plays at about 30 fps and has no slow-motion data, so it may have been trimmed, edited or '
                'sent through a messenger. If you recorded it in slow motion, use the original from your camera.',
            'ক্লিপটি প্রায় ৩০ fps-এ চলে এবং এতে স্লো-মোশনের কোনো তথ্য নেই; হয়তো এটি কাটা, এডিট করা বা মেসেঞ্জারে '
                'পাঠানো হয়েছে। স্লো-মোশনে রেকর্ড করে থাকলে ক্যামেরার আসল ক্লিপটি ব্যবহার করুন।',
          ),
        CaptureFpsWarning.likelyInterpolated => t(
            'Above 480 fps many phones create in-between frames artificially, so results can be less reliable.',
            '৪৮০ fps-এর বেশি হলে অনেক ফোন মাঝের ফ্রেম কৃত্রিমভাবে তৈরি করে, তাই ফল কম নির্ভরযোগ্য হতে পারে।',
          ),
        CaptureFpsWarning.belowFileRate => t(
            "This is lower than the file's own frame rate ($fileFps). Please check it.",
            'এটি ফাইলের নিজের ফ্রেম রেটের ($fileFps) চেয়ে কম। রেটটি আবার দেখুন।',
          ),
      };

  // --------------------------------------------------------- session/mode
  String get videoSportLabel => t('Sport', 'খেলা');

  String get videoChooseSport => t('Choose the sport', 'খেলা বেছে নিন');

  String get videoChange => t('Change', 'বদলান');

  String get videoModeLabel => t('Measuring method', 'মাপার পদ্ধতি');

  String get videoModeAutoHint => t(
        'The app finds the ball and fits its flight for you.',
        'অ্যাপ নিজেই বল খুঁজে তার উড়ানের পথ হিসাব করবে।',
      );

  String get videoModeManualHint => t(
        'You mark two frames over a known distance. Simple and very robust.',
        'জানা দূরত্বের দুই প্রান্তে আপনি দুটি ফ্রেম চিহ্নিত করবেন। সহজ ও খুব নির্ভরযোগ্য।',
      );

  // ------------------------------------------------------- distance picker
  String videoDistanceChip(String title, String distance) => '$title · $distance';

  String get videoDistanceTitle => t('Distance', 'দূরত্ব');

  String get videoDistanceHint => t('Metres, e.g. 17.68', 'মিটারে, যেমন ১৭.৬৮');

  String get videoDistanceError =>
      t('Enter a distance from 0.5 to 150 m.', '০.৫ থেকে ১৫০ মিটারের মধ্যে দূরত্ব দিন।');

  String get videoChangeDistance => t('Change distance', 'দূরত্ব বদলান');

  // ------------------------------------------------------------- auto mode
  String get videoAutoMarksTitle => t('Mark two points on the ground', 'মাটিতে দুটি বিন্দু চিহ্নিত করুন');

  String get videoAutoMarksIntro => t(
        'Find a frame where both marks are clearly visible, pinch to zoom if needed, then tap them in order.',
        'যে ফ্রেমে দুটি চিহ্নই পরিষ্কার দেখা যায় সেটি খুঁজুন, দরকার হলে দুই আঙুলে জুম করুন, তারপর ক্রম অনুযায়ী ট্যাপ করুন।',
      );

  String get videoAutoMarksDone => t(
        'Both marks are set. Tap near a mark to move it.',
        'দুটি চিহ্নই দেওয়া হয়েছে। সরাতে চাইলে চিহ্নের কাছে ট্যাপ করুন।',
      );

  String get videoAutoMarksLocked => t(
        'The marks are locked for this result.',
        'এই ফলাফলের জন্য চিহ্নগুলো লক করা আছে।',
      );

  String get videoMarksDistanceLabel => t('Distance between the marks', 'চিহ্ন দুটির মধ্যে দূরত্ব');

  String get videoClearMarks => t('Clear marks', 'চিহ্ন মুছুন');

  String get videoEditMarks => t('Edit marks', 'চিহ্ন বদলান');

  String get videoRangeTitle => t('Frames to analyse', 'যে ফ্রেমগুলো বিশ্লেষণ হবে');

  String videoRangeSummary(int start, int end, String seconds) => t(
        'Frames $start–$end · $seconds real time',
        'ফ্রেম ${digits('$start')}–${digits('$end')} · আসল সময় $seconds',
      );

  String get videoRangeStartHere => t('Start here', 'এখান থেকে শুরু');

  String get videoRangeEndHere => t('End here', 'এখানে শেষ');

  String get videoRangeWhole => t('Whole clip', 'পুরো ক্লিপ');

  String get videoRangeTip => t(
        'Keep just the flight, from shortly before the ball is released or struck to just after it passes the far mark. '
            'The analysis is faster and cleaner.',
        'শুধু বলের উড়ানটুকু রাখুন: বল ছাড়া বা মারার একটু আগে থেকে দূরের চিহ্ন পেরোনোর একটু পর পর্যন্ত। '
            'এতে বিশ্লেষণ দ্রুত ও পরিষ্কার হয়।',
      );

  String get videoAnalyzeTitle => t('Analyse', 'বিশ্লেষণ');

  String get videoAnalyzeButton => t('Analyse video', 'ভিডিও বিশ্লেষণ করুন');

  String get videoAnalyzeAgain => t('Analyse again', 'আবার বিশ্লেষণ করুন');

  String videoAnalyzing(String percent) => t('Analysing… $percent', 'বিশ্লেষণ চলছে… $percent');

  String get videoCancelling => t('Stopping…', 'থামানো হচ্ছে…');

  String videoAnalyzeBlocker(AnalyzeBlocker blocker) => switch (blocker) {
        AnalyzeBlocker.fpsNotConfirmed => videoNeedFps,
        AnalyzeBlocker.marksMissing => t('Tap two ground marks on the frame.', 'ফ্রেমে মাটির দুটি চিহ্নে ট্যাপ করুন।'),
        AnalyzeBlocker.distanceInvalid => t('Enter the distance between the marks.', 'চিহ্ন দুটির দূরত্ব দিন।'),
        AnalyzeBlocker.rangeTooShort => t('Choose a longer frame range.', 'আরও বড় ফ্রেম পরিসর বেছে নিন।'),
      };

  String get videoNeedFps => t('Confirm the recording frame rate first.', 'আগে রেকর্ডিংয়ের ফ্রেম রেট নিশ্চিত করুন।');

  String get videoAnalysisFailedTitle => t('No speed this time', 'এবার গতি মাপা যায়নি');

  String videoAnalysisError(String code) => switch (code) {
        VideoErrorCodes.invalidResponse || VideoErrorCodes.unknown || 'busy' => t(
            'The analysis did not return a usable result. Please try again.',
            'বিশ্লেষণ থেকে ব্যবহারযোগ্য ফল পাওয়া যায়নি। আবার চেষ্টা করুন।',
          ),
        _ => VideoAnalysisErrors.message(code, this),
      };

  String get videoTipsTitle => t('What to try', 'যা করে দেখতে পারেন');

  List<String> get videoNoBallTips => <String>[
        t('Make sure the frame range covers the whole flight.', 'ফ্রেম পরিসরে বলের পুরো উড়ান আছে কি না দেখুন।'),
        t(
          "Tap the marks on the ground, right on the ball's path.",
          'চিহ্নগুলো মাটিতে, ঠিক বলের পথের ওপর ট্যাপ করুন।',
        ),
        t(
          'Check the frame rate: it must be the rate you recorded at.',
          'ফ্রেম রেট যাচাই করুন: যে রেটে রেকর্ড করেছেন ঠিক সেটিই হতে হবে।',
        ),
        t(
          'The camera must not move during the clip; a tripod helps.',
          'ক্লিপের মধ্যে ক্যামেরা নড়া চলবে না; ট্রাইপড এতে সাহায্য করে।',
        ),
        t(
          'Raise the detection sensitivity in Settings, or use Manual mode.',
          'সেটিংসে শনাক্তকরণের সংবেদনশীলতা বাড়ান, অথবা ম্যানুয়াল মোড ব্যবহার করুন।',
        ),
      ];

  String get videoTryManual => t('Try Manual mode', 'ম্যানুয়াল মোডে চেষ্টা করুন');

  // ----------------------------------------------------------- manual mode
  String get videoManualDistanceTitle => t('Distance between the two moments', 'দুই মুহূর্তের মধ্যে দূরত্ব');

  String get videoManualFrom => t('From', 'শুরু');

  String get videoManualTo => t('To', 'শেষ');

  /// First moment for [preset], as a clause ("the ball leaves the bowler's hand").
  String videoManualFirstEvent(DistancePreset preset) => switch (preset.id) {
        DistancePreset.creasesId => t(
            "the ball leaves the bowler's hand (front foot at the popping crease)",
            'বল বোলারের হাত ছাড়ে (সামনের পা পপিং ক্রিজে)',
          ),
        DistancePreset.stumpsId => t(
            "the ball is level with the bowler's stumps",
            'বল বোলারের স্টাম্প বরাবর থাকে',
          ),
        DistancePreset.penaltyId => t('the ball is struck on the penalty spot', 'পেনাল্টি স্পটে বলে শট নেওয়া হয়'),
        DistancePreset.sixYardId => t('the ball crosses the six-yard line', 'বল ছয় গজের লাইন পার হয়'),
        _ => t('the ball passes the first mark', 'বল প্রথম চিহ্ন পার হয়'),
      };

  /// Second moment for [preset], as a clause.
  String videoManualSecondEvent(DistancePreset preset) => switch (preset.id) {
        DistancePreset.creasesId => t(
            "the ball reaches the batter's popping crease",
            'বল ব্যাটারের পপিং ক্রিজে পৌঁছায়',
          ),
        DistancePreset.stumpsId => t("the ball reaches the batter's stumps", 'বল ব্যাটারের স্টাম্পে পৌঁছায়'),
        DistancePreset.penaltyId || DistancePreset.sixYardId => t('the ball crosses the goal line', 'বল গোললাইন পার হয়'),
        _ => t('the ball passes the second mark', 'বল দ্বিতীয় চিহ্ন পার হয়'),
      };

  String get videoManualCreasesTip => t(
        "For bowling, crease to crease matches release to the batter's crease best.",
        'বোলিংয়ের ক্ষেত্রে রিলিজ থেকে ব্যাটারের ক্রিজ পর্যন্ত মাপতে ক্রিজ থেকে ক্রিজ দূরত্বটিই সবচেয়ে ভালো মেলে।',
      );

  String videoManualStartTitle(DistancePreset preset) => switch (preset.id) {
        DistancePreset.creasesId => t('Release frame', 'রিলিজের ফ্রেম'),
        DistancePreset.penaltyId => t('Kick frame', 'কিকের ফ্রেম'),
        _ => t('Start frame', 'শুরুর ফ্রেম'),
      };

  String get videoManualArrivalTitle => t('Arrival frame', 'পৌঁছানোর ফ্রেম');

  String videoManualStepTo(String event) => t(
        'Go to the frame where $event, then mark it.',
        'যে ফ্রেমে $event, সেই ফ্রেমে গিয়ে চিহ্নিত করুন।',
      );

  String get videoMarkThisFrame => t('Mark this frame', 'এই ফ্রেম চিহ্নিত করুন');

  String get videoMarkedThisFrame => t('This frame is marked', 'এই ফ্রেমটি চিহ্নিত');

  String videoMarkedAt(int frame, String time) =>
      t('Frame $frame · $time', 'ফ্রেম ${digits('$frame')} · $time');

  String videoGoToFrame(int frame) => t('Go to frame $frame', 'ফ্রেম ${digits('$frame')}-এ যান');

  String get videoNotMarkedYet => t('Not marked yet', 'এখনও চিহ্নিত হয়নি');

  String get videoClearFrames => t('Clear frames', 'ফ্রেম মুছুন');

  String videoManualSpan(int frames, String seconds) => t(
        '$frames frames apart · $seconds',
        '${digits('$frames')} ফ্রেমের ব্যবধান · $seconds',
      );

  String get videoManualTip => t(
        'Zoom in and step with ±1 to find the exact frame for each moment.',
        'জুম করে ±১ বোতাম দিয়ে প্রতিটি মুহূর্তের ঠিক ফ্রেমটি খুঁজে নিন।',
      );

  String videoManualIssue(ManualIssue issue) => switch (issue) {
        ManualIssue.fpsNotConfirmed => videoNeedFps,
        ManualIssue.distanceInvalid => t('Enter the distance.', 'দূরত্ব দিন।'),
        ManualIssue.releaseMissing => t('Mark the first moment.', 'প্রথম মুহূর্তটি চিহ্নিত করুন।'),
        ManualIssue.arrivalMissing => t('Mark the arrival.', 'পৌঁছানোর মুহূর্তটি চিহ্নিত করুন।'),
        ManualIssue.arrivalBeforeRelease => t(
            'The arrival must come after the first moment. Check the two frames.',
            'পৌঁছানোর ফ্রেমটি প্রথম ফ্রেমের পরে হতে হবে। ফ্রেম দুটি আবার দেখুন।',
          ),
        ManualIssue.tooFewFrames => t(
            'The two frames are too close together. Check the marks.',
            'ফ্রেম দুটি খুব কাছাকাছি। চিহ্নগুলো আবার দেখুন।',
          ),
      };

  // ----------------------------------------------------------------- result
  String get videoResultTitle => t('Result', 'ফলাফল');

  String get videoResultAuto => t('Auto analysis', 'অটো বিশ্লেষণ');

  String get videoResultManual => t('Manual marking', 'ম্যানুয়াল চিহ্ন');

  String get videoFrames => t('Frames', 'ফ্রেম');

  String get videoTime => t('Time', 'সময়');

  String get videoAutoHonesty => t(
        'Check that the drawn track follows the ball. The ± margin is the engine’s own estimate; it cannot catch a wrong distance or frame rate.',
        'আঁকা পথটি বলের সঙ্গে মিলছে কি না দেখুন। ± সীমাটি ইঞ্জিনের নিজস্ব হিসাব; ভুল দূরত্ব বা ফ্রেম রেট এতে ধরা পড়ে না।',
      );

  String get videoManualHonesty => t(
        'The ± margin assumes each mark could be one frame off. It cannot catch a wrong distance or frame rate.',
        'প্রতিটি চিহ্ন এক ফ্রেম এদিক-ওদিক হতে পারে ধরে ± সীমা হিসাব করা। ভুল দূরত্ব বা ফ্রেম রেট এতে ধরা পড়ে না।',
      );

  String get videoImplausible => t(
        'This speed looks unusual. Check the frames, the distance and the frame rate.',
        'এই গতিটি অস্বাভাবিক লাগছে। ফ্রেম, দূরত্ব ও ফ্রেম রেট আবার দেখুন।',
      );

  String get videoFirstTracked => t('First tracked frame', 'ট্র্যাকের প্রথম ফ্রেম');

  String get videoLastTracked => t('Last tracked frame', 'ট্র্যাকের শেষ ফ্রেম');

  String get videoSaved => t('Saved', 'সংরক্ষিত');

  String get videoSavedToHistory => t('Saved to history', 'ইতিহাসে সংরক্ষিত হয়েছে');

  String get videoView => t('View', 'দেখুন');

  String videoSavingFor(String player) => t('Saving for $player', '$player-এর নামে সংরক্ষণ হবে');

  String get videoShareFailed => t('Sharing is not available right now.', 'এখন শেয়ার করা যাচ্ছে না।');

  String get videoDiscardTitle => t('Discard this result?', 'এই ফলাফলটি বাদ দেবেন?');

  String get videoDiscardMessage => t('It has not been saved to history.', 'এটি এখনও ইতিহাসে সংরক্ষণ করা হয়নি।');

  String get videoKeep => t('Keep', 'রেখে দিন');

  String get videoDiscard => t('Discard', 'বাদ দিন');
}
