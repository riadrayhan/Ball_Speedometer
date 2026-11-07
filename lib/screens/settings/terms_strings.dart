import '../../core/l10n.dart';

/// Strings of the in-app terms and conditions (keep in step with docs/TERMS_OF_USE.md).
extension TermsStrings on L10n {
  String get termsTitle => t('Terms and conditions', 'শর্তাবলি');
  String get termsHeadline => t('Fair use, safe play', 'ন্যায্য ব্যবহার, নিরাপদ খেলা');
  String get termsLead => t(
        'By using Ball Speedometer you agree to these terms. They are short, and most of them are about getting honest readings without anyone getting hurt.',
        'বল স্পিডোমিটার ব্যবহার করলে আপনি এই শর্তাবলিতে সম্মত হচ্ছেন। এগুলো ছোট, আর বেশিরভাগই কাউকে আঘাত না করে সৎ রিডিং পাওয়া নিয়ে।',
      );

  String get termsEstimateTitle => t('Speeds are estimates', 'স্পিড একটি অনুমান');
  String get termsEstimateBody => t(
        'Every speed is an estimate, not a certified measurement. Accuracy depends on light, the camera frame rate, where the phone stands and how carefully you calibrate; each result shows its own ± margin. Do not use it for umpiring or refereeing, betting, records, selection or contracts, or medical, safety or legal decisions.',
        'প্রতিটি স্পিডই একটি অনুমান, প্রত্যয়িত মাপ নয়। নির্ভুলতা নির্ভর করে আলো, ক্যামেরার ফ্রেম রেট, ফোন কোথায় রাখা এবং কতটা যত্নে ক্যালিব্রেট করেছেন তার ওপর; প্রতিটি ফলাফলে তার নিজের ± সীমা দেখানো হয়। আম্পায়ারিং বা রেফারির সিদ্ধান্ত, বাজি, রেকর্ড, দল নির্বাচন বা চুক্তি, কিংবা চিকিৎসা, নিরাপত্তা বা আইনি সিদ্ধান্তে এটি ব্যবহার করবেন না।',
      );

  String get termsSafetyTitle => t('Keep the phone out of play', 'ফোন খেলার লাইনের বাইরে রাখুন');
  String get termsSafetyBody => t(
        'Put the phone and tripod outside the line of play, where a ball, bat or player cannot hit it or anyone near it, and never stand in the path of the ball to set it up. Supervise children, and ask people before you film them. You are responsible for where you place your phone; we are not liable for damage or injury caused by its placement or by the ball.',
        'ফোন ও ট্রাইপড খেলার লাইনের বাইরে রাখুন, যেখানে বল, ব্যাট বা খেলোয়াড় ফোনটিকে বা আশেপাশের কাউকে আঘাত করতে পারবে না, আর সেট করতে কখনো বলের পথে দাঁড়াবেন না। শিশুদের তত্ত্বাবধানে রাখুন এবং কাউকে ভিডিও করার আগে অনুমতি নিন। ফোন কোথায় রাখবেন তার দায়িত্ব আপনার; ফোন রাখার জায়গা বা বলের কারণে ক্ষতি বা আঘাতের জন্য আমরা দায়ী নই।',
      );

  String get termsVideosTitle => t('Your videos', 'আপনার ভিডিও');
  String get termsVideosBody => t(
        'Only analyse videos you have the right to use. They are read on your phone and never uploaded. Anything you share, such as a result card, you share yourself through the app you choose.',
        'শুধু সেই ভিডিও বিশ্লেষণ করুন যা ব্যবহারের অধিকার আপনার আছে। ভিডিও ফোনেই পড়া হয়, কখনো আপলোড হয় না। ফলাফলের কার্ডের মতো যা কিছু শেয়ার করেন, তা আপনার বেছে নেওয়া অ্যাপের মাধ্যমে আপনিই শেয়ার করেন।',
      );

