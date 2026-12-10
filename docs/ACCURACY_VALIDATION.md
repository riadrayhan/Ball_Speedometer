# Ball Speedometer — Field accuracy validation protocol

This protocol decides whether the app may state accuracy numbers anywhere: in the store
listing, the in-app copy, or marketing. Until a validation round has **passed** for the engine
version being shipped, the listing uses the "pre-validation" wording (`playconsole file/PLAY_CONSOLE_LISTING.md` §9).
That wording gives no numbers.

Claims under test (docs/ARCHITECTURE.md §1):

| Mode | Claim to be published | Condition |
|---|---|---|
| Live, 60 fps or more | "typically within about ±2–4 %" | correct side-on tripod setup |
| Slow-motion video analysis | "typically within about ±1–2 %" | 240 fps clip, known distance |

---

## 1. What is compared, and why radar is not ground truth

- **App value:** the headline `speedKmh`, which is the **release speed**: the speed at the first
  tracked point, from the drag-model fit. Do **not** compare `averageSpeedKmh` with a radar. In a
  cricket delivery, the average speed to the bounce is about 4–6 % below release speed, so the
  comparison would be meaningless.
- **Reference:** a sports radar gun in peak (release-speed) mode. A radar is the field standard,
  but it is **not the truth**:
  - In cricket, a radar placed in line behind the stumps overestimated peak ball speed by
    1.7 ± 0.8 m/s against 3-D motion capture (Smith & Burke, *Sports Biomechanics*, 2021).
  - Radar readings should be quoted as ±1 mph (≈ ±1.6 km/h), and they lose accuracy off-axis
    (cosine effect: 5° off-line reads about 0.4 % low).
  - Every agreement statistic below therefore contains the radar's own error. The live claim is
    judged against radar. The **slow-motion claim** (±1–2 %) is tighter than a radar can
    confirm at club speeds, so it needs a higher-grade reference (§2).
- **Published context:** the leading automatic phone app (Fulltrack AI) was validated on 1,081
  deliveries against a Stalker Pro IIs. It over-read by +0.74 ± 1.25 m/s for pace, with limits of
  agreement wider than ±3 % (Shorter et al., *IJSSC*, 2025). Expect real-world spread to be
  larger than the synthetic engine tests suggest. That is why this protocol exists.

## 2. Equipment

