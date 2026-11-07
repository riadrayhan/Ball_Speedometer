import '../../core/l10n.dart';
import '../../models/calibration.dart';
import '../../models/sport.dart';
import '../../state/live_session_controller.dart';

/// Strings of the live camera screen.
extension LiveStrings on L10n {
  // ------------------------------------------------------------- status line

  String get liveStartingCamera => t('Starting camera…', 'ক্যামেরা চালু হচ্ছে…');

  String liveReady(Sport sport) => switch (sport) {
        Sport.cricketBowling => t('Ready — bowl when set', 'প্রস্তুত — এবার বল করুন'),
        Sport.cricketThrow => t('Ready — throw when set', 'প্রস্তুত — এবার থ্রো করুন'),
        Sport.footballKick => t('Ready — kick when set', 'প্রস্তুত — এবার কিক নিন'),
        Sport.custom => t('Ready — go when set', 'প্রস্তুত — এবার শুরু করুন'),
      };

  String get liveTracking => t('Tracking…', 'বল ট্র্যাক হচ্ছে…');
  String liveSavedResult(String speed) => t('Saved · $speed', 'সংরক্ষিত · $speed');
  String get liveHoldStill => t('Hold the phone still', 'ফোনটি স্থির রাখুন');
  String get liveTooDark => t('Too dark: find more light', 'আলো খুব কম: আরও আলোতে যান');
  String get liveLowFps => t(
        'Low frame rate: fast balls are less precise',
        'ফ্রেম রেট কম: দ্রুত বলের মাপ কম নির্ভুল হবে',
      );
  String get liveUnreadable => t(
        'That one could not be read. Try again.',
        'এটি পড়া যায়নি। আবার চেষ্টা করুন।',
      );
  String get liveZoomCleared => t(
        'Zoom changed: tap the marks again',
        'জুম বদলেছে: চিহ্নগুলোতে আবার ট্যাপ করুন',
      );
  String get liveLayoutCleared => t(
        'The view changed shape: tap the marks again',
        'দৃশ্যের আকার বদলেছে: চিহ্নগুলোতে আবার ট্যাপ করুন',
      );
  String get liveCalibrationRestored => t(
        'Setup restored. Recalibrate if the phone moved.',
        'আগের সেটআপ ফিরিয়ে আনা হয়েছে। ফোন নড়ে থাকলে আবার ক্যালিব্রেট করুন।',
      );
  String get liveCalibrationLost => t(
        'The setup could not be restored: confirm the marks again',
        'সেটআপ ফিরিয়ে আনা যায়নি: চিহ্নগুলো আবার নিশ্চিত করুন',
      );
  String get liveNotMeasuredPrefix => t('Not measured', 'মাপা যায়নি');

  // ---------------------------------------------------------------- top bar

  String get liveDemoBadge => t('DEMO', 'ডেমো');
  String get liveDemoSemantics => t(
        'Demo mode: simulated camera, not a real measurement',
        'ডেমো মোড: কৃত্রিম ক্যামেরা, আসল মাপ নয়',
      );
  String get liveCameraOptions => t('Camera options', 'ক্যামেরা অপশন');
  String get liveSteady => t('Steady', 'স্থির');
  String get liveShaking => t('Shaking', 'নড়ছে');
  String get liveShutterAuto => t('Auto', 'অটো');
  String liveStatusSemantics(String light, String steady) =>
      t('Camera: $light, $steady', 'ক্যামেরা: $light, $steady');
  String get liveLightGood => t('Good light', 'আলো ভালো');
  String get liveLightLow => t('Low light', 'আলো কম');
  String get liveLightTooDark => t('Too dark', 'খুব অন্ধকার');
  String get liveTorchOn => t('Turn flash on', 'ফ্ল্যাশ চালু করুন');
  String get liveTorchOff => t('Turn flash off', 'ফ্ল্যাশ বন্ধ করুন');
  String livePlayerChipSemantics(String name) =>
      t('Player: $name. Change player', 'খেলোয়াড়: $name। খেলোয়াড় বদলান');
  String get liveChoosePlayer => t('Choose player', 'খেলোয়াড় বাছাই করুন');

  // ------------------------------------------------------------------ panel

