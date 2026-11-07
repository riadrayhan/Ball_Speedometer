"""Synthetic side-on ball clips with known speed, for tuning the detector and for instrumented tests.

Each clip is rendered with a 3-D pinhole camera looking side-on at the ball's path:
procedural sky / stands / trees / striped grass / pitch strip (ray-cast per pixel), static
stumps or cones, an animated player silhouette (bowler or kicker), a static batter, and the ball
flying under quadratic drag + gravity with a bounce. The ball is motion-blurred over the exposure
time (coverage averaged over sub-samples), then sensor noise and a slow brightness drift (or
floodlight flicker) are added and the frames are encoded to H.264 MP4 with ffmpeg.

World axes: X along the path (m), Y up, Z toward the camera. The calibrated path is the ground
line Z = 0, Y = 0. Buffer pixel coordinates are continuous: pixel i spans [i, i + 1).

Outputs per clip (into --out, default android/app/src/androidTest/assets/synth):
  <name>.mp4   and   <name>.json   (ground truth: markers in view-normalized upright coords and
                                    metres, per-frame ball position and 3-D speed, fps, metadata)

Usage:  python tools/synth/synth.py [--out DIR] [--only NAME ...] [--preview]
Requires numpy, opencv-python and ffmpeg/ffprobe on PATH.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import subprocess
import sys
from dataclasses import dataclass, field

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mp4meta  # noqa: E402

G = 9.81
AIR_DENSITY = 1.20
REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DEFAULT_OUT = os.path.join(REPO, "android", "app", "src", "androidTest", "assets", "synth")


# ------------------------------------------------------------------------------------------------
# Camera
# ------------------------------------------------------------------------------------------------

@dataclass
class Camera:
    width: int
    height: int
    position: np.ndarray            # world (X, Y, Z)
    hfov_deg: float                 # horizontal field of view of the rendered (upright) image
    pitch_deg: float = 0.0          # negative = looking down
    yaw_deg: float = 0.0            # positive = turned toward +X
    roll_deg: float = 0.0

    def __post_init__(self):
        self.f = (self.width / 2.0) / math.tan(math.radians(self.hfov_deg) / 2.0)
        self.cx = self.width / 2.0
        self.cy = self.height / 2.0
        p, y, r = (math.radians(a) for a in (self.pitch_deg, self.yaw_deg, self.roll_deg))
        forward = np.array([math.sin(y) * math.cos(p), math.sin(p), -math.cos(y) * math.cos(p)])
        right = np.cross(forward, [0.0, 1.0, 0.0])
        right /= np.linalg.norm(right)
        down = np.cross(forward, right)
        # roll about the forward axis
        cr, sr = math.cos(r), math.sin(r)
        right, down = cr * right + sr * down, -sr * right + cr * down
        self.R = np.stack([right, down, forward])  # rows: camera x (right), y (down), z (forward)

    def project(self, pts) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """World points (..., 3) -> continuous pixel (u, v) and depth."""
        q = np.asarray(pts, dtype=np.float64) - self.position
        c = q @ self.R.T
        z = c[..., 2]
        return self.f * c[..., 0] / z + self.cx, self.f * c[..., 1] / z + self.cy, z

    def rays(self) -> np.ndarray:
        """World-space ray directions through every pixel centre, shape (H, W, 3)."""
        xs = (np.arange(self.width) + 0.5 - self.cx) / self.f
        ys = (np.arange(self.height) + 0.5 - self.cy) / self.f
        gx, gy = np.meshgrid(xs, ys)
        d = np.stack([gx, gy, np.ones_like(gx)], axis=-1) @ self.R
        return d / np.linalg.norm(d, axis=-1, keepdims=True)


# ------------------------------------------------------------------------------------------------
# Procedural textures
# ------------------------------------------------------------------------------------------------

class ValueNoise:
    def __init__(self, rng: np.random.Generator, size: int = 256):
        self.size = size
        self.grid = rng.random((size, size)).astype(np.float32)

    def sample(self, x: np.ndarray, y: np.ndarray) -> np.ndarray:
        x0 = np.floor(x)
        y0 = np.floor(y)
        fx = x - x0
        fy = y - y0
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        s = self.size
        xi = x0.astype(np.int64) % s
        yi = y0.astype(np.int64) % s
        x1 = (xi + 1) % s
        y1 = (yi + 1) % s
        g = self.grid
        top = g[yi, xi] * (1 - fx) + g[yi, x1] * fx
        bottom = g[y1, xi] * (1 - fx) + g[y1, x1] * fx
        return top * (1 - fy) + bottom * fy

    def fbm(self, x, y, octaves: int = 4) -> np.ndarray:
        total = np.zeros_like(x, dtype=np.float64)
        amp, freq, norm = 1.0, 1.0, 0.0
        for o in range(octaves):
            total += amp * self.sample(x * freq + 17.3 * o, y * freq - 9.1 * o)
            norm += amp
            amp *= 0.5
            freq *= 2.0
        return total / norm


def bgr(*c) -> np.ndarray:
    return np.array(c, dtype=np.float32)


@dataclass
class SceneStyle:
    sport: str                       # "cricket" | "football"
    far_z: float = -75.0             # distance of the stands plane
    stands_height: float = 7.0
    trees_height: float = 15.0
    pitch_strip: bool = True
    lines_x: tuple = ()              # white ground lines across the path (creases / pitch lines)


def render_background(cam: Camera, style: SceneStyle, rng: np.random.Generator) -> np.ndarray:
    noise = ValueNoise(rng)
    d = cam.rays()
    o = cam.position
    h, w = cam.height, cam.width
    img = np.zeros((h, w, 3), np.float32)

    # Sky gradient by elevation.
    elev = np.clip(d[..., 1], -1, 1)
    t = np.clip(elev / 0.35, 0, 1)[..., None]
    sky = bgr(245, 228, 212) * (1 - t) + bgr(228, 178, 120) * t
    clouds = noise.fbm(d[..., 0] / np.maximum(d[..., 1], 0.02) * 1.5, d[..., 2] / np.maximum(d[..., 1], 0.02) * 1.5, 4)
    sky = sky + (np.clip(clouds - 0.55, 0, 1) * 80.0)[..., None] * (t > 0.02)
    img[:] = sky

    # Far plane (stands + trees) at Z = far_z.
    with np.errstate(divide="ignore", invalid="ignore"):
        t_far = (style.far_z - o[2]) / d[..., 2]
    far_pt = o + d * t_far[..., None]
    far_ok = (t_far > 0) & (far_pt[..., 1] >= 0)
    fy = far_pt[..., 1]
    fx = far_pt[..., 0]
    stands = far_ok & (fy < style.stands_height)
    trees_top = style.trees_height + 2.5 * noise.fbm(fx / 6.0, np.zeros_like(fx) + 3.3, 3)
    trees = far_ok & (fy >= style.stands_height) & (fy < trees_top)
    tier = np.floor(fy / 0.9)
    seat_color = np.where((tier % 2 == 0)[..., None], bgr(120, 80, 60), bgr(90, 70, 70))
    crowd = noise.fbm(fx * 9.0, fy * 9.0, 2)
    people = (crowd > 0.52)[..., None]
    people_color = bgr(70, 90, 160) * crowd[..., None] + bgr(160, 160, 170) * (1 - crowd[..., None])
    stands_img = np.where(people, people_color, seat_color) * (0.85 + 0.3 * noise.fbm(fx * 2, fy * 2, 2))[..., None]
    board = far_ok & (fy < 1.1)
    board_img = np.where(((np.floor(fx / 4.0) % 2) == 0)[..., None], bgr(40, 40, 170), bgr(200, 190, 60))
    tree_img = bgr(40, 80, 45) * (0.6 + 0.7 * noise.fbm(fx * 1.5, fy * 1.5, 4))[..., None]
    img = np.where(stands[..., None], stands_img, img)
    img = np.where(board[..., None], board_img, img)
    img = np.where(trees[..., None], tree_img, img)

    # Ground plane Y = 0 in front of the far plane.
    with np.errstate(divide="ignore", invalid="ignore"):
        t_g = -o[1] / d[..., 1]
    g = o + d * t_g[..., None]
    ground = (d[..., 1] < 0) & (t_g > 0) & (g[..., 2] > style.far_z)
    gx, gz = g[..., 0], g[..., 2]
    stripes = np.where((np.floor(gx / 4.0) % 2) == 0, 1.06, 0.94)
    blades = noise.fbm(gx * 12.0, gz * 12.0, 3)
    patches = noise.fbm(gx * 0.4, gz * 0.4, 3)
    grass = bgr(62, 132, 72) * (stripes * (0.82 + 0.25 * blades + 0.18 * patches))[..., None]
    ground_img = grass
    if style.pitch_strip:
        strip = (np.abs(gz) < 1.52) & (gx > -1.5) & (gx < 21.6)
        soil = bgr(120, 168, 192) * (0.85 + 0.2 * noise.fbm(gx * 6.0, gz * 6.0, 3) + 0.1 * patches)[..., None]
        ground_img = np.where(strip[..., None], soil, ground_img)
    for lx in style.lines_x:
        line = (np.abs(gx - lx) < 0.04) & (np.abs(gz) < 2.0)
        ground_img = np.where(line[..., None], bgr(235, 238, 240), ground_img)
    img = np.where(ground[..., None], ground_img, img)
    return img


# ------------------------------------------------------------------------------------------------
# Drawing helpers (anti-aliased, composited in float BGR)
# ------------------------------------------------------------------------------------------------

def composite_segments(img: np.ndarray, cam: Camera, segments, color: np.ndarray):
    """segments: list of (P0, P1, radius_m) world capsules drawn as AA thick lines."""
    pts = []
    for p0, p1, r in segments:
        u0, v0, z0 = cam.project(p0)
        u1, v1, z1 = cam.project(p1)
        if z0 <= 0.1 or z1 <= 0.1:
            continue
        rad = r * cam.f / ((z0 + z1) / 2)
        pts.append((u0, v0, u1, v1, rad))
    if not pts:
        return
    pad = 6
    x0 = int(max(0, min(min(p[0], p[2]) - p[4] for p in pts) - pad))
    x1 = int(min(cam.width, max(max(p[0], p[2]) + p[4] for p in pts) + pad))
    y0 = int(max(0, min(min(p[1], p[3]) - p[4] for p in pts) - pad))
    y1 = int(min(cam.height, max(max(p[1], p[3]) + p[4] for p in pts) + pad))
    if x1 <= x0 or y1 <= y0:
        return
    ss = 4  # supersampling for sub-pixel accurate edges
    mask = np.zeros(((y1 - y0) * ss, (x1 - x0) * ss), np.uint8)
    for u0, v0, u1, v1, rad in pts:
        a = (int(round((u0 - x0) * ss * 16)), int(round((v0 - y0) * ss * 16)))
        b = (int(round((u1 - x0) * ss * 16)), int(round((v1 - y0) * ss * 16)))
        thick = max(1, int(round(2 * rad * ss)))
        cv2.line(mask, a, b, 255, thick, cv2.LINE_AA, shift=4)
        cv2.circle(mask, a, int(round(rad * ss * 16)), 255, -1, cv2.LINE_AA, shift=4)
        cv2.circle(mask, b, int(round(rad * ss * 16)), 255, -1, cv2.LINE_AA, shift=4)
    alpha = cv2.resize(mask, (x1 - x0, y1 - y0), interpolation=cv2.INTER_AREA).astype(np.float32)[..., None] / 255.0
    region = img[y0:y1, x0:x1]
    region[:] = region * (1 - alpha) + color * alpha


def composite_ball(img: np.ndarray, cam: Camera, centers: np.ndarray, radius_m: float, color: np.ndarray,
                   pattern: str):
    """Motion-blurred ball: coverage averaged over the exposure sub-sample centres (N, 3)."""
    u, v, z = cam.project(centers)
    if np.any(z <= 0.1):
        return
    r = radius_m * cam.f / z
    pad = 3
    x0 = int(max(0, math.floor(np.min(u - r)) - pad))
    x1 = int(min(cam.width, math.ceil(np.max(u + r)) + pad))
    y0 = int(max(0, math.floor(np.min(v - r)) - pad))
    y1 = int(min(cam.height, math.ceil(np.max(v + r)) + pad))
    if x1 <= x0 or y1 <= y0:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float64)
    xs += 0.5
    ys += 0.5
    cov = np.zeros(xs.shape, np.float64)
    shade = np.zeros(xs.shape, np.float64)
    for ui, vi, ri in zip(u, v, r):
        dx = xs - ui
        dy = ys - vi
        dist = np.hypot(dx, dy)
        c = np.clip(ri - dist + 0.5, 0.0, 1.0)
        cov += c
        # Lit from above: top brighter, bottom darker; football gets a darker patch pattern.
        lum = 1.0 - 0.25 * np.clip(dy / np.maximum(ri, 0.5), -1, 1)
        if pattern == "football":
            lum *= 1.0 - 0.35 * (np.cos(3.0 * dx / max(ri, 0.5)) * np.cos(3.0 * dy / max(ri, 0.5)) > 0.6)
        shade += c * lum
    n = len(u)
    alpha = (cov / n)[..., None].astype(np.float32)
    lum = np.where(cov > 0, shade / np.maximum(cov, 1e-9), 1.0)[..., None].astype(np.float32)
    region = img[y0:y1, x0:x1]
    region[:] = region * (1 - alpha) + (color * lum) * alpha


# ------------------------------------------------------------------------------------------------
# Ball physics
# ------------------------------------------------------------------------------------------------

@dataclass
class Ball:
    diameter: float
    mass: float
    cd: float
    restitution: float = 0.5        # vertical
    friction_loss: float = 0.12     # horizontal speed lost at a bounce

    @property
    def k(self) -> float:
        return AIR_DENSITY * self.cd * (math.pi * self.diameter ** 2 / 4) / (2 * self.mass)


def integrate(ball: Ball, p0, v0, duration: float, dt: float = 1e-4):
    """RK4 with drag + gravity and an instantaneous bounce. Returns (times, positions, velocities)."""
    k = ball.k
    radius = ball.diameter / 2

    def acc(v):
        s = np.linalg.norm(v)
        return -k * s * v + np.array([0.0, -G, 0.0])

    n = int(math.ceil(duration / dt)) + 1
    ts = np.arange(n) * dt
    ps = np.zeros((n, 3))
    vs = np.zeros((n, 3))
    p = np.array(p0, float)
    v = np.array(v0, float)
    bounced = None
    for i in range(n):
        ps[i] = p
        vs[i] = v
        k1v = acc(v); k1p = v
        k2v = acc(v + 0.5 * dt * k1v); k2p = v + 0.5 * dt * k1v
        k3v = acc(v + 0.5 * dt * k2v); k3p = v + 0.5 * dt * k2v
        k4v = acc(v + dt * k3v); k4p = v + dt * k3v
        p = p + dt / 6 * (k1p + 2 * k2p + 2 * k3p + k4p)
        v = v + dt / 6 * (k1v + 2 * k2v + 2 * k3v + k4v)
        if p[1] < radius and v[1] < 0:
            p[1] = radius + (radius - p[1])
            v[1] = -ball.restitution * v[1]
            v[0] *= 1 - ball.friction_loss
            v[2] *= 1 - ball.friction_loss
            if bounced is None:
                bounced = ts[i] + dt
    return ts, ps, vs, bounced


def aim_for_bounce(ball: Ball, p0, speed: float, bounce_x: float) -> float:
    """Release angle (rad, negative = downward) so that the first bounce lands at X = bounce_x."""
    lo, hi = math.radians(-25), math.radians(8)
    for _ in range(28):
        mid = (lo + hi) / 2
        v0 = [speed * math.cos(mid), speed * math.sin(mid), 0.0]
        ts, ps, vs, tb = integrate(ball, p0, v0, 1.5, 2e-4)
        if tb is None or ps[min(len(ps) - 1, int(round(tb / 2e-4)))][0] > bounce_x:
            hi = mid
        else:
            lo = mid
    return (lo + hi) / 2


class Trajectory:
    def __init__(self, ball: Ball, t_release: float, p0, v0, duration: float):
        self.t_release = t_release
        self.ts, self.ps, self.vs, tb = integrate(ball, p0, v0, duration)
        self.t_bounce = None if tb is None else t_release + tb

    def at(self, t: float):
        """Position and velocity at absolute clip time t (t >= release)."""
        x = (t - self.t_release) / (self.ts[1] - self.ts[0])
        i = int(np.clip(math.floor(x), 0, len(self.ts) - 2))
        f = float(np.clip(x - i, 0.0, 1.0))
        return self.ps[i] * (1 - f) + self.ps[i + 1] * f, self.vs[i] * (1 - f) + self.vs[i + 1] * f


# ------------------------------------------------------------------------------------------------
# Players
# ------------------------------------------------------------------------------------------------

def bowler_segments(t: float, t_release: float, release_point, z: float):
    """Bowler figure in the plane Z = z. Returns (segments by colour, hand position).

    The bowling arm (angle phi from +X, Y up) circles clockwise as seen from the camera: hanging
    down, back, over the top, released just past vertical, then down in front.
    """
    arm = 0.78
    phi_release = math.radians(84)
    omega = 23.0                                   # rad/s
    shoulder_release = np.array([release_point[0] - arm * math.cos(phi_release),
                                 release_point[1] - arm * math.sin(phi_release)])
    dt = t - t_release
    if dt < 0:
        sx = shoulder_release[0] + 5.5 * dt        # run-up
    else:
        sx = shoulder_release[0] + 1.8 * (1 - math.exp(-dt / 0.35))   # follow-through
    stride = sx - shoulder_release[0]
    shoulder = np.array([sx, shoulder_release[1] + 0.03 * math.sin(stride * 5.0)])
    phi = phi_release - omega * float(np.clip(dt, -0.15, 0.09))
    hand = shoulder + arm * np.array([math.cos(phi), math.sin(phi)])
    hip = shoulder + np.array([-0.05, -0.62])
    head = shoulder + np.array([0.04, 0.24])
    gait = math.sin(stride * 3.3)
    knee_a = hip + np.array([0.25 * gait, -0.45])
    foot_a = knee_a + np.array([0.18 * gait - 0.05, -0.47])
    knee_b = hip + np.array([-0.25 * gait, -0.45])
    foot_b = knee_b + np.array([-0.18 * gait - 0.05, -0.47])
    other_hand = shoulder + 0.7 * np.array([math.cos(phi + math.pi), 0.6 * math.sin(phi + math.pi) - 0.3])

    def w(p):
        return np.array([p[0], max(p[1], 0.02), z])

    white = [(w(hip), w(shoulder), 0.17), (w(hip), w(knee_a), 0.09), (w(knee_a), w(foot_a), 0.07),
             (w(hip), w(knee_b), 0.09), (w(knee_b), w(foot_b), 0.07)]
    skin = [(w(shoulder), w(hand), 0.05), (w(shoulder), w(other_hand), 0.05), (w(head), w(head), 0.11)]
    return {"white": white, "skin": skin}, np.array([hand[0], hand[1], z])


def kicker_segments(t: float, t_kick: float, ball_x: float, z: float):
    """Footballer running in and swinging the kicking leg through the ball at t_kick."""
    dt = t - t_kick
    plant_x = ball_x - 0.3
    if dt < 0:
        hx = ball_x - 0.05 + 5.0 * dt
    else:
        hx = ball_x - 0.05 + 1.2 * (1 - math.exp(-dt / 0.3))
    hip = np.array([hx, 0.95 + 0.03 * math.sin(hx * 6)])
    shoulder = hip + np.array([0.08, 0.6])
    head = shoulder + np.array([0.03, 0.24])
    swing = np.clip(dt / 0.09, -1.8, 1.4)   # leg angle relative to vertical (radians-ish)
    knee_k = hip + 0.46 * np.array([math.sin(0.9 * swing), -math.cos(0.9 * swing)])
    foot_k = knee_k + 0.48 * np.array([math.sin(1.2 * swing), -math.cos(1.2 * swing)])
    knee_p = hip + np.array([0.12, -0.45])
    foot_p = np.array([plant_x if dt > -0.2 else hx + 0.3 * math.sin(hx * 5), 0.05])
    hand_a = shoulder + np.array([0.35 * math.sin(swing), -0.55])
    hand_b = shoulder + np.array([-0.35 * math.sin(swing), -0.55])

    def w(p):
        return np.array([p[0], max(p[1], 0.03), z])

    shirt = [(w(hip), w(shoulder), 0.18), (w(shoulder), w(hand_a), 0.05), (w(shoulder), w(hand_b), 0.05)]
    shorts = [(w(hip), w(knee_k), 0.09), (w(hip), w(knee_p), 0.09)]
    socks = [(w(knee_k), w(foot_k), 0.065), (w(knee_p), w(foot_p), 0.065)]
    skin = [(w(head), w(head), 0.11)]
    return {"shirt": shirt, "shorts": shorts, "socks": socks, "skin": skin}, np.array([foot_k[0], foot_k[1], z])


# ------------------------------------------------------------------------------------------------
# Clip description and rendering
# ------------------------------------------------------------------------------------------------

@dataclass
class Clip:
    name: str
    sport: str                       # engine sport key
    fps: float                       # capture (real) frame rate
    file_fps: float                  # container frame rate (== fps unless time-stretched)
    duration: float                  # real seconds
    speed_kmh: float
    exposure: float                  # seconds
    upright_size: tuple              # (width, height) of the upright rendered image
    rotation: int = 0                # stored = upright rotated CCW by this; metadata = this
    capture_fps_metadata: float | None = None
    seed: int = 1
    bframes: int = 0
    gop: int | None = None
    # Constant quantizer (not CRF): x264's CRF depends on the container frame rate, which would
    # give a time-stretched 30 fps file far more bits (and noise) than the same frames at 240 fps.
    qp: int = 21
    flicker: bool = False
    # Low-light scenes: overall scene brightness (1 = daylight) and luma sensor-noise sigma.
    scene_gain: float = 1.0
    noise_sigma: float = 2.0
    tolerance: float = 0.05
    camera: dict = field(default_factory=dict)
    markers_m: tuple = ()
    lead_in: float = 0.2             # seconds before release / kick
    extra: dict = field(default_factory=dict)


CRICKET_BALL = Ball(0.072, 0.160, 0.45, restitution=0.5, friction_loss=0.12)
FOOTBALL = Ball(0.22, 0.43, 0.25, restitution=0.6, friction_loss=0.15)
PITCH_M = 20.12

CLIPS = [
    Clip("cricket_60fps", "cricket_bowling", fps=60, file_fps=60, duration=1.4, speed_kmh=125.0, exposure=1 / 500,
         upright_size=(1280, 720), seed=11, bframes=2, gop=30, tolerance=0.05,
         camera=dict(position=(10.3, 1.25, 18.0), hfov=66.0, pitch=-1.5, yaw=0.0),
         markers_m=(0.0, PITCH_M), extra=dict(bounce_x=14.2)),
    Clip("cricket_240fps", "cricket_bowling", fps=240, file_fps=240, duration=1.0, speed_kmh=140.0,
         exposure=1 / 1000, upright_size=(1280, 720), capture_fps_metadata=240.0, seed=23, gop=240,
         tolerance=0.03, camera=dict(position=(10.0, 1.30, 18.5), hfov=66.0, pitch=-1.5, yaw=0.5),
         markers_m=(0.0, PITCH_M), lead_in=0.15, extra=dict(bounce_x=14.8)),
    Clip("cricket_240fps_slowmo", "cricket_bowling", fps=240, file_fps=30, duration=1.0, speed_kmh=132.0,
         exposure=1 / 1000, upright_size=(1280, 720), capture_fps_metadata=240.0, seed=37, gop=30,
         tolerance=0.03, camera=dict(position=(10.1, 1.20, 17.5), hfov=66.0, pitch=-1.2, yaw=-0.4),
         markers_m=(0.0, PITCH_M), lead_in=0.15, extra=dict(bounce_x=13.6)),
    # Dim indoor nets / dusk on a budget phone (NEXG N74 behaviour): auto exposure at 30 fps with a
    # ~1/33 s shutter (ball = long faint streak), a third of daylight brightness, 3x sensor noise,
    # mains flicker.
    Clip("cricket_30fps_lowlight", "cricket_bowling", fps=30, file_fps=30, duration=1.4, speed_kmh=125.0,
         exposure=1 / 33, upright_size=(1280, 720), seed=61, gop=30, flicker=True, tolerance=0.06, qp=28,
         scene_gain=0.35, noise_sigma=6.0,
         camera=dict(position=(10.3, 1.25, 18.0), hfov=66.0, pitch=-1.5, yaw=0.0),
         markers_m=(0.0, PITCH_M), extra=dict(bounce_x=14.2)),
    # Dim light with the app's low-light policy: shutter held at 1/500 s, ISO 3200 still ~1.7 stops
    # short (scene at 30 %), heavy grain, mains flicker, 30 fps budget phone. Must still measure.
    Clip("cricket_30fps_dim", "cricket_bowling", fps=30, file_fps=30, duration=1.4, speed_kmh=128.0,
         exposure=1 / 500, upright_size=(1280, 720), seed=67, gop=30, flicker=True, tolerance=0.06, qp=28,
         scene_gain=0.30, noise_sigma=7.0,
         camera=dict(position=(10.3, 1.25, 18.0), hfov=66.0, pitch=-1.5, yaw=0.0),
         markers_m=(0.0, PITCH_M), extra=dict(bounce_x=14.6)),
    # Evening / floodlit nets: 1/500 s held at ISO 3200 about one stop short (scene at 50 %),
    # moderate grain after the phone's own noise reduction, mains flicker, 30 fps budget phone.
    Clip("cricket_30fps_evening", "cricket_bowling", fps=30, file_fps=30, duration=1.4, speed_kmh=122.0,
         exposure=1 / 500, upright_size=(1280, 720), seed=71, gop=30, flicker=True, tolerance=0.06, qp=26,
         scene_gain=0.50, noise_sigma=4.5,
         camera=dict(position=(10.3, 1.25, 18.0), hfov=66.0, pitch=-1.5, yaw=0.0),
         markers_m=(0.0, PITCH_M), extra=dict(bounce_x=14.0)),
    Clip("football_120fps", "football_kick", fps=120, file_fps=120, duration=1.2, speed_kmh=95.0, exposure=1 / 1000,
         upright_size=(1280, 720), seed=41, gop=60, flicker=True, tolerance=0.05,
         camera=dict(position=(9.0, 1.2, 20.0), hfov=66.0, pitch=-1.0, yaw=0.0),
         markers_m=(0.0, 8.0, 16.0), extra=dict(elevation_deg=14.0)),
    Clip("football_60fps_rot90", "football_kick", fps=60, file_fps=60, duration=1.2, speed_kmh=80.0, exposure=1 / 500,
         upright_size=(720, 1280), rotation=90, seed=53, gop=30, tolerance=0.05,
         camera=dict(position=(7.4, 1.4, 24.0), hfov=40.3, pitch=-3.0, yaw=0.0),
         markers_m=(0.0, 7.0, 14.0), extra=dict(elevation_deg=10.0)),
]


def to_stored(u, v, upright_w, upright_h, rotation):
    """Upright continuous pixel -> stored (buffer) continuous pixel for a CCW-stored frame."""
    if rotation == 0:
        return u, v
    if rotation == 90:
        return v, upright_w - u
    if rotation == 180:
        return upright_w - u, upright_h - v
    return upright_h - v, u


def rotate_to_stored(img: np.ndarray, rotation: int) -> np.ndarray:
    if rotation == 0:
        return img
    if rotation == 90:
        return cv2.rotate(img, cv2.ROTATE_90_COUNTERCLOCKWISE)
    if rotation == 180:
        return cv2.rotate(img, cv2.ROTATE_180)
    return cv2.rotate(img, cv2.ROTATE_90_CLOCKWISE)


def render_clip(clip: Clip, out_dir: str, preview: bool = False, qp: int | None = None) -> dict:
    rng = np.random.default_rng(clip.seed)
    W, H = clip.upright_size
    cc = clip.camera
    cam = Camera(W, H, np.array(cc["position"], float), cc["hfov"], cc.get("pitch", 0.0), cc.get("yaw", 0.0),
                 cc.get("roll", 0.0))
    cricket = clip.sport.startswith("cricket")
    style = SceneStyle("cricket" if cricket else "football", pitch_strip=cricket,
                       lines_x=(0.0, 1.22, PITCH_M, PITCH_M - 1.22) if cricket else (-0.6, 16.5))
    background = render_background(cam, style, rng)

    ball = CRICKET_BALL if cricket else FOOTBALL
    speed = clip.speed_kmh / 3.6
    t_release = clip.lead_in
    if cricket:
        p0 = np.array([1.15, 2.15, 0.0])
        angle = aim_for_bounce(ball, p0, speed, clip.extra["bounce_x"])
    else:
        p0 = np.array([0.0, ball.diameter / 2, 0.0])
        angle = math.radians(clip.extra["elevation_deg"])
    v0 = np.array([speed * math.cos(angle), speed * math.sin(angle), 0.0])
    traj = Trajectory(ball, t_release, p0, v0, clip.duration - t_release + 0.05)

    # Static objects (stumps / cones) baked into the background.
    static = background.copy()
    if cricket:
        for sx in (0.0, PITCH_M):
            for sz in (-0.114, 0.0, 0.114):
                composite_segments(static, cam, [(np.array([sx, 0.0, sz]), np.array([sx, 0.711, sz]), 0.0175)],
                                   bgr(170, 214, 236))
            composite_segments(static, cam, [(np.array([sx - 0.01, 0.72, -0.12]), np.array([sx + 0.01, 0.72, 0.12]),
                                              0.008)], bgr(170, 214, 236))
    else:
        for mx in clip.markers_m[1:]:
            composite_segments(static, cam, [(np.array([mx, 0.0, 0.0]), np.array([mx, 0.18, 0.0]), 0.06)],
                               bgr(30, 120, 250))

    n_frames = int(round(clip.duration * clip.fps))
    stored_w, stored_h = (W, H) if clip.rotation % 180 == 0 else (H, W)
    path = os.path.join(out_dir, clip.name + ".mp4")
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{stored_w}x{stored_h}",
           "-r", f"{clip.file_fps:g}", "-i", "-", "-an", "-c:v", "libx264", "-preset", "slow", "-qp", str(qp if qp is not None else clip.qp),
           "-pix_fmt", "yuv420p", "-bf", str(clip.bframes), "-g", str(clip.gop or int(clip.file_fps)),
           "-map_metadata", "-1", "-fflags", "+bitexact", "-movflags", "-faststart", path]
    enc = subprocess.Popen(cmd, stdin=subprocess.PIPE)

    frames_gt = []
    ball_color = bgr(38, 32, 150) if cricket else bgr(236, 236, 236)
    pattern = "cricket" if cricket else "football"
    batter_z = -0.6
    phase = rng.uniform(0, 2 * math.pi)
    for i in range(n_frames):
        t0 = i / clip.fps                      # exposure start (real time)
        tm = t0 + clip.exposure / 2            # mid-exposure
        img = static.copy()
        if cricket:
            # Batter: static-ish figure beside the far stumps (behind the ball line), small sway.
            sway = 0.03 * math.sin(2 * math.pi * 0.9 * tm + phase)
            bx = PITCH_M - 1.0 + sway
            batter = [(np.array([bx, 0.95, batter_z]), np.array([bx + 0.05, 1.5, batter_z]), 0.17),
                      (np.array([bx, 0.95, batter_z]), np.array([bx - 0.1, 0.05, batter_z]), 0.09),
                      (np.array([bx, 0.95, batter_z]), np.array([bx + 0.15, 0.05, batter_z]), 0.09)]
            composite_segments(img, cam, batter, bgr(232, 236, 238))
            composite_segments(img, cam, [(np.array([bx + 0.06, 1.75, batter_z]),) * 2 + (0.12,)], bgr(60, 50, 40))
        released = t0 >= t_release
        # Ball (drawn before the player: the player is between ball line and camera).
        if t0 + clip.exposure > t_release:
            # Enough sub-samples that a long (low-light) shutter renders a continuous streak.
            m = 24 if clip.exposure <= 0.004 else 72
            ts = t0 + (np.arange(m) + 0.5) / m * clip.exposure
            ts = ts[ts >= t_release]
            centers = np.array([traj.at(t)[0] for t in ts]) if len(ts) else np.zeros((0, 3))
            if len(centers):
                composite_ball(img, cam, centers, ball.diameter / 2, ball_color, pattern)
        if cricket:
            segs, hand = bowler_segments(tm, t_release, p0, 0.35)
            if not released:
                composite_ball(img, cam, np.array([[hand[0], hand[1], 0.3]]), ball.diameter / 2, ball_color, pattern)
            composite_segments(img, cam, segs["white"], bgr(236, 238, 240))
            composite_segments(img, cam, segs["skin"], bgr(120, 150, 200))
        else:
            if not released:
                composite_ball(img, cam, np.array([p0]), ball.diameter / 2, ball_color, pattern)
            segs, _ = kicker_segments(tm, t_release, p0[0], 0.45)
            composite_segments(img, cam, segs["socks"], bgr(240, 240, 240))
            composite_segments(img, cam, segs["shorts"], bgr(40, 40, 40))
            composite_segments(img, cam, segs["shirt"], bgr(170, 80, 30))
            composite_segments(img, cam, segs["skin"], bgr(120, 150, 200))

        # Exposure: slow cloud drift, or 100 Hz floodlight flicker sampled at the frame rate.
        gain = 1.0 + 0.012 * math.sin(2 * math.pi * 0.7 * tm + phase)
        if clip.flicker:
            gain *= 1.0 + 0.02 * math.sin(2 * math.pi * 100.0 * tm)
        img = img * (gain * clip.scene_gain)
        noise_l = rng.standard_normal((H, W, 1), dtype=np.float32) * clip.noise_sigma
        noise_c = rng.standard_normal((H, W, 3), dtype=np.float32) * (clip.noise_sigma / 2.0)
        img = np.clip(img + noise_l + noise_c, 0, 255).astype(np.uint8)
        stored = rotate_to_stored(img, clip.rotation)
        enc.stdin.write(stored.tobytes())
        if preview and i == int(n_frames * 0.4):
            cv2.imwrite(os.path.join(out_dir, clip.name + "_preview.png"), img)

        rec = {"i": i, "t": round(t0, 9), "released": bool(released)}
        if released:
            pos, vel = traj.at(tm)
            u, v, _ = cam.project(pos)
            su, sv = to_stored(float(u), float(v), W, H, clip.rotation)
            r_px = ball.diameter / 2 * cam.f / float(cam.project(pos)[2])
            visible = (r_px < u < W - r_px) and (r_px < v < H - r_px)
            rec.update({
                "visible": bool(visible),
                "u": round(su, 3), "v": round(sv, 3),
                "nx": round(float(u) / W, 6), "ny": round(float(v) / H, 6),
                "s": round(float(pos[0]), 4), "h": round(float(pos[1]), 4),
                "speedKmh": round(float(np.linalg.norm(vel)) * 3.6, 3),
                "diameterPx": round(2 * r_px, 2),
            })
        frames_gt.append(rec)
    enc.stdin.close()
    if enc.wait() != 0:
        raise RuntimeError(f"ffmpeg failed for {clip.name}")
    mp4meta.edit_mp4(path, capture_fps=clip.capture_fps_metadata,
                     rotation=clip.rotation if clip.rotation else None)

    markers = []
    for m in clip.markers_m:
        u, v, _ = cam.project(np.array([m, 0.0, 0.0]))
        su, sv = to_stored(float(u), float(v), W, H, clip.rotation)
        markers.append({"nx": round(float(u) / W, 6), "ny": round(float(v) / H, 6), "meters": m,
                        "u": round(su, 3), "v": round(sv, 3)})
    release_frame = next(f["i"] for f in frames_gt if f["released"])
    bounce_frame = None
    if traj.t_bounce is not None:
        bounce_frame = next((f["i"] for f in frames_gt if f["t"] >= traj.t_bounce), None)
    gt = {
        "name": clip.name,
        "file": clip.name + ".mp4",
        "sport": clip.sport,
        "storedWidth": stored_w, "storedHeight": stored_h,
        "uprightWidth": W, "uprightHeight": H,
        "rotation": clip.rotation,
        "captureFps": clip.fps,
        "fileFps": clip.file_fps,
        "captureFpsMetadata": clip.capture_fps_metadata,
        "timeStretched": clip.fps >= 1.5 * clip.file_fps,
        "exposureS": clip.exposure,
        "frameCount": n_frames,
        "releaseSpeedKmh": clip.speed_kmh,
        "releaseTimeS": t_release,
        "releaseFrame": release_frame,
        "bounceFrame": bounce_frame,
        "ballDiameterM": ball.diameter,
        "speedTolerance": clip.tolerance,
        "camera": {"position": list(cc["position"]), "hfovDeg": cc["hfov"], "pitchDeg": cc.get("pitch", 0.0),
                   "yawDeg": cc.get("yaw", 0.0), "focalPx": cam.f},
        "markers": markers,
        "analyzeRange": [max(0, release_frame - 6), n_frames - 1],
        "frames": frames_gt,
    }
    with open(os.path.join(out_dir, clip.name + ".json"), "w") as f:
        json.dump(gt, f, indent=1)
    return gt


def probe(path: str) -> dict:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_format", "-show_streams", "-of", "json", path],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", default=DEFAULT_OUT)
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--preview", action="store_true", help="also write a PNG of one upright frame per clip")
    ap.add_argument("--qp", type=int, help="override every clip's x264 quantizer (experiments)")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    total = 0
    for clip in CLIPS:
        if args.only and clip.name not in args.only:
            continue
        gt = render_clip(clip, args.out, args.preview, args.qp)
        path = os.path.join(args.out, gt["file"])
        size = os.path.getsize(path)
        total += size
        info = probe(path)
        stream = info["streams"][0]
        tags = info.get("format", {}).get("tags", {})
        rot = [sd.get("rotation") for sd in stream.get("side_data_list", []) if "rotation" in sd]
        print(f"{clip.name}: {size / 1e6:.2f} MB, {stream['width']}x{stream['height']} "
              f"r={stream['r_frame_rate']} frames={stream.get('nb_frames')} "
              f"capture.fps={tags.get('com.android.capture.fps')} (box: {mp4meta.read_capture_fps(path)}) "
              f"rotation={rot} (tkhd: {mp4meta.read_rotation(path)}) release={gt['releaseFrame']} "
              f"bounce={gt['bounceFrame']}")
    print(f"total {total / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