| Item | Requirement |
|---|---|
| Reference radar | Professional sports radar (Stalker Pro IIs / ATS II class) with a stated accuracy of ±1 mph or better, a peak-speed mode and km/h display. Check it with its tuning fork or the manufacturer's procedure at the start of every session, and record the result. |
| Higher-grade reference (slow-motion claim) | One of these: **(a)** a high-speed camera at 1,000 fps or more, side-on, with a measured scale at ball height near release; **(b)** a pair of light/timing gates 1.0–2.0 m apart, starting within 1 m of release, corrected to release speed with the ball's drag constant. Validate the reference itself against a known speed (for example a calibrated bowling machine) before use. |
| Phones under test | At least **3 models from 3 OEMs**, covering low, mid and high end (from the RELEASE.md §9 matrix). At least one must offer 120 fps live, and at least one only 30/60 fps. Production build from the internal track, same version on all phones. |
| Slow-motion phone | At least one phone that records 240 fps slow motion (real, not interpolated), on its own tripod. |
| Setup gear | Tripods, a 30 m tape, ground markers, a spirit level (or the app's roll/pitch read-out), a laser distance meter (optional). |
| Logging | A tablet or paper sheet with the CSV columns in §4.4, and a session camera filming the delivery area and the radar display for audit. |

## 3. Sample design

At least **300 valid pairs** for the live claim. A pair is one delivery with both a radar reading
and an app result. Every attempt is logged, including no-reads (§4.3).

| Stratum | Minimum valid pairs |
|---|---|
| Cricket pace, radar ≥ 100 km/h | 100 (of which ≥ 30 above 120 km/h) |
| Cricket medium/spin, radar < 100 km/h | 60 |
| Cricket throws (fielding throw along the calibrated line) | 40 |
| Football kicks / shots | 60 |
| Indoor (nets, artificial light; app "indoor" mode) | 40, overlapping with the rows above |
| Outdoor low light / floodlit | 30 (only if the listing will claim it) |
| **Slow-motion subset** vs the higher-grade reference | **100** (240 fps, analysed in the app) |

Balance rules:
- Each phone model contributes at least 60 pairs, and no phone more than 40 % of the total.
- At least 8 bowlers (pace and spin, right- and left-arm) and 4 kickers. No single participant
  contributes more than 15 % of the pairs.
- At least two camera distances per phone within the recommended range. Record the
  perpendicular camera-to-path distance, for example 15 m and 25 m.
- Cover at least two sites or days with different light.

**Stress subset** (at least 60 attempts, analysed separately and *not* part of the claim). It
shows how bad readings get when users set up wrongly, and whether the app's warnings fire:
- camera about 15° off perpendicular;
- ball line 0.5 m off the calibrated line;
- phone not level (roll 5°);
- 30 fps.

Why 300: with a spread of about 1.5 %, the 95 % confidence interval of each limit of agreement
is about ±0.3 % at n = 300 (half-width ≈ t·s·√(3/n)). That is precise enough to tell a ±4 % LoA
from a ±5 % one.

## 4. Field procedure

### 4.1 Setup, per phone, per session

1. Mount the phone on a tripod side-on to the ball's path, square to it, at about 1.0–1.5 m
   height. Level it: the app's roll read-out within ±2°.
2. Calibrate as a user would:
   - cricket: the base of both sets of stumps at 0 m and 20.12 m;
   - football: two taped marks at a measured distance along the kick line, at least 10 m apart
     where possible.
3. Note the app version, phone, reported fps, resolution, motion-freeze on/off, exposure and ISO
   from the stats read-out, lighting (and lux if available), wind, and camera distance.
4. Do not re-calibrate mid-session unless the phone was moved. If it was, start a new session ID.

### 4.2 Reference placement

- **Cricket:** radar directly behind the bowler's stumps, on the line of the delivery, at
  roughly release height, aimed down the pitch. Keep the angle to the ball's path under 5°.
  Record the peak reading.
- **Football:** radar behind the kicker, on the line of the shot, aimed at the target. Low-cost
  radars placed in front of the kicker have shown very large errors.
- **Higher-grade reference:** set up per §2, at the release end, independent of the phones.

### 4.3 Running deliveries

- **Blinding:**
  - The radar operator cannot see the phones.
  - The phone operators cannot see the radar.
  - A third person (the logger) calls the delivery ID before each ball and writes both values,
    or each operator logs independently and the logs are merged by delivery ID and time.
- Log **every** attempt, with an app status:
  - `ok` (reading);
  - `rejected:<reason>` (the app's rejection reason);
  - `no_reading`.
- A radar miss is logged as `radar_missing`.
- **Exclusions** are allowed only for these reasons, written down *before* anyone looks at the
  difference:
  1. no radar reading;
  2. the delivery was invalid for both systems, for example the ball hit the batter or a net
     within 2 m of release;
  3. a documented equipment fault, for example the tripod was knocked or the phone overheated
     and stopped.
- Never exclude a pair because its difference is large.
- Slow-motion subset: the slow-motion phone records each delivery. Analyse clips afterwards in
  the app's video analysis, blind to the reference values, using the same calibration marks.

### 4.4 Data sheet (CSV columns)

```text
session_id, delivery_id, timestamp, site, phone_model, android_version, app_version, mode (live|slowmo),
sport (cricket_bowling|cricket_throw|football_kick), participant_id, pace_class (pace|spin|throw|kick),
camera_distance_m, camera_height_m, lighting (outdoor_day|outdoor_low|indoor), fps_reported, motion_freeze,
ref_type (radar|highspeed|gates), ref_kmh, app_kmh, app_avg_kmh, app_margin_kmh, app_confidence, app_warnings,
app_status (ok|no_reading|rejected:<reason>), excluded (true|false), exclusion_reason, notes
```

## 5. Analysis

For each valid pair *i* with app value *aᵢ* and reference *rᵢ* (km/h):

- difference: dᵢ = aᵢ − rᵢ (km/h)
- percent difference: pᵢ = 100 · (aᵢ − rᵢ) / rᵢ (%)
- mean: mᵢ = (aᵢ + rᵢ) / 2, the x-axis of the Bland–Altman plot

Steps:
1. **Plot first.** Draw the Bland–Altman plot of pᵢ against mᵢ, and dᵢ against mᵢ, per mode.
   Error usually grows with speed. Our claims are relative, so use **pᵢ** for the statistics.
   Check by regressing |dᵢ| on mᵢ.
2. **Bias:** b = mean(pᵢ). **Spread:** s = SD(pᵢ).
3. **95 % limits of agreement:** LoA = b ± 1.96 · s.
4. **Confidence intervals.** Pairs are clustered by participant, phone and session, so the
   simple formulas are optimistic. Use the simple ones as a check:
   - CI(b) = b ± t₀.₉₇₅,ₙ₋₁ · s/√n
   - CI(LoA) ≈ LoA ± t₀.₉₇₅,ₙ₋₁ · s · √(3/n)

   The primary method is a **cluster bootstrap**: resample participants with replacement, keep
   all their pairs, recompute b and both LoA, 2,000 replicates, and take the 2.5–97.5 percentiles.
   Alternatively, use Bland–Altman for repeated measures, with a variance-components model (bowler
   and phone as random effects) and s² = s²between + s²within.
5. **Also report:**
   - MAE (km/h) and median |pᵢ|;
   - the share of pairs within ±2 %, ±3 %, ±4 % and ±5 %;
   - **detection rate** = valid app readings / deliveries with a reference reading;
   - **gross-error rate** = readings with |pᵢ| > 10 %;
   - **margin coverage** = share of pairs with |dᵢ| ≤ √(marginᵢ² + u_ref²), where u_ref is the
     reference's 95 % uncertainty (1.6 km/h for a ±1 mph radar). The app's `errorMarginKmh` is
     meant to be a 95 % half-width, so this should be near 95 %.
6. **Stratify:** report all of the above per mode, sport and pace class, phone model, fps,
   lighting, and camera distance.

Analysis script (Python 3 with pandas and numpy). Run it on the merged CSV:

```python
import numpy as np, pandas as pd

df = pd.read_csv("validation.csv")
ok = df[(df.app_status == "ok") & (~df.excluded) & df.ref_kmh.notna()].copy()
ok["p"] = 100 * (ok.app_kmh - ok.ref_kmh) / ok.ref_kmh
ok["d"] = ok.app_kmh - ok.ref_kmh

def stats(g):
    b, s = g.p.mean(), g.p.std(ddof=1)
    return pd.Series({"n": len(g), "bias_%": b, "sd_%": s, "loa_lo_%": b - 1.96 * s, "loa_hi_%": b + 1.96 * s,
                      "mae_kmh": g.d.abs().mean(), "within2_%": 100 * (g.p.abs() <= 2).mean(),
                      "within4_%": 100 * (g.p.abs() <= 4).mean(), "gross_%": 100 * (g.p.abs() > 10).mean()})

def cluster_bootstrap(g, reps=2000, seed=1):
    rng = np.random.default_rng(seed)
    groups = [x.p.to_numpy() for _, x in g.groupby("participant_id")]
    out = []
    for _ in range(reps):
        p = np.concatenate([groups[i] for i in rng.integers(0, len(groups), len(groups))])
        b, s = p.mean(), p.std(ddof=1)
        out.append((b, b - 1.96 * s, b + 1.96 * s))
    lo, hi = np.percentile(np.array(out), [2.5, 97.5], axis=0)
    ci = lambda k: (round(float(lo[k]), 2), round(float(hi[k]), 2))  # noqa: E731
    return {"bias_ci_%": ci(0), "loa_lo_ci_%": ci(1), "loa_hi_ci_%": ci(2)}

pd.set_option("display.width", 200)
pd.set_option("display.max_columns", 20)
for mode, g in ok.groupby("mode"):
    print(mode, stats(g).round(2).to_dict(), cluster_bootstrap(g))
print(ok.groupby(["mode", "pace_class"])[["p", "d"]].apply(stats).round(2))
print(ok.groupby(["mode", "phone_model"])[["p", "d"]].apply(stats).round(2))
attempts = df[(~df.excluded) & df.ref_kmh.notna()]
print("detection rate %:", (100 * attempts.groupby(["mode", "pace_class"]).app_status
                            .apply(lambda s: (s == "ok").mean())).round(1))
u_ref = 1.6  # km/h, 95 % uncertainty of a ±1 mph radar
ok["covered"] = ok.d.abs() <= np.sqrt(ok.app_margin_kmh ** 2 + u_ref ** 2)
print("margin coverage %:", (100 * ok.groupby("mode").covered.mean()).round(1))
```

## 6. Acceptance thresholds

All criteria are computed on the valid pairs from correct setups. The stress subset is excluded.

### Live claim: "typically within about ±2–4 % with a correct side-on tripod setup"

| # | Criterion | Threshold |
|---|---|---|
| L1 | Pooled bias | \|b\| ≤ 1.5 %, and its 95 % CI inside ±2 % |
| L2 | Pooled 95 % limits of agreement | inside [−4 %, +4 %], and the outer CI bound of each limit inside ±5 % |
| L3 | Share of pairs within tolerance | ≥ 90 % within ±4 %, and ≥ 60 % within ±2 % |
| L4 | Every phone model | \|b\| ≤ 2 % and LoA inside ±5 % |
| L5 | Every stratum named in the listing (pace, spin, throws, football, indoor, low light) | LoA inside ±5 %, otherwise drop that stratum from the claim (see below) |
| L6 | Detection rate in correct setups | ≥ 85 % for pace and football, ≥ 70 % for spin and throws |
| L7 | False readings | **zero** readings in a ≥ 30-minute session with no deliveries: run-ups, fielders walking, the ball rolled slowly back to the bowler, changing light |
| L8 | Error-margin honesty | margin coverage between 85 % and 99 % |

### Slow-motion claim: "typically within about ±1–2 % at 240 fps"

| # | Criterion | Threshold |
|---|---|---|
| S1 | Against the higher-grade reference (§2), n ≥ 100 | \|b\| ≤ 0.75 %, LoA inside ±2 %, ≥ 95 % of pairs within ±2 % |
| S2 | Capture-rate handling | the analysed fps equals the clip's true capture rate on every test phone, whether read from metadata or entered by the user when the app asked |
| S3 | Error-margin honesty | margin coverage between 85 % and 99 % |

### What to publish for each outcome

| Outcome | Listing and in-app wording |
|---|---|
| L1–L8 pass and S1–S3 pass | Validated paragraph as written (±2–4 % live, ±1–2 % slow-motion) |
| Live passes, slow-motion not tested against a higher-grade reference | Keep the live sentence. For slow-motion, use at most the **measured** LoA against radar, rounded outward (for example "within about ±3 %"), or say nothing numeric |
| Live LoA between ±4 % and ±6 % | State the measured range, rounded outward ("typically within about ±5 %"), never ±2–4 % |
| A stratum fails L5 | Name the limitation, for example "football speeds are less precise than cricket", or restrict the claim ("for cricket bowling") |
| L6 or L7 fails | No accuracy numbers. Fix detection first, then re-run the protocol |
| Anything else fails | Pre-validation wording (`playconsole file/PLAY_CONSOLE_LISTING.md` §9) |

## 7. Report, archive and re-validation

- **Validation report** (kept with the release ticket), containing:
  - app version and engine commit;
  - dates, sites, weather and light;
  - devices (model, Android version, camera hardware level, fps, exposure);
  - the reference instruments and their checks;
  - attempts and valid pairs per stratum;
  - the full exclusion log;
  - all tables from §5, the Bland–Altman plots, and the pass/fail verdict per criterion.
- **Archive** the raw CSV, the session videos (subject to consent, §8) and the analysis script
  output in the team drive, under the app version.
- **Re-validate** in any of these cases:
  - a change to detection, tracking, trajectory fitting, timestamps or calibration;
  - support for a new minimum fps;
  - a new claimed sport or stratum;
  - a claim tighter than the current report supports;
  - otherwise, once a year.

  Changes outside measurement (UI or copy) do not require re-validation.

## 8. Safety and consent

- **Ball and equipment safety:**
  - Bowl and kick into nets, or with a keeper and protective equipment.
  - Place tripods, phones and operators outside the line of the ball and behind netting.
  - The radar operator stands behind the bowler's stumps, never in front of the batter.
- **Consent:**
  - Get written consent from every participant before filming. A guardian consents for
    participants under 18.
  - Session videos are for audit only. They are not used in store material without separate
    permission.
  - Store videos securely and delete them when the report is archived, unless consent covers
    longer storage.
- Record participants only by ID (`participant_id`) in the CSV.
