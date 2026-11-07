# Ball Speedometer

Cricket and football ball speed from an Android phone's camera, in real time. Set the phone
side-on to the ball's path, mark two (or four) known distances on the screen, and every delivery
or kick shows its speed in km/h or mph with a ± error margin. Slow-motion videos can be analysed
too. Everything runs on the phone: no accounts, no ads, no internet permission.

- **App:** Flutter 3.38 (UI) + Kotlin (CameraX 1.6 capture, OpenCV 4.14 detection).
- **Engine:** pure-Kotlin JVM module (`android/engine`): calibration, trajectory fit, speed.
- **Languages:** English and Bangla.

## Build and test

```sh
flutter pub get
flutter analyze
flutter test                                   # Dart tests
cd android && ./gradlew :engine:test           # engine unit tests (JVM; run a flutter build once first, it creates gradlew)
flutter build appbundle --release              # needs android/key.properties, see docs/RELEASE.md
```

## Docs

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — how the camera, detector and engine fit together
- [docs/ACCURACY_VALIDATION.md](docs/ACCURACY_VALIDATION.md) — how accuracy is measured
- [docs/RELEASE.md](docs/RELEASE.md) — signing and Play Store release steps
- [Privacy policy](https://riadrayhan.github.io/Ball_Speedometer/privacy-policy.html) ·
  [Terms and conditions](https://riadrayhan.github.io/Ball_Speedometer/terms.html)
  (source: [docs/PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md), [docs/TERMS_OF_USE.md](docs/TERMS_OF_USE.md))

© Riad Rayhan. All rights reserved.
