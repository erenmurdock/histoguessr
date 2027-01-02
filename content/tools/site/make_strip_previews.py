"""Writes the blurred previews of the home page film strip into
`landing/film.css` (between the two STRIP PREVIEWS comments).

Each photo of the strip (`data-photo` in landing/index.html) becomes a
16x11 WebP of about 100-250 bytes as a `data:` URL: it fills the frame until the
photo itself is loaded. Run again after a strip photo changes:

    .venv\\Scripts\\python content/tools/site/make_strip_previews.py [--check]
"""

from __future__ import annotations

import argparse
import base64
import io
import re
import sys
from pathlib import Path

from PIL import Image

LANDING = Path(__file__).resolve().parents[3] / "landing"
START = "/* STRIP PREVIEWS (make_strip_previews.py) */"
END = "/* END STRIP PREVIEWS */"
SIZE = (16, 11)


def strip_photos(html: str) -> list[str]:
    """Names of the strip photos, in order, each once."""
    return list(dict.fromkeys(re.findall(r'data-photo="([a-z0-9-]+)"', html)))


def preview(photo: Path) -> bytes:
    with Image.open(photo) as image:
        small = image.convert("RGB").resize(SIZE, Image.Resampling.BOX)
    out = io.BytesIO()
    small.save(out, "WEBP", quality=40, method=6)
    return out.getvalue()


def block(names: list[str]) -> str:
    rules = [START]
    for name in names:
        data = base64.b64encode(preview(LANDING / "home" / f"{name}-800.webp"))
        rules.append(
            f'[data-photo="{name}"] {{\n'
            f'  background-image: url("data:image/webp;base64,{data.decode()}");\n}}'
        )
    rules.append(END)
    return "\n".join(rules)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="only compare")
    args = parser.parse_args()
    css_path = LANDING / "film.css"
    css = css_path.read_text(encoding="utf-8")
    names = strip_photos((LANDING / "index.html").read_text(encoding="utf-8"))
    before, rest = css.split(START)
    new = before + block(names) + rest.split(END)[1]
    if args.check:
        print("up to date" if new == css else "film.css previews are out of date")
        return 0 if new == css else 1
    newline = "\r\n" if b"\r\n" in css_path.read_bytes() else "\n"
    css_path.write_text(new, encoding="utf-8", newline=newline)
    print(f"{len(names)} previews written")
    return 0


if __name__ == "__main__":
    sys.exit(main())
