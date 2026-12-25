"""Builds the static site's web fonts (A9.2).

Subsets the app's TTF fonts to Latin + Turkish (including the dotted / dotless
I, G breve and S cedilla) and writes WOFF2 files plus their SIL OFL licence
texts into `landing/fonts/`. The site then loads its fonts from its own
origin: no third-party font service, no request to Google.

Run (from the project root, with the .venv):
    .venv\Scripts\python content\tools\site\make_site_fonts.py
Needs fonttools + brotli (content/tools/site/requirements.txt).
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

from fontTools import subset

ROOT = Path(__file__).resolve().parents[3]
SRC = ROOT / "app" / "assets" / "fonts"
OUT = ROOT / "landing" / "fonts"

# (source ttf, output name). A12.1: Barlow (body) and Barlow Condensed
# (headings), the same files the app ships.
FONTS = [
    ("barlow/Barlow-Medium.ttf", "barlow-500.woff2"),
    ("barlow/Barlow-SemiBold.ttf", "barlow-600.woff2"),
    ("barlow/Barlow-Bold.ttf", "barlow-700.woff2"),
    ("barlow/BarlowCondensed-SemiBold.ttf", "barlow-condensed-600.woff2"),
    ("barlow/BarlowCondensed-Bold.ttf", "barlow-condensed-700.woff2"),
]

# Basic Latin, Latin-1 supplement, Turkish letters, punctuation and arrows the
# pages use.
UNICODES = (
    list(range(0x20, 0x7F))
    + list(range(0xA0, 0x100))
    + [0x11E, 0x11F, 0x130, 0x131, 0x15E, 0x15F]  # Ğ ğ İ ı Ş ş
    + [0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026]
    + [0x2190, 0x2192, 0x2212, 0x20BA]  # arrows, minus, Turkish lira
)

LICENCES = [
    ("barlow/OFL-Barlow.txt", "OFL-Barlow.txt"),
    ("barlow/OFL-BarlowCondensed.txt", "OFL-BarlowCondensed.txt"),
]


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for src, name in FONTS:
        options = subset.Options()
        options.flavor = "woff2"
        options.layout_features = ["*"]
        options.name_IDs = ["*"]
        options.notdef_outline = True
        options.hinting = False
        font = subset.load_font(str(SRC / src), options)
        subsetter = subset.Subsetter(options)
        subsetter.populate(unicodes=UNICODES)
        subsetter.subset(font)
        target = OUT / name
        subset.save_font(font, str(target), options)
        print(f"{name}: {target.stat().st_size / 1024:.1f} KB")
    for src, name in LICENCES:
        shutil.copyfile(SRC / src, OUT / name)
        print(f"{name}: copied")
    return 0


if __name__ == "__main__":
    sys.exit(main())
