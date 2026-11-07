<!--
PUBLISHING NOTES (this comment is not part of the policy; it does not render)
1. Do not edit the placeholders by hand. Fill in tools/legal/legal_config.json and run
   python tools/legal/build_site.py. It fills [DEVELOPER NAME] (the name exactly as on Google
   Play) and [CONTACT EMAIL] (a monitored address, the same as in Play Console > Store settings)
   in the web pages (docs/site/) and in the app (lib/core/app_info.dart). It exits with an error
   while either one is empty: do not publish until it succeeds.
2. Publish at a public HTTPS URL (GitHub Pages, Google Sites, own site). It must not be a PDF,
   must not need a sign-in and must not be geo-blocked. Enter that URL in Play Console.
3. Before every release, re-check the facts below against the build (docs/RELEASE.md §4.2):
   CAMERA as the only permission, no INTERNET, no analytics/ads/crash SDKs. If any of that
   changes, update this policy and docs/DATA_SAFETY.md first.
-->

# Ball Speedometer — Privacy Policy

**English** · [বাংলা](#বল-স্পিডোমিটার--গোপনীয়তা-নীতি)

Last updated: 7 November 2026

This policy covers the Android app **Ball Speedometer** (package `com.riad.ball_speedometer`),
published on Google Play by **[DEVELOPER NAME]** ("we", "us").

## In short

- The camera picture is analysed **on your phone only**. It is never recorded, stored or sent
  anywhere.
- Your measurements are stored **only on your phone**, and in your own Android backup if you have
  turned that on.
- Videos you import are read **on your phone**. They are never uploaded.
- There are **no accounts, no analytics, no advertising and no tracking**. The app does not even
  have permission to use the internet.

## 1. Camera

Ball Speedometer uses the camera to detect a moving ball and estimate its speed. The app
processes the camera frames in your phone's memory, one frame at a time, as they arrive. Each
frame is discarded within a fraction of a second.

The live camera mode never saves photos or videos. No camera image ever leaves your device. The
camera is used only while a camera screen of the app is open.

## 2. Imported videos

In slow-motion analysis, you pick a video with Android's system photo and video picker. The app
can read only the video you choose, and it reads it only on your device. To show and analyse
the clip, the app:
- reads its technical details (frame rate, length, size);
- decodes its frames in memory.

Videos are never uploaded or shared by the app. Depending on your Android version, the picker
may give the app a temporary copy of the selected video in the app's private cache folder. Other
apps cannot read that copy. It is removed when you clear the app's cache or uninstall the app.

## 3. Data stored on your device

The app keeps the following in its private storage on your phone:

- **Measurement history:**
  - speed results and when they were taken;
  - the sport or ball type;
  - quality information, such as the confidence and the error margin;
  - the tracked path of the ball, as screen positions and times.
- **Calibration:** the points you tapped on the screen, the distances you entered, and the zoom
  setting.
- **Settings:** your choices, such as language, units, sport and voice announcements.

History does not contain photos or video frames. We cannot see any of this data: it never leaves
your phone through the app.

**Android backup.** If Android backup is turned on for your Google account, Android may include
this app data in your device backup. That backup is made and stored by Android and Google
under your Google account and Google's terms. We cannot access it. When a screen lock is set,
Android 9 and later encrypt the backup with your screen lock. You can turn backup off in your
phone's settings.

**Deleting your data.** You can delete single measurements or your whole history in the app.
You can also delete everything the app has stored: open Android Settings > Apps > Ball
Speedometer > Storage > Clear storage, or uninstall the app.

## 4. Motion sensor

The app reads the phone's gravity sensor to know which way is "down" in the picture and to show
whether the phone is level. These readings are used on your device only, at the moment they are
taken, and are not stored.

## 5. Spoken results

If you turn on voice announcements, the app sends the text of the result (for example
"128 kilometres per hour") to the text-to-speech engine installed on your phone. That engine is
part of Android or a separate app, such as Speech Services by Google. It is covered by its own
privacy policy. The app sends it nothing except the words to be spoken.

## 6. Sharing

Nothing is shared unless you tap **Share**. Then the app prepares the result you chose to share
and hands it to the app you pick, such as a messaging app. What happens next is covered by that
app's privacy policy. While sharing, the app may write a temporary file to its private cache.

## 7. What we do not do

- No account, sign-in or registration.
- No analytics, advertising, tracking or crash-reporting software in the app.
- No advertising ID.
- No internet: the published app does not request Android's Internet permission, so it cannot
  send anything over the network.
- No location, contacts, microphone, photo library or file-storage permissions. The only
  permission the app asks you for is **Camera**.
- We do not sell, rent or share personal data. The app collects none.

**Google Play.** Google Play gives developers anonymous, aggregated statistics, such as install
counts. If you have allowed your phone to share usage and diagnostics, Google Play also gives
developers technical crash reports: the device model, the Android version and where in the app
the error happened. These reports are collected by Google under Google's privacy policy, not by
this app. We use them only to fix bugs.

## 8. Children

Ball Speedometer is a sports tool for a general audience and is not directed at children. The
app does not collect personal information from anyone, including children under 13 (or the
equivalent minimum age in your country). Parents and coaches should supervise children who
set up a phone near a cricket pitch or football area, for their safety.

## 9. Security

App data stays in the app's private storage, which Android protects from other apps. The data is
never transmitted, so there is no server copy that could be breached.

## 10. Your choices and rights

We do not collect personal data, so we hold no data about you to access, correct, export or
delete. You keep full control of the data on your phone (section 3). If you have a question
about privacy, contact us (section 12).

## 11. Changes to this policy

If the app's handling of data changes, we will update this policy and the "Last updated" date
before that version of the app is released. Significant changes will also be mentioned in the
app's release notes on Google Play.

## 12. Contact

**[DEVELOPER NAME]**<br>
Email: **[CONTACT EMAIL]**

---

# বল স্পিডোমিটার — গোপনীয়তা নীতি

[English](#ball-speedometer--privacy-policy) · **বাংলা**

সর্বশেষ হালনাগাদ: ৭ নভেম্বর ২০২৬

এই নীতি অ্যান্ড্রয়েড অ্যাপ **Ball Speedometer (বল স্পিডোমিটার)**-এর জন্য প্রযোজ্য
(প্যাকেজ `com.riad.ball_speedometer`)। অ্যাপটি Google Play-তে প্রকাশ করেছেন
**[DEVELOPER NAME]** ("আমরা")।

## সংক্ষেপে

- ক্যামেরার ছবি **শুধু আপনার ফোনেই** বিশ্লেষণ করা হয়। তা কখনো রেকর্ড, সংরক্ষণ বা কোথাও পাঠানো
  হয় না।
- আপনার মাপগুলো **শুধু আপনার ফোনে** থাকে। আপনি অ্যান্ড্রয়েড ব্যাকআপ চালু রাখলে আপনার নিজের
  ব্যাকআপেও থাকে।
- আপনি যে ভিডিও আনেন, তা **আপনার ফোনেই** পড়া হয়। কখনো আপলোড করা হয় না।
- কোনো **অ্যাকাউন্ট, অ্যানালিটিক্স, বিজ্ঞাপন বা ট্র্যাকিং নেই**। অ্যাপটির ইন্টারনেট ব্যবহারের অনুমতিও
  নেই।

## ১. ক্যামেরা

চলমান বল শনাক্ত করে তার গতি অনুমান করতে বল স্পিডোমিটার ক্যামেরা ব্যবহার করে। অ্যাপটি
ক্যামেরার ফ্রেমগুলো আসার সঙ্গে সঙ্গে আপনার ফোনের মেমরিতে একটি একটি করে প্রক্রিয়া করে। প্রতিটি
ফ্রেম এক সেকেন্ডেরও কম সময়ে মুছে ফেলা হয়।

লাইভ ক্যামেরা মোড কখনো ছবি বা ভিডিও সংরক্ষণ করে না। কোনো ক্যামেরার ছবি কখনো আপনার ডিভাইসের
বাইরে যায় না। অ্যাপের কোনো ক্যামেরা স্ক্রিন খোলা থাকলেই কেবল ক্যামেরা ব্যবহার হয়।

## ২. আনা (ইমপোর্ট করা) ভিডিও

স্লো-মোশন বিশ্লেষণে আপনি অ্যান্ড্রয়েডের নিজস্ব ছবি ও ভিডিও পিকার দিয়ে একটি ভিডিও বেছে নেন।
অ্যাপটি কেবল আপনার বেছে নেওয়া ভিডিওটিই পড়তে পারে, এবং তা শুধু আপনার ডিভাইসেই পড়ে। ক্লিপটি
দেখাতে ও বিশ্লেষণ করতে অ্যাপটি:
- এর কারিগরি তথ্য (ফ্রেম রেট, দৈর্ঘ্য, মাপ) পড়ে;
- এর ফ্রেমগুলো মেমরিতে ডিকোড করে।

অ্যাপটি কখনো ভিডিও আপলোড বা শেয়ার করে না। আপনার অ্যান্ড্রয়েড সংস্করণভেদে পিকার বেছে নেওয়া
ভিডিওর একটি অস্থায়ী কপি অ্যাপের ব্যক্তিগত ক্যাশ ফোল্ডারে দিতে পারে। অন্য কোনো অ্যাপ সেই কপি
পড়তে পারে না। অ্যাপের ক্যাশ মুছলে বা অ্যাপ আনইনস্টল করলে তা মুছে যায়।

## ৩. আপনার ডিভাইসে সংরক্ষিত তথ্য

অ্যাপটি আপনার ফোনে তার ব্যক্তিগত স্টোরেজে নিচের তথ্যগুলো রাখে:

- **মাপের ইতিহাস:**
  - গতির ফলাফল ও কখন মাপা হয়েছে;
  - খেলা বা বলের ধরন;
  - মান-সংক্রান্ত তথ্য, যেমন আস্থা ও ত্রুটির সীমা;
  - বলের অনুসৃত পথ, স্ক্রিনের অবস্থান ও সময় হিসেবে।
- **ক্যালিব্রেশন:** স্ক্রিনে আপনার ট্যাপ করা বিন্দু, আপনার দেওয়া দূরত্ব এবং জুম সেটিং।
- **সেটিংস:** আপনার পছন্দ, যেমন ভাষা, একক, খেলা ও কণ্ঠে ঘোষণা।

ইতিহাসে কোনো ছবি বা ভিডিও ফ্রেম থাকে না। এসব তথ্য আমরা দেখতে পাই না: অ্যাপের মাধ্যমে তা কখনো
আপনার ফোনের বাইরে যায় না।

**অ্যান্ড্রয়েড ব্যাকআপ।** আপনার Google অ্যাকাউন্টে অ্যান্ড্রয়েড ব্যাকআপ চালু থাকলে অ্যান্ড্রয়েড এই
অ্যাপের তথ্য আপনার ডিভাইসের ব্যাকআপে রাখতে পারে। সেই ব্যাকআপ অ্যান্ড্রয়েড ও Google তৈরি করে এবং
আপনার Google অ্যাকাউন্টে Google-এর শর্ত অনুযায়ী সংরক্ষণ করে। আমরা তা দেখতে পারি না। স্ক্রিন লক
সেট করা থাকলে অ্যান্ড্রয়েড ৯ ও পরবর্তী সংস্করণে ব্যাকআপটি আপনার স্ক্রিন লক দিয়ে এনক্রিপ্ট করা থাকে।
ফোনের সেটিংস থেকে ব্যাকআপ বন্ধ করা যায়।

**তথ্য মুছে ফেলা।** অ্যাপের ভেতরেই আলাদা আলাদা মাপ বা পুরো ইতিহাস মুছতে পারেন। অ্যাপের রাখা সব
তথ্যও মুছতে পারেন: অ্যান্ড্রয়েড সেটিংস > অ্যাপস > Ball Speedometer > স্টোরেজ > স্টোরেজ মুছুন
(Clear storage) খুলুন, অথবা অ্যাপটি আনইনস্টল করুন।

## ৪. মোশন সেন্সর

ছবিতে কোন দিকটা "নিচ" তা বুঝতে এবং ফোন সমতলে আছে কি না দেখাতে অ্যাপটি ফোনের গ্র্যাভিটি সেন্সর
পড়ে। এই রিডিংগুলো শুধু আপনার ডিভাইসে, নেওয়ার মুহূর্তেই ব্যবহার হয়, এবং সংরক্ষণ করা হয় না।

## ৫. কণ্ঠে ফলাফল

কণ্ঠে ঘোষণা চালু করলে অ্যাপটি ফলাফলের লেখা (যেমন "ঘণ্টায় ১২৮ কিলোমিটার") আপনার ফোনে ইনস্টল করা
টেক্সট-টু-স্পিচ ইঞ্জিনে পাঠায়। সেই ইঞ্জিন অ্যান্ড্রয়েডের অংশ বা আলাদা একটি অ্যাপ, যেমন Speech
Services by Google। তার নিজস্ব গোপনীয়তা নীতি প্রযোজ্য। উচ্চারণের শব্দগুলো ছাড়া অ্যাপটি তাকে আর
কিছু পাঠায় না।

## ৬. শেয়ার করা

আপনি **শেয়ার** ট্যাপ না করলে কিছুই শেয়ার হয় না। তখন আপনি যে ফলাফল শেয়ার করতে চেয়েছেন, অ্যাপটি তা
তৈরি করে আপনার বেছে নেওয়া অ্যাপে (যেমন মেসেজিং অ্যাপ) দেয়। এরপর যা হয় তা সেই অ্যাপের গোপনীয়তা
নীতির আওতায়। শেয়ার করার সময় অ্যাপটি তার ব্যক্তিগত ক্যাশে একটি অস্থায়ী ফাইল লিখতে পারে।

## ৭. আমরা যা করি না

- কোনো অ্যাকাউন্ট, সাইন-ইন বা নিবন্ধন নেই।
- অ্যাপে কোনো অ্যানালিটিক্স, বিজ্ঞাপন, ট্র্যাকিং বা ক্র্যাশ-রিপোর্টিং সফটওয়্যার নেই।
- কোনো বিজ্ঞাপন আইডি নেই।
- ইন্টারনেট নেই: প্রকাশিত অ্যাপটি অ্যান্ড্রয়েডের ইন্টারনেট অনুমতি চায় না, তাই নেটওয়ার্কে কিছু
  পাঠাতে পারে না।
- লোকেশন, কন্টাক্টস, মাইক্রোফোন, ছবির লাইব্রেরি বা ফাইল-স্টোরেজের কোনো অনুমতি নেই। অ্যাপটি আপনার
  কাছে কেবল একটি অনুমতিই চায়: **ক্যামেরা**।
- আমরা ব্যক্তিগত তথ্য বিক্রি, ভাড়া বা শেয়ার করি না। অ্যাপটি কোনো ব্যক্তিগত তথ্য সংগ্রহই করে না।

**Google Play।** Google Play ডেভেলপারদের বেনামি, সমষ্টিগত পরিসংখ্যান (যেমন কতবার ইনস্টল হয়েছে)
দেয়। আপনি ফোনে ব্যবহার ও ডায়াগনস্টিকস শেয়ার করার অনুমতি দিয়ে থাকলে Google Play ডেভেলপারদের
কারিগরি ক্র্যাশ রিপোর্টও দেয়: ডিভাইস মডেল, অ্যান্ড্রয়েড সংস্করণ এবং অ্যাপের কোথায় ত্রুটি হয়েছে।
এসব রিপোর্ট এই অ্যাপ নয়, Google তার গোপনীয়তা নীতি অনুযায়ী সংগ্রহ করে। আমরা সেগুলো শুধু ত্রুটি
সারাতে ব্যবহার করি।

## ৮. শিশু

বল স্পিডোমিটার সাধারণ ব্যবহারকারীদের জন্য একটি খেলাধুলার টুল, শিশুদের লক্ষ্য করে তৈরি নয়। অ্যাপটি
কারও কাছ থেকেই ব্যক্তিগত তথ্য সংগ্রহ করে না, ১৩ বছরের কম বয়সী (বা আপনার দেশের সমতুল্য ন্যূনতম
বয়সের) শিশুদের কাছ থেকেও নয়। নিরাপত্তার জন্য শিশুরা ক্রিকেট পিচ বা ফুটবল মাঠের কাছে ফোন বসালে
অভিভাবক বা কোচের তত্ত্বাবধানে রাখা উচিত।

## ৯. নিরাপত্তা

অ্যাপের তথ্য অ্যাপের ব্যক্তিগত স্টোরেজে থাকে, যা অ্যান্ড্রয়েড অন্য অ্যাপ থেকে সুরক্ষিত রাখে। তথ্য কখনো
পাঠানো হয় না, তাই কোনো সার্ভারে এর কপি নেই যা ফাঁস হতে পারে।

## ১০. আপনার পছন্দ ও অধিকার

আমরা ব্যক্তিগত তথ্য সংগ্রহ করি না, তাই দেখা, সংশোধন, রপ্তানি বা মুছে ফেলার মতো আপনার কোনো তথ্য
আমাদের কাছে নেই। আপনার ফোনের তথ্যের পুরো নিয়ন্ত্রণ আপনার হাতে (অংশ ৩)। গোপনীয়তা নিয়ে প্রশ্ন থাকলে
আমাদের সঙ্গে যোগাযোগ করুন (অংশ ১২)।

## ১১. এই নীতির পরিবর্তন

অ্যাপের তথ্য ব্যবহারের ধরন বদলালে সেই সংস্করণের অ্যাপ প্রকাশের আগে আমরা এই নীতি ও "সর্বশেষ হালনাগাদ"
তারিখ হালনাগাদ করব। বড় পরিবর্তনের কথা Google Play-তে অ্যাপের রিলিজ নোটেও জানানো হবে।

## ১২. যোগাযোগ

**[DEVELOPER NAME]**<br>
ইমেইল: **[CONTACT EMAIL]**

ইংরেজি ও বাংলা সংস্করণের মধ্যে কোনো অমিল হলে ইংরেজি সংস্করণ প্রাধান্য পাবে।
