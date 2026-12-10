# Ball Speedometer — Play Console store listing

Everything Play Console asks for, in one place. Copy each text block exactly. Upload the files
from this folder.

- **Text:** Play Console → **Grow users → Store presence → Main store listing**.
  - Default language: **English (United States), en-US**.
  - Translation: **Bengali (Bangladesh), bn-BD**, via "Manage translations → Add your own
    translations".
- **Files:** `graphics/` (icon, feature graphic) and `screenshots/phone/` (7 phone screenshots).
- **Rebuild and re-check everything:** run `python tools/store/build_store_assets.py`. It also
  counts every text block below against its limit. Play counts Unicode characters.

| Play Console field | Limit | What to use |
|---|---|---|
| App name | 30 | §2 |
| Short description | 80 | §3 |
| Full description | 4000 | §4 (en-US), §5 (bn-BD) |
| App icon | 512×512 PNG, ≤ 1 MB | `graphics/app-icon-512x512.png` |
| Feature graphic | 1024×500 PNG/JPG, no transparency, ≤ 15 MB | `graphics/feature-graphic-1024x500.png` |
| Phone screenshots | 2–8, 16:9 or 9:16, 320–3840 px | `screenshots/phone/01…07` in that order |
| Tablet screenshots | optional | leave empty (the app is phone-first) |
| Video | optional, YouTube URL | leave empty until there is real field footage |
| Privacy policy URL | required, public URL | `https://riadrayhan.github.io/Ball_Speedometer/privacy-policy.html`. Enter it in **Policy and programs → App content → Privacy policy** (see §8) |

---

## 1. Rules for every word, image and caption

These rules come from Google Play's Metadata and Deceptive Behavior policies, plus our own
standard. Check every edit against them. The build script flags the obvious words.

- **No** "best", "#1", "top", "perfect", "exact", "100 % accurate", "most accurate" or any
  ranking or award claim. Feature names like "personal best" and the "Best" stat are fine.
- **No** comparison with radar guns or other measuring devices: no "radar", no "speed gun", not
  even as keywords.
- Every speed is an **estimate**. Accuracy figures may be published only after
  `docs/ACCURACY_VALIDATION.md` has passed for the shipped version (see §9).
- No keyword lists, no repeated keywords, no emoji, no ALL-CAPS promotion, no fake reviews, no
  "free" or price text in the name or icon.
- Screenshots show the real app UI only (see §7).

---

## 2. App name (limit 30)

<!-- play:name:en-US max=30 -->
```text
Ball Speedometer: Cricket
```

<!-- play:name:bn-BD max=30 -->
```text
বল স্পিডোমিটার: ক্রিকেট
```

The brand plus the strongest search word. The icon label on the phone stays "Ball
Speedometer"; Play allows the two to differ. If you prefer the plain brand, use
`Ball Speedometer` / `বল স্পিডোমিটার`. Never add more keywords.

---

## 3. Short description (limit 80)

<!-- play:short:en-US max=80 -->
```text
Cricket bowling speed meter & football kick speed in km/h from your phone camera
```

<!-- play:short:bn-BD max=80 -->
```text
ফোনের ক্যামেরায় ক্রিকেট বোলিং স্পিড ও ফুটবল কিকের গতি মাপুন, লাইভ বা স্লো-মোশনে
```

---

## 4. Full description, en-US (limit 4000)

