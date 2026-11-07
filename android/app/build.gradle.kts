import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: create android/key.properties (never commit it) with
//   storePassword=...  keyPassword=...  keyAlias=upload  storeFile=<path to upload-keystore.jks>
// Without it, release builds fall back to the debug key so `flutter run --release` still works,
// but such a build can NOT be uploaded to Google Play.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.riad.ball_speedometer"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.riad.ball_speedometer"
        // Android 8.0+. Video analysis additionally needs API 28 (checked at runtime).
        minSdk = 26
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (hasReleaseKeystore) signingConfigs.getByName("release")
                else signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    packaging {
        jniLibs {
            // Keep native libs uncompressed + 16 KB aligned (Google Play requirement).
            useLegacyPackaging = false
            // Flutter ships no 32-bit x86 engine, so OpenCV's 44 MB x86 build would be dead weight.
            excludes += setOf("lib/x86/**")
        }
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Measurement engine (pure Kotlin, JVM-tested).
    implementation(project(":engine"))

    // OpenCV — pin EXACTLY. 4.14.0 is 16 KB-page aligned (incl. bundled libc++_shared.so);
    // 4.11.0 and older and 5.0.0 are NOT. Never use a dynamic version (metadata "release" = 5.0.0).
    implementation("org.opencv:opencv:4.14.0")

    // CameraX 1.6.2 (stable): SessionConfig + setFrameRateRange, Camera2 interop for metadata/exposure.
    val camerax = "1.6.2"
    implementation("androidx.camera:camera-core:$camerax")
    implementation("androidx.camera:camera-camera2:$camerax")
    implementation("androidx.camera:camera-lifecycle:$camerax")
    implementation("androidx.camera:camera-view:$camerax")

    // Media3: reads slow-motion capture frame rate (incl. Samsung SEF/smta) from imported videos.
    implementation("androidx.media3:media3-exoplayer:1.11.1")

    implementation("androidx.core:core-ktx:1.17.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")

    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test:rules:1.7.0")
}
