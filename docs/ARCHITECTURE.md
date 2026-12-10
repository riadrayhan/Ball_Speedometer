# Ball Speedometer — Architecture & Contracts

Single source of truth for how the app is built. Every module below is owned by
one place in the code; when code and this document disagree, fix one of them.

App: Android (Google Play). Flutter 3.38 UI + native Kotlin camera/vision.
Package / applicationId: `com.riad.ball_speedometer`. Display name: **Ball Speedometer**.
minSdk 26, compile/target SDK 36, NDK 28.2.13676358, ABIs: arm64-v8a, armeabi-v7a, x86_64.

---

## 1. How the speed is measured (the physics)

The phone sits still (tripod / propped), side-on to the ball's path. The user
calibrates by tapping ≥ 2 ground-level points on the ball's path whose
distances are known (cricket default: base of bowler's stumps = 0 m, base of
batter's stumps = 20.12 m). From then on, every frame:

1. **Detect** (OpenCV, native): three-frame differencing inside a region of
   interest (ROI) band above the calibrated path → small moving blobs with
   sub-pixel, intensity-weighted centroids.
2. **Time-stamp**: sensor timestamp (ns) of the frame + mid-exposure offset +
   rolling-shutter row offset (`row / bufferHeight × skew`).
3. **Track** (pure Kotlin): associate blobs over frames into tracks; confirm a
   track only when it moves like a ball (speed gate, direction consistency,
   compact blob, ≥ N points).
4. **Map to the world**: project each ball image point onto the calibrated
   path along the image "down" direction (gravity, from the device's gravity
   sensor) → distance along the path `s` (m) and height `h` (m). Distance uses
   a 1-D projective map fitted to the markers (affine with 2 markers,
   projective with ≥ 3), so perspective along the path is handled.
5. **Fit**: split at the bounce (cricket), fit the pre-bounce segment with a
   drag model `s(t) = s0 + ln(1 + k·v0·(t−t0)) / k` (k = ρ·Cd·A / 2m, known per
   ball) and `h(t)` with gravity; fall back to / cross-check with a free
   quadratic. Release speed = `sqrt(vs² + vh²)` at the first tracked point.
6. **Quality**: confidence and ± error margin from fit covariance, calibration
   tap error, frame rate, track length; implausible results are rejected.

Why classical CV and not a neural detector: a 7.2 cm cricket ball at 130 km/h
is a 3–8 px blurred streak in a side-on frame. COCO detectors (YOLO,
EfficientDet) are unreliable at that size and blur, cost 20–60 ms per frame on
mid-range phones (we need < 10 ms at 60 fps), and Ultralytics YOLO is
AGPL-3.0 (requires open-sourcing the app or an enterprise licence). Motion
differencing + physics-constrained tracking is what works for small fast
balls. Accuracy comes from timestamps, calibration and fitting — not from the
detector.

Realistic accuracy (state it honestly in the UI; never claim "100%"):
- Live, 60 fps, good side-on setup: about ±2–4 % (≈ ±3–5 km/h at 130 km/h).
  Dominant errors: calibration taps, the ball's sideways offset from the
  calibrated line (error ≈ offset / camera distance), camera tilt.
- Slow-motion video (240 fps), manual frame marking over a known distance:
  about ±1–2 %.

## 2. Repository layout and ownership

```
android/
  settings.gradle.kts            includes :app and :engine
  engine/                        PURE Kotlin/JVM module — no Android imports
    build.gradle.kts             kotlin("jvm"), junit 4 tests
    src/main/kotlin/com/riad/ball_speedometer/engine/
      Geometry.kt                Vec2, RectD, down-vector math, line utils
      Calibration.kt             PathCalibration (markers → 1-D projective map, ROI)
      Models.kt                  Sport, SportProfile, Detection, FrameInfo, Measurement, EngineEvent
      BallTracker.kt             multi-track association + confirmation
      TrajectoryFitter.kt        bounce split, robust drag/quadratic fits, speeds, confidence
      SpeedEngine.kt             per-frame orchestration, cooldown, events
    src/test/kotlin/...          synthetic 3-D camera simulation + accuracy tests
  app/
    build.gradle.kts             deps: :engine, OpenCV 4.14.0, CameraX 1.6.x
    src/main/AndroidManifest.xml
    src/main/kotlin/com/riad/ball_speedometer/
      MainActivity.kt            registers SpeedPlugin, forwards permission results
      bridge/SpeedPlugin.kt      MethodChannel + EventChannel + PlatformView registration
      bridge/CameraPreviewFactory.kt   PlatformView hosting a CameraX PreviewView
      camera/CameraController.kt CameraX binding, fps range, capture-result metadata
      camera/ExposureController.kt     "motion-freeze" short shutter (manual sensor)
      camera/GravitySensor.kt    TYPE_GRAVITY listener → roll/pitch + down vector
      vision/FrameTransform.kt   buffer ↔ view-normalized coordinate mapping
      vision/MotionDetector.kt   OpenCV three-frame difference → List<Detection>
      vision/FramePipeline.kt    detector + engine glue, used by live and video
      video/VideoAnalyzer.kt     slow-mo video: metadata, frame JPEGs, MediaCodec decode → pipeline
    src/androidTest/...          instrumented tests (real OpenCV on emulator, synthetic videos)
lib/
  main.dart, app.dart
  core/      theme.dart, l10n.dart, units.dart, format.dart
  models/    sport.dart, measurement.dart, calibration.dart, camera_info.dart, video_info.dart
  services/  speed_channel.dart, settings_store.dart, history_store.dart, announcer.dart
  state/     settings_controller.dart, history_controller.dart, live_session_controller.dart,
             video_analysis_controller.dart
  widgets/   speedometer_gauge.dart, camera_preview_view.dart, glass_panel.dart, ...
  screens/   onboarding, home, live, video_analysis, history, measurement_detail,
             settings, setup_guide
test/        Dart unit + widget tests
docs/        ARCHITECTURE.md, RELEASE.md, PRIVACY_POLICY.md, TERMS_OF_USE.md
playconsole file/   Play Console listing text, icon, feature graphic, screenshots
```

## 3. Coordinate systems (critical — read before touching geometry)

- **Buffer coords** `(u, v)`: pixel coordinates in the camera/video luma
  buffer as delivered (sensor orientation, NOT rotated). Pixels are square.
  `v` is the sensor row → used for rolling-shutter timing.
- **Crop rect** `C`: the region of the buffer that the preview shows
  (`ImageProxy.cropRect`, matched to the PreviewView via CameraX ViewPort +
  UseCaseGroup). Video: the full frame.
- **Rotation** `r ∈ {0, 90, 180, 270}`: clockwise rotation that makes the
  buffer upright on screen (`ImageProxy.imageInfo.rotationDegrees`; video:
  rotation metadata).
- **View-normalized coords** `(nx, ny) ∈ [0,1]²`: position inside the
  displayed preview (or displayed upright video frame), x right, y down.
  This is the ONLY coordinate space that crosses the platform channel.

Mapping buffer → view (`FrameTransform.bufferToView`):
```
cu = (u − C.left) / C.width ;  cv = (v − C.top) / C.height
r=0   → (cu, cv)
r=90  → (1 − cv, cu)
r=180 → (1 − cu, 1 − cv)
r=270 → (cv, 1 − cu)
```
`viewToBuffer` is the exact inverse. Unit-test both directions.

- **Down vector** (buffer coords, unit length): direction of gravity in the
  image. The engine works entirely in buffer coords and uses this vector for
  "vertical". Default from rotation only (phone assumed level):
  `r=0 → (0,1); r=90 → (1,0); r=180 → (0,−1); r=270 → (−1,0)`.
  With the gravity sensor (device natural coords, x right, y up; TYPE_GRAVITY
  reads ≈ (0, +9.81, 0) when upright portrait):
  `downNatural = normalize(−gx, +gy)` in natural screen coords (X right, Y down),
  then rotate counter-clockwise by `sensorOrientation` degrees into buffer coords:
  for a vector (X, Y) one 90° CCW step is `(X, Y) → (Y, −X)`.
  Check: portrait upright, sensorOrientation 90 → downNatural (0,1) → buffer (1,0). ✓
  Implemented once, in `engine/Geometry.kt` (`downVectorInBuffer(gx, gy, sensorOrientation)`),
  JVM-tested.

The calibration is stored in buffer coords together with the down vector at
calibration time, so later display-rotation changes do not corrupt it. Overlay
points always go out through the current `FrameTransform`.

## 4. Engine contract (`:engine`, package `com.riad.ball_speedometer.engine`)

Pure Kotlin, no Android / OpenCV imports, deterministic, thread-confined (the
caller serializes calls). Doubles everywhere; time in nanoseconds (Long) at
the API, seconds (Double, relative to track start) inside fits.

```kotlin
data class Vec2(val x: Double, val y: Double)        // + minus/plus/times/dot/cross/norm/normalized
data class RectD(val left: Double, val top: Double, val right: Double, val bottom: Double)

fun downVectorInBuffer(gx: Double, gy: Double, sensorOrientation: Int): Vec2?  // null: phone points up/down
fun defaultDownVector(rotationDegrees: Int): Vec2
object ViewMapping { bufferToView(...); viewToBuffer(...); viewAspect(...) }      // §3 math, implemented

enum class Sport(val key: String) {
    CRICKET_BOWLING("cricket_bowling"), CRICKET_THROW("cricket_throw"),
    FOOTBALL_KICK("football_kick"), CUSTOM("custom");
    companion object { fun fromKey(k: String): Sport }
}

data class SportProfile(
    val sport: Sport,
    val ballDiameterM: Double,   // cricket 0.072, football 0.22
    val ballMassKg: Double,      // cricket 0.160, football 0.43
    val dragCd: Double,          // cricket 0.45, football 0.25
    val minSpeedKmh: Double,     // bowling 30, throw 25, football 15, custom 10
    val maxSpeedKmh: Double,     // bowling 175, throw 180, football 220, custom 250
    val expectBounce: Boolean,   // bowling true, others false (bounces still handled)
    val directional: Boolean,    // bowling true: only motion from marker[0] toward marker[last]
    val roiHeightM: Double,      // band height above the path: bowling 3.2, throw 4.0, football 5.0
) {
    val dragK: Double            // rho(1.20) * Cd * (pi d²/4) / (2 m)   [1/m]
    companion object { fun forSport(s: Sport, customDiameterM: Double? = null): SportProfile }
}

data class CalPoint(val u: Double, val v: Double, val meters: Double)

sealed class CalibrationResult {
    data class Ok(val calibration: PathCalibration) : CalibrationResult()
    data class Error(val code: String) : CalibrationResult()
    // codes: tooFewPoints, pointsTooClose (<40 px apart), duplicateDistance,
    //        nonMonotonic, axisTooVertical (|cross(down, axisDir)| < 0.34)
}

class PathCalibration {
    companion object {
        fun create(points: List<CalPoint>, down: Vec2, bufferWidth: Int, bufferHeight: Int): CalibrationResult
    }
    val points: List<CalPoint>
    val down: Vec2
    val axisAngleDeg: Double                 // angle of path vs image horizontal (0 = ideal side-on)
    fun project(u: Double, v: Double): WorldPoint?     // null if outside valid mapping range
    fun metersPerPixelAt(sMeters: Double): Double
    fun roiPolygon(profile: SportProfile, marginM: Double = 2.0): List<Vec2>   // buffer coords
    fun roiBounds(profile: SportProfile, marginM: Double = 2.0): RectD          // clipped to buffer
    fun contains(u: Double, v: Double, profile: SportProfile): Boolean          // inside ROI band
    fun ballSizePxAt(sMeters: Double, ballDiameterM: Double): Double
}
data class WorldPoint(val s: Double, val h: Double, val metersPerPixel: Double)

data class Detection(            // produced by the vision layer, buffer coords
    val u: Double, val v: Double,
    val areaPx: Double, val widthPx: Double, val heightPx: Double,
    val contrast: Double,        // mean |diff| inside the blob, 0..255
)

data class FrameInfo(
    val timestampNs: Long,           // sensor timestamp (start of exposure) or video index time
    val exposureNs: Long,            // 0 if unknown
    val rollingShutterSkewNs: Long,  // 0 if unknown
    val bufferWidth: Int, val bufferHeight: Int,
)

data class EngineConfig(
    val profile: SportProfile,
    val sensitivity: Double = 0.5,   // 0..1, higher = accepts weaker tracks
    val cooldownMs: Long = 1200,     // after a measurement, ignore new tracks
)

data class Measurement(
    val speedKmh: Double,            // headline = releaseSpeedKmh
    val releaseSpeedKmh: Double,     // 3-D speed at first tracked point (drag-model fit)
    val averageSpeedKmh: Double,     // path distance / time over the measured pre-bounce segment
    val endSpeedKmh: Double?,        // speed at the last pre-bounce point
    val postBounceSpeedKmh: Double?,
    val confidence: Double,          // 0..1
    val errorMarginKmh: Double,      // ~95 % half-width
    val pointsUsed: Int,
    val fps: Double,                 // measured from track timestamps
    val flightTimeMs: Double,
    val distanceM: Double,
    val bounceIndex: Int?,           // index into track
    val releaseHeightM: Double?,
    val track: List<Vec2>,           // buffer coords, chronological
    val trackTimesNs: List<Long>,
    val warnings: List<String>,      // lowFps, fewPoints, shortSpan, steepAxis, fitDisagreement
)

sealed class EngineEvent {
    data class TrackUpdate(val points: List<Vec2>, val confirmed: Boolean) : EngineEvent()
    data class MeasurementReady(val measurement: Measurement) : EngineEvent()
    data class Rejected(val reason: String, val detail: String) : EngineEvent()
    // reasons: tooFewPoints, tooSlow, tooFast, poorFit, shortSpan, wrongDirection
}

class SpeedEngine(config: EngineConfig, calibration: PathCalibration) {
    fun processFrame(frame: FrameInfo, detections: List<Detection>, globalMotion: Boolean): List<EngineEvent>
    fun flush(): List<EngineEvent>   // finalize any open track (end of video)
    fun reset()
    val isTracking: Boolean
}
```

Per-detection time: `t = timestampNs + exposureNs/2 + (v / bufferHeight) · rollingShutterSkewNs`.

Engine behaviour requirements (enforced by tests):
- Tracks are confirmed only with ≥ 5 points, speed within the profile range,
  consistent direction (bounce allowed), ≥ 2.0 m covered along the path.
- Up to 3 consecutive missed frames (or ≤ 70 ms gap, whichever is larger)
  before a track is closed. Closing a confirmed track → fit → event.
- `globalMotion = true` frames are treated as missed frames, never as data.
- After a measurement, a cooldown suppresses new measurements (rebounds,
  ball returned by the keeper).
- Directional profiles reject tracks moving from the last marker toward the first.
- An unconfirmed track that still moved like a ball reports why (`Rejected`):
  `tooFewPoints` / `shortSpan`, or `tooSlow` when a clean ball track (enough
  points, ≥ 2 m, compact blobs) ran at 0.5–0.85 × the profile minimum, such as
  a gentle test throw. Anything else unconfirmed stays silent.
- Deterministic: same inputs → same outputs.

Accuracy test matrix (synthetic 3-D pinhole camera simulation in `src/test`):
side-on camera 18–30 m from the path, 1280×720 / 1920×1080, 30/60/120/240 fps,
drag + gravity + bounce (vertical restitution 0.5, horizontal loss 10–15 %),
centroid noise σ = 0.5–1 px, 10 % missed detections, timestamp jitter ±0.3 ms,
rolling-shutter skew 10–20 ms, calibration tap error ±1.5 px, ball line offset
0–0.4 m from the calibrated line, distractor blobs (slow "bowler" blob near the
start, random flicker). Targets: release-speed error ≤ 1.5 % at ≥ 60 fps with
no line offset; ≤ 3 % with 0.3 m offset at 20 m; zero measurements from
distractor-only scenes.

## 5. Vision + camera (`app`, Kotlin)

### FrameTransform (`vision/FrameTransform.kt`)
```kotlin
class FrameTransform(val bufferWidth: Int, val bufferHeight: Int,
                     val crop: android.graphics.Rect, val rotationDegrees: Int) {
    fun bufferToView(u: Double, v: Double): DoubleArray   // [nx, ny]
    fun viewToBuffer(nx: Double, ny: Double): DoubleArray // [u, v]
    val viewAspect: Double     // upright crop width / height
}
```
(Keep the math in a pure helper that takes ints so it can live in `:engine` if
tests need it; `android.graphics.Rect` only at the edge.)

### MotionDetector (`vision/MotionDetector.kt`, OpenCV `org.opencv:opencv:4.14.0`)
```kotlin
class MotionDetector {
    data class Config(val sensitivity: Double, val minAreaPx: Double, val maxAreaPx: Double,
                      val maxCandidates: Int = 16)
    data class Result(val detections: List<Detection>, val meanBrightness: Double,
                      val changedFraction: Double, val globalMotion: Boolean, val processingMs: Double)
    fun configure(config: Config)
    fun setRoi(roi: android.graphics.Rect?)     // buffer coords; null = whole buffer
    fun process(y: java.nio.ByteBuffer, rowStride: Int, width: Int, height: Int): Result
    fun reset()
    fun release()
}
```
Algorithm: wrap the Y plane zero-copy (`Mat(h, w, CV_8UC1, buffer, rowStride)`),
copy the ROI submat into an owned Mat, keep the two previous ROI frames,
`d1 = |I_t − I_{t−1}|`, `d2 = |I_t − I_{t−2}|`, mask = (d1 > T) AND (d2 > T)
with `T = clamp(10 + 3.0·mean(d1), 12, 60)` scaled by sensitivity, one 3×3
dilate, `connectedComponentsWithStats` (8-connectivity), filter by area
[minArea, maxArea] and elongation, intensity-weighted centroid from
`min(d1, d2)` via `Imgproc.moments` on the blob bbox. `changedFraction > 0.08`
→ `globalMotion = true` (shake / exposure jump) and no detections. Reset the
history when ROI or buffer size changes. Never hold a Mat that wraps a camera
buffer after `process` returns. Pre-allocate Mats; no per-frame allocation
beyond small lists.

### FramePipeline (`vision/FramePipeline.kt`) — shared by live and video
```kotlin
interface PipelineListener {
    fun onTrack(pointsView: List<DoubleArray>, confirmed: Boolean)
    fun onMeasurement(m: Measurement, trackView: List<DoubleArray>)
    fun onRejected(reason: String, detail: String)
    fun onStats(stats: PipelineStats)        // throttled by caller
}
data class PipelineStats(val fps: Double, val processingMs: Double, val brightness: Double,
                         val globalMotion: Boolean, val tracking: Boolean)
data class CalibrationOutcome(val ok: Boolean, val error: String?, val roiView: List<DoubleArray>,
                              val ballSizePx: Double, val pixelsPerMeter: Double,
                              val axisAngleDeg: Double, val warnings: List<String>)
class FramePipeline(private val listener: PipelineListener) {
    fun configure(profile: SportProfile, sensitivity: Double)
    fun setCalibration(pointsView: List<DoubleArray> /* [nx, ny, meters] */, down: Vec2?): CalibrationOutcome
    fun clearCalibration()
    fun setEnabled(enabled: Boolean)
    fun process(y: java.nio.ByteBuffer, rowStride: Int, transform: FrameTransform, frame: FrameInfo)
    fun flush()
    fun reset()
    fun release()
}
```
`setCalibration` may be called from the main thread while `process` runs on
the analysis thread: hand state across with an `AtomicReference`/`@Volatile`
pending object applied at the start of the next `process`. It uses the most
recent `FrameTransform` (error `noFrame` if none yet). `down == null` →
`defaultDownVector(rotation)`. Warnings: `ballTooSmall` (< 3 px),
`steepAxis` (> 35°), `shortBaseline` (< 25 % of view width).
Detector min/max area derive from the ball size in px along the ROI:
`minArea = max(2, 0.15·d²)`, `maxArea = 6·d² + 2·d·blurPx + 40`, where
`blurPx = maxSpeed · exposure / metersPerPixel`.

### CameraController / ExposureController / GravitySensor (verified against CameraX 1.6.2)
- `ProcessCameraProvider.awaitInstance(context)`, `DEFAULT_BACK_CAMERA`, Preview +
  ImageAnalysis (`OUTPUT_IMAGE_FORMAT_YUV_420_888`, `STRATEGY_KEEP_ONLY_LATEST`,
  `setOutputImageRotationEnabled(false)` so buffer rows stay in sensor readout
  order), both with the same `ResolutionSelector`
  (`RATIO_16_9_FALLBACK_AUTO_STRATEGY` + `ResolutionStrategy(1280×720 | 1920×1080,
  FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER)`).
- Bind with `SessionConfig.Builder(preview, analysis).setViewPort(previewView.viewPort)
  .setFrameRateRange(range).build()` and `bindToLifecycle(owner, selector, sessionConfig)`,
  inside `previewView.doOnLayout {}` (viewPort is null before layout). Then
  `ImageProxy.cropRect` == what the PreviewView shows.
- Frame rate: `cameraInfo.getSupportedFrameRateRanges(sessionConfigWithoutFps)`;
  prefer fixed `[120,120]`, then `[60,60]`, then the highest fixed range, then the
  highest max (respecting the user's target). NEVER also call
  `Preview.Builder.setTargetFrameRate` (throws) or set
  `CONTROL_AE_TARGET_FPS_RANGE` through interop (silently overrides). Report the
  real fps measured from timestamps — never assume.
- Per-frame metadata: `Camera2Interop.Extender(analysisBuilder).setSessionCaptureCallback(cb)`;
  `cb` (camera thread, keep it tiny) stores `SENSOR_TIMESTAMP → (SENSOR_EXPOSURE_TIME,
  SENSOR_FRAME_DURATION, SENSOR_ROLLING_SHUTTER_SKEW, SENSOR_SENSITIVITY)` in a bounded
  (128) synchronized LinkedHashMap. Results can arrive AFTER the image: if the exact
  timestamp is missing, use the latest known values (constant under manual exposure).
  These keys are optional (null on LEGACY/LIMITED) → 0 = unknown.
  Skew covers the full active array: scale it to the stream's rows,
  `skewEffective = skew · min(1, (activeW/activeH) / (bufW/bufH))` for a landscape
  sensor with a wider (cropped-height) stream.
- Motion-freeze shutter (target 1/1000 s; 1/500 s floor in low light):
  1. `MANUAL_SENSOR` supported → after AE settles (~1.5 s) read back exposure/ISO, then
     `Camera2CameraControl.from(camera.cameraControl).setCaptureRequestOptions(...)` with
     `CONTROL_AE_MODE_OFF`, `SENSOR_EXPOSURE_TIME`, `SENSOR_SENSITIVITY = iso·exp/exp'`
     (clamped to `SENSOR_INFO_SENSITIVITY_RANGE`), and `SENSOR_FRAME_DURATION = 1e9/fps`
     (the fps range no longer applies with AE off). These options win over builder interop.
  2. API 36 without manual sensor → `CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY`
     if listed in `CONTROL_AE_AVAILABLE_PRIORITY_MODES`.
  3. Otherwise keep AE (the fixed fps range caps exposure at the frame time) with the
     lowest exposure compensation, and report `motionFreeze: false`.
  Always read back actual `SENSOR_EXPOSURE_TIME`/`SENSOR_SENSITIVITY` and report them.
  Re-meter on request; while not tracking, nudge ISO when brightness drifts > 25 %.
- Indoor (artificial light) mode: `CONTROL_AE_ANTIBANDING_MODE_AUTO` with AE on and no
  short shutter (mains flicker at 100/120 Hz breaks frame differencing at 1/1000 s).
- Always request `CONTROL_VIDEO_STABILIZATION_MODE_OFF` and, when available,
  `LENS_OPTICAL_STABILIZATION_MODE_OFF` (stabilization warps geometry / drifts on a tripod).
- Focus: `focusAt(nx, ny)` → `FocusMeteringAction` with auto-cancel disabled
  (prevents focus hunting / focus breathing changing the scale mid-session).
- Zoom: linear zoom; changing zoom invalidates the calibration (Dart clears it).
- PreviewView: set `implementationMode = COMPATIBLE` BEFORE `setSurfaceProvider` (TLHC
  can only render a TextureView), `scaleType = FILL_CENTER`; re-assign `scaleType` on
  layout change and on `StreamState.STREAMING` (forces a transform refresh).
- Keep screen on while the camera runs. Release everything on stop/dispose.
- OpenCV: `OpenCVLoader.initLocal()` once (returns false instead of throwing). Only use
  `INTER_AREA` resizes on CV_8UC1 (KleidiCV resize bug #29794 is on CV_8UC3 INTER_LINEAR).
  `release()` any Mat that wraps a camera buffer before `ImageProxy.close()`.

### VideoAnalyzer (slow-motion import)
- Dart picks the clip with `image_picker` `pickVideo` (Android Photo Picker; copies the
  file byte-for-byte, so metadata survives) and passes the file path.
- Capture frame rate, first match wins: Media3 `MetadataRetriever` with
  `DefaultExtractorsFactory().setMp4ExtractorFlags(Mp4Extractor.FLAG_READ_SEF_DATA)` —
  `MdtaMetadataEntry` key `com.android.capture.fps` (big-endian float32),
  `SmtaMetadataEntry.captureFrameRate` (Samsung), `SlowMotionData` segments — then the
  platform `METADATA_KEY_CAPTURE_FRAMERATE`. Report the source; if none, Dart asks the
  user which rate it was recorded at (never silently assume). Flag > 480 fps
  (often interpolated).
- Real time per frame: sorted PTS from `MediaExtractor.getSampleTime()`,
  `fileFps = (n−1)·1e6 / (last−first)`. If `captureFps ≥ 1.5·fileFps` the file is
  time-stretched: `realDt = ΔPTS · fileFps / captureFps`; otherwise `realDt = ΔPTS`.
  Feed real elapsed time as `FrameInfo.timestampNs` (exposure/skew = 0).
- Analysis decode: `MediaCodec` → `Image` (YUV_420_888) Y plane → `FramePipeline`,
  sequentially, with progress + cancel. UI frames: `getFrameAtIndex` (API 28+,
  strictly increasing indices when scanning) scaled + rotated upright → JPEG.
- MediaCodec output is in stored orientation → use `FrameTransform` with the video's
  rotation metadata so detections map to the upright frame the user sees.

## 6. Platform channel contract

MethodChannel `com.riad.ball_speedometer/speed`, EventChannel
`com.riad.ball_speedometer/speed_events`, platform view type
`com.riad.ball_speedometer/camera_preview` (Dart `AndroidView` = Texture Layer
Hybrid Composition; the native view MUST be a TextureView-based PreviewView).

| Method | Args | Returns |
|---|---|---|
| `cameraPermissionStatus` | – | `"granted" \| "denied" \| "permanentlyDenied"` |
| `requestCameraPermission` | – | same strings |
| `openAppSettings` | – | null |
| `startCamera` | `{targetFps: 0\|30\|60\|120, resolution: "720p"\|"1080p", motionFreeze: bool, lighting: "outdoor"\|"indoor"}` | `{fps: int, resolution: "1280x720", manualExposureSupported: bool, fpsRanges: [[min,max]...], viewAspect: double}` |
| `stopCamera` | – | null |
| `configureEngine` | `{sport: key, sensitivity: 0..1, ballDiameterM?: double}` | null |
| `setCalibration` | `{points: [[nx, ny, meters], ...]}` | `{ok: true, roi: [[nx,ny]...], ballSizePx, pixelsPerMeter, axisAngleDeg, warnings: [..]}` or `{ok: false, error: code}` |
| `clearCalibration` | – | null |
| `setDetectionEnabled` | `{enabled: bool}` | null |
| `setZoom` | `{linear: 0..1}` | `{zoomRatio: double}` |
| `focusAt` | `{x: nx, y: ny}` | null |
| `remeter` | – | null |
| `videoOpen` | `{path}` | `{frameCount, durationMs, width, height (upright), rotation, captureFps: double?, captureFpsSource: "android"\|"samsung"\|"platform"\|null, fileFps, timeStretched: bool, supported: bool (API ≥ 28)}` |
| `videoFrame` | `{index, maxWidth}` | `Uint8List` JPEG (upright) |
| `videoAnalyze` | `{points: [[nx,ny,m]...], sport, sensitivity, ballDiameterM?, captureFps, startIndex, endIndex}` | `{ok: true, measurement: {...}, firstFrame, lastFrame}` or `{ok: false, error: noBallFound\|cancelled\|calibration:<code>\|decodeError, detail}` |
| `videoCancel` / `videoClose` | – | null |

Errors from native use `result.error(code, message, null)`.

Events (maps with `type`):
- `{type: "cameraState", state: "starting"|"running"|"stopped"|"error", message?, fps?, resolution?, manualExposure?}`
- `{type: "stats", fps, processingMs, brightness, exposureUs?, iso?, motionFreeze, shake, tracking, rollDeg?, pitchDeg?}` (~2 Hz)
- `{type: "track", points: [[nx,ny]...], confirmed}` (≤ 30 Hz, only while tracking; `points: []` clears)
- `{type: "measurement", data: MeasurementMap}`
- `{type: "rejected", reason, detail}`
- `{type: "videoProgress", progress: 0..1}`

MeasurementMap: `{speedKmh, releaseSpeedKmh, averageSpeedKmh, endSpeedKmh?, postBounceSpeedKmh?, confidence, errorMarginKmh, pointsUsed, fps, flightTimeMs, distanceM, bounceIndex?, releaseHeightM?, track: [[nx,ny]...], warnings: [..]}`.

## 7. Flutter app

- State: `provider` + `ChangeNotifier` controllers (settings, history, live
  session, video analysis). Native access only through `SpeedChannel`
  (`lib/services/speed_channel.dart`), which is mockable for tests.
- Persistence: settings in `shared_preferences`; history as JSON
  (`measurements.json`, atomic write via temp file + rename, cap 5000) in the
  app documents directory; last calibration per sport (view coords +
  distances + zoom).
- Localization: English + বাংলা via `L10n` (`lib/core/l10n.dart`):
  `L10n.of(context).t(en, bn)` style helpers grouped per feature as
  extensions; Material widgets via `flutter_localizations`. Bangla digits
  for running text in Bangla mode (`l10n.digits()`); the hero speed readout and
  gauge ticks keep Latin digits in the display font.
- Speech: `flutter_tts` announces each result (bn-BD voice when Bangla and
  available, else en). Haptics on result.
- Orientation: live camera screen is landscape; the rest portrait.

### Design system (dark "floodlit stadium")
| Token | Value |
|---|---|
| bg | `#07090D` |
| surface / surfaceHigh | `#10151C` / `#171E28` |
| outline | `#243041` |
| text / textMuted / textFaint | `#F2F5F8` / `#9AA7B6` / `#5E6B7A` |
| accent (volt) | `#C8FF2E` |
| accentCyan | `#33D6FF` |
| warning / danger | `#FFB020` / `#FF4D4F` |
| gauge gradient | cyan `#33D6FF` → volt `#C8FF2E` → amber `#FFB020` → red `#FF4D4F` |
| cricket / football tint | `#E2453C` / `#2FD27A` |

Type: Barlow Condensed (bundled, OFL) for numbers/headlines with tabular
figures; system font for body. Radii 20 (cards) / 14 (chips). 8-pt spacing.
Glass panels over the camera: blur 18, fill `surface` @ 62 %, 1 px outline.
Motion: needle sweeps past the value (+4 %) then settles (≈ 900 ms total),
number counts up in sync, "armed" ring pulses slowly.

## 8. Testing & verification

- `cd android && ./gradlew :engine:test` — engine accuracy matrix (JVM).
- `flutter analyze` (zero issues) and `flutter test`.
- Instrumented (emulator, real OpenCV): synthetic ball videos with known speed
  → `VideoAnalyzer` → speed within tolerance.
- `flutter build appbundle --release` and `flutter build apk --release`;
  16 KB check: `zipalign -c -P 16 -v 4 app-release.apk` + `llvm-readelf -l`.
- Emulator smoke run on the 16 KB-page Pixel_9_Pro AVD: every screen, camera
  start/stop, no crashes in logcat.