<!-- play:full:en-US max=4000 -->
```text
Ball Speedometer turns your phone into a ball speed meter for cricket and football. Put the phone on a tripod side-on to the pitch, tap two marks whose distance you know, and bowl: the bowling speed appears on a live gauge in km/h or mph moments after the ball passes.

Made for net practice, coaching and backyard games. It measures fast bowling, spin bowling, throws from the field and football kicks, and gives every result its own ± error margin.

WHAT YOU CAN MEASURE
• Cricket bowling speed: fast bowling, medium pace and spin
• Throw speed from the outfield
• Football (soccer) kick and shot speed: penalties, free kicks and long balls
• Other balls, using your own ball size

HOW THE SPEED IS MEASURED
The camera watches the path you calibrated and follows the ball frame by frame. Each position is placed on the real distance you marked, and a physics model with air drag and gravity is fitted to the flight. You get the release speed, plus average speed, end speed, speed after the bounce, flight time and a confidence rating.

LIVE CAMERA MODE
• A big live speedometer gauge in km/h or mph
• Stumps-to-stumps preset (20.12 m) for cricket and a penalty-spot preset for football
• Four-mark calibration for cricket when the camera cannot be square to the pitch
• Light and steadiness check, plus a flash button for evening sessions
• Spoken results in English, and in Bangla where your phone has a Bangla voice
• 60 or 120 frames per second where your phone supports it

SLOW-MOTION VIDEO ANALYSIS
• Import a slow-motion video from your gallery, for example 240 fps
• The app reads the capture frame rate when the video stores it, and asks you when it does not
• Step through the frames, mark a known distance and measure the ball speed from the clip

PLAYERS, HISTORY AND PROGRESS
• Tag each delivery or shot with a player
• Personal bests for bowling, throws and kicks
• Best, average and a trend chart of recent results
• Share a result card with your team or coach

TRY IT ANYWHERE WITH DEMO MODE
Demo mode shows a simulated pitch and deliveries, so you can learn the app before you go to the nets.

ACCURACY — PLEASE READ
Every speed is an estimate. Accuracy depends on your setup: a phone that does not move, a camera square to the ball's path, careful calibration taps, how far the ball travels from the marked line, the light and the frame rate. Each result shows its own error margin, and the built-in setup guide walks you through a good setup. Ball Speedometer is a training aid, not a certified measuring instrument, so do not use it for umpiring decisions or records.

PRIVATE AND OFFLINE
• Works offline: the app does not use the internet
• Camera frames are processed on your phone and never stored or sent
• No account, no ads, no analytics
• Your measurements stay on your device

SETUP TIPS FOR NETS AND MATCHES
• Use a tripod, or prop the phone so it cannot move
• Place the phone side-on, level and square to the ball's path, 15–25 m back, so it sees the whole run of the ball
• Tap the base of both sets of stumps, or two marks you have measured
• Bright, even light helps the camera see the ball

Available in English and বাংলা (Bangla).
```

---

## 5. Full description, bn-BD (limit 4000)