  String get liveGaugeReady => t('READY', 'প্রস্তুত');
  String get liveGaugeTracking => t('TRACKING', 'ট্র্যাকিং');
  String get liveGaugeCalibrate => t('CALIBRATE', 'ক্যালিব্রেট');
  String get liveMarginPlaceholder => t(
        'Each result shows its ± margin',
        'প্রতিটি ফলাফলে ± ত্রুটির সীমা দেখানো হবে',
      );
  String get liveLast5 => t('LAST 5', 'শেষ ৫টি');

  String liveCountLabel(Sport sport) => switch (sport) {
        Sport.cricketBowling => t('Balls', 'বল'),
        Sport.cricketThrow => t('Throws', 'থ্রো'),
        Sport.footballKick => t('Kicks', 'কিক'),
        Sport.custom => t('Shots', 'শট'),
      };

  String get liveCollapsePanel => t('Hide speed panel', 'স্পিড প্যানেল লুকান');
  String get liveExpandPanel => t('Show speed panel', 'স্পিড প্যানেল দেখান');
  String get liveOpenSession => t('Open this session’s results', 'এই সেশনের ফলাফল দেখুন');
  String get liveNoResultsYet => t('No results yet', 'এখনও কোনো ফলাফল নেই');

  // ----------------------------------------------------------------- result

  String get liveTagPlayer => t('Tag player', 'খেলোয়াড় যুক্ত করুন');
  String get liveDiscard => t('Discard', 'বাদ দিন');
  String get liveDiscarded => t('Result discarded', 'ফলাফল বাদ দেওয়া হয়েছে');
  String get liveRecalibrate => t('Recalibrate', 'আবার ক্যালিব্রেট');
  String get liveSession => t('This session', 'এই সেশন');
  String liveTaggedAs(String name) => t('Tagged: $name', 'যুক্ত হয়েছে: $name');
  String get liveTagCleared => t('Player removed from the result', 'ফলাফল থেকে খেলোয়াড় সরানো হয়েছে');

  // ------------------------------------------------------------ calibration

  String liveStepOf(int step, int total) => t('STEP $step OF $total', 'ধাপ ${digits('$step')}/${digits('$total')}');
  String get liveStepCheck => t('CHECK AND CONFIRM', 'যাচাই করে নিশ্চিত করুন');
  String get liveFineTuneHint => t(
        'Drag the handles until each ring sits exactly on its mark, then confirm',
        'হ্যান্ডেল টেনে প্রতিটি রিং ঠিক চিহ্নের ওপর বসান, তারপর নিশ্চিত করুন',
      );
  String get liveFrameTip => t(
        'Zoom so both marks are in view and keep the phone still',
        'দুটি চিহ্নই যেন দেখা যায় এমনভাবে জুম করুন এবং ফোন স্থির রাখুন',
      );
  String get liveSetupTips => t('Setup tips', 'সেটআপ টিপস');
  String get liveUseLastSetup => t('Use last setup', 'আগের সেটআপ ব্যবহার করুন');
  String get liveUndoMark => t('Remove last mark', 'শেষ চিহ্নটি সরান');
  String get liveCancelRecalibration => t('Keep previous setup', 'আগের সেটআপ রাখুন');
  String get liveZoom => t('Zoom', 'জুম');
  String liveLevelSemantics(String roll, bool level) => level
      ? t('Phone is level, tilt $roll', 'ফোন সমান আছে, হেলানো $roll')
      : t('Phone is tilted $roll. Straighten it', 'ফোন $roll হেলানো। সোজা করুন');
  String get liveDistanceTitle => t('Distance between the marks', 'চিহ্ন দুটির মধ্যে দূরত্ব');
  String liveDistanceHelp(String min, String max) => t(
        'Measured along the ground, in metres ($min–$max)',
        'মাটি বরাবর মাপা, মিটারে ($min–$max)',
      );
  String get liveDistanceInvalid => t('Enter a distance in this range', 'এই সীমার মধ্যে দূরত্ব লিখুন');
  String get liveEditDistance => t('Edit distance', 'দূরত্ব বদলান');
  String get liveCalibrationPreset => t('Calibration distance', 'ক্যালিব্রেশনের দূরত্ব');
  String liveMarkerSemantics(int index, String meters) =>
      t('Mark ${index + 1} at $meters. Drag to adjust', 'চিহ্ন ${digits('${index + 1}')}, $meters। সরাতে টেনে আনুন');
  String get liveTapAreaSemantics => t('Camera view. Tap a ground mark', 'ক্যামেরার দৃশ্য। মাটির চিহ্নে ট্যাপ করুন');

