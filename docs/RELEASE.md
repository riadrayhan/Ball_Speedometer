# Ball Speedometer — Release guide

How to sign, build, verify and ship Ball Speedometer (`com.riad.ball_speedometer`) on Google
Play. Written for Windows PowerShell on the team's build machine. Paths assume:

| Tool | Path |
|---|---|
| Flutter 3.38.5 | `C:\src\flutter\bin\flutter` |
| JDK 21 (keytool) | `C:\Program Files\Java\jdk-21\bin\keytool.exe` |
| Android SDK | `C:\Android\Sdk` |
| build-tools (zipalign, aapt2) | `C:\Android\Sdk\build-tools\36.1.0\` (35.0.0+ is needed for `zipalign -P 16`) |
| NDK llvm-readelf | `C:\Android\Sdk\ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\llvm-readelf.exe` |
| bundletool | download `bundletool-all-1.18.x.jar` from <https://github.com/google/bundletool/releases> to `%USERPROFILE%\tools\bundletool.jar` |

Related documents: [playconsole file/PLAY_CONSOLE_LISTING.md](../playconsole%20file/PLAY_CONSOLE_LISTING.md) (store text, graphics, screenshots),
[DATA_SAFETY.md](DATA_SAFETY.md) (Play Console declarations),
[PRIVACY_POLICY.md](PRIVACY_POLICY.md) (must be hosted at a public URL),
[ACCURACY_VALIDATION.md](ACCURACY_VALIDATION.md) (must pass before accuracy numbers are published).

---

## 1. One-time setup

### 1.1 Create the upload keystore

The upload key signs what you upload. Google Play App Signing (section 6) holds the real
app-signing key, so a lost upload key can be replaced. A lost key still blocks releases for
days, so back it up.

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\keys" | Out-Null
& "C:\Program Files\Java\jdk-21\bin\keytool.exe" -genkeypair -v `
  -keystore "$env:USERPROFILE\keys\ball_speedometer_upload.jks" `
  -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

- keytool asks for a keystore password, then for your name, organisation and country. These go
  into the certificate. Anyone who inspects the APK can see them.
- JDK 21 creates a PKCS12 keystore. **PKCS12 keystores have one password**: keytool ignores a
  separate key password. In `key.properties`, set `keyPassword` to the same value as
  `storePassword`.
- Check the result:
  `& "C:\Program Files\Java\jdk-21\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\keys\ball_speedometer_upload.jks" -alias upload`
- Back up the `.jks` file and its password in the team password manager, plus one offline copy.
  Keep the keystore outside the repository. `.gitignore` already ignores `*.jks` and `*.keystore`.

### 1.2 `android/key.properties` (never commit)

Create `android/key.properties` with exactly these four keys:

```properties
storePassword=<keystore password>
keyPassword=<same password as storePassword (PKCS12)>
keyAlias=upload
storeFile=C:/Users/<you>/keys/ball_speedometer_upload.jks
```

- Use forward slashes, or double backslashes (`C:\\Users\\...`). A single `\` is an escape
  character in `.properties` files.
- `storeFile` is resolved from `android/app/`, so use an absolute path.
- The file is git-ignored (`/android/key.properties` in the root `.gitignore`, and
  `key.properties` in `android/.gitignore`). Confirm with `git check-ignore -v android/key.properties`
  before the first commit on a new machine.
- **Pitfall:** without `key.properties`, `android/app/build.gradle.kts` signs release builds with
  the **debug** key, so `flutter run --release` still works. Play rejects a debug-signed bundle.
  Section 4.1 checks for this.

### 1.3 CI signing

On CI, keep the keystore as a base64 secret and the passwords as separate secrets. Write both
files before the build and delete them in an `always()` step:

```powershell
[IO.File]::WriteAllBytes("$env:RUNNER_TEMP\upload.jks", [Convert]::FromBase64String($env:UPLOAD_KEYSTORE_B64))
@"
storePassword=$env:UPLOAD_STORE_PASSWORD
keyPassword=$env:UPLOAD_STORE_PASSWORD
keyAlias=upload
storeFile=$($env:RUNNER_TEMP -replace '\\','/')/upload.jks
"@ | Out-File -Encoding ascii android\key.properties
```

---

## 2. Versioning

`pubspec.yaml` holds the version: `version: <versionName>+<versionCode>`, for example
`version: 1.0.0+1`. `flutter.versionName` and `flutter.versionCode` feed
`android/app/build.gradle.kts`.

- **versionCode** is an integer. It must be higher than every code you have ever uploaded to any
  track of this app, including a draft that was never rolled out. Increase it by 1 for every
  upload.
- **versionName** uses `MAJOR.MINOR.PATCH`:
  - PATCH for fixes only.
  - MINOR for new features, or for changes to measurement behaviour (engine, vision or
    calibration).
  - MAJOR for incompatible changes to stored data, such as the history format.
- To override the version for one build without editing pubspec:
  `flutter build appbundle --build-name 1.0.1 --build-number 7 ...`
- Tag every uploaded build in git (`v1.0.1+7`). Archive its symbols (section 3.2) under the same
  name.
- Release notes, 500 characters maximum per language, go in Play Console for en-US and bn-BD. The
  template is in `playconsole file/PLAY_CONSOLE_LISTING.md` §10.

---

## 3. Build

### 3.1 Pre-flight (all must pass)

```powershell
cd "C:\Users\BM COMPUTERS\AndroidStudioProjects\ball_speedometer"
flutter pub get
flutter analyze                      # zero issues
flutter test
cd android; .\gradlew :engine:test --console=plain; cd ..   # engine accuracy matrix
```

If the brand art changed, regenerate it first. Never hand-edit the generated files.

```powershell
python tools\icons\generate_assets.py      # launcher icons, splash icon, store graphics
```

### 3.2 Release bundle

```powershell
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```

- Output: `build\app\outputs\bundle\release\app-release.aab`.
- `--obfuscate` renames Dart symbols. It only works with `--split-debug-info`, which writes
  `build\symbols\app.android-<abi>.symbols`. Archive the whole `build\symbols` folder with the
  version tag: without it, Dart stack traces from that build cannot be decoded. To decode one:
  `flutter symbolize -i trace.txt -d build\symbols\app.android-arm64.symbols`.
- Optional name map for debugging: add
  `--extra-gen-snapshot-options=--save-obfuscation-map=build/symbols/map.json`.
- R8 is always on for Flutter release builds. The plugin applies
  `proguard-android-optimize.txt`, Flutter's rules and `android/app/proguard-rules.pro`. The AAB
  already contains the R8 mapping and the native `libflutter.so.sym` debug symbols, and Play
  Console uses them automatically for Java/Kotlin and native traces. Dart symbols are **not**
  uploaded, so keep the `build\symbols` archive.
- Obfuscation pitfalls: code must not depend on `runtimeType.toString()` or class names. Enum
  `.name` values are kept, so stored keys like `cricket_bowling` are safe.

### 3.3 APKs for device testing (built from the same bundle)

Test the exact binary you upload. Build the APKs from the AAB with bundletool. Do not run a
second `flutter build`: it produces different Dart symbols.

```powershell
$BT = "$env:USERPROFILE\tools\bundletool.jar"
$AAB = "build\app\outputs\bundle\release\app-release.aab"
# Universal APK (signed with the upload key) for side-loading and the checks below:
java -jar $BT build-apks --bundle=$AAB --output=build\release.apks --mode=universal --overwrite `
  --ks="$env:USERPROFILE\keys\ball_speedometer_upload.jks" --ks-key-alias=upload
New-Item -ItemType Directory -Force build\release_apks | Out-Null
tar -xf build\release.apks -C build\release_apks          # -> build\release_apks\universal.apk
# Or install the device-specific split APKs straight to a connected phone:
java -jar $BT install-apks --apks=build\release.apks
```

