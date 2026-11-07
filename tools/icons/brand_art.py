"""Ball Speedometer brand mark: one geometry, two renderers.

The launcher icon is described once (GaugeMark) and rendered two ways:

* as Android VectorDrawable XML (adaptive-icon layers, splash icon), and
* as anti-aliased PNGs (legacy mipmaps, Play Store icon) through a small
  signed-distance-field rasteriser built on numpy.

Both renderers read the same numbers, so the PNGs and the vectors match. All
icon coordinates are in adaptive-icon viewport units: a 108 x 108 canvas whose
central 72 x 72 square is the visible launcher icon and whose central circle of
diameter 66 is the safe zone that no launcher mask ever clips.

Angles follow Android's drawing conventions: degrees, measured clockwise from
the +x axis (3 o'clock), because the y axis points down. Android's sweep
gradient starts at 3 o'clock and runs clockwise too, so a gauge colour can be
expressed directly as sweep-gradient stops.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, replace
from typing import Callable, Sequence

import numpy as np

# ---------------------------------------------------------------------------
# Palette (docs/ARCHITECTURE.md, "Design system")
# ---------------------------------------------------------------------------

BG = "#07090D"
SURFACE = "#10151C"
SURFACE_HIGH = "#171E28"
OUTLINE = "#243041"
TEXT = "#F2F5F8"
TEXT_MUTED = "#9AA7B6"
TEXT_FAINT = "#5E6B7A"
VOLT = "#C8FF2E"
CYAN = "#33D6FF"
AMBER = "#FFB020"
RED = "#FF4D4F"
CRICKET = "#E2453C"
FOOTBALL = "#2FD27A"

# Gauge gradient, evenly spaced along the arc: cyan -> volt -> amber -> red.
GAUGE_STOPS: tuple[tuple[float, str], ...] = (
    (0.0, CYAN),
    (1.0 / 3.0, VOLT),
    (2.0 / 3.0, AMBER),
    (1.0, RED),
)

# Cricket-ball shading and seam.
BALL_HIGHLIGHT = "#FF8A7A"
BALL_SHADOW = "#9E2620"
SEAM = "#F7E9CF"

RGBA = tuple[float, float, float, float]


def hex_to_rgba(color: str, alpha: float = 1.0) -> RGBA:
    """'#RRGGBB' or '#AARRGGBB' -> floats in 0..1 (straight alpha)."""
    c = color.lstrip("#")
    if len(c) == 6:
        a = 1.0
        r, g, b = (int(c[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    elif len(c) == 8:
        a = int(c[0:2], 16) / 255.0
        r, g, b = (int(c[i:i + 2], 16) / 255.0 for i in (2, 4, 6))
    else:
        raise ValueError(f"bad colour {color!r}")
    return (r, g, b, a * alpha)


def rgba_to_android(c: RGBA) -> str:
    """floats -> '#AARRGGBB' (Android colour literal)."""
    r, g, b, a = (max(0, min(255, round(v * 255))) for v in c)
    return f"#{a:02X}{r:02X}{g:02X}{b:02X}"


def lerp_stops(stops: Sequence[tuple[float, RGBA]], t: np.ndarray) -> np.ndarray:
    """Piecewise-linear colour lookup, clamped like Android's gradients.

    Returns an array of shape t.shape + (4,), straight (non-premultiplied)
    RGBA, interpolated per channel exactly as android.graphics gradients do.
    """
    offsets = np.array([s[0] for s in stops], dtype=np.float64)
    colors = np.array([s[1] for s in stops], dtype=np.float64)
    tt = np.clip(t, offsets[0], offsets[-1])
    out = np.empty(t.shape + (4,), dtype=np.float32)
    for ch in range(4):
        out[..., ch] = np.interp(tt, offsets, colors[:, ch])
    return out


def gauge_color(p: float) -> RGBA:
    """Colour of the gauge gradient at arc progress p (0 = start, 1 = end)."""
    stops = [(o, hex_to_rgba(c)) for o, c in GAUGE_STOPS]
    return tuple(float(v) for v in lerp_stops(stops, np.array(p))[()])  # type: ignore[return-value]


# ---------------------------------------------------------------------------
# Signed distance functions (negative inside). All take arrays x, y.
# ---------------------------------------------------------------------------

SDF = Callable[[np.ndarray, np.ndarray], np.ndarray]


def sdf_circle(cx: float, cy: float, r: float) -> SDF:
    return lambda x, y: np.hypot(x - cx, y - cy) - r


def sdf_rect(x0: float, y0: float, x1: float, y1: float, radius: float = 0.0) -> SDF:
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hx, hy = (x1 - x0) / 2 - radius, (y1 - y0) / 2 - radius

    def f(x, y):
        qx = np.abs(x - cx) - hx
        qy = np.abs(y - cy) - hy
        outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
        inside = np.minimum(np.maximum(qx, qy), 0)
        return outside + inside - radius

    return f


def sdf_segment(ax: float, ay: float, bx: float, by: float, half_width: float) -> SDF:
    """Line segment with round caps (a capsule)."""
    dx, dy = bx - ax, by - ay
    ll = dx * dx + dy * dy

    def f(x, y):
        px, py = x - ax, y - ay
        h = np.clip((px * dx + py * dy) / ll, 0.0, 1.0)
        return np.hypot(px - dx * h, py - dy * h) - half_width

    return f


def sdf_arc(cx: float, cy: float, r: float, start_deg: float, sweep_deg: float,
            half_width: float) -> SDF:
    """Stroked circular arc with round caps, clockwise from start_deg."""
    a0 = math.radians(start_deg)
    sw = math.radians(sweep_deg)
    e0 = (cx + r * math.cos(a0), cy + r * math.sin(a0))
    e1 = (cx + r * math.cos(a0 + sw), cy + r * math.sin(a0 + sw))

    def f(x, y):
        dx, dy = x - cx, y - cy
        rel = np.mod(np.arctan2(dy, dx) - a0, 2 * math.pi)
        on_arc = np.abs(np.hypot(dx, dy) - r)
        to_ends = np.minimum(np.hypot(x - e0[0], y - e0[1]), np.hypot(x - e1[0], y - e1[1]))
        return np.where(rel <= sw, on_arc, to_ends) - half_width

    return f


def sdf_uneven_capsule(ax: float, ay: float, ra: float, bx: float, by: float, rb: float) -> SDF:
    """Tapered capsule: circle (A, ra) joined by tangents to circle (B, rb).

    Inigo Quilez's exact 2-D uneven-capsule distance, in a local frame whose
    +y axis runs from A to B.
    """
    h = math.hypot(bx - ax, by - ay)
    uy = ((bx - ax) / h, (by - ay) / h)      # local +y
    ux = (uy[1], -uy[0])                      # local +x (perpendicular)
    b = (ra - rb) / h
    a = math.sqrt(max(0.0, 1.0 - b * b))

    def f(x, y):
        px, py = x - ax, y - ay
        lx = np.abs(px * ux[0] + py * ux[1])
        ly = px * uy[0] + py * uy[1]
        k = -b * lx + a * ly
        d_a = np.hypot(lx, ly) - ra
        d_b = np.hypot(lx, ly - h) - rb
        d_side = a * lx + b * ly - ra
        return np.where(k < 0.0, d_a, np.where(k > a * h, d_b, d_side))

    return f


def sdf_polygon(points: Sequence[tuple[float, float]]) -> SDF:
    """Exact distance to a simple polygon (even-odd inside test)."""
    pts = np.asarray(points, dtype=np.float64)

    def f(x, y):
        d = np.full(x.shape, np.inf)
        inside = np.zeros(x.shape, dtype=bool)
        n = len(pts)
        for i in range(n):
            ax, ay = pts[i]
            bx, by = pts[(i + 1) % n]
            ex, ey = bx - ax, by - ay
            wx, wy = x - ax, y - ay
            ll = ex * ex + ey * ey
            h = np.clip((wx * ex + wy * ey) / ll, 0.0, 1.0) if ll > 0 else 0.0
            d = np.minimum(d, np.hypot(wx - ex * h, wy - ey * h))
            crosses = (ay > y) != (by > y)
            with np.errstate(divide="ignore", invalid="ignore"):
                xint = ax + (y - ay) * ex / np.where(ey == 0, 1e-12, ey)
            inside ^= crosses & (x < xint)
        return np.where(inside, -d, d)

    return f


def sdf_intersect(*fs: SDF) -> SDF:
    return lambda x, y: np.maximum.reduce([f(x, y) for f in fs])


def sdf_union(*fs: SDF) -> SDF:
    return lambda x, y: np.minimum.reduce([f(x, y) for f in fs])


def sdf_subtract(base: SDF, cut: SDF) -> SDF:
    return lambda x, y: np.maximum(base(x, y), -cut(x, y))


# ---------------------------------------------------------------------------
# Raster canvas
# ---------------------------------------------------------------------------

class Canvas:
    """Premultiplied float RGBA canvas over a rectangle of "world" units.

    Every sample evaluates exact SDFs with a one-pixel analytic edge ramp,
    on a supersampled grid that is box-filtered on export. That gives clean
    edges at 48 px as well as 512 px.
    """

    def __init__(self, width_px: int, height_px: int, world_x0: float, world_y0: float,
                 world_w: float, world_h: float, supersample: int = 3):
        self.w, self.h, self.ss = width_px, height_px, supersample
        sw, sh = width_px * supersample, height_px * supersample
        self.unit_per_sample = world_w / sw
        xs = world_x0 + (np.arange(sw) + 0.5) * (world_w / sw)
        ys = world_y0 + (np.arange(sh) + 0.5) * (world_h / sh)
        self.x, self.y = np.meshgrid(xs, ys)
        self.rgba = np.zeros((sh, sw, 4), dtype=np.float32)

    def coverage(self, sdf: SDF) -> np.ndarray:
        d = sdf(self.x, self.y) / self.unit_per_sample
        return np.clip(0.5 - d, 0.0, 1.0).astype(np.float32)

    def paint(self, cov: np.ndarray, color) -> None:
        """Source-over a colour (RGBA tuple, or (H, W, 4) straight array) through coverage."""
        if isinstance(color, tuple):
            col = np.array(color, dtype=np.float32).reshape(1, 1, 4)
        else:
            col = color
        a = col[..., 3] * cov
        src = np.empty_like(self.rgba)
        src[..., :3] = col[..., :3] * a[..., None]
        src[..., 3] = a
        self.rgba = src + self.rgba * (1.0 - a[..., None])

    def fill(self, sdf: SDF, color) -> None:
        self.paint(self.coverage(sdf), color)

    def fill_all(self, color) -> None:
        self.paint(np.ones(self.x.shape, dtype=np.float32), color)

    def clip_alpha(self, sdf: SDF) -> None:
        """Multiply everything by a mask (used for launcher-shape previews)."""
        self.rgba *= self.coverage(sdf)[..., None]

    def radial(self, cx: float, cy: float, radius: float, stops) -> np.ndarray:
        t = np.hypot(self.x - cx, self.y - cy) / radius
        return lerp_stops(stops, t)

    def linear(self, x0: float, y0: float, x1: float, y1: float, stops) -> np.ndarray:
        dx, dy = x1 - x0, y1 - y0
        t = ((self.x - x0) * dx + (self.y - y0) * dy) / (dx * dx + dy * dy)
        return lerp_stops(stops, t)

    def sweep(self, cx: float, cy: float, stops) -> np.ndarray:
        t = np.mod(np.arctan2(self.y - cy, self.x - cx), 2 * math.pi) / (2 * math.pi)
        return lerp_stops(stops, t)

    def to_array(self) -> np.ndarray:
        """Box-filter down to pixels; returns straight-alpha uint8 RGBA."""
        ss = self.ss
        small = self.rgba.reshape(self.h, ss, self.w, ss, 4).mean(axis=(1, 3))
        a = small[..., 3:4]
        rgb = np.where(a > 1e-6, small[..., :3] / np.maximum(a, 1e-6), 0.0)
        out = np.concatenate([rgb, a], axis=-1)
        return np.clip(np.round(out * 255.0), 0, 255).astype(np.uint8)


# ---------------------------------------------------------------------------
# The mark
# ---------------------------------------------------------------------------

ARC_START_DEG = 150.0     # lower-left
ARC_SWEEP_DEG = 240.0     # bold 240-degree gauge, gap at the bottom


@dataclass(frozen=True)
class GaugeMark:
    """Geometry of the speedometer mark in a 108-unit adaptive-icon viewport."""

    cx: float = 54.0
    cy: float = 60.0              # pivot sits low so the arc + ball read as centred
    r: float = 24.5               # arc centre-line radius
    stroke: float = 9.0           # arc thickness
    tick_count: int = 9           # ticks every 30 degrees
    tick_len: float = 2.6
    tick_width: float = 1.5
    tick_gap: float = 2.0         # between the arc's inner edge and the ticks
    needle_p: float = 0.70        # needle position along the arc (0..1)
    needle_base_r: float = 2.6    # half-width of the needle where it leaves the ball
    needle_tip_r: float = 0.75
    needle_tip_gap: float = 1.0   # between needle tip and the arc's inner edge
    ball_r: float = 6.1
    ball_gap: float = 1.4         # clear ring between the ball and the needle
    seam_width: float = 1.25

    # -- derived ----------------------------------------------------------
    def point_at(self, deg: float, radius: float) -> tuple[float, float]:
        a = math.radians(deg)
        return (self.cx + radius * math.cos(a), self.cy + radius * math.sin(a))

    @property
    def needle_deg(self) -> float:
        return ARC_START_DEG + self.needle_p * ARC_SWEEP_DEG

    @property
    def needle_tip(self) -> tuple[float, float]:
        length = self.r - self.stroke / 2 - self.needle_tip_gap - self.needle_tip_r
        return self.point_at(self.needle_deg, length)

    @property
    def needle_clip_r(self) -> float:
        return self.ball_r + self.ball_gap

    def ticks(self) -> list[tuple[tuple[float, float], tuple[float, float]]]:
        outer = self.r - self.stroke / 2 - self.tick_gap - self.tick_width / 2
        inner = outer - self.tick_len
        out = []
        for i in range(self.tick_count):
            deg = ARC_START_DEG + ARC_SWEEP_DEG * i / (self.tick_count - 1)
            out.append((self.point_at(deg, inner), self.point_at(deg, outer)))
        return out

    # Seam: a band on a large circle that crosses the ball diagonally.
    @property
    def seam_circle(self) -> tuple[float, float, float]:
        rs = self.ball_r * 1.9
        # Centre below-left of the ball so the seam bows towards the upper-right.
        d = rs - self.ball_r * 0.22
        ang = math.radians(135.0)
        return (self.cx + d * math.cos(ang), self.cy + d * math.sin(ang), rs)

    def sweep_stops(self) -> list[tuple[float, RGBA]]:
        """Sweep-gradient stops that paint the gauge colours along the arc.

        The sweep starts at 3 o'clock, inside the arc (the arc runs from 150
        to 390 degrees), so the colour at 0 degrees is the one 210/240 of the
        way along the gauge. The stops in the bottom gap hold the end colours
        out past the round caps, so the caps do not pick up a blend.
        """
        def at_deg(deg: float) -> RGBA:
            p = ((deg - ARC_START_DEG) % 360.0) / ARC_SWEEP_DEG
            return gauge_color(min(p, 1.0))

        cap_deg = math.degrees(math.asin((self.stroke / 2) / self.r)) + 2.0
        end_deg = (ARC_START_DEG + ARC_SWEEP_DEG) % 360.0           # 30
        stops = [(0.0, at_deg(0.0)), (end_deg / 360.0, gauge_color(1.0)),
                 ((end_deg + cap_deg) / 360.0, gauge_color(1.0)),
                 ((ARC_START_DEG - cap_deg) / 360.0, gauge_color(0.0)),
                 (ARC_START_DEG / 360.0, gauge_color(0.0))]
        for o, _ in GAUGE_STOPS[1:-1]:
            deg = ARC_START_DEG + o * ARC_SWEEP_DEG
            stops.append((deg / 360.0, gauge_color(o)))
        stops.append((1.0, at_deg(360.0)))
        return sorted(stops, key=lambda s: s[0])

    def ball_stops(self) -> list[tuple[float, RGBA]]:
        return [(0.0, hex_to_rgba(BALL_HIGHLIGHT)), (0.45, hex_to_rgba(CRICKET)),
                (1.0, hex_to_rgba(BALL_SHADOW))]

    @property
    def ball_light(self) -> tuple[float, float, float]:
        """Radial-gradient centre and radius for the ball's shading."""
        return (self.cx - self.ball_r * 0.38, self.cy - self.ball_r * 0.42, self.ball_r * 1.55)

    def scaled(self, factor: float, about: tuple[float, float] = (54.0, 54.0)) -> "GaugeMark":
        ox, oy = about
        return GaugeMark(
            cx=ox + (self.cx - ox) * factor, cy=oy + (self.cy - oy) * factor,
            r=self.r * factor, stroke=self.stroke * factor, tick_count=self.tick_count,
            tick_len=self.tick_len * factor, tick_width=self.tick_width * factor,
            tick_gap=self.tick_gap * factor, needle_p=self.needle_p,
            needle_base_r=self.needle_base_r * factor, needle_tip_r=self.needle_tip_r * factor,
            needle_tip_gap=self.needle_tip_gap * factor, ball_r=self.ball_r * factor,
            ball_gap=self.ball_gap * factor, seam_width=self.seam_width * factor)

    # -- extents (safe-zone check) ---------------------------------------
    def max_extent_from(self, ox: float = 54.0, oy: float = 54.0) -> float:
        """Farthest painted point from (ox, oy), in viewport units."""
        best = 0.0
        for i in range(721):
            deg = ARC_START_DEG + ARC_SWEEP_DEG * i / 720
            px, py = self.point_at(deg, self.r)
            best = max(best, math.hypot(px - ox, py - oy) + self.stroke / 2)
        return best

    # -- SDFs ------------------------------------------------------------
    def sdf_arc(self) -> SDF:
        return sdf_arc(self.cx, self.cy, self.r, ARC_START_DEG, ARC_SWEEP_DEG, self.stroke / 2)

    def sdf_ticks(self) -> SDF:
        segs = [sdf_segment(a[0], a[1], b[0], b[1], self.tick_width / 2) for a, b in self.ticks()]
        return sdf_union(*segs)

    def sdf_needle(self) -> SDF:
        tx, ty = self.needle_tip
        cap = sdf_uneven_capsule(self.cx, self.cy, self.needle_base_r, tx, ty, self.needle_tip_r)
        return sdf_subtract(cap, sdf_circle(self.cx, self.cy, self.needle_clip_r))

    def sdf_ball(self) -> SDF:
        return sdf_circle(self.cx, self.cy, self.ball_r)

    def sdf_seam(self) -> SDF:
        sx, sy, rs = self.seam_circle
        band = lambda x, y: np.abs(np.hypot(x - sx, y - sy) - rs) - self.seam_width / 2  # noqa: E731
        return sdf_intersect(band, self.sdf_ball())

    # -- vector outlines (same shapes, as polylines) ----------------------
    def needle_outline(self, steps: int = 12) -> list[tuple[float, float]]:
        """Tapered-capsule outline outside the clip circle, as a closed polyline."""
        tx, ty = self.needle_tip
        ax, ay, ra, rb = self.cx, self.cy, self.needle_base_r, self.needle_tip_r
        h = math.hypot(tx - ax, ty - ay)
        u = ((tx - ax) / h, (ty - ay) / h)
        n = (-u[1], u[0])
        s = (ra - rb) / h
        c = math.sqrt(1.0 - s * s)
        m_plus = (s * u[0] + c * n[0], s * u[1] + c * n[1])
        m_minus = (s * u[0] - c * n[0], s * u[1] - c * n[1])
        clip = self.needle_clip_r

        def side_point_at_clip(m):
            # Point on the tangent line (A + ra m) + t (B - A) at distance `clip` from A.
            p0 = (ax + ra * m[0], ay + ra * m[1])
            dvec = (tx + rb * m[0] - p0[0], ty + rb * m[1] - p0[1])
            fx, fy = p0[0] - ax, p0[1] - ay
            qa = dvec[0] ** 2 + dvec[1] ** 2
            qb = 2 * (fx * dvec[0] + fy * dvec[1])
            qc = fx * fx + fy * fy - clip * clip
            t = (-qb + math.sqrt(qb * qb - 4 * qa * qc)) / (2 * qa)
            return (p0[0] + t * dvec[0], p0[1] + t * dvec[1])

        left = side_point_at_clip(m_plus)
        right = side_point_at_clip(m_minus)
        pts = [left, (tx + rb * m_plus[0], ty + rb * m_plus[1])]
        a_plus = math.atan2(m_plus[1], m_plus[0])
        a_minus = math.atan2(m_minus[1], m_minus[0])
        # Tip arc from m+ to m- through +u (the short way, since ra > rb).
        span = (a_minus - a_plus) % (2 * math.pi)
        if span > math.pi:
            span -= 2 * math.pi
        for i in range(1, steps):
            a = a_plus + span * i / steps
            pts.append((tx + rb * math.cos(a), ty + rb * math.sin(a)))
        pts.append((tx + rb * m_minus[0], ty + rb * m_minus[1]))
        pts.append(right)
        # Back along the clip circle (concave edge facing the ball).
        b_r = math.atan2(right[1] - ay, right[0] - ax)
        b_l = math.atan2(left[1] - ay, left[0] - ax)
        span2 = (b_l - b_r) % (2 * math.pi)
        if span2 > math.pi:
            span2 -= 2 * math.pi
        for i in range(1, 16):
            a = b_r + span2 * i / 16
            pts.append((ax + clip * math.cos(a), ay + clip * math.sin(a)))
        return pts

    def seam_outline(self, steps: int = 28) -> list[tuple[float, float]]:
        """Band-inside-ball outline as a closed polyline."""
        sx, sy, rs = self.seam_circle
        bx, by, br = self.cx, self.cy, self.ball_r

        def crossings(radius: float) -> tuple[float, float]:
            # Angles (around the seam centre) where the seam circle meets the ball edge.
            d = math.hypot(bx - sx, by - sy)
            base = math.atan2(by - sy, bx - sx)
            cos_a = (d * d + radius * radius - br * br) / (2 * d * radius)
            half = math.acos(max(-1.0, min(1.0, cos_a)))
            return (base - half, base + half)

        outer = rs + self.seam_width / 2
        inner = rs - self.seam_width / 2
        o0, o1 = crossings(outer)
        i0, i1 = crossings(inner)
        pts = []
        for i in range(steps + 1):
            a = o0 + (o1 - o0) * i / steps
            pts.append((sx + outer * math.cos(a), sy + outer * math.sin(a)))
        # Along the ball edge from the outer crossing to the inner crossing.
        pe = pts[-1]
        qe = (sx + inner * math.cos(i1), sy + inner * math.sin(i1))
        pts.extend(_ball_edge(bx, by, br, pe, qe, 6))      # ends exactly on the inner circle
        for i in range(1, steps + 1):
            a = i1 + (i0 - i1) * i / steps
            pts.append((sx + inner * math.cos(a), sy + inner * math.sin(a)))
        ps = pts[-1]
        qs = pts[0]
        pts.extend(_ball_edge(bx, by, br, ps, qs, 6)[:-1])
        return pts


