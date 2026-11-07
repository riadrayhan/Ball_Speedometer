# Ball Speedometer — Play Console declarations

These are the answers for Play Console > Policy > **App content**, covering the Data safety form,
content rating, target audience and the other declarations, with the reasoning behind each one
so they can be re-checked.

**These answers are only true while the release build:**
- requests only the CAMERA permission, with **no INTERNET permission**;
- contains no analytics, crash-reporting, advertising or attribution SDK;
- has no account or sign-in;
- stores measurements only on the device.

RELEASE.md §4.2 checks the permissions on every build. If any of the above changes, redo this
document and PRIVACY_POLICY.md **before** uploading. Common triggers:
- adding Firebase (Analytics, Crashlytics, Remote Config) or AdMob;
- a plugin that adds `INTERNET`;
- cloud sync;
- a "send feedback with logs" feature that uploads data.

---

## 1. Data safety form

Google's definition: "Collect" means transmitting data from your app off a user's device. Data
that is only processed locally on the user's device and never sent off it does not need to be
disclosed. Developers whose apps collect no user data must still complete the form and provide a
privacy policy.

### Step "Data collection and security"

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **No** |

Answering **No** skips the follow-up questions. If a later revision of the form still shows
them, answer:
- "Is all of the user data collected by your app encrypted in transit?" → not applicable / No data
  is collected.
- "Do you provide a way for users to request that their data be deleted?" → not applicable / No
  data is collected. Users can delete everything on the device: in-app history delete, Clear
  storage, or uninstall.
- Independent security review: **not done**. It is optional.

### Resulting store label

- "No data shared with third parties"
- "No data collected"

### Why each data type is "not collected"

| Play data type | What the app does | Why it is not collection |
|---|---|---|
| Photos and videos | Camera frames are analysed in memory and discarded. An imported slow-motion video is read and decoded on the device. | Processed only on the device and never transmitted (on-device exemption). Nothing is uploaded. |
| Files and docs | The video the user picks with the system photo picker. The picker may place a temporary copy in the app-private cache. | Read only on the device. Never transmitted. |
| App activity (interactions, in-app search, other actions) | Measurement history and settings are stored in app-private storage. | Stays on the device. The app has no network access, so it cannot transmit it. |
| App info and performance (crash logs, diagnostics) | The app includes no crash or diagnostics SDK. | Android vitals crash and ANR data is collected by Google Play and Android from users who opted in to usage and diagnostics. The app's own code does not collect it. |
| Device or other IDs | None read. No advertising ID. | Not accessed. |
| Location | No location permission. | Not accessed. |
| Personal info, Financial info, Messages, Contacts, Calendar, Web browsing | None. | Not accessed. |
| Audio | No microphone permission. Text-to-speech only *plays* sound. | Not accessed. The result text is passed to the device's TTS engine on the device, and that engine is a separate app with its own policy. |
| Health and fitness | The app measures the speed of a **ball**. It does not measure the user's body, activity or fitness. | Not accessed. |

#### Android Auto Backup (`android:allowBackup="true"`)

Android may include the app's history and settings in the user's own device backup to their
Google account. This is not collection by the app:
- The backup is made by the Android OS under the user's own account and setting.
- The developer has no access to it, and the data never reaches the developer or any third
  party.
- On Android 9+ with a screen lock, Android encrypts the backup on the device with the user's
  lock-screen credential, which matches the end-to-end encryption exemption.

The privacy policy discloses this behaviour in §3. This is our reading of the form, because
Google's Data safety help does not mention Android backup. If Google's guidance changes, or
reviewers disagree, the conservative alternative is to disable backup for the history file with
`android:dataExtractionRules` / `android:fullBackupContent` in the manifest. That file belongs to
the orchestrator.

#### User-initiated sharing

When the user taps Share, the result goes through the Android share sheet to an app the user
picks. Google's guidance excludes sharing "based on a specific user-initiated action, where the
user reasonably expects the data to be shared". Nothing is collected by us in the process.

---

## 2. Other App content declarations

