import '../../core/l10n.dart';

/// Strings of the in-app privacy policy (a summary of docs/PRIVACY_POLICY.md).
extension PrivacyStrings on L10n {
  String get privacyTitle => t('Privacy policy', 'গোপনীয়তা নীতি');
  String get privacyHeadline => t('Your data stays on your phone', 'আপনার তথ্য আপনার ফোনেই থাকে');
  String get privacyLead => t(
        'Ball Speedometer has no accounts, no analytics, no ads and no tracking. Here is exactly what it does with your data.',
        'বল স্পিডোমিটারে কোনো অ্যাকাউন্ট, অ্যানালিটিক্স, বিজ্ঞাপন বা ট্র্যাকিং নেই। আপনার তথ্য দিয়ে অ্যাপটি ঠিক কী করে, তা নিচে দেওয়া হলো।',
      );

  String get privacyOnDeviceTitle => t('Processed on your phone only', 'শুধু আপনার ফোনেই প্রক্রিয়া হয়');
  String get privacyOnDeviceBody => t(
        'Camera frames are analysed in memory, one at a time, and discarded within a fraction of a second. The live camera never saves photos or videos, and no camera image ever leaves your device.',
        'ক্যামেরার ফ্রেমগুলো মেমরিতে একটি একটি করে বিশ্লেষণ হয় এবং এক সেকেন্ডেরও কম সময়ে মুছে যায়। লাইভ ক্যামেরা কখনো ছবি বা ভিডিও সংরক্ষণ করে না, কোনো ক্যামেরার ছবি আপনার ডিভাইসের বাইরে যায় না।',
      );

  String get privacyNothingUploadedTitle => t('Nothing is uploaded', 'কিছুই আপলোড হয় না');
  String get privacyNothingUploadedBody => t(
        'Slow-motion videos you pick are read on your phone and never uploaded or shared by the app. There are no accounts, analytics, advertising, tracking or crash-reporting tools.',
        'আপনার বেছে নেওয়া স্লো-মোশন ভিডিও ফোনেই পড়া হয়; অ্যাপটি তা কখনো আপলোড বা শেয়ার করে না। কোনো অ্যাকাউন্ট, অ্যানালিটিক্স, বিজ্ঞাপন, ট্র্যাকিং বা ক্র্যাশ-রিপোর্টিং টুল নেই।',
      );

  String get privacyNoInternetTitle => t('No internet permission', 'ইন্টারনেটের অনুমতি নেই');
  String get privacyNoInternetBody => t(
        "The app does not request Android's internet permission, so it cannot send anything over the network. The only permission it asks for is the camera.",
        'অ্যাপটি অ্যান্ড্রয়েডের ইন্টারনেট অনুমতি চায় না, তাই নেটওয়ার্কে কিছু পাঠাতেই পারে না। অ্যাপটি কেবল ক্যামেরার অনুমতি চায়।',
      );

  String get privacyLocalTitle => t('History stays local', 'ইতিহাস ফোনেই থাকে');
  String get privacyLocalBody => t(
        "Your measurements, calibrations and settings are kept in the app's private storage on this phone (and in your own Android backup if you turned that on). They contain no photos or video frames.",
        'আপনার মাপ, ক্যালিব্রেশন ও সেটিংস এই ফোনে অ্যাপের ব্যক্তিগত স্টোরেজে থাকে (আর আপনি অ্যান্ড্রয়েড ব্যাকআপ চালু রাখলে আপনার নিজের ব্যাকআপে)। এগুলোতে কোনো ছবি বা ভিডিও ফ্রেম থাকে না।',
      );

  String get privacyDeleteTitle => t('You are in control', 'নিয়ন্ত্রণ আপনার হাতে');
  String get privacyDeleteBody => t(
        'Delete single results in History, or everything in Settings > Data. To remove all app data, use Android Settings > Apps > Ball Speedometer > Storage > Clear storage, or uninstall the app.',
        'ইতিহাসে আলাদা আলাদা ফলাফল মুছুন, অথবা সেটিংস > ডেটা থেকে সব। অ্যাপের সব তথ্য মুছতে অ্যান্ড্রয়েড সেটিংস > অ্যাপস > Ball Speedometer > স্টোরেজ > স্টোরেজ মুছুন ব্যবহার করুন, অথবা অ্যাপটি আনইনস্টল করুন।',
      );

  String get privacyVoiceTitle => t('Voice and sharing', 'কণ্ঠ ও শেয়ার');
  String get privacyVoiceBody => t(
        "Spoken results send only the words to your phone's text-to-speech engine. Nothing is shared unless you tap Share, and then only to the app you choose.",
        'কণ্ঠে ফলাফল শোনাতে শুধু শব্দগুলো ফোনের টেক্সট-টু-স্পিচ ইঞ্জিনে যায়। আপনি শেয়ার ট্যাপ না করলে কিছুই শেয়ার হয় না, আর তখনও শুধু আপনার বেছে নেওয়া অ্যাপে যায়।',
      );

  String get privacyContactTitle => t('Questions?', 'কোনো প্রশ্ন?');

  String privacyUpdated(String date) => t('Last updated: $date', 'সর্বশেষ হালনাগাদ: $date');
}