def _ball_edge(cx, cy, r, p, q, steps):
    a0 = math.atan2(p[1] - cy, p[0] - cx)
    a1 = math.atan2(q[1] - cy, q[0] - cx)
    span = (a1 - a0) % (2 * math.pi)
    if span > math.pi:
        span -= 2 * math.pi
    return [(cx + r * math.cos(a0 + span * i / steps), cy + r * math.sin(a0 + span * i / steps))
            for i in range(1, steps + 1)]


MARK = GaugeMark()

# Background layer of the adaptive icon: a soft "floodlit" radial glow.
BG_CENTER = (54.0, 50.0)
BG_RADIUS = 62.0
BG_STOPS: tuple[tuple[float, str], ...] = ((0.0, SURFACE), (1.0, BG))

# Themed (monochrome) icons sit on a tinted disc and read better with more
# air, so the glyph is drawn at 82 % of the full-colour mark. With one colour
# the ball and needle only separate through the gap between them, so the gap is
# not scaled down (it is 10 % wider than in colour), and the needle is bolder
# than a plain scale-down (a thinner single-colour needle breaks up at 48 dp).
MONO_SCALE = 0.82
MONO_MARK = replace(MARK.scaled(MONO_SCALE), needle_base_r=2.3, needle_tip_r=MARK.needle_tip_r,
                    ball_gap=MARK.ball_gap * 1.1)