bundletool asks for the keystore password. On a developer machine you can leave out `--ks` and
`--ks-key-alias`. bundletool then signs with the local debug key, which is fine for the alignment
checks but not for testing upgrades over a Play-installed copy.

---

## 4. Verify the release build

Run every check on every release. A failed check blocks the upload.

### 4.1 Signed with the upload key, not the debug key

```powershell
& "C:\Program Files\Java\jdk-21\bin\keytool.exe" -printcert -jarfile build\app\outputs\bundle\release\app-release.aab
```

The `Owner:` line must match the upload certificate from section 1.1. If it shows
`CN=Android Debug`, `key.properties` was missing or wrong.

### 4.2 Permissions: only CAMERA

The privacy policy and the Data safety form both say the release build has no internet access.
Check this on every build, because a new plugin can add permissions through manifest merging.

```powershell
& "C:\Android\Sdk\build-tools\36.1.0\aapt2.exe" dump permissions build\release_apks\universal.apk
```

Expected: `android.permission.CAMERA` and the AndroidX-internal
`com.riad.ball_speedometer.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (a signature permission
from androidx.core, not shown to users). **Any** of these blocks the release until
PRIVACY_POLICY.md and DATA_SAFETY.md are re-done:
- `android.permission.INTERNET`
- `ACCESS_NETWORK_STATE`
- `com.google.android.gms.permission.AD_ID`
- any `READ_MEDIA_*` or storage permission
- any location permission

The debug and profile builds legitimately add `INTERNET` for the Flutter tool.

### 4.3 16 KB memory pages

Google Play requires 64-bit native code to support 16 KB pages for apps that target API 35+.
`developer.android.com` states that from 1 February 2027, updates that do not comply cannot be
released. Treat it as mandatory now. This app ships native code from the Flutter engine, the
Dart AOT snapshot, OpenCV 4.14.0 (with `libc++_shared.so`) and CameraX. AGP 8.13 and NDK r28
align by default, but a new or changed dependency can break alignment. Verify every build.

**a) Bundle config** must request 16 KB alignment for uncompressed native libraries:

```powershell
java -jar $BT dump config --bundle=$AAB | Select-String -Pattern alignment
```

Expected: `"alignment": "PAGE_ALIGNMENT_16K"`.

**b) Zip alignment** of the APK built from that bundle (needs build-tools 35.0.0+):

```powershell
& "C:\Android\Sdk\build-tools\36.1.0\zipalign.exe" -c -P 16 -v 4 build\release_apks\universal.apk
```

Expected last line: `Verification successful`.

**c) ELF alignment** of every 64-bit `.so`. Every `LOAD` segment must have Align `0x4000` or
higher:

```powershell
$readelf = "C:\Android\Sdk\ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\llvm-readelf.exe"
New-Item -ItemType Directory -Force build\apk_contents | Out-Null
tar -xf build\release_apks\universal.apk -C build\apk_contents lib
foreach ($abi in "arm64-v8a", "x86_64") {
  foreach ($so in Get-ChildItem "build\apk_contents\lib\$abi" -Filter *.so) {
    $aligns = & $readelf -Wl $so.FullName | Select-String '^\s*LOAD\s' |
      ForEach-Object { [Convert]::ToInt64(($_.Line.Trim() -split '\s+')[-1], 16) }
    $min = ($aligns | Measure-Object -Minimum).Minimum
    $state = if ($min -ge 0x4000) { "OK" } else { "UNALIGNED" }
    "{0,-10} {1,-40} min LOAD align 0x{2:X}  {3}" -f $abi, $so.Name, $min, $state
  }
}
```

Every row must say `OK`. `armeabi-v7a` libraries may stay at `0x1000`, because Google only
requires the 64-bit ABIs. `lib/x86` is excluded from the build on purpose.

**d) RELRO.** Newer Play and Android Studio checks also look at `GNU_RELRO`. The segment is fine
in either of two cases:
- `(VirtAddr + MemSiz)` of `GNU_RELRO` is a multiple of `0x4000`;
- `GNU_RELRO` ends exactly where its containing RW `LOAD` segment ends, with the writable data
  in a separate `LOAD`.

Check the libraries you changed or added:

```powershell
& $readelf -Wl build\apk_contents\lib\arm64-v8a\libopencv_java4.so | Select-String 'LOAD|RELRO'
```

Android Studio's APK Analyzer (Build > Analyze APK) shows both the alignment and the RELRO status
per library. It is the quickest visual check. OpenCV 4.14.0, Flutter 3.38.5 `libflutter.so` /
`libapp.so` and `libc++_shared.so` passed both checks when this guide was written. Never move
OpenCV to a dynamic version: Maven's "release" is 5.0.0, which is not aligned.

**e) Runtime on a 16 KB device.** Install the APKs on the "Google APIs Experimental 16 KB Page
Size" emulator image (the `Pixel_9_Pro` AVD), or on a Pixel 8/9 with Developer options >
"Boot with 16KB page size". First confirm `adb shell getconf PAGE_SIZE` prints `16384`. Then:
1. Cold-start the app.
2. Open the live camera.
3. Run a video analysis.
4. Confirm `adb logcat` shows no `dlopen` or alignment errors and no page-size-compat warning
   dialog.

After upload, Play Console > App bundle explorer also reports 16 KB support for the bundle.

### 4.4 Launch and icon

On the Android 8–11 and 12+ devices from the matrix:
- Cold start shows the dark background with the gauge logo, then the app, with no white frame.
- The launcher icon is correct under the circle and squircle masks.
- On Android 13+, with Wallpaper & style > Themed icons turned on, the monochrome icon appears.

---

## 5. Play Console setup (first release only)

1. **Create app:** name "Ball Speedometer", default language English (United States) – en-US,
   App, Free. Accept the declarations.
2. **Store listing:** run `python tools/store/build_store_assets.py`, then enter the text from
   `playconsole file/PLAY_CONSOLE_LISTING.md` in en-US and add the Bengali (bn-BD) translation.
   Upload `playconsole file/graphics/app-icon-512x512.png` (512×512 PNG),
   `playconsole file/graphics/feature-graphic-1024x500.png` (1024×500, no transparency) and the
   phone screenshots in `playconsole file/screenshots/phone/`, in file-name order.
3. **Privacy policy:** it is published by GitHub Pages at
   https://riadrayhan.github.io/Ball_Speedometer/privacy-policy.html (see `docs/site/README.md`).
   Enter that URL under App content > Privacy policy and in Store settings.
4. **App content:** answer every declaration exactly as DATA_SAFETY.md specifies: data safety,
   ads, app access, content rating, target audience, advertising ID, and the financial and health
   features declarations.
5. **Store settings:** category **Sports**, tags as listed in `playconsole file/PLAY_CONSOLE_LISTING.md` §8, contact
   email (the same one as in the privacy policy).

## 6. Play App Signing

- New apps must publish an AAB and are enrolled in Play App Signing. On the first upload, accept
  "Let Google manage and protect your app signing key". Google keeps the app-signing key and signs
  the APKs it serves. You only ever sign with the upload key.
- Afterwards, record both certificate fingerprints from Play Console > Test and release > App
  integrity > App signing:
  - the app-signing certificate (what users' devices see);
  - the upload certificate (what you sign with).
  The app uses no Google APIs today. You will need the fingerprints if the app ever adds Android
  App Links, Google sign-in or Play Integrity.
- **Lost or leaked upload key:**
  1. In Play Console, App signing > Request upload key reset.
  2. Create a new keystore (section 1.1).
  3. Export its certificate and attach it:
     `keytool -export -rfc -keystore new.jks -alias upload -file upload_certificate.pem`.
  4. Google confirms the reset, usually within a few days. Until then you cannot publish.

## 7. Testing tracks

### 7.1 Internal testing (every build)

1. Test and release > Testing > Internal testing > Testers. Create an email list of the team and
   device owners (up to 100) and copy the opt-in link.
2. Create a new release, upload `app-release.aab` and add release notes. Save, review, then roll
   out to internal testing.
3. Testers open the opt-in link, accept, and install from Google Play. Internal releases are
   usually available within minutes. The first release of a new app can take longer.
4. Run the device matrix (section 9) on the **Play-installed** build. This is the only way to test
   what Play's app signing and split APKs actually deliver.

### 7.2 Closed testing and production access

A **personal** developer account created after 13 November 2023 cannot publish to production
until it has:
1. run a **closed test with at least 12 testers who stayed opted in for at least 14 continuous
   days**;
2. applied for production access from the Dashboard. Google usually answers within 7 days.

Plan two to three weeks for this before launch:
- Recruit testers from local cricket and football clubs.
- Ask testers to keep the app installed and use it a few times. The application asks how you
  collected and acted on feedback.

Organisation accounts do not have this requirement.

### 7.3 Production rollout

- Use a staged rollout: 10 % → 50 % → 100 %, at least 24–48 h per stage.
- At each stage, watch Android vitals.
  - Keep the user-perceived crash rate below 1.09 % and the user-perceived ANR rate below
    0.47 %. These are Play's bad-behaviour thresholds.
  - Watch the camera-related clusters by device in particular.
- Halt the rollout from the release page if a new crash cluster appears.

## 8. Pre-launch report

Play runs the pre-launch report automatically when a bundle is uploaded to a testing track, on
real devices in Google's lab. Results usually arrive within an hour. If nothing appears after
2 days, re-upload.

- **Settings:** Pre-launch report > Settings, in the Testing section of Play Console.
  - Languages: add **English (United States)** and **Bengali**, so the crawler screenshots both
    UIs.
  - Test-account credentials are not needed: the app has no sign-in.
- **What to expect:** the lab cameras see a static or empty scene. "No ball detected" and
  calibration screens are normal. The crawler can grant the camera permission, so the live camera
  screen opens on most devices.
- **Blockers:**
  - any crash or ANR, especially a `CameraX`/`Camera2` exception on a specific OEM, an OpenCV
    `UnsatisfiedLinkError`, or a native crash;
  - any security warning.
- **Fix or justify:**
  - accessibility warnings: touch targets under 48 dp, low contrast on the glass panels over the
    camera, missing content labels;
  - performance warnings: slow cold start, janky frames.
- Compare the crawler screenshots with the store screenshots to make sure they match.

## 9. Device test matrix

Cover each OEM at low, mid and high end, and Android 8.0 (API 26, our minSdk) through Android 16.
The models below are examples: any device in the same tier and chipset family works. Record the
model, Android version, camera hardware level and the fps/exposure the app reports.

| OEM | Low end | Mid range | High end | Why this OEM matters |
|---|---|---|---|---|
| Samsung | Galaxy A05s / A15 | Galaxy A35 / A55 | Galaxy S23 / S24 | Largest share in BD/IN; One UI camera HAL; Samsung slow-motion files (SEF `smta` metadata, "super slow-mo" 960 fps is interpolated) |
| Xiaomi / Redmi / POCO | Redmi 13C / Redmi A3 | Redmi Note 13 / POCO X6 | Xiaomi 14 | HyperOS/MIUI background and permission quirks; LIMITED/LEGACY Camera2 on low-end MediaTek; 120/240 fps slow-mo formats |
| realme | realme C55 / C67 | realme 12 Pro | realme GT 6 | realme UI (ColorOS base) camera behaviour, aggressive battery management, popular in the target markets |
| Google Pixel | Pixel 6a | Pixel 7a / 8a | Pixel 8 / 9 Pro (+ 16 KB mode) | Reference Android behaviour, latest OS first, 16 KB page-size developer option, `com.android.capture.fps` slow-motion metadata |
| Emulator | API 26 (minSdk) | API 34 | `Pixel_9_Pro` 16 KB image (API 35+) | Oldest supported OS, edge-to-edge, 16 KB pages (emulated camera only) |

Per-device checklist (record pass/fail and notes):
1. Install from the internal track.
2. Cold start: no white flash, splash logo correct. On Android 13+, the themed icon works.
3. Camera permission: grant; deny; deny twice (permanently denied → opens app settings); revoke
   in Settings while the app is in the background.
4. Live camera at each offered fps (30/60/120): the reported fps matches the frame timestamps,
   the preview is not stretched, motion-freeze and manual exposure work or the app says they are
   unsupported, and the indoor (antibanding) mode works.
5. Calibration on a real pitch, then 10 deliveries: results appear, the error margin is shown,
   and no phantom readings come from the bowler run-up or the fielders.
6. Slow-motion import of a clip from **this phone's own camera app**: the capture fps is detected
   (note the reported source), or the app asks for it; the analysis completes; cancel works.
7. Lifecycle:
   - Home, then back to the app, during live mode.
   - Lock the screen during live mode.
   - Rotate the screen.
   - A phone call or notification shade during analysis.
   - After a 10-minute continuous session: no overheating shutdown, and the frame rate does not
     drop below 80 % of the start value.
8. History: survives restart; delete one entry; delete all.
9. Bangla UI (no truncated or overlapping text). Spoken result in Bangla where a bn voice is
   installed, English otherwise.
10. Share a result. Display size and font size at maximum. TalkBack can reach the main actions.
11. Backup and restore of history:
    1. `adb shell bmgr backupnow com.riad.ball_speedometer`.
    2. Uninstall, then reinstall from Play. Android restores the data on install.
    3. To force a restore, run `adb shell bmgr list sets` to get the token, then
       `adb shell bmgr restore <token> com.riad.ball_speedometer`.
    4. History and settings must come back intact.

## 10. Release checklist

Copy this list into the release ticket and tick every line.

**Before building**
- [ ] `pubspec.yaml` version bumped (versionCode higher than any uploaded build).
- [ ] `flutter analyze` clean, `flutter test` green, `./gradlew :engine:test` green.
- [ ] Brand assets regenerated if `tools/icons/` changed.
- [ ] Any change to what the app stores or sends is reflected in PRIVACY_POLICY.md and
      DATA_SAFETY.md.
- [ ] Any accuracy number in the listing or UI is backed by a passing ACCURACY_VALIDATION.md
      report for this engine version.

**Build and verify**
- [ ] `flutter build appbundle --release --obfuscate --split-debug-info=build/symbols`.
- [ ] 4.1: signed with the upload key (no `CN=Android Debug`).
- [ ] 4.2: permissions are CAMERA only (no INTERNET, AD_ID, media, location).
- [ ] 4.3a: `PAGE_ALIGNMENT_16K`. 4.3b: `zipalign -c -P 16` reports `Verification successful`.
      4.3c: all 64-bit `.so` files OK.
- [ ] 4.3e: smoke run on a 16 KB device or emulator.
- [ ] 4.4: no white flash; icons correct.
- [ ] `build\symbols` and `build\app\outputs\mapping\release\mapping.txt` archived under the
      version tag.
- [ ] Git tag `v<versionName>+<versionCode>` created.

**Play Console**
- [ ] Uploaded to internal testing; release notes in en-US and bn-BD.
- [ ] Pre-launch report: no crashes, no ANRs, no security issues; accessibility warnings
      triaged.
- [ ] Device matrix run on the Play-installed build (section 9).
- [ ] Store listing, screenshots and graphics match the current app (no outdated screens).
- [ ] Data safety, content rating and target audience still accurate.
- [ ] Promote to closed testing, then production as a staged rollout; Android vitals watched at
      each stage.

**After release**
- [ ] Android vitals checked at 24 h and 72 h; new crash clusters are triaged with the archived
      symbols.
- [ ] Reviews in both languages answered. Accuracy complaints are logged with the user's setup
      (fps, distance, phone) for the next validation round.
