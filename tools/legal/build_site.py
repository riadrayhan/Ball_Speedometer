"""Builds the public privacy-policy / terms web pages and the app's publisher constants.

One source of truth:
  tools/legal/legal_config.json   developer name, contact email, published URLs
  docs/PRIVACY_POLICY.md          policy text (English + Bangla)
  docs/TERMS_OF_USE.md            terms text (English + Bangla)

Outputs:
  docs/site/index.html, docs/site/privacy-policy.html, docs/site/terms.html
      Static, self-contained pages to host (GitHub Pages, Google Sites embed, any web host).
  lib/core/app_info.dart
      Constants the in-app Privacy / Terms screens show.

Usage:  python tools/legal/build_site.py
Exit code 1 (and a warning) while the developer name or email is still empty: never publish then.
"""

from __future__ import annotations

import html
import json
import os
import re
import sys

import markdown
from markdown.extensions.toc import TocExtension

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CONFIG = os.path.join(REPO, "tools", "legal", "legal_config.json")
SITE = os.path.join(REPO, "docs", "site")
APP_INFO = os.path.join(REPO, "lib", "core", "app_info.dart")

PAGES = [
    # (source markdown, output file, page title)
    ("docs/PRIVACY_POLICY.md", "privacy-policy.html", "Privacy Policy — Ball Speedometer"),
    ("docs/TERMS_OF_USE.md", "terms.html", "Terms and Conditions — Ball Speedometer"),
]