# ---------------------------------------------------------------------------
# Painting the mark onto a canvas
# ---------------------------------------------------------------------------

def paint_background(cv: Canvas) -> None:
    stops = [(o, hex_to_rgba(c)) for o, c in BG_STOPS]
    cv.fill_all(cv.radial(BG_CENTER[0], BG_CENTER[1], BG_RADIUS, stops))


def paint_foreground(cv: Canvas, m: GaugeMark = MARK) -> None:
    cv.paint(cv.coverage(m.sdf_ticks()), hex_to_rgba(TEXT_MUTED, 0.55))
    cv.paint(cv.coverage(m.sdf_arc()), cv.sweep(m.cx, m.cy, m.sweep_stops()))
    cv.paint(cv.coverage(m.sdf_needle()), hex_to_rgba(TEXT))
    lx, ly, lr = m.ball_light
    cv.paint(cv.coverage(m.sdf_ball()), cv.radial(lx, ly, lr, m.ball_stops()))
    cv.paint(cv.coverage(m.sdf_seam()), hex_to_rgba(SEAM, 0.92))


def paint_monochrome(cv: Canvas, color: RGBA, m: GaugeMark = MONO_MARK) -> None:
    cv.paint(cv.coverage(m.sdf_arc()), color)
    cv.paint(cv.coverage(m.sdf_needle()), color)
    cv.paint(cv.coverage(sdf_subtract(m.sdf_ball(), m.sdf_seam())), color)