  String get termsLicenceTitle => t('Licence', 'লাইসেন্স');
  String get termsLicenceBody => t(
        'You may use the app on devices you own or control for your own training, coaching and fun. Do not copy, sell, rent or redistribute it, remove its notices or reverse engineer it, except where the law allows. Open-source parts keep their own licences (Settings > Open-source licences).',
        'নিজের মালিকানাধীন বা নিয়ন্ত্রণে থাকা ডিভাইসে নিজের অনুশীলন, কোচিং ও আনন্দের জন্য অ্যাপটি ব্যবহার করতে পারবেন। আইন যেখানে অনুমতি দেয় তা ছাড়া এটি কপি, বিক্রি, ভাড়া বা পুনর্বিতরণ করবেন না, নোটিশ সরাবেন না বা রিভার্স ইঞ্জিনিয়ারিং করবেন না। ওপেন-সোর্স অংশগুলো নিজ নিজ লাইসেন্সের অধীন (সেটিংস > ওপেন-সোর্স লাইসেন্স)।',
      );

  String get termsWarrantyTitle => t('No warranty', 'কোনো ওয়ারেন্টি নেই');
  String get termsWarrantyBody => t(
        'The app is free and provided "as is", without warranties of accuracy or fitness for a purpose, as far as the law allows. To that extent we are not liable for losses from relying on a reading or from using the app. Rights you have under consumer law that cannot be limited stay unaffected. We may change or stop the app at any time.',
        'অ্যাপটি বিনামূল্যে এবং "যেমন আছে" ভিত্তিতে দেওয়া হয়; আইন যতটা অনুমতি দেয়, ততটা পর্যন্ত নির্ভুলতা বা কোনো কাজের উপযোগিতার ওয়ারেন্টি নেই। সেই সীমা পর্যন্ত রিডিংয়ের ওপর নির্ভর করা বা অ্যাপ ব্যবহারের কারণে কোনো ক্ষতির জন্য আমরা দায়ী নই। ভোক্তা আইনে আপনার যে অধিকার সীমিত করা যায় না, তা বহাল থাকে। আমরা যেকোনো সময় অ্যাপটি বদলাতে বা বন্ধ করতে পারি।',
      );

  String get termsChangesTitle => t('Changes and ending', 'পরিবর্তন ও সমাপ্তি');
  String get termsChangesBody => t(
        'We may update these terms; the date below shows the current version, and important changes will be shown in the app. Using the app after a change means you accept it. You can stop at any time by uninstalling the app; breaking these terms ends your licence.',
        'আমরা এই শর্তাবলি হালনাগাদ করতে পারি; নিচের তারিখ বর্তমান সংস্করণ দেখায়, আর গুরুত্বপূর্ণ পরিবর্তন অ্যাপে জানানো হবে। পরিবর্তনের পর অ্যাপ ব্যবহার করলে আপনি তা মেনে নিচ্ছেন। অ্যাপটি আনইনস্টল করে যেকোনো সময় বন্ধ করতে পারেন; শর্তাবলি ভঙ্গ করলে লাইসেন্স শেষ হয়ে যায়।',
      );

  String get termsContactTitle => t('Contact', 'যোগাযোগ');

  String termsUpdated(String date) => t('Last updated: $date', 'সর্বশেষ হালনাগাদ: $date');
}

/// Shared by the privacy policy and the terms: who to contact.
extension LegalContactStrings on L10n {
  /// "Developer: X\nEmail: Y" once AppInfo is filled in, else a pointer to the store listing.
  String legalContactBody({required String developerName, required String email}) {
    if (developerName.isEmpty || email.isEmpty) {
      return t(
        "Write to the developer at the contact email shown on Ball Speedometer's Google Play page.",
        'Google Play-তে বল স্পিডোমিটারের পাতায় দেওয়া যোগাযোগের ইমেইলে ডেভেলপারকে লিখুন।',
      );
    }
    return t('Developer: $developerName\nEmail: $email', 'ডেভেলপার: $developerName\nইমেইল: $email');
  }

  // "By continuing you agree to the [Terms and conditions] and [Privacy policy]." /
  // "চালিয়ে গেলে আপনি [শর্তাবলি] ও [গোপনীয়তা নীতি]-তে সম্মত হচ্ছেন।" (Bangla puts the verb last).
  String get legalAgreePrefix => t('By continuing you agree to the', 'চালিয়ে গেলে আপনি');
  String get legalAnd => t('and', 'ও');
  String get legalAgreeSuffix => t('.', '-তে সম্মত হচ্ছেন।');
}
