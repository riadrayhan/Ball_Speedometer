"""Python prototype of the app's MotionDetector (same OpenCV calls, same constants) plus a
minimal tracker and drag-model fit, used to tune detection on the synthetic clips.

The detector here mirrors android/app/src/main/kotlin/.../vision/MotionDetector.kt line for
line: gain-compensated three-frame difference, adaptive threshold, min(d1, d2) mask, 3×3 dilate,
8-connected components, raw-area / elongation filters, intensity-weighted centroid (pixel
centres at i + 0.5). Keep the two in sync when tuning.

Usage:
  python tools/synth/detector_proto.py                 # evaluate every clip in the assets dir
  python tools/synth/detector_proto.py --unit          # synthetic disc-on-noise checks only
  python tools/synth/detector_proto.py --sensitivity 0.7 --clips cricket_60fps

Reports per clip: detection rate on visible post-release frames, centroid error vs truth,
false candidates per frame inside the ROI band, and the release speed a simple drag-model fit
of the tracked detections gives vs the true speed at the first tracked frame.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import subprocess
import sys

import cv2
import numpy as np

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DEFAULT_DIR = os.path.join(REPO, "android", "app", "src", "androidTest", "assets", "synth")

GLOBAL_MOTION_FRACTION = 0.08
MIN_GAIN, MAX_GAIN = 0.67, 1.5
WEIGHT_FLOOR_FRACTION = 0.25
MAX_ELONGATION_BASE, MAX_ELONGATION_SPAN = 8.0, 4.0
DEFAULT_EXPOSURE_S = 1 / 500

PROFILES = {  # engine SportProfile values used by the pipeline
    "cricket_bowling": dict(diameter=0.072, mass=0.160, cd=0.45, min_kmh=30, max_kmh=175, roi_h=3.2),
    "cricket_throw": dict(diameter=0.072, mass=0.160, cd=0.45, min_kmh=25, max_kmh=180, roi_h=4.0),
    "football_kick": dict(diameter=0.22, mass=0.43, cd=0.25, min_kmh=15, max_kmh=220, roi_h=5.0),
}


def adaptive_threshold(mean_diff: float, sensitivity: float) -> float:
    base = min(max(4.4 * mean_diff, 7.0), 60.0)
    return base * (1.4 - 0.8 * min(max(sensitivity, 0.0), 1.0))


class MotionDetector:
    def __init__(self, sensitivity=0.5, min_area=2.0, max_area=4000.0, max_candidates=16, max_elongation=None,
                 smoothing=0):
        self.sensitivity, self.min_area, self.max_area, self.max_candidates = sensitivity, min_area, max_area, max_candidates
        self.max_elongation, self.smoothing = max_elongation, smoothing
        self.roi = None
        self.history = []  # [(frame, mean)] newest last, at most 2
        self.kernel = np.ones((3, 3), np.uint8)

    def set_roi(self, roi):
        if roi != self.roi:
            self.roi = roi
            self.history = []

    @staticmethod
    def _diff(cur, cur_mean, old, old_mean):
        gain = min(max(cur_mean / old_mean, MIN_GAIN), MAX_GAIN) if old_mean > 1.0 else 1.0
        return cv2.convertScaleAbs(cv2.addWeighted(cur, 1.0, old, -gain, 0.0, dtype=cv2.CV_16S))

    def process(self, y: np.ndarray):
        h, w = y.shape
        x0, y0, x1, y1 = self.roi if self.roi else (0, 0, w, h)
        cur = np.ascontiguousarray(y[y0:y1, x0:x1])
        if self.smoothing >= 3:
            cur = cv2.GaussianBlur(cur, (self.smoothing, self.smoothing), 0)
        mean = cv2.mean(cur)[0]
        if len(self.history) < 2:
            self.history.append((cur, mean))
            return [], mean, 0.0, False
        (p2, m2), (p1, m1) = self.history
        self.history = [(p1, m1), (cur, mean)]
        d1 = self._diff(cur, mean, p1, m1)
        d2 = self._diff(cur, mean, p2, m2)
        thr = adaptive_threshold(cv2.mean(d1)[0], self.sensitivity)
        dmin = cv2.min(d1, d2)
        _, mask = cv2.threshold(dmin, thr, 255, cv2.THRESH_BINARY)
        changed = cv2.countNonZero(mask) / mask.size
        if changed > GLOBAL_MOTION_FRACTION:
            return [], mean, changed, True
        dil = cv2.dilate(mask, self.kernel)
        n, labels, stats, _ = cv2.connectedComponentsWithStats(dil, connectivity=8, ltype=cv2.CV_32S)
        dil_min = self.min_area + 2.0 * math.sqrt(max(self.min_area, 0.0)) + 4.0
        dil_max = 9.0 * self.max_area
        level = math.floor(thr)
        wfloor = WEIGHT_FLOOR_FRACTION * thr
        max_el = self.max_elongation or (MAX_ELONGATION_BASE + MAX_ELONGATION_SPAN * self.sensitivity)
        out = []
        for lab in range(1, n):
            bx, by, bw, bh, area = stats[lab]
            if area < dil_min or area > dil_max:
                continue
            lsub = labels[by:by + bh, bx:bx + bw] == lab
            vsub = dmin[by:by + bh, bx:bx + bw].astype(np.float64)
            raw = lsub & (vsub > level)
            nraw = int(raw.sum())
            if nraw == 0:
                continue
            wts = np.where(lsub, np.maximum(vsub - wfloor, 0.0), 0.0)
            m00 = wts.sum()
            if m00 <= 0:
                continue
            yy, xx = np.mgrid[0:bh, 0:bw]
            cx = (wts * xx).sum() / m00
            cy = (wts * yy).sum() / m00
            mu20 = max((wts * xx * xx).sum() / m00 - cx * cx, 0.0)
            mu02 = max((wts * yy * yy).sum() / m00 - cy * cy, 0.0)
            mu11 = (wts * xx * yy).sum() / m00 - cx * cy
            half = (mu20 + mu02) / 2
            spread = math.sqrt(((mu20 - mu02) / 2) ** 2 + mu11 ** 2)
            minor = max(half - spread, 1 / 12)
            major = max(half + spread, minor)
            el = math.sqrt(major / minor)
            if nraw < self.min_area or nraw > self.max_area or el > max_el:
                continue
            ys, xs = np.nonzero(raw)
            contrast = vsub[raw].mean()
            out.append(dict(u=x0 + bx + cx + 0.5, v=y0 + by + cy + 0.5, area=nraw,
                            w=int(xs.max() - xs.min() + 1), h=int(ys.max() - ys.min() + 1),
                            contrast=float(contrast), elongation=el))
        out.sort(key=lambda d: -d["contrast"] * d["area"])
        return out[:self.max_candidates], mean, changed, False


# ------------------------------------------------------------------------------------------------
# Prototype calibration (projection along image-down onto the marker line, 1-D affine/projective)
# ------------------------------------------------------------------------------------------------

class Calibration:
    def __init__(self, markers, down):
        self.m = np.array([[mk["u"], mk["v"]] for mk in markers], float)
        self.s = np.array([mk["meters"] for mk in markers], float)
        self.down = np.array(down, float) / np.linalg.norm(down)
        c = self.m.mean(axis=0)
        _, _, vt = np.linalg.svd(self.m - c)
        d = vt[0]
        if np.dot(self.m[-1] - self.m[0], d) < 0:
            d = -d
        self.origin, self.dir = self.m[0], d
        a = (self.m - self.origin) @ d
        if len(a) == 2:
            self.p = (self.s[0], (self.s[1] - self.s[0]) / (a[1] - a[0]), 0.0)
        else:
            A = np.stack([np.ones_like(a), a, -a * self.s], axis=1)
            self.p = tuple(np.linalg.lstsq(A, self.s, rcond=None)[0])

    def _s(self, a):
        p0, p1, p2 = self.p
        return (p0 + p1 * a) / (1 + p2 * a)

    def _dsda(self, a):
        p0, p1, p2 = self.p
        return (p1 - p0 * p2) / (1 + p2 * a) ** 2

    def _a_of_s(self, s):
        p0, p1, p2 = self.p
        return (s - p0) / (p1 - p2 * s)

    def project(self, u, v):
        """(s, h, metres per pixel) of buffer point (u, v)."""
        p = np.array([u, v], float)
        # Solve origin + a·dir = p + lam·down.
        A = np.array([[self.dir[0], -self.down[0]], [self.dir[1], -self.down[1]]])
        a, lam = np.linalg.solve(A, p - self.origin)
        mpp = abs(self._dsda(a))
        return self._s(a), lam * mpp, mpp

    def mpp_at(self, s):
        return abs(self._dsda(self._a_of_s(s)))

    def ground(self, s):
        return self.origin + self.dir * self._a_of_s(s)

    def roi(self, roi_h, margin, w, h):
        pts = []
        for s in (self.s.min() - margin, self.s.max() + margin):
            g = self.ground(s)
            pts += [g + self.down * 0.5 / self.mpp_at(s), g - self.down * roi_h / self.mpp_at(s)]
        pts = np.array(pts)
        x0, y0 = np.floor(pts.min(axis=0)).astype(int)
        x1, y1 = np.ceil(pts.max(axis=0)).astype(int)
        return (max(0, x0), max(0, y0), min(w, x1), min(h, y1))

    def contains(self, u, v, roi_h, margin):
        s, hh, _ = self.project(u, v)
        return self.s.min() - margin <= s <= self.s.max() + margin and -0.5 <= hh <= roi_h


# ------------------------------------------------------------------------------------------------
# Prototype tracker + fit
# ------------------------------------------------------------------------------------------------

def track(dets_by_frame, times, cal, prof, fps):
    """Greedy constant-velocity tracker in (s, h) world space. Returns the best ball-like track."""
    vmax = prof["max_kmh"] / 3.6
    vmin = prof["min_kmh"] / 3.6
    max_miss = max(3, int(math.floor(0.070 * fps)))   # engine rule: 3 frames or 70 ms
    open_tracks, done = [], []
    for i, dets in enumerate(dets_by_frame):
        t = times[i]
        world = [(cal.project(d["u"], d["v"])[:2], d) for d in dets]
        used = set()
        for tr in open_tracks:
            (s_last, h_last), t_last = tr["pts"][-1][1], tr["pts"][-1][0]
            if len(tr["pts"]) >= 2:
                (s_p, h_p), t_p = tr["pts"][-2][1], tr["pts"][-2][0]
                vs, vh = (s_last - s_p) / (t_last - t_p), (h_last - h_p) / (t_last - t_p)
            else:
                vs, vh = None, None
            best, best_d = None, None
            for j, ((s, hh), d) in enumerate(world):
                if j in used:
                    continue
                dt = t - t_last
                if vs is None:
                    dist = math.hypot(s - s_last, hh - h_last)
                    ok = vmin * dt * 0.5 <= dist <= vmax * dt * 1.2
                    cost = abs(dist - 0.5 * (vmin + vmax) * dt) if ok else None
                else:
                    ps, ph = s_last + vs * dt, h_last + vh * dt - 4.9 * dt * dt
                    cost = math.hypot(s - ps, hh - ph)
                    ok = cost <= max(0.35, 0.25 * math.hypot(vs, vh) * dt + 0.15)
                if ok and (best_d is None or cost < best_d):
                    best, best_d = j, cost
            if best is not None:
                used.add(best)
                tr["pts"].append((t, world[best][0], world[best][1], i))
                tr["miss"] = 0
            else:
                tr["miss"] += 1
        # A lone seed point must be confirmed within 3 frames; established tracks may coast longer.
        for tr in [tr for tr in open_tracks if tr["miss"] > (max_miss if len(tr["pts"]) > 1 else 3)]:
            open_tracks.remove(tr)
            done.append(tr)
        for j, (sh, d) in enumerate(world):
            if j not in used:
                open_tracks.append({"pts": [(t, sh, d, i)], "miss": 0})
    done += open_tracks
    good = []
    for tr in done:
        pts = tr["pts"]
        if len(pts) < 5:
            continue
        s = np.array([p[1][0] for p in pts])
        tt = np.array([p[0] for p in pts])
        span = s[-1] - s[0]
        v = span / (tt[-1] - tt[0])
        if abs(span) < 2.0 or not (vmin <= abs(v) <= vmax):
            continue
        good.append(tr)
    return max(good, key=lambda tr: len(tr["pts"])) if good else None


def trim_inconsistent_ends(pts):
    """Drops leading/trailing points whose step speed along the path is off by > 20 % from the
    median of the neighbouring steps (e.g. the bowler's hand chained in before release)."""
    while len(pts) >= 8:
        steps = [abs(b[1][0] - a[1][0]) / (b[0] - a[0]) for a, b in zip(pts, pts[1:])]
        head, tail = float(np.median(steps[1:6])), float(np.median(steps[-6:-1]))
        if abs(steps[0] - head) > 0.2 * head:
            pts = pts[1:]
        elif abs(steps[-1] - tail) > 0.2 * tail:
            pts = pts[:-1]
        else:
            break
    return pts


def fit_release_speed(tr, prof):
    k = 1.20 * prof["cd"] * (math.pi * prof["diameter"] ** 2 / 4) / (2 * prof["mass"])
    tr["pts"] = trim_inconsistent_ends(tr["pts"])
    pts = tr["pts"]
    t = np.array([p[0] for p in pts]) - pts[0][0]
    s = np.array([p[1][0] for p in pts])
    h = np.array([p[1][1] for p in pts])
    # Bounce: the lowest point, if the ball clearly falls before it and rises after it.
    end = len(pts)
    i_min = int(np.argmin(h))
    if 2 <= i_min <= len(pts) - 3 and h[:i_min].max() - h[i_min] > 0.05 and h[i_min:].max() - h[i_min] > 0.05:
        end = i_min
    t, s, h = t[:end], s[:end], h[:end]
    sign = 1.0 if s[-1] > s[0] else -1.0
    sd = sign * (s - s[0])
    # Drag model sd(t) = d0 + ln(1 + k·v0·t)/k: scan v0, closed-form d0.
    best = None
    for v0 in np.linspace(3, 80, 3081):
        model = np.log1p(k * v0 * t) / k
        d0 = np.mean(sd - model)
        r = np.sum((sd - model - d0) ** 2)
        if best is None or r < best[0]:
            best = (r, v0)
    v0 = best[1]
    A = np.stack([np.ones_like(t), t], axis=1)
    hc = h + 4.905 * t * t
    _, vh0 = np.linalg.lstsq(A, hc, rcond=None)[0]
    return math.hypot(v0, vh0) * 3.6, end, len(pts)


# ------------------------------------------------------------------------------------------------

def read_luma(path, w, h):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-noautorotate", "-i", path, "-f", "rawvideo",
                          "-pix_fmt", "yuv420p", "-"], capture_output=True, check=True).stdout
    fs = w * h * 3 // 2
    return [np.frombuffer(raw[i * fs:i * fs + w * h], np.uint8).reshape(h, w) for i in range(len(raw) // fs)]


def evaluate_clip(gt_path, sensitivity, verbose=False):
    with open(gt_path) as f:
        gt = json.load(f)
    W, H = gt["storedWidth"], gt["storedHeight"]
    frames = read_luma(os.path.join(os.path.dirname(gt_path), gt["file"]), W, H)
    prof = PROFILES[gt["sport"]]
    down = {0: (0, 1), 90: (1, 0), 180: (0, -1), 270: (-1, 0)}[gt["rotation"]]
    cal = Calibration(gt["markers"], down)
    roi = cal.roi(prof["roi_h"], 2.0, W, H)
    s_samples = np.linspace(cal.s.min() - 2, cal.s.max() + 2, 9)
    sizes = [prof["diameter"] / cal.mpp_at(s) for s in s_samples]
    mpp_min = min(cal.mpp_at(s) for s in s_samples)
    # Mirrors FramePipeline: unknown shutter (video) -> blur bounded by the frame interval.
    blur = prof["max_kmh"] / 3.6 * (1.0 / gt["captureFps"]) / mpp_min
    dmin_px, dmax_px = min(sizes), max(sizes)
    max_el = max(MAX_ELONGATION_BASE + MAX_ELONGATION_SPAN * sensitivity, 1.3 * (blur + dmin_px) / dmin_px)
    smoothing = 0 if dmin_px < 2.0 else (3 if dmin_px < 6.0 else 5)
    det = MotionDetector(sensitivity, max(2.0, 0.15 * dmin_px ** 2), 6 * dmax_px ** 2 + 2 * dmax_px * blur + 40,
                         max_elongation=max_el, smoothing=smoothing)
    det.set_roi(roi)
    lo, hi = gt["analyzeRange"]
    start = max(0, lo - 2)
    dets_by_frame, times = [], []
    errs, tp, visible, fp, n_frames, global_frames = [], 0, 0, 0, 0, 0
    for i in range(start, hi + 1):
        dets, _, changed, glob = det.process(frames[i])
        global_frames += glob
        dets = [d for d in dets if cal.contains(d["u"], d["v"], prof["roi_h"], 2.0)]
        dets_by_frame.append(dets)
        times.append(i / gt["captureFps"])
        if i < start + 2:
            continue
        n_frames += 1
        f = gt["frames"][i]
        matched = None
        if f.get("visible") and cal.contains(f["u"], f["v"], prof["roi_h"], 2.0):
            visible += 1
            gate = max(3.0, 0.75 * f["diameterPx"])
            for d in dets:
                e = math.hypot(d["u"] - f["u"], d["v"] - f["v"])
                if e <= gate and (matched is None or e < matched[0]):
                    matched = (e, d)
            if matched:
                tp += 1
                errs.append((matched[1]["u"] - f["u"], matched[1]["v"] - f["v"]))
            if verbose:
                print(f"  frame {i:3d} ball ({f['u']:7.1f},{f['v']:6.1f}) d={f['diameterPx']:.1f}px "
                      f"{'HIT err %.2f' % matched[0] if matched else 'MISS':12s} dets={len(dets)}"
                      + (f" near={[(round(d['u']), round(d['v']), d['area'], round(d['elongation'],1)) for d in dets[:3]]}" if not matched else ""))
        fp += len(dets) - (1 if matched else 0)
    errs = np.array(errs) if errs else np.zeros((0, 2))
    res = dict(clip=gt["name"], visible=visible, detected=tp, rate=tp / max(visible, 1),
               err_mean=float(np.hypot(errs[:, 0], errs[:, 1]).mean()) if len(errs) else float("nan"),
               err_rms=float(np.sqrt((errs ** 2).sum(axis=1).mean())) if len(errs) else float("nan"),
               bias=(float(errs[:, 0].mean()), float(errs[:, 1].mean())) if len(errs) else (0, 0),
               fp_per_frame=fp / max(n_frames, 1), global_frames=global_frames,
               min_area=det.min_area, max_area=det.max_area, ball_px=(dmin_px, dmax_px))
    tr = track(dets_by_frame, times, cal, prof, gt["captureFps"])
    if tr is None:
        res.update(speed=None)
    else:
        speed, used, total = fit_release_speed(tr, prof)
        first_frame = tr["pts"][0][3] + start
        truth = gt["frames"][first_frame].get("speedKmh") or gt["releaseSpeedKmh"]
        res.update(speed=speed, truth_at_first=truth, first_frame=first_frame, release_frame=gt["releaseFrame"],
                   err_pct=100 * (speed - truth) / truth, pts=total, pre_bounce=used,
                   release_truth=gt["releaseSpeedKmh"])
    return res


def unit_checks(sensitivity):
    """Mirrors MotionDetectorTest: moving disc on noise, static noise, global brightness step."""
    rng = np.random.default_rng(5)
    w, h = 320, 240

    def frame(cx, cy, r=3.0, contrast=60.0, gain=1.0, base=None):
        img = base.copy() if base is not None else np.full((h, w), 110.0)
        ys, xs = np.mgrid[0:h, 0:w]
        cov = np.clip(r - np.hypot(xs + 0.5 - cx, ys + 0.5 - cy) + 0.5, 0, 1)
        img = img + contrast * cov
        return np.clip(img * gain + rng.normal(0, 2.0, (h, w)), 0, 255).astype(np.uint8)

    det = MotionDetector(sensitivity, 2.0, 200.0)
    errs = []
    for k in range(12):
        cx, cy = 40.3 + 9.37 * k, 100.6 + 2.21 * k
        dets, *_ = det.process(frame(cx, cy))
        if k >= 2:
            if not dets:
                errs.append(float("inf"))
                continue
            d = min(dets, key=lambda d: math.hypot(d["u"] - cx, d["v"] - cy))
            errs.append(math.hypot(d["u"] - cx, d["v"] - cy))
    det2 = MotionDetector(sensitivity, 2.0, 200.0)
    static_dets = sum(len(det2.process(frame(-50, -50))[0]) for _ in range(20))
    det3 = MotionDetector(sensitivity, 2.0, 200.0)
    flick = 0
    for k in range(20):
        flick += len(det3.process(frame(-50, -50, gain=1.0 + 0.06 * ((k % 2) * 2 - 1)))[0])
    print(f"unit: disc centroid error max {max(errs):.3f} px mean {np.mean(errs):.3f} px; "
          f"static-noise detections {static_dets}; ±6% brightness flicker detections {flick}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dir", default=DEFAULT_DIR)
    ap.add_argument("--clips", nargs="*")
    ap.add_argument("--sensitivity", type=float, default=0.5)
    ap.add_argument("--unit", action="store_true")
    ap.add_argument("--verbose", action="store_true", help="per-frame hit/miss report")
    args = ap.parse_args()
    unit_checks(args.sensitivity)
    if args.unit:
        return
    names = args.clips or sorted(f[:-5] for f in os.listdir(args.dir) if f.endswith(".json"))
    for name in names:
        r = evaluate_clip(os.path.join(args.dir, name + ".json"), args.sensitivity, args.verbose)
        line = (f"{r['clip']}: detected {r['detected']}/{r['visible']} ({100 * r['rate']:.0f}%), centroid err "
                f"mean {r['err_mean']:.2f} px rms {r['err_rms']:.2f} px bias ({r['bias'][0]:+.2f},{r['bias'][1]:+.2f}), "
                f"false/frame {r['fp_per_frame']:.2f}, global {r['global_frames']}, area [{r['min_area']:.1f},"
                f"{r['max_area']:.0f}], ball {r['ball_px'][0]:.1f}-{r['ball_px'][1]:.1f} px")
        if r["speed"] is None:
            line += " | no track"
        else:
            line += (f" | speed {r['speed']:.2f} km/h vs truth {r['truth_at_first']:.2f} at frame {r['first_frame']}"
                     f" ({r['err_pct']:+.2f}%), {r['pre_bounce']}/{r['pts']} pts pre-bounce, release truth "
                     f"{r['release_truth']:.1f} (frame {r['release_frame']})")
        print(line)


if __name__ == "__main__":
    sys.exit(main())