# ---------------------------------------------------------------------------
# VectorDrawable XML
# ---------------------------------------------------------------------------

def _f(v: float) -> str:
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def _poly_path(pts: Sequence[tuple[float, float]]) -> str:
    head = f"M{_f(pts[0][0])},{_f(pts[0][1])}"
    body = "".join(f"L{_f(x)},{_f(y)}" for x, y in pts[1:])
    return head + body + "Z"


def _circle_path(cx: float, cy: float, r: float) -> str:
    return (f"M{_f(cx - r)},{_f(cy)}A{_f(r)},{_f(r)} 0 1,1 {_f(cx + r)},{_f(cy)}"
            f"A{_f(r)},{_f(r)} 0 1,1 {_f(cx - r)},{_f(cy)}Z")


def _arc_path(m: GaugeMark) -> str:
    sx, sy = m.point_at(ARC_START_DEG, m.r)
    ex, ey = m.point_at(ARC_START_DEG + ARC_SWEEP_DEG, m.r)
    large = 1 if ARC_SWEEP_DEG > 180 else 0
    return f"M{_f(sx)},{_f(sy)}A{_f(m.r)},{_f(m.r)} 0 {large},1 {_f(ex)},{_f(ey)}"


def _gradient_items(stops: Sequence[tuple[float, RGBA]], indent: str) -> str:
    return "\n".join(f'{indent}<item android:offset="{_f(o)}" android:color="{rgba_to_android(c)}" />'
                     for o, c in stops)


