"""End-to-end check without a device: the Python detector prototype (same algorithm as the app's
MotionDetector) feeds the REAL :engine (PathCalibration + SpeedEngine, called from a tiny Java
harness) exactly the way FramePipeline + VideoAnalyzer do — engine ROI bounds, detector area
limits from the ball size along the ROI (default 1/500 s exposure), contains() filter, two
warm-up frames, real elapsed time from the capture rate — and compares the measured release
speed with the clip's ground truth at the first tracked frame.

Usage (from the repo root):
  cd android && ./gradlew :engine:jar && cd ..
  python tools/synth/engine_e2e.py [clip ...]

Needs a JDK (javac/java on PATH or JAVA_HOME), the Kotlin stdlib jar in the Gradle cache, ffmpeg.
"""

from __future__ import annotations

import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import detector_proto as dp  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
ASSETS = os.path.join(REPO, "android", "app", "src", "androidTest", "assets", "synth")
ENGINE_JAR = os.path.join(REPO, "build", "engine", "libs", "engine.jar")
CLIPS = ["cricket_60fps", "cricket_240fps", "cricket_240fps_slowmo", "football_120fps", "football_60fps_rot90"]


def jdk_tool(name: str) -> str:
    home = os.environ.get("JAVA_HOME")
    if home:
        for candidate in (os.path.join(home, "bin", name), os.path.join(home, "bin", name + ".exe")):
            if os.path.exists(candidate):
                return candidate
    found = shutil.which(name)
    if not found:
        sys.exit(f"{name} not found: set JAVA_HOME or put the JDK on PATH")
    return found


def kotlin_stdlib() -> str:
    pattern = os.path.join(os.path.expanduser("~"), ".gradle", "caches", "modules-2", "files-2.1",
                           "org.jetbrains.kotlin", "kotlin-stdlib", "*", "*", "kotlin-stdlib-*.jar")
    jars = sorted(j for j in glob.glob(pattern) if "-sources" not in j and "-common" not in j)
    if not jars:
        sys.exit("kotlin-stdlib jar not found in the Gradle cache (build the project once)")
    return jars[-1]


def main() -> int:
    if not os.path.exists(ENGINE_JAR):
        sys.exit(f"{ENGINE_JAR} missing: run ./gradlew :engine:jar in android/")
    work = tempfile.mkdtemp(prefix="engine_e2e_")
    cp = os.pathsep.join([ENGINE_JAR, kotlin_stdlib(), work])
    subprocess.run([jdk_tool("javac"), "-cp", cp, "-d", work, os.path.join(HERE, "EngineHarness.java")], check=True)
    java = jdk_tool("java")
    failures = 0
    for name in sys.argv[1:] or CLIPS:
        with open(os.path.join(ASSETS, name + ".json")) as f:
            gt = json.load(f)
        w, h = gt["storedWidth"], gt["storedHeight"]
        clip_txt = os.path.join(work, name + ".clip.txt")
        with open(clip_txt, "w") as f:
            f.write(f"{gt['sport']} {w} {h} {gt['rotation']}\n")
            for m in gt["markers"]:
                f.write(f"{m['nx']} {m['ny']} {m['meters']}\n")
        roi = subprocess.run([java, "-cp", cp, "EngineHarness", "roi", clip_txt], capture_output=True, text=True,
                             check=True).stdout.split()
        if roi[0] == "calibration-error":
            print(f"{name}: calibration error {roi[1]}")
            failures += 1
            continue
        left, top, right, bottom = map(int, roi[:4])
        detector = dp.MotionDetector(0.5, float(roi[4]), float(roi[5]))
        detector.set_roi((left, top, right, bottom))
        frames = dp.read_luma(os.path.join(ASSETS, gt["file"]), w, h)
        start, end = gt["analyzeRange"]
        feed = max(0, start - 2)
        dets_txt = os.path.join(work, name + ".dets.txt")
        with open(dets_txt, "w") as f:
            for i in range(feed, end + 1):
                dets, _, _, global_motion = detector.process(frames[i])
                f.write(f"{i} {round((i - feed) * 1e9 / gt['captureFps'])} {int(global_motion)} {len(dets)}\n")
                for d in dets:
                    f.write(f"{d['u']} {d['v']} {d['area']} {d['w']} {d['h']} {d['contrast']}\n")
        out = subprocess.run([java, "-cp", cp, "EngineHarness", "run", clip_txt, dets_txt], capture_output=True,
                             text=True, check=True).stdout.splitlines()
        measurements = [line for line in out if line.startswith("measurement")]
        if not measurements:
            print(f"{name}: NO MEASUREMENT  {out}")
            failures += 1
            continue
        fields = dict(p.split("=", 1) for p in measurements[0].split()[1:] if "=" in p)
        first = int(fields["first"])
        truth = gt["frames"][first].get("speedKmh") or gt["releaseSpeedKmh"]
        speed = float(fields["release"])
        error = (speed - truth) / truth
        ok = abs(error) <= gt["speedTolerance"]
        failures += 0 if ok else 1
        print(f"{name}: {speed:.2f} km/h vs truth {truth:.2f} at frame {first} (release frame {gt['releaseFrame']}) "
              f"{100 * error:+.2f}% [tolerance {100 * gt['speedTolerance']:.0f}%] fps {float(fields['fps']):.1f} "
              f"points {fields['points']} confidence {float(fields['conf']):.2f} {'OK' if ok else 'FAIL'}")
    shutil.rmtree(work, ignore_errors=True)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