<!-- play:full:bn-BD max=4000 -->
```text
বল স্পিডোমিটার আপনার ফোনকে ক্রিকেট ও ফুটবলের বল স্পিড মিটারে পরিণত করে। ফোনটি ট্রাইপডে পিচের পাশ থেকে (সাইড-অন) বসান, জানা দূরত্বের দুটি চিহ্নে ট্যাপ করুন, তারপর বল করুন: বল পার হওয়ার কয়েক মুহূর্তের মধ্যেই লাইভ গেজে বোলিং স্পিড দেখা যাবে, কিমি/ঘণ্টা বা মাইল/ঘণ্টায়।

নেট প্র্যাকটিস, কোচিং আর পাড়ার খেলার জন্য তৈরি। ফাস্ট বোলিং, স্পিন বোলিং, ফিল্ডিং থেকে থ্রো এবং ফুটবল কিক মাপে, আর প্রতিটি ফলাফলের সঙ্গে তার নিজের ± ত্রুটির সীমা দেখায়।

যা মাপতে পারবেন
• ক্রিকেট বোলিং স্পিড: ফাস্ট বোলিং, মিডিয়াম পেস ও স্পিন
• আউটফিল্ড থেকে থ্রোর গতি
• ফুটবলের কিক ও শটের গতি: পেনাল্টি, ফ্রি কিক ও লং বল
• অন্য বল, আপনার দেওয়া বলের মাপ অনুযায়ী

গতি যেভাবে মাপা হয়
ক্যামেরা আপনার ক্যালিব্রেট করা পথে নজর রাখে এবং ফ্রেম ধরে ধরে বলটিকে অনুসরণ করে। প্রতিটি অবস্থানকে আপনার চিহ্নিত আসল দূরত্বে বসানো হয়, তারপর বাতাসের বাধা ও মাধ্যাকর্ষণসহ একটি পদার্থবিজ্ঞান মডেল বলের উড়ানের সঙ্গে মেলানো হয়। ফলাফলে পাবেন রিলিজ স্পিড, সঙ্গে গড় গতি, শেষ গতি, বাউন্সের পরের গতি, উড়ানের সময় ও আস্থার মাত্রা।

লাইভ ক্যামেরা মোড
• বড় লাইভ স্পিডোমিটার গেজ, কিমি/ঘণ্টা বা মাইল/ঘণ্টায়
• ক্রিকেটে স্টাম্প থেকে স্টাম্প (২০.১২ মি), ফুটবলে পেনাল্টি স্পটের প্রিসেট
• ক্যামেরা পিচের সঙ্গে সমকোণে রাখা না গেলে ক্রিকেটে চার-চিহ্নের ক্যালিব্রেশন
• আলো ও স্থিরতার চেক, আর সন্ধ্যার সেশনের জন্য ফ্ল্যাশ বোতাম
• কণ্ঠে ফলাফল: ইংরেজিতে, আর ফোনে বাংলা কণ্ঠ থাকলে বাংলায়
• ফোন সমর্থন করলে সেকেন্ডে ৬০ বা ১২০ ফ্রেম

স্লো-মোশন ভিডিও বিশ্লেষণ
• গ্যালারি থেকে স্লো-মোশন ভিডিও আনুন, যেমন ২৪০ fps
• ভিডিওতে ধারণ-ফ্রেম রেট সংরক্ষিত থাকলে অ্যাপ তা পড়ে নেয়, না থাকলে আপনাকে জিজ্ঞেস করে
• ফ্রেম ধরে ধরে এগোন, জানা দূরত্ব চিহ্নিত করুন এবং ক্লিপ থেকে বলের গতি মাপুন

খেলোয়াড়, ইতিহাস ও উন্নতি
• প্রতিটি বল বা শটে খেলোয়াড়ের নাম যুক্ত করুন
• বোলিং, থ্রো ও কিকের ব্যক্তিগত সেরা (পার্সোনাল বেস্ট)
• সেরা, গড় এবং সাম্প্রতিক ফলাফলের ট্রেন্ড চার্ট
• দল বা কোচের সঙ্গে ফলাফলের কার্ড শেয়ার করুন

ডেমো মোডে যেকোনো জায়গায় চেষ্টা করুন
ডেমো মোড একটি সিমুলেটেড পিচ ও ডেলিভারি দেখায়, যাতে নেটে যাওয়ার আগেই অ্যাপটি শিখে নিতে পারেন।

নির্ভুলতা — অনুগ্রহ করে পড়ুন
প্রতিটি গতি একটি অনুমান। নির্ভুলতা আপনার সেটআপের ওপর নির্ভর করে: ফোন নড়বে না, ক্যামেরা বলের পথের সঙ্গে সমকোণে থাকবে, ক্যালিব্রেশনের ট্যাপ যত্ন করে দিতে হবে; চিহ্নিত রেখা থেকে বল কতটা দূর দিয়ে যায়, আলো ও ফ্রেম রেটও প্রভাব ফেলে। প্রতিটি ফলাফলে তার নিজের ত্রুটির সীমা দেখানো হয়, আর অ্যাপের সেটআপ গাইড ভালো সেটআপ ধাপে ধাপে দেখিয়ে দেয়। বল স্পিডোমিটার একটি অনুশীলন-সহায়ক, কোনো প্রত্যয়িত পরিমাপ যন্ত্র নয়, তাই আম্পায়ারিংয়ের সিদ্ধান্ত বা রেকর্ডের জন্য এটি ব্যবহার করবেন না।

গোপনীয় ও অফলাইন
• অফলাইনে চলে: অ্যাপটি ইন্টারনেট ব্যবহার করে না
• ক্যামেরার ফ্রেম আপনার ফোনেই প্রক্রিয়া হয়, কখনো সংরক্ষণ বা পাঠানো হয় না
• কোনো অ্যাকাউন্ট, বিজ্ঞাপন বা অ্যানালিটিক্স নেই
• আপনার মাপ আপনার ডিভাইসেই থাকে

নেট ও ম্যাচে সেটআপের টিপস
• ট্রাইপড ব্যবহার করুন, বা ফোনটি এমনভাবে ঠেস দিয়ে রাখুন যাতে না নড়ে
• ফোন পাশ থেকে, সমতলে ও বলের পথের সঙ্গে সমকোণে রাখুন, ১৫–২৫ মি দূরে, যাতে বলের পুরো পথ দেখা যায়
• দুই প্রান্তের স্টাম্পের গোড়ায়, বা আপনার মাপা দুটি চিহ্নে ট্যাপ করুন
• উজ্জ্বল, সমান আলো ক্যামেরাকে বল দেখতে সাহায্য করে

ইংরেজি ও বাংলায় পাওয়া যায়।
```

