# OpenCV Java bindings are called from native code (JNI) and look classes/fields up by name.
-keep class org.opencv.** { *; }
-dontwarn org.opencv.**

# Platform-channel / engine data classes are converted to maps by hand, but keep the engine's
# public API intact for readable crash reports and for reflection-free safety.
-keep class com.riad.ball_speedometer.engine.** { *; }

# Media3 MetadataRetriever / extractors are discovered reflectively for some formats.
-dontwarn androidx.media3.**