  /// Short, actionable headline for a calibration error code.
  String liveCalibrationErrorTitle(String code) => switch (code) {
        CalibrationErrors.tooFewPoints => t('Tap both marks first', 'আগে দুটি চিহ্নেই ট্যাপ করুন'),
        CalibrationErrors.pointsTooClose => t(
            'The marks are too close: zoom in or use marks further apart',
            'চিহ্ন দুটি খুব কাছে: জুম করুন বা আরও দূরের চিহ্ন নিন',
          ),
        CalibrationErrors.duplicateDistance => t(
            'Each mark needs its own distance',
            'প্রতিটি চিহ্নের আলাদা দূরত্ব দরকার',
          ),
        CalibrationErrors.nonMonotonic => t(
            'Tap the start mark first, then the end mark',
            'আগে শুরুর চিহ্নে, পরে শেষের চিহ্নে ট্যাপ করুন',
          ),
        CalibrationErrors.axisTooVertical => t(
            'Move the phone to the side of the pitch',
            'ফোনটি পিচের পাশে সরিয়ে রাখুন',
          ),
        CalibrationErrors.noFrame => t(
            'The camera is still starting: try again in a second',
            'ক্যামেরা এখনও চালু হচ্ছে: এক সেকেন্ড পরে আবার চেষ্টা করুন',
          ),
        _ => t('Calibration failed: place the marks again', 'ক্যালিব্রেশন হয়নি: চিহ্নগুলো আবার বসান'),
      };

  /// Short, actionable text for a calibration warning code.
  String liveCalibrationWarning(String code) => switch (code) {
        CalibrationWarnings.ballTooSmall => t('Ball looks tiny: move closer or zoom in', 'বল খুব ছোট দেখাচ্ছে: কাছে আসুন বা জুম করুন'),
        CalibrationWarnings.steepAxis => t(
            'The path is tilted: film the pitch side-on',
            'পথটি হেলানো: পিচের ঠিক পাশ থেকে ভিডিও করুন',
          ),
        CalibrationWarnings.shortBaseline => t(
            'The marks span little of the view: zoom in or use marks further apart',
            'চিহ্নগুলো দৃশ্যের অল্প জায়গা জুড়ে: জুম করুন বা আরও দূরের চিহ্ন নিন',
          ),
        _ => CalibrationWarnings.message(code, this),
      };

  // --------------------------------------------------------------- summary

  String get liveCalibrated => t('Calibrated', 'ক্যালিব্রেশন সম্পন্ন');
  String liveBallSize(String px) => t('Ball ≈ $px px', 'বল ≈ $px পিক্সেল');
  String livePathTilt(String degrees) => t('Path tilt $degrees', 'পথের হেলানো $degrees');

  String liveVerdict(BallSizeVerdict verdict) => switch (verdict) {
        BallSizeVerdict.poor => t('Too small', 'খুব ছোট'),
        BallSizeVerdict.fair => t('Usable', 'চলবে'),
        BallSizeVerdict.good => t('Good', 'ভালো'),
      };

  String get liveDismiss => t('Dismiss', 'বন্ধ করুন');

  // ------------------------------------------------------------- permission

  String get livePermissionTitle => t('Camera access needed', 'ক্যামেরার অনুমতি দরকার');
  String get livePermissionBody => t(
        'Ball Speedometer tracks the ball with your camera. Frames are analysed on this phone only; nothing is recorded or uploaded.',
        'বল স্পিডোমিটার ক্যামেরা দিয়ে বল ট্র্যাক করে। ছবি শুধু এই ফোনেই বিশ্লেষণ হয়; কিছুই রেকর্ড বা আপলোড হয় না।',
      );
  String get livePermissionBlockedBody => t(
        'Camera access is turned off for this app. Open the settings, allow the camera, then come back.',
        'এই অ্যাপের জন্য ক্যামেরার অনুমতি বন্ধ আছে। সেটিংস খুলে ক্যামেরার অনুমতি দিন, তারপর ফিরে আসুন।',
      );
  String get liveAllowCamera => t('Allow camera', 'ক্যামেরার অনুমতি দিন');
  String get liveOpenSettings => t('Open settings', 'সেটিংস খুলুন');

