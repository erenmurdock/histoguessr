"""Generate synthetic, metadata-free WebP test images for the R2 CORS check.

Output (git-ignored): content/_local/r2-test/{full,thumb}/<key>.webp
Run: python content/tools/make_test_images.py
Requires: Pillow with WebP support.
"""

import pathlib
import re
import secrets

from PIL import Image, ImageDraw

KEY_RE = re.compile(r"^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$")  # = DB rule
OUT = pathlib.Path(__file__).resolve().parents[1] / "_local" / "r2-test"
VARIANTS = {"full": (1600, 1200), "thumb": (480, 360)}


def draw(size):
    w, h = size
    img = Image.new("RGB", size)
    px = img.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = (int(40 + 120 * x / w), int(30 + 90 * y / h), 90)
    d = ImageDraw.Draw(img)
    d.rectangle([w * 0.1, h * 0.1, w * 0.9, h * 0.9], outline=(227, 169, 69), width=max(2, w // 200))
    d.ellipse([w * 0.3, h * 0.25, w * 0.7, h * 0.75], fill=(239, 231, 214))
    d.line([0, 0, w, h], fill=(21, 18, 14), width=max(2, w // 200))
    d.line([0, h, w, 0], fill=(21, 18, 14), width=max(2, w // 200))
    return img


def main():
    key = secrets.token_hex(16) + ".webp"
    assert KEY_RE.match(key)
    for name, size in VARIANTS.items():
        path = OUT / name / key
        path.parent.mkdir(parents=True, exist_ok=True)
        draw(size).save(path, "WEBP", quality=80)  # no exif/icc/xmp passed
        with Image.open(path) as check:
            assert not check.getexif(), "EXIF found"
            extra = {k for k in check.info if k not in ("loop", "background", "duration")}
            assert not extra, f"metadata found: {extra}"
        raw = path.read_bytes()
        assert b"EXIF" not in raw and b"XMP" not in raw and b"ICCP" not in raw
        print(f"full path: {path}  ({check.size[0]}x{check.size[1]}, {len(raw)} bytes)")
    print(f"KEY={key}")


if __name__ == "__main__":
    main()
