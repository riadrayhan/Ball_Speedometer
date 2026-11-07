# Ball Speedometer — Google Play store listing

Ready-to-paste text for Play Console > Grow users > Store presence > Main store listing:
- default language **English (United States), en-US**;
- translation **Bengali (Bangladesh), bn-BD**, added with "Manage translations > Add your own
  translations".

Paste the text between the fences exactly. Character counts were measured for every field (Play
counts Unicode characters) and are shown next to each limit.

## 0. Rules for every word on the listing

These apply to Google Play's Metadata and Deceptive Behavior policies, and to our own standard.
Check every edit against them.

- **No** "100% accurate", "perfect", "exact", "best", "#1", "top", "most accurate", or any
  ranking or award claim. This covers the title, icon, screenshots and descriptions.
- **No** comparisons with, or equivalence to, radar guns or other measuring devices: no "as
  accurate as a radar", no "radar app", no "speed gun". Do not use those words as keywords
  either.
- Speeds are always **estimates**. Every accuracy figure is a *typical* range, tied to a
  *correct setup*, and must stay together with the sentence saying that it depends on the setup.
- The numbers (±2–4 % live, ±1–2 % slow-motion at 240 fps) may only be published once
  [ACCURACY_VALIDATION.md](ACCURACY_VALIDATION.md) has passed for the shipped engine version.
  Until then, use the "pre-validation" accuracy paragraph in section 3.
- No user testimonials, no fake review quotes, no emoji spam, no keyword lists, no ALL-CAPS
  promotional phrases.
- Screenshots must be real captures of the current app (section 5).

---

## 1. App details

### Title — limit 30

| Language | Title | Characters |
|---|---|---|
| en-US | `Ball Speedometer` | 16 / 30 |
| bn-BD | `বল স্পিডোমিটার` | 14 / 30 |

The title matches the launcher label. Do not append keywords: the Metadata policy treats
keyword-stuffed titles as spam.

### Short description — limit 80

en-US (74 / 80):
```text
Estimate cricket bowling and football kick speed with your phone's camera.
```

bn-BD (75 / 80):
```text
ফোনের ক্যামেরায় ক্রিকেট বোলিং ও ফুটবল কিকের গতি জানুন, লাইভ বা স্লো-মোশনে।
```

### Full description — limit 4000

en-US (validated version, 2,715 / 4,000):
```text
Ball Speedometer estimates the speed of a cricket ball or a football from your phone's camera, right on the field. Set the phone on a tripod side-on to the ball's path, tap two marks whose distance you know, and play: the speed appears on a live gauge moments after the ball passes.

WHAT YOU CAN MEASURE
• Cricket bowling: pace and spin
• Cricket throws from the field
• Football kicks and shots
• Other balls, using your own ball size

HOW IT WORKS
The app watches the area above the path you calibrated and looks for a small, fast-moving ball. It follows the ball frame by frame, places each position on the real distances you marked, and fits a physics model with air drag and gravity to the flight. You get the release speed, plus average speed, flight time, distance and a confidence rating.

LIVE MODE
• Speed on an animated gauge, in km/h or mph
• 60 or 120 frames per second where your phone supports it
• Motion-freeze shutter on supported phones, for sharper tracking of the ball
• Spoken results in English, and in Bangla where your phone has a Bangla voice
• An error margin with every result, and a warning when conditions are poor

SLOW-MOTION VIDEO ANALYSIS
• Import a slow-motion clip from your gallery, for example 240 fps
• The app reads the real capture frame rate from the video when it is stored there, and asks you when it is not
• Step through the frames, mark a known distance and analyse the flight

HISTORY
• Every measurement is saved on your phone with the date, sport and details
• Look back at the ball's tracked path and speeds
• Share a result with friends or your coach

ACCURACY — PLEASE READ
Every speed is an estimate. With a correct side-on tripod setup, live readings are typically within about ±2–4 % (about ±3–5 km/h at 130 km/h). Slow-motion analysis at 240 fps is typically within about ±1–2 %. Accuracy depends on your setup: a phone that does not move, a camera square to the ball's path, careful calibration taps, how far the ball travels from the marked line, the light and the frame rate. The built-in setup guide walks you through it. Ball Speedometer is a training aid, not a certified measuring instrument.

PRIVATE BY DESIGN
• Camera frames are processed on your phone and never stored or sent
• No account, no ads, no analytics
• The app does not use the internet
• Your measurements stay on your device

SETUP TIPS
• Use a tripod, or prop the phone so it cannot move
• Place the phone side-on, level and square to the ball's path, far enough back to see the whole run of the ball
• For cricket, tap the base of both sets of stumps (20.12 m apart) or two marks you have measured
• Bright, even light helps the camera see the ball

Available in English and বাংলা.
```

