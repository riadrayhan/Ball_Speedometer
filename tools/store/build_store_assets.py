"""Builds everything in "playconsole file/" that Play Console asks you to upload, and checks it.

Usage (from the project root; Python 3.11 with numpy + Pillow, Flutter on PATH):

    python tools/store/build_store_assets.py              # graphics + screenshots + checks
    python tools/store/build_store_assets.py --check      # only check what is already there

Steps:
  1. tools/icons/generate_assets.py   -> graphics/app-icon-512x512.png, graphics/feature-graphic-1024x500.png
  2. tools/store/store_screenshots_test.dart (flutter test, real app widgets in Demo mode)
                                      -> screenshots/phone/*.png (1080x1920, 24-bit PNG)
  3. checks every file against Play Console's limits, and every text block in
     PLAY_CONSOLE_LISTING.md against its character limit.

Exit code 1 when any check fails.
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
CONSOLE = ROOT / "playconsole file"
GRAPHICS = CONSOLE / "graphics"
PHONE = CONSOLE / "screenshots" / "phone"
LISTING = CONSOLE / "PLAY_CONSOLE_LISTING.md"
RENDER_OUT = ROOT / "build" / "store_shots"

# Play Console limits (Help > "Add preview assets to showcase your app").
ICON = {"size": (512, 512), "max_bytes": 1024 * 1024}
FEATURE = {"size": (1024, 500), "max_bytes": 15 * 1024 * 1024}
SHOT_MAX_BYTES = 8 * 1024 * 1024
SHOT_MIN_SIDE, SHOT_MAX_SIDE = 320, 3840


def run(cmd: list[str]) -> None:
    print("$", " ".join(cmd))
    subprocess.run(cmd, cwd=ROOT, check=True)


def flutter_root() -> Path:
    exe = shutil.which("flutter") or shutil.which("flutter.bat")
    if not exe:
        sys.exit("flutter is not on PATH")
    return Path(exe).resolve().parent.parent


def build_graphics() -> None:
    run([sys.executable, str(ROOT / "tools" / "icons" / "generate_assets.py")])


def build_screenshots() -> None:
    if RENDER_OUT.exists():
        shutil.rmtree(RENDER_OUT)
    flutter = shutil.which("flutter") or shutil.which("flutter.bat")
    run([
        flutter, "test", "tools/store/store_screenshots_test.dart",
        f"--dart-define=FLUTTER_ROOT={flutter_root().as_posix()}",
        f"--dart-define=STORE_OUT={RENDER_OUT.as_posix()}",
    ])
    if PHONE.exists():
        shutil.rmtree(PHONE)
    PHONE.mkdir(parents=True)
    for src in sorted((RENDER_OUT / "framed").glob("*.png")):
        # Play wants screenshots without transparency: flatten to 24-bit RGB.
        with Image.open(src) as im:
            im.convert("RGB").save(PHONE / src.name, optimize=True)
        print(f"wrote {(PHONE / src.name).relative_to(ROOT)}")


def check_files() -> list[str]:
    problems: list[str] = []

    def check_image(path: Path, size: tuple[int, int], max_bytes: int, alpha_ok: bool) -> None:
        if not path.exists():
            problems.append(f"missing {path.relative_to(ROOT)}")
            return
        with Image.open(path) as im:
            if im.size != size:
                problems.append(f"{path.name}: {im.size}, need {size}")
            if not alpha_ok and "A" in im.getbands():
                problems.append(f"{path.name}: has an alpha channel, Play needs 24-bit")
        if path.stat().st_size > max_bytes:
            problems.append(f"{path.name}: {path.stat().st_size} bytes, limit {max_bytes}")
        print(f"ok  {path.relative_to(ROOT)}  {size[0]}x{size[1]}  {path.stat().st_size // 1024} KB")

    check_image(GRAPHICS / "app-icon-512x512.png", ICON["size"], ICON["max_bytes"], alpha_ok=True)
    check_image(GRAPHICS / "feature-graphic-1024x500.png", FEATURE["size"], FEATURE["max_bytes"], alpha_ok=False)

    shots = sorted(PHONE.glob("*.png"))
    if not 2 <= len(shots) <= 8:
        problems.append(f"{len(shots)} phone screenshots, Play needs 2 to 8")
    for path in shots:
        with Image.open(path) as im:
            w, h = im.size
            bands = im.getbands()
        long_side, short_side = max(w, h), min(w, h)
        if short_side < SHOT_MIN_SIDE or long_side > SHOT_MAX_SIDE:
            problems.append(f"{path.name}: {w}x{h} outside {SHOT_MIN_SIDE}-{SHOT_MAX_SIDE} px")
        if long_side > 2 * short_side:
            problems.append(f"{path.name}: long side more than twice the short side")
        if "A" in bands:
            problems.append(f"{path.name}: has an alpha channel")
        if path.stat().st_size > SHOT_MAX_BYTES:
            problems.append(f"{path.name}: over 8 MB")
        print(f"ok  {path.relative_to(ROOT)}  {w}x{h}  {path.stat().st_size // 1024} KB")
    if len([p for p in shots if min(Image.open(p).size) >= 1080]) < 4:
        print("note: fewer than 4 screenshots of 1080 px or more; Play's larger layouts need 4")
    return problems


# <!-- play:<field>:<lang> max=<n> --> followed by a ```text fence
BLOCK = re.compile(r"<!--\s*play:(?P<field>[\w-]+):(?P<lang>[\w-]+)\s+max=(?P<max>\d+)\s*-->\s*```text\n(?P<body>.*?)\n```", re.S)


# Ranking, perfection and device-comparison wording that the listing rules forbid
# ("Best" as a stat name and "personal best" are fine).
CLAIMS = re.compile(
    r"(?<!\w)(the best|best app|#1|number one|top-rated|100\s*%|radar|speed gun|perfect|exact|most accurate)(?!\w)",
    re.I,
)


def check_listing() -> list[str]:
    problems: list[str] = []
    text = LISTING.read_text(encoding="utf-8")
    blocks = list(BLOCK.finditer(text))
    if not blocks:
        problems.append("no marked text blocks found in PLAY_CONSOLE_LISTING.md")
    for m in blocks:
        body, limit = m["body"], int(m["max"])
        n = len(body)  # Play counts Unicode characters
        status = "ok " if n <= limit else "TOO LONG"
        print(f"{status} {m['field']:<14} {m['lang']:<6} {n:>5} / {limit}")
        if n > limit:
            problems.append(f"{m['field']} {m['lang']}: {n} characters, limit {limit}")
        for hit in CLAIMS.finditer(body):
            problems.append(f"{m['field']} {m['lang']}: contains '{hit.group(0)}' (see the listing rules)")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only run the checks")
    args = parser.parse_args()
    if not args.check:
        build_graphics()
        build_screenshots()
    problems = check_files() + check_listing()
    if problems:
        print("\nPROBLEMS:")
        for p in problems:
            print(" -", p)
        return 1
    print("\nAll Play Console assets pass.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
