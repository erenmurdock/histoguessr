"""Avatar asset builder (A11.0a).

Reads the 12 source avatars (1024 px transparent PNGs, git-ignored) and writes
WebP variants into the Flutter assets folder:

    content/_local/avatars/avatar_XX.png       -> avatar_XX_256.webp, avatar_XX_512.webp
    content/_local/avatars/avatar_XX_full.png  -> avatar_XX_full_512.webp

The source folder is only read, never written. The output folder may not be
the source folder or inside it. Output carries no metadata (no EXIF/ICC/XMP);
alpha is kept. Safe to run again: files are overwritten.

Run (project root, .venv):
    .venv\\Scripts\\python tools\\make_avatars.py
"""

from __future__ import annotations

import argparse
import io
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = ROOT / "content" / "_local" / "avatars"
DEFAULT_OUTPUT = ROOT / "app" / "assets" / "avatars"

AVATAR_COUNT = 12
SOURCE_SIZE = 1024
CHEST_SIZES = (256, 512)
FULL_SIZE = 512
WEBP_QUALITY = 85
# method 6 is ~25x slower for ~2 % smaller files; 4 is the encoder default.
WEBP_METHOD = 4


class AvatarError(Exception):
    """A source file is missing or not usable, or the output path is unsafe."""


def _check_paths(source: Path, output: Path) -> tuple[Path, Path]:
    src = source.resolve()
    out = output.resolve()
    if out == src or src in out.parents:
        raise AvatarError("output folder must not be the source folder or inside it")
    return src, out


def _load(path: Path) -> Image.Image:
    if not path.is_file():
        raise AvatarError(f"missing source: {path.name}")
    with Image.open(path) as img:
        img.load()
        if img.mode != "RGBA" or img.size != (SOURCE_SIZE, SOURCE_SIZE):
            raise AvatarError(
                f"{path.name}: expected {SOURCE_SIZE}x{SOURCE_SIZE} RGBA, got {img.size[0]}x{img.size[1]} {img.mode}"
            )
        # Copy pixel data only: no info dict, no ICC, no EXIF.
        return Image.frombytes("RGBA", img.size, img.tobytes())


def _encode(img: Image.Image, size: int) -> bytes:
    resized = img.resize((size, size), Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    resized.save(
        buf,
        format="WEBP",
        quality=WEBP_QUALITY,
        method=WEBP_METHOD,
        exact=False,
    )
    return buf.getvalue()


def build(source: Path = DEFAULT_SOURCE, output: Path = DEFAULT_OUTPUT) -> list[Path]:
    """Builds every variant; returns the written paths. Validates all sources first."""
    src, out = _check_paths(source, output)
    jobs: list[tuple[Image.Image, int, str]] = []
    for n in range(1, AVATAR_COUNT + 1):
        chest = _load(src / f"avatar_{n:02d}.png")
        full = _load(src / f"avatar_{n:02d}_full.png")
        for size in CHEST_SIZES:
            jobs.append((chest, size, f"avatar_{n:02d}_{size}.webp"))
        jobs.append((full, FULL_SIZE, f"avatar_{n:02d}_full_{FULL_SIZE}.webp"))

    out.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    for img, size, name in jobs:
        target = out / name
        target.write_bytes(_encode(img, size))
        written.append(target)
    return written


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args(argv)
    try:
        written = build(args.source, args.output)
    except AvatarError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    total = sum(p.stat().st_size for p in written)
    print(f"wrote {len(written)} files ({total // 1024} KiB) to {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
