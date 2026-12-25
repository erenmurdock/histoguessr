"""Draws the PLACEHOLDER share image and app icons (A9.2).

Since A12.5 the real artwork is in place (docs/design/pastpin/simge). This
script never replaces it: a file is written only when it is missing or still a
marked placeholder, and no share image is drawn while og-image.jpg exists.

These are stand-ins until a designer's artwork exists. Every PNG carries a
`PLACEHOLDER:OG` / `PLACEHOLDER:ICONS` text chunk (and the SVG a comment), and
`tools/check_site.py --production` refuses to build while any of them is still
in the output. Replace a file with the real artwork (a plain PNG without the
marker) and the check passes.

Run (project root, .venv):
    .venv\Scripts\python content\tools\site\make_placeholder_assets.py
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[3]
FONTS = ROOT / "app" / "assets" / "fonts"
# A12.1 PastPin palette (lib/core/theme/app_colors.dart).
BG = (0xE6, 0xEB, 0xF4)  # background
DOCK = (0x17, 0x2A, 0x5C)  # dock: icon ground
ACCENT = (0xF6, 0xC4, 0x45)  # yellow: fills / on navy only
ACCENT_TEXT = (0x17, 0x2A, 0x5C)  # accentText
TEXT = (0x11, 0x1D, 0x3F)
MUTED = (0x47, 0x54, 0x80)  # textSecondary
DISPLAY = "barlow/BarlowCondensed-Bold.ttf"
BODY_SEMI = "barlow/Barlow-SemiBold.ttf"
BODY_BOLD = "barlow/Barlow-Bold.ttf"


def _png_info(marker: str) -> PngInfo:
    info = PngInfo()
    info.add_text("Comment", marker)
    info.add_text("Description", "Placeholder artwork, replace before launch")
    return info


def _may_write(path: Path) -> bool:
    """False for real artwork: an existing file without our marker."""
    if not path.exists() or b"PLACEHOLDER:" in path.read_bytes():
        return True
    print(f"kept {path.relative_to(ROOT)} (real artwork)")
    return False


def _font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / path), size)


def _icon(size: int, *, maskable: bool) -> Image.Image:
    img = Image.new("RGB", (size, size), DOCK)
    draw = ImageDraw.Draw(img)
    # Maskable icons keep the mark inside the central 80 % "safe zone".
    scale = 0.5 if maskable else 0.66
    font = _font(DISPLAY, int(size * scale))
    draw.text((size / 2, size / 2), "P", font=font, fill=ACCENT, anchor="mm")
    return img


def make_icons() -> None:
    web = ROOT / "app" / "web"
    out = {
        web / "icons" / "Icon-192.png": _icon(192, maskable=False),
        web / "icons" / "Icon-512.png": _icon(512, maskable=False),
        web / "icons" / "Icon-maskable-192.png": _icon(192, maskable=True),
        web / "icons" / "Icon-maskable-512.png": _icon(512, maskable=True),
        web / "favicon.png": _icon(64, maskable=False),
        ROOT / "landing" / "favicon.png": _icon(64, maskable=False),
        ROOT / "landing" / "apple-touch-icon.png": _icon(180, maskable=False),
    }
    for path, img in out.items():
        if not _may_write(path):
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        img.save(path, pnginfo=_png_info("PLACEHOLDER:ICONS"))
        print(f"wrote {path.relative_to(ROOT)}")
    svg = ROOT / "landing" / "favicon.svg"
    if not _may_write(svg):
        return
    svg.write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">\n'
        "<!-- PLACEHOLDER:ICONS -->\n"
        '<rect width="64" height="64" rx="8" fill="#172A5C"/>\n'
        '<text x="32" y="47" font-family="Arial Narrow, Arial, sans-serif" '
        'font-weight="700" font-size="44" text-anchor="middle" '
        'fill="#F6C445">P</text>\n'
        "</svg>\n",
        encoding="utf-8",
    )
    print(f"wrote {svg.relative_to(ROOT)}")


def make_og() -> None:
    if (ROOT / "landing" / "og-image.jpg").exists():
        print("kept landing/og-image.jpg (real artwork)")
        return
    img = Image.new("RGB", (1200, 630), BG)
    draw = ImageDraw.Draw(img)
    draw.rectangle((0, 0, 1200, 8), fill=ACCENT)
    logo = _font(DISPLAY, 130)
    draw.text((90, 190), "PastPin", font=logo, fill=TEXT, anchor="ls")
    title = _font(DISPLAY, 64)
    draw.text((90, 330), "Bu fotoğraf ne zaman,", font=title, fill=TEXT, anchor="ls")
    draw.text((90, 400), "nerede çekildi?", font=title, fill=TEXT, anchor="ls")
    sub = _font(BODY_SEMI, 32)
    draw.text(
        (90, 500),
        "Tarih ve coğrafya tahmin oyunu",
        font=sub,
        fill=MUTED,
        anchor="ls",
    )
    badge = _font(BODY_BOLD, 24)
    draw.text((90, 575), "PLACEHOLDER", font=badge, fill=ACCENT_TEXT, anchor="ls")
    path = ROOT / "landing" / "og-image.png"
    img.save(path, pnginfo=_png_info("PLACEHOLDER:OG"))
    print(f"wrote {path.relative_to(ROOT)}")


def main() -> int:
    make_icons()
    make_og()
    return 0


if __name__ == "__main__":
    sys.exit(main())