_VECTOR_HEAD = """<?xml version="1.0" encoding="utf-8"?>
<!-- GENERATED by tools/icons/generate_assets.py from tools/icons/brand_art.py. Do not edit by hand. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"{extra_ns}
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
"""

_AAPT_NS = '\n    xmlns:aapt="http://schemas.android.com/aapt"'


def vector_background() -> str:
    stops = [(o, hex_to_rgba(c)) for o, c in BG_STOPS]
    return _VECTOR_HEAD.format(extra_ns=_AAPT_NS) + f"""    <path android:pathData="M0,0h108v108h-108z">
        <aapt:attr name="android:fillColor">
            <gradient
                android:type="radial"
                android:centerX="{_f(BG_CENTER[0])}"
                android:centerY="{_f(BG_CENTER[1])}"
                android:gradientRadius="{_f(BG_RADIUS)}">
{_gradient_items(stops, " " * 16)}
            </gradient>
        </aapt:attr>
    </path>
</vector>
"""


def vector_foreground(m: GaugeMark = MARK) -> str:
    tick_path = "".join(f"M{_f(a[0])},{_f(a[1])}L{_f(b[0])},{_f(b[1])}" for a, b in m.ticks())
    lx, ly, lr = m.ball_light
    seam = hex_to_rgba(SEAM, 0.92)
    muted = hex_to_rgba(TEXT_MUTED, 0.55)
    return _VECTOR_HEAD.format(extra_ns=_AAPT_NS) + f"""    <!-- Scale ticks -->
    <path
        android:pathData="{tick_path}"
        android:strokeWidth="{_f(m.tick_width)}"
        android:strokeLineCap="round"
        android:strokeColor="{rgba_to_android(muted)}" />
    <!-- 240-degree gauge arc in the gauge gradient -->
    <path
        android:pathData="{_arc_path(m)}"
        android:strokeWidth="{_f(m.stroke)}"
        android:strokeLineCap="round">
        <aapt:attr name="android:strokeColor">
            <gradient
                android:type="sweep"
                android:centerX="{_f(m.cx)}"
                android:centerY="{_f(m.cy)}">
{_gradient_items(m.sweep_stops(), " " * 16)}
            </gradient>
        </aapt:attr>
    </path>
    <!-- Needle -->
    <path
        android:pathData="{_poly_path(m.needle_outline())}"
        android:fillColor="{rgba_to_android(hex_to_rgba(TEXT))}" />
    <!-- Ball at the pivot -->
    <path android:pathData="{_circle_path(m.cx, m.cy, m.ball_r)}">
        <aapt:attr name="android:fillColor">
            <gradient
                android:type="radial"
                android:centerX="{_f(lx)}"
                android:centerY="{_f(ly)}"
                android:gradientRadius="{_f(lr)}">
{_gradient_items(m.ball_stops(), " " * 16)}
            </gradient>
        </aapt:attr>
    </path>
    <path
        android:pathData="{_poly_path(m.seam_outline())}"
        android:fillColor="{rgba_to_android(seam)}" />
</vector>
"""


def vector_monochrome(m: GaugeMark = MONO_MARK) -> str:
    ball_with_seam_cut = _circle_path(m.cx, m.cy, m.ball_r) + _poly_path(m.seam_outline())
    return _VECTOR_HEAD.format(extra_ns="") + f"""    <!-- Android 13+ themed icon: only the alpha channel is used; the system tints it. -->
    <path
        android:pathData="{_arc_path(m)}"
        android:strokeWidth="{_f(m.stroke)}"
        android:strokeLineCap="round"
        android:strokeColor="#FFFFFFFF" />
    <path
        android:pathData="{_poly_path(m.needle_outline())}"
        android:fillColor="#FFFFFFFF" />
    <path
        android:pathData="{ball_with_seam_cut}"
        android:fillType="evenOdd"
        android:fillColor="#FFFFFFFF" />
</vector>
"""