---

## 6. ASO keyword plan

Google Play ranks a listing on the words in the **name** (strongest), the **short
description**, and how naturally and how often terms appear in the **full description**. It
does not read a hidden keyword field, and it penalises keyword lists and repetition. So each
target phrase appears in a real sentence, a few times, never in a list.

| Priority | Search phrase people type | Where it appears |
|---|---|---|
| 1 | cricket speed / ball speedometer | Name, short, full (intro) |
| 1 | bowling speed, bowling speed meter | Short ("bowling speed meter"), full ×3 |
| 1 | ball speed, ball speed meter | Full (intro, slow-motion) |
| 2 | football kick speed, shot speed, soccer | Short ("football kick speed"), full ×3, screenshot 3 |
| 2 | fast bowling, spin bowling, pace | Full (intro, "What you can measure") |
| 2 | speedometer, speed meter, km/h, mph | Name, short, full, every screenshot |
| 3 | throw speed | Full ("What you can measure") |
| 3 | slow motion video, 240 fps | Full (video section) |
| 3 | net practice, nets, coaching, training aid | Full (intro, tips, accuracy) |
| 3 | offline, no internet | Full ("Private and offline") |
| bn | ক্রিকেট বোলিং স্পিড, বল স্পিড মিটার, ফুটবল কিক, স্পিডোমিটার | bn-BD name, short, full |

Other ASO levers in this folder:
- **Screenshots** carry the same phrases in their headlines: "Bowling speed live", "Football
  shot speed". The first three are what most people see, so they show the live gauge, the
  result detail and football.
- **Feature graphic** says "Cricket & football ball speed from your camera".
- **Ratings and reviews** weigh heavily. Reply to reviews, and fix what people report.
- After launch, check **Play Console → Grow users → Store performance → Store analysis** for
  the real search terms that bring installs. Then tune the full description, one change at a
  time, at most every few weeks.
- Optional: run a **store listing experiment** (Grow users → Store listing experiments) on the
  name or the first screenshot.

Words we do **not** target, because they break §1: "radar", "speed gun", "best", "accurate".

---

## 7. Screenshots

Upload `screenshots/phone/01…07` in this order. Each is 1080×1920 (9:16), a 24-bit PNG, with a
caption frame in the brand style: `#07090D` background, Barlow Condensed headline, volt
`#C8FF2E` accent.

| # | File | Headline | Screen |
|---|---|---|---|
| 1 | `01-live-bowling-speed.png` | Bowling speed **live** | Live screen right after a delivery |
| 2 | `02-every-ball-explained.png` | Every ball **explained** | Result detail: gauge, ± margin, confidence, speeds |
| 3 | `03-football-shot-speed.png` | Football **shot speed** | Live screen after a football kick |
| 4 | `04-calibrate-in-two-taps.png` | Calibrate in **two taps** | Calibration with the stumps preset |
| 5 | `05-track-your-progress.png` | Track your **progress** | History with best, average and trend |
| 6 | `06-cricket-and-football.png` | Cricket and **football** | Home: personal best and sports |
| 7 | `07-setup-guide.png` | Set up in **a minute** | Setup guide with the side-on diagram |

How they are made, and what is real:
- Every screen is the app's own UI, rendered from its widgets with its own fonts by
  `tools/store/store_screenshots_test.dart`. Nothing is drawn by hand.
- Screens 1, 3 and 4 run in the app's **Demo mode**: the simulated pitch and demo deliveries
  that ship in the app, so they keep the app's "DEMO" badge. The speeds on them are the demo's
  output, not a field measurement.
- The history, home and detail data is a sample practice session.
- When you have a real session at the nets in good light, consider replacing screenshot 1 with
  a real capture. Take it with the phone connected over USB:
  `adb exec-out screencap -p > live.png`. Keep the ± margin that the app showed.

Bangla screenshots: none for now. The bn-BD listing shows the English set, which Play allows.

---

## 8. Store settings and app content