| Declaration | Answer | Notes |
|---|---|---|
| Privacy policy | URL of the hosted PRIVACY_POLICY.md | It must be public, HTTPS and not a PDF. Fill in the `[...]` placeholders first. |
| Ads | **No, my app does not contain ads** | No ad SDK. Check the merged manifest has no `AD_ID` permission. |
| App access | **All functionality is available without special access** | No login. See "Instructions for reviewers" below. |
| Content rating | IARC questionnaire, section 3 | |
| Target audience and content | Section 4 | |
| News apps | **No** | |
| COVID-19 contact tracing and status apps | **No / not applicable** | |
| Data safety | Section 1 | |
| Government apps | **No** | |
| Financial features | **My app doesn't provide any financial features** | |
| Health apps (if the declaration is shown) | **My app does not have any health features** | It measures a ball's speed, not the user's health or fitness. |
| Advertising ID | **No**, the app does not use an advertising ID | Requires that no dependency merges `com.google.android.gms.permission.AD_ID` (RELEASE.md §4.2). |
| Photo and video permissions | **Not applicable**: no `READ_MEDIA_IMAGES`/`READ_MEDIA_VIDEO` declared | Videos are chosen through the system photo picker, which needs no permission. Do not add media permissions: they would need a Play declaration that this app does not qualify for. |
| Foreground service, full-screen intent, exact alarms, accessibility API, VPN, SMS/call log, all-files access | **Not used** | No declarations needed. If one of these appears in the merged manifest, find out why. |

**Instructions for reviewers** (paste into App access > "Add instructions" only if Play asks;
otherwise "all functionality available" is enough):

```text
No account is needed. Grant the Camera permission when asked.
Live mode: choose a sport, place the phone so it sees a straight path, tap two points on the ground along the path and enter their distance (for cricket the defaults are the two sets of stumps, 0 m and 20.12 m), then roll or throw a ball along the path. A speed appears after the ball passes.
Slow-motion analysis: open Video analysis, pick any slow-motion clip of a thrown or kicked ball, mark two points with a known distance and run the analysis.
The app has no internet access, no ads and no in-app purchases.
```

---

## 3. Content rating (IARC questionnaire)

- Email for the rating certificate: `[CONTACT EMAIL]`.
- Category: **"All Other App Types"** (named "Utility, Productivity, Communication, or Other" in
  older versions of the form). Do not choose Game: the app is a measurement utility.

| Topic | Answer | Why |
|---|---|---|
| Violence (realistic, fantasy, blood, gore) | No | Sports measurement only. |
| Fear / horror | No | |
| Sexuality, nudity | No | |
| Gambling (real or simulated), betting odds, loot boxes | No | |
| Language (profanity, crude humour) | No | |
| Controlled substances (drugs, alcohol, tobacco) | No | |
| Users can interact or exchange content with each other | No | No chat, no accounts, no online features. Sharing through the Android share sheet hands content to other apps and is not in-app user interaction. |
| Shares the user's current physical location with other users | No | No location access. |
| Allows users to purchase digital goods | No | |
| Unrestricted internet or web browsing | No | No internet permission, no web view browser. |
| User-generated content shown to others | No | |
| Promotes or depicts age-restricted products | No | |

Expected result: Everyone / PEGI 3 / USK 0 / ESRB Everyone / ClassInd L, or the equivalent in
other regions. This is the expected outcome, not a guarantee: IARC assigns the actual ratings.
Re-take the questionnaire whenever content changes, for example if online features, ads or
user-generated content are added.

## 4. Target audience and content

- **Target age groups: 13–15, 16–17, 18 and over.** Do not select the under-13 groups.
- "Could your store listing unintentionally appeal to children?" **No.**
  - The listing uses no cartoon characters or child-directed language.
  - It shows sports equipment and a gauge, aimed at players, coaches and parents.
- Why not under 13:
  - The app is a coaching and training tool. Its setup puts a phone on a tripod near a live
    cricket pitch or football area, which is an adult-supervised activity.
  - Targeting children brings the app under the **Families policy** and extra review. The app
    would technically comply (no data collection, no ads, no third-party SDKs), but the audience
    does not justify the obligations.
- If the team later decides to include children:
  - Select the under-13 age groups only after reading the Families policy requirements.
  - Keep the "no ads, no data, no SDKs" stance, because that is what makes compliance possible.
  - Review the store listing for child appeal.
  - Re-check every Data safety answer.
- **Children in the privacy policy:** §8 already states that the app collects no personal
  information from anyone, including children, and recommends supervision for safety.

## 5. Re-audit checklist (every release)

- [ ] Merged release manifest permissions: CAMERA only (RELEASE.md §4.2).
- [ ] No new dependency that sends data. Check `flutter pub deps` and the Gradle dependencies
      for `firebase`, `analytics`, `crashlytics`, `sentry`, `ads`, `appsflyer`, `facebook` and
      similar names.
- [ ] What is stored on the device is unchanged. If thumbnails, frames or video are now saved,
      update PRIVACY_POLICY.md §3 and section 1 here.
- [ ] Content-rating answers still accurate.
- [ ] Target audience unchanged.
- [ ] Privacy-policy URL reachable, with no `[...]` placeholders left.