  // ------------------------------------------------------------ camera error

  String get liveCameraErrorTitle => t('Camera unavailable', 'ক্যামেরা চালু করা যায়নি');

  String liveCameraErrorBody(String code) => switch (code) {
        'cameraInUse' || 'maxCamerasInUse' => t(
            'Another app is using the camera. Close it, then try again.',
            'অন্য একটি অ্যাপ ক্যামেরা ব্যবহার করছে। সেটি বন্ধ করে আবার চেষ্টা করুন।',
          ),
        'cameraDisabled' => t(
            'The camera is disabled on this phone by a setting or policy.',
            'কোনো সেটিং বা নীতির কারণে এই ফোনে ক্যামেরা বন্ধ আছে।',
          ),
        'doNotDisturb' => t(
            'Do Not Disturb is blocking the camera. Turn it off, then try again.',
            '"বিরক্ত করবেন না" মোড ক্যামেরা আটকে রেখেছে। সেটি বন্ধ করে আবার চেষ্টা করুন।',
          ),
        'noCamera' => t('This phone has no back camera.', 'এই ফোনে পেছনের ক্যামেরা নেই।'),
        'unavailable' => t(
            'The live camera is not available on this device. Demo mode still works.',
            'এই ডিভাইসে লাইভ ক্যামেরা নেই। ডেমো মোড তবুও চলবে।',
          ),
        LiveCameraError.interrupted || 'cameraRemoved' || 'cameraRecoverableError' => t(
            'The camera was interrupted.',
            'ক্যামেরা হঠাৎ বন্ধ হয়ে গেছে।',
          ),
        _ => t('The camera could not be started.', 'ক্যামেরা চালু করা যায়নি।'),
      };

  String liveErrorCode(String code) => t('Code: $code', 'কোড: $code');

  // ---------------------------------------------------------- camera options

  String get liveActualCamera => t('Camera now', 'ক্যামেরা এখন');
  String get liveResolution => t('Resolution', 'রেজোলিউশন');
  String get liveLighting => t('Light', 'আলো');
  String get liveOutdoor => t('Outdoor', 'বাইরে');
  String get liveIndoor => t('Indoor', 'ঘরের ভেতরে');
  String get liveMotionFreeze => t('Motion-freeze shutter', 'মোশন-ফ্রিজ শাটার');
  String get liveMotionFreezeHelp => t(
        'A short shutter keeps the ball sharp in daylight',
        'ছোট শাটারে দিনের আলোয় বল পরিষ্কার দেখা যায়',
      );
  String get liveMotionFreezeIndoor => t(
        'Off indoors: lights flicker at short shutter speeds',
        'ঘরের ভেতরে বন্ধ থাকে: ছোট শাটারে বাতি ঝিলমিল করে',
      );
  String get liveSensitivity => t('Detection sensitivity', 'শনাক্ত করার সংবেদনশীলতা');
  String get liveSensitivityLow => t('Strict', 'কড়া');
  String get liveSensitivityHigh => t('Sensitive', 'সংবেদনশীল');
  String get liveSensitivityHelp => t(
        'Higher finds faint balls but may react to other movement',
        'বেশি হলে অস্পষ্ট বলও ধরা পড়ে, তবে অন্য নড়াচড়াতেও সাড়া দিতে পারে',
      );
  String get liveShowTrack => t('Show ball track', 'বলের ট্র্যাক দেখান');
  String get liveRemeter => t('Re-measure exposure', 'আবার এক্সপোজার মাপুন');
  String get liveRestartNote => t(
        'Changing these restarts the camera; your marks are kept.',
        'এগুলো বদলালে ক্যামেরা আবার চালু হবে; আপনার চিহ্নগুলো থেকে যাবে।',
      );
  String get liveManualExposure => t('Manual exposure', 'ম্যানুয়াল এক্সপোজার');
  String get liveAutoExposure => t('Auto exposure', 'অটো এক্সপোজার');

  // ----------------------------------------------------------------- players

  String get livePlayerNameHint => t('Player name', 'খেলোয়াড়ের নাম');
  String get livePlayerExists => t('That name is already in the list', 'এই নামটি তালিকায় আছে');
}