bn-BD (validated version, 2,551 / 4,000):
```text
বল স্পিডোমিটার আপনার ফোনের ক্যামেরা দিয়ে মাঠেই ক্রিকেট বল বা ফুটবলের গতি অনুমান করে। ফোনটি ট্রাইপডে বলের পথের পাশ থেকে (সাইড-অন) বসান, জানা দূরত্বের দুটি চিহ্নে ট্যাপ করুন, তারপর খেলুন: বল পার হওয়ার কয়েক মুহূর্তের মধ্যেই লাইভ গেজে গতি দেখা যাবে।

যা মাপতে পারবেন
• ক্রিকেট বোলিং: পেস ও স্পিন
• ফিল্ডিং থেকে ক্রিকেট থ্রো
• ফুটবলের কিক ও শট
• অন্য বল, আপনার দেওয়া বলের মাপ অনুযায়ী

যেভাবে কাজ করে
অ্যাপটি আপনার ক্যালিব্রেট করা পথের ওপরের অংশে নজর রাখে এবং ছোট, দ্রুতগামী বল খোঁজে। ফ্রেম ধরে ধরে বলটিকে অনুসরণ করে, প্রতিটি অবস্থানকে আপনার চিহ্নিত আসল দূরত্বে বসায়, এবং বাতাসের বাধা ও মাধ্যাকর্ষণসহ একটি পদার্থবিজ্ঞান মডেল বলের উড়ানের সঙ্গে মেলায়। ফলাফলে পাবেন রিলিজ স্পিড, সঙ্গে গড় গতি, উড়ানের সময়, দূরত্ব ও আস্থার মাত্রা।

লাইভ মোড
• অ্যানিমেটেড গেজে গতি, কিমি/ঘণ্টা বা মাইল/ঘণ্টায়
• ফোন সমর্থন করলে সেকেন্ডে ৬০ বা ১২০ ফ্রেম
• সমর্থিত ফোনে মোশন-ফ্রিজ শাটার, যাতে বল আরও স্পষ্টভাবে ধরা পড়ে
• কণ্ঠে ফলাফল: ইংরেজিতে, আর ফোনে বাংলা কণ্ঠ থাকলে বাংলায়
• প্রতিটি ফলাফলের সঙ্গে ত্রুটির সীমা, আর পরিস্থিতি খারাপ হলে সতর্কবার্তা

স্লো-মোশন ভিডিও বিশ্লেষণ
• গ্যালারি থেকে স্লো-মোশন ক্লিপ আনুন, যেমন ২৪০ fps
• ভিডিওতে আসল ধারণ-ফ্রেম রেট সংরক্ষিত থাকলে অ্যাপ তা পড়ে নেয়, না থাকলে আপনাকে জিজ্ঞেস করে
• ফ্রেম ধরে ধরে এগোন, জানা দূরত্ব চিহ্নিত করুন এবং উড়ান বিশ্লেষণ করুন

ইতিহাস
• প্রতিটি মাপ তারিখ, খেলা ও বিস্তারিতসহ আপনার ফোনে সংরক্ষিত থাকে
• পরে বলের অনুসৃত পথ ও গতি আবার দেখুন
• বন্ধু বা কোচের সঙ্গে ফলাফল শেয়ার করুন

নির্ভুলতা — অনুগ্রহ করে পড়ুন
প্রতিটি গতি একটি অনুমান। সঠিকভাবে পাশ থেকে ট্রাইপডে বসালে লাইভ রিডিং সাধারণত প্রায় ±২–৪ %-এর মধ্যে থাকে (ঘণ্টায় ১৩০ কিমিতে প্রায় ±৩–৫ কিমি)। ২৪০ fps-এ স্লো-মোশন বিশ্লেষণ সাধারণত প্রায় ±১–২ %-এর মধ্যে থাকে। নির্ভুলতা আপনার সেটআপের ওপর নির্ভর করে: ফোন নড়বে না, ক্যামেরা বলের পথের সঙ্গে সমকোণে থাকবে, ক্যালিব্রেশনের ট্যাপ যত্ন করে দিতে হবে; চিহ্নিত রেখা থেকে বল কতটা দূর দিয়ে যায়, আলো ও ফ্রেম রেটও প্রভাব ফেলে। অ্যাপের সেটআপ গাইড ধাপে ধাপে দেখিয়ে দেয়। বল স্পিডোমিটার একটি অনুশীলন-সহায়ক, কোনো প্রত্যয়িত পরিমাপ যন্ত্র নয়।

গোপনীয়তা শুরু থেকেই
• ক্যামেরার ফ্রেম আপনার ফোনেই প্রক্রিয়া হয়, কখনো সংরক্ষণ বা পাঠানো হয় না
• কোনো অ্যাকাউন্ট, বিজ্ঞাপন বা অ্যানালিটিক্স নেই
• অ্যাপটি ইন্টারনেট ব্যবহার করে না
• আপনার মাপ আপনার ডিভাইসেই থাকে

সেটআপের টিপস
• ট্রাইপড ব্যবহার করুন, বা ফোনটি এমনভাবে ঠেস দিয়ে রাখুন যাতে না নড়ে
• ফোন পাশ থেকে, সমতলে ও বলের পথের সঙ্গে সমকোণে রাখুন, এতটা দূরে যাতে বলের পুরো পথ দেখা যায়
• ক্রিকেটে দুই প্রান্তের স্টাম্পের গোড়ায় (২০.১২ মি দূরে) বা আপনার মাপা দুটি চিহ্নে ট্যাপ করুন
• উজ্জ্বল, সমান আলো ক্যামেরাকে বল দেখতে সাহায্য করে

ইংরেজি ও বাংলায় পাওয়া যায়।
```