TEMPLATE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<style>
  :root {{ --bg:#ffffff; --fg:#14181f; --muted:#5b6573; --line:#e3e7ec; --accent:#3d6b00; --card:#f6f8fa; }}
  @media (prefers-color-scheme: dark) {{
    :root {{ --bg:#07090d; --fg:#f2f5f8; --muted:#9aa7b6; --line:#243041; --accent:#c8ff2e; --card:#10151c; }}
  }}
  * {{ box-sizing: border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--fg);
         font: 16px/1.65 system-ui, -apple-system, "Segoe UI", Roboto, "Noto Sans Bengali", sans-serif; }}
  main {{ max-width: 760px; margin: 0 auto; padding: 32px 16px 64px; }}
  h1 {{ font-size: 1.9rem; line-height: 1.25; margin: 1.2em 0 .4em; }}
  h2 {{ font-size: 1.2rem; margin: 1.8em 0 .4em; padding-top: .6em; border-top: 1px solid var(--line); }}
  a {{ color: var(--accent); }}
  hr {{ border: 0; border-top: 2px solid var(--line); margin: 3em 0; }}
  code {{ background: var(--card); padding: .1em .35em; border-radius: 4px; font-size: .9em; }}
  ul {{ padding-left: 1.3em; }}
  .brand {{ display:flex; gap:10px; align-items:center; font-weight:700; letter-spacing:.02em; color:var(--muted); }}
  .brand b {{ color: var(--fg); }}
  footer {{ margin-top: 48px; color: var(--muted); font-size: .9rem; }}
  nav.pages a {{ margin-right: 16px; }}
</style>
</head>
<body>
<main>
<div class="brand">⚡ <b>Ball Speedometer</b></div>
{body}
<footer><nav class="pages"><a href="privacy-policy.html">Privacy Policy</a><a href="terms.html">Terms and Conditions</a></nav></footer>
</main>
</body>
</html>
"""

INDEX_BODY = """<h1>Ball Speedometer</h1>
<p>Cricket and football ball speed from your phone's camera. Everything runs on your phone:
no accounts, no ads, no tracking.</p>
<ul>
<li><a href="privacy-policy.html">Privacy Policy</a> · গোপনীয়তা নীতি</li>
<li><a href="terms.html">Terms and Conditions</a> · শর্তাবলি</li>
</ul>
{contact}
"""


def load_config() -> dict:
    with open(CONFIG, encoding="utf-8") as f:
        cfg = json.load(f)
    return {k: str(cfg.get(k, "")).strip() for k in ("developerName", "contactEmail", "privacyPolicyUrl", "termsUrl")}


def slugify(value: str, separator: str) -> str:
    """GitHub-style heading anchors that keep Bangla intact.

    Each space becomes a separator (so "A — B" gives "a--b", like GitHub), punctuation goes, and
    the whole Bengali block (letters AND vowel signs / virama) plus ZWNJ/ZWJ is kept. The stock
    slugify_unicode drops combining marks and turned "স্পিডোমিটার" into "সপডমটর".
    """
    value = value.strip().lower()
    value = re.sub(r"[^\wঀ-৿‌‍\s-]", "", value)
    return value.replace(" ", separator)


def render(md_text: str, cfg: dict) -> str:
    # Publishing notes live in a leading HTML comment; they are not part of the document.
    md_text = re.sub(r"<!--.*?-->", "", md_text, flags=re.S).strip()
    if cfg["developerName"]:
        md_text = md_text.replace("[DEVELOPER NAME]", cfg["developerName"])
    if cfg["contactEmail"]:
        email = cfg["contactEmail"]
        md_text = md_text.replace("[CONTACT EMAIL]", f"[{email}](mailto:{email})")
    # Cross-links between the two documents point at the published pages.
    md_text = md_text.replace("(PRIVACY_POLICY.md)", "(privacy-policy.html)").replace("(TERMS_OF_USE.md)", "(terms.html)")
    return markdown.markdown(
        md_text,
        extensions=["extra", "sane_lists", TocExtension(slugify=slugify, permalink=False)],
        output_format="html",
    )


def dart_string(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$") + "'"


def write_app_info(cfg: dict) -> None:
    src = f"""// GENERATED by tools/legal/build_site.py from tools/legal/legal_config.json — edit the JSON, not
// this file, so the in-app screens and the published web pages always show the same details.

/// Publisher details shown in the in-app privacy policy and terms.
abstract final class AppInfo {{
  /// Developer name exactly as on Google Play ('' until filled in).
  static const String developerName = {dart_string(cfg['developerName'])};

  /// Monitored support / privacy contact email ('' until filled in).
  static const String contactEmail = {dart_string(cfg['contactEmail'])};

  /// Public URL of the privacy policy (the one entered in Play Console), '' until published.
  static const String privacyPolicyUrl = {dart_string(cfg['privacyPolicyUrl'])};

  /// Public URL of the terms and conditions, '' until published.
  static const String termsUrl = {dart_string(cfg['termsUrl'])};

  /// True once both the developer name and the contact email are filled in.
  static bool get hasContact => developerName.isNotEmpty && contactEmail.isNotEmpty;
}}
"""
    with open(APP_INFO, "w", encoding="utf-8", newline="\n") as f:
        f.write(src)


def main() -> int:
    cfg = load_config()
    os.makedirs(SITE, exist_ok=True)
    leftovers = []
    for src, out, title in PAGES:
        with open(os.path.join(REPO, src), encoding="utf-8") as f:
            body = render(f.read(), cfg)
        if "[DEVELOPER NAME]" in body or "[CONTACT EMAIL]" in body:
            leftovers.append(out)
        page = TEMPLATE.format(title=html.escape(title), description=html.escape(title), body=body)
        with open(os.path.join(SITE, out), "w", encoding="utf-8", newline="\n") as f:
            f.write(page)
        print(f"wrote docs/site/{out}")

    contact = ""
    if cfg["developerName"] and cfg["contactEmail"]:
        e = html.escape(cfg["contactEmail"])
        contact = f"<p>Contact: {html.escape(cfg['developerName'])} · <a href=\"mailto:{e}\">{e}</a></p>"
    index = TEMPLATE.format(title="Ball Speedometer", description="Ball Speedometer — privacy policy and terms",
                            body=INDEX_BODY.format(contact=contact))
    with open(os.path.join(SITE, "index.html"), "w", encoding="utf-8", newline="\n") as f:
        f.write(index)
    print("wrote docs/site/index.html")

    write_app_info(cfg)
    print("wrote lib/core/app_info.dart")

    if leftovers:
        print("WARNING: developerName / contactEmail are empty in tools/legal/legal_config.json; "
              f"{', '.join(leftovers)} still contain placeholders. Do NOT publish these pages yet.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