| Field | Value |
|---|---|
| App or game | App |
| Category | **Sports** |
| Tags | Up to 5 from Play's list. Choose the closest to: Cricket; Football / Soccer; Sports training / coaching; Fitness; Camera. Only tags that describe the app. |
| Contact email | `riadrayhan111@gmail.com` |
| Website | `https://riadrayhan.github.io/Ball_Speedometer/` |
| Privacy policy URL | `https://riadrayhan.github.io/Ball_Speedometer/privacy-policy.html` |
| Price | Free. No in-app purchases. "Contains ads": **No** |
| Target audience | 13 and over (the app is not directed at children; see the privacy policy §8) |
| Data safety | Answer from `docs/DATA_SAFETY.md`: no data collected or shared |
| Content rating | Fill in the questionnaire honestly: a sports utility with no violence, user content, gambling or chat |

---

## 9. Accuracy figures: when you may add them

The full descriptions above use the **pre-validation** accuracy paragraph: no numbers. Add
numbers only after `docs/ACCURACY_VALIDATION.md` has passed for the version you ship. Then
replace the paragraph under "ACCURACY — PLEASE READ" (and the Bangla one) with the following,
using the measured ranges. Never publish ranges tighter than the validation report.

en-US:
```text
Every speed is an estimate. With a correct side-on tripod setup, live readings are typically within about ±2–4 % (about ±3–5 km/h at 130 km/h). Slow-motion analysis at 240 fps is typically within about ±1–2 %. Accuracy depends on your setup: a phone that does not move, a camera square to the ball's path, careful calibration taps, how far the ball travels from the marked line, the light and the frame rate. The built-in setup guide walks you through it. Ball Speedometer is a training aid, not a certified measuring instrument.
```

bn-BD:
```text
প্রতিটি গতি একটি অনুমান। সঠিকভাবে পাশ থেকে ট্রাইপডে বসালে লাইভ রিডিং সাধারণত প্রায় ±২–৪ %-এর মধ্যে থাকে (ঘণ্টায় ১৩০ কিমিতে প্রায় ±৩–৫ কিমি)। ২৪০ fps-এ স্লো-মোশন বিশ্লেষণ সাধারণত প্রায় ±১–২ %-এর মধ্যে থাকে। নির্ভুলতা আপনার সেটআপের ওপর নির্ভর করে: ফোন নড়বে না, ক্যামেরা বলের পথের সঙ্গে সমকোণে থাকবে, ক্যালিব্রেশনের ট্যাপ যত্ন করে দিতে হবে; চিহ্নিত রেখা থেকে বল কতটা দূর দিয়ে যায়, আলো ও ফ্রেম রেটও প্রভাব ফেলে। অ্যাপের সেটআপ গাইড ধাপে ধাপে দেখিয়ে দেয়। বল স্পিডোমিটার একটি অনুশীলন-সহায়ক, কোনো প্রত্যয়িত পরিমাপ যন্ত্র নয়।
```

If only one mode passed, keep only the sentence for that mode.

---

## 10. Release notes (limit 500 per language)

<!-- play:release:en-US max=500 -->
```text
First release of Ball Speedometer.
• Live ball speed from the camera for cricket bowling, throws and football kicks
• Slow-motion video analysis
• Players, personal bests and history saved on your phone
• Flash button and light check for evening sessions
• English and Bangla
Speeds are estimates; follow the setup guide for good results.
```

<!-- play:release:bn-BD max=500 -->
```text
বল স্পিডোমিটারের প্রথম সংস্করণ।
• ক্রিকেট বোলিং, থ্রো ও ফুটবল কিকের জন্য ক্যামেরায় লাইভ বলের গতি
• স্লো-মোশন ভিডিও বিশ্লেষণ
• খেলোয়াড়, ব্যক্তিগত সেরা ও ইতিহাস আপনার ফোনেই সংরক্ষিত
• সন্ধ্যার সেশনের জন্য ফ্ল্যাশ বোতাম ও আলোর চেক
• ইংরেজি ও বাংলা
গতিগুলো অনুমান; ভালো ফলাফলের জন্য সেটআপ গাইড অনুসরণ করুন।
```

For later versions, list the changes people will notice first. Describe changes to measuring
("better detection in low light") without new accuracy claims, unless a new validation report
supports them.