---

## 2. Feature bullets

Use these for screenshot captions, the promo text on the website, and release announcements.
Keep them in sync with the full description.

| # | English | বাংলা |
|---|---|---|
| 1 | Live ball speed from your phone camera | ফোনের ক্যামেরায় লাইভ বলের গতি |
| 2 | Cricket bowling, throws and football kicks | ক্রিকেট বোলিং, থ্রো ও ফুটবল কিক |
| 3 | Calibrate with two marks you know | জানা দুটি চিহ্ন দিয়ে ক্যালিব্রেট করুন |
| 4 | Release speed, average speed and flight time | রিলিজ স্পিড, গড় গতি ও উড়ানের সময় |
| 5 | Error margin and confidence on every result | প্রতিটি ফলাফলে ত্রুটির সীমা ও আস্থা |
| 6 | Slow-motion video analysis (e.g. 240 fps) | স্লো-মোশন ভিডিও বিশ্লেষণ (যেমন ২৪০ fps) |
| 7 | Spoken results in English and Bangla | ইংরেজি ও বাংলায় কণ্ঠে ফলাফল |
| 8 | History saved on your phone | ইতিহাস আপনার ফোনেই সংরক্ষিত |
| 9 | No account, no ads, no internet | অ্যাকাউন্ট, বিজ্ঞাপন বা ইন্টারনেট লাগে না |

---

## 3. Accuracy paragraph: which version to publish

The full descriptions above contain the **validated** paragraph. It may go live only after
ACCURACY_VALIDATION.md §6 has passed for the engine version being shipped. Swap in **each** of
the following when the corresponding condition holds:

- **Before validation has passed**, or if it failed. This replaces the whole "ACCURACY — PLEASE
  READ" paragraph and its Bangla equivalent:

  en-US:
  ```text
  Every speed is an estimate. Accuracy depends on your setup: a phone that does not move, a camera square to the ball's path, careful calibration taps, how far the ball travels from the marked line, the light and the frame rate. Each result shows its own error margin, and the built-in setup guide walks you through a good setup. Ball Speedometer is a training aid, not a certified measuring instrument.
  ```

  bn-BD:
  ```text
  প্রতিটি গতি একটি অনুমান। নির্ভুলতা আপনার সেটআপের ওপর নির্ভর করে: ফোন নড়বে না, ক্যামেরা বলের পথের সঙ্গে সমকোণে থাকবে, ক্যালিব্রেশনের ট্যাপ যত্ন করে দিতে হবে; চিহ্নিত রেখা থেকে বল কতটা দূর দিয়ে যায়, আলো ও ফ্রেম রেটও প্রভাব ফেলে। প্রতিটি ফলাফলে তার নিজের ত্রুটির সীমা দেখানো হয়, আর অ্যাপের সেটআপ গাইড ভালো সেটআপ ধাপে ধাপে দেখিয়ে দেয়। বল স্পিডোমিটার একটি অনুশীলন-সহায়ক, কোনো প্রত্যয়িত পরিমাপ যন্ত্র নয়।
  ```

- **If validation passed with different numbers**, publish the measured ranges. Never publish
  ranges tighter than the validation report.
- **If one mode passed and the other did not**, keep only the sentence for the mode that passed.

---

## 4. Graphics

| Asset | File | Spec | Notes |
|---|---|---|---|
| App icon | `store/play_icon_512.png` | 512×512 PNG, 32-bit, opaque | Full-bleed square. Play applies its own rounded mask, so the file has no rounded corners and no shadow. Generated from the launcher geometry. |
| Feature graphic | `store/feature_graphic_1024x500.png` | 1024×500 PNG, 24-bit, no transparency | Title and tagline sit inside a safe margin of at least 64 px. The art reads at small sizes. |

