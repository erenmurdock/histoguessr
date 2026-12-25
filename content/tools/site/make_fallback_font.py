"""Builds the app's Cyrillic + Greek fallback font (A12.1).

Barlow and Barlow Condensed have no Cyrillic or Greek letters. Map labels and
place names can contain them, so the app keeps one small fallback family:
Inter 500 (SIL OFL), cut down to the Greek and Cyrillic blocks only. The app
declares it as `InterFallback` and lists it in `fontFamilyFallback` of every
text style; Latin text never reaches it.

Source: content/tools/site/source-fonts/inter/Inter_18pt-Medium.ttf (+ OFL).
Output: app/assets/fonts/inter/Inter-500-cyrillic-greek.ttf and OFL.txt.

Run (from the project root, with the .venv):
    .venv\\Scripts\\python content\\tools\\site\\make_fallback_font.py
Needs fonttools (content/tools/site/requirements.txt).
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

from fontTools import subset

ROOT = Path(__file__).resolve().parents[3]
SRC_DIR = ROOT / "content" / "tools" / "site" / "source-fonts" / "inter"
SRC = SRC_DIR / "Inter_18pt-Medium.ttf"
OUT_DIR = ROOT / "app" / "assets" / "fonts" / "inter"
OUT = OUT_DIR / "Inter-500-cyrillic-greek.ttf"

# Greek and Coptic, Cyrillic, Cyrillic Supplement, Greek Extended. No Latin:
# Latin text must always come from Barlow.
UNICODES = (
    list(range(0x0370, 0x0400))
    + list(range(0x0400, 0x0500))
    + list(range(0x0500, 0x0530))
    + list(range(0x1F00, 0x2000))
)


def build(src: Path = SRC, out: Path = OUT) -> Path:
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.notdef_outline = True
    options.hinting = False
    options.drop_tables += ["DSIG"]
    font = subset.load_font(str(src), options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=UNICODES)
    subsetter.subset(font)
    out.parent.mkdir(parents=True, exist_ok=True)
    subset.save_font(font, str(out), options)
    return out


def main() -> int:
    if not SRC.is_file():
        print(f"missing source font: {SRC.relative_to(ROOT)}", file=sys.stderr)
        return 1
    out = build()
    shutil.copyfile(SRC_DIR / "OFL.txt", OUT_DIR / "OFL.txt")
    print(f"wrote {out.relative_to(ROOT)} ({out.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