Regenerate both with `python tools/icons/generate_assets.py`. Do not edit the files by hand.

The gauge reading "128 km/h" in the feature graphic is illustrative art, not a claim. Do not add
accuracy text or ranking text to any graphic.

---

## 5. Screenshot plan

Play needs at least 2 phone screenshots. Plan for **8**, because 4 or more at 1080 px or above
are needed for the larger store layouts. Specs:
- PNG or JPEG;
- 16:9 or 9:16;
- each side between 320 and 3840 px.

Capture 1080 × 1920 (portrait) or 1920 × 1080 (landscape; the live screen is landscape) on a
real phone, in a real session, on the current build. Captions are overlaid on a frame in the
brand style: `#07090D` background, Barlow Condensed type, volt `#C8FF2E` accent. Make a
separate bn-BD set with the app switched to বাংলা and the Bangla captions.

| # | Screen and moment | Orientation | Caption (en) | Caption (bn) |
|---|---|---|---|---|
| 1 | Live screen just after a cricket delivery: gauge showing the result, error margin visible, tracked path overlay on the pitch | Landscape | Live ball speed from your camera | ফোনের ক্যামেরায় লাইভ বলের গতি |
| 2 | Calibration: two tapped markers at the stumps with distances 0 m and 20.12 m | Landscape | Calibrate with two marks you know | জানা দুটি চিহ্ন দিয়ে ক্যালিব্রেট করুন |
| 3 | Measurement detail: release and average speed, flight time, distance, confidence, ± margin, track | Portrait | Release speed, average speed and more | রিলিজ স্পিড, গড় গতি এবং আরও অনেক কিছু |
| 4 | Slow-motion analysis: frame scrubber on a 240 fps clip with the detected capture rate shown | Portrait | Analyse slow-motion video frame by frame | ফ্রেম ধরে ধরে স্লো-মোশন ভিডিও বিশ্লেষণ |
| 5 | Football kick result on the live screen | Landscape | Football kicks and shots too | ফুটবলের কিক ও শটও |
| 6 | History list with several sessions | Portrait | Your history stays on your phone | আপনার ইতিহাস আপনার ফোনেই থাকে |
| 7 | Setup guide: side-on tripod diagram | Portrait | Set up side-on for good results | ভালো ফলাফলের জন্য পাশ থেকে সেটআপ করুন |
| 8 | Home screen in বাংলা | Portrait | English and বাংলা | ইংরেজি ও বাংলা |

Rules:
- Real UI only. No mock-ups and no speeds that the app did not produce in that session.
- The result shown in screenshot 1 must have been measured in a correct setup, and the
  screenshot must keep the ± margin that the app displayed.
- No device frames showing other brands' logos.
- No text claiming accuracy beyond section 3.
- Promo video: optional. Add one only from real footage (side-by-side delivery and app screen).
  Leave it empty for launch.

---

## 6. Categorisation and contact

| Field | Value |
|---|---|
| App or game | App |
| Category | **Sports** |
| Tags | Choose up to 5 from Play Console's tag list. Prefer, in order: Cricket; Football / Soccer; Sports tools / training; Coaching; Camera. Use the closest available names, and only tags that describe the app. |
| Email | `[CONTACT EMAIL]`, the same address as in PRIVACY_POLICY.md |
| Website | optional, for example the page that hosts the privacy policy |
| Privacy policy URL | the public URL of PRIVACY_POLICY.md (RELEASE.md §5) |
| Price | Free; no in-app purchases; no ads ("Contains ads": **No**) |

---

## 7. Release notes template (limit 500 per language)

v1.0.0, en-US (258 / 500):
```text
First release of Ball Speedometer.
• Live ball speed from the camera for cricket bowling, throws and football kicks
• Slow-motion video analysis
• History saved on your phone
• English and Bangla
Speeds are estimates; follow the setup guide for good results.
```

v1.0.0, bn-BD (229 / 500):
```text
বল স্পিডোমিটারের প্রথম সংস্করণ।
• ক্রিকেট বোলিং, থ্রো ও ফুটবল কিকের জন্য ক্যামেরায় লাইভ বলের গতি
• স্লো-মোশন ভিডিও বিশ্লেষণ
• ইতিহাস আপনার ফোনেই সংরক্ষিত
• ইংরেজি ও বাংলা
গতিগুলো অনুমান; ভালো ফলাফলের জন্য সেটআপ গাইড অনুসরণ করুন।
```

For later versions, list user-visible changes first. Mention any change to measurement behaviour
("improved detection in low light") without new accuracy claims, unless a new validation report
supports them.
