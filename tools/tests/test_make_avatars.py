"""Tests of tools/make_avatars.py (A11.0a). Offline; uses synthetic PNGs.

    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import make_avatars  # noqa: E402


# Small synthetic sizes keep the tests fast; the production values are covered
# by the same code paths (only the numbers differ).
SRC = 64
SIZES = (16, 32)
FULL = 32


def _png(path: Path, *, size: int = SRC, mode: str = "RGBA", exif: bool = False) -> None:
    color = (200, 120, 40, 0) if mode == "RGBA" else (200, 120, 40)
    img = Image.new(mode, (size, size), color)
    # Opaque square in the middle so the alpha channel carries real data.
    inner = (10, 20, 30, 255) if mode == "RGBA" else (10, 20, 30)
    img.paste(inner, (size // 4, size // 4, 3 * size // 4, 3 * size // 4))
    kwargs = {}
    if exif:
        e = Image.Exif()
        e[0x010E] = "secret description"
        kwargs["exif"] = e
    img.save(path, format="PNG", **kwargs)


def _sources(folder: Path, **kwargs) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for n in range(1, make_avatars.AVATAR_COUNT + 1):
        _png(folder / f"avatar_{n:02d}.png", **kwargs)
        _png(folder / f"avatar_{n:02d}_full.png", **kwargs)


class MakeAvatars(unittest.TestCase):
    def setUp(self) -> None:
        for name, value in (("SOURCE_SIZE", SRC), ("CHEST_SIZES", SIZES), ("FULL_SIZE", FULL)):
            old = getattr(make_avatars, name)
            setattr(make_avatars, name, value)
            self.addCleanup(setattr, make_avatars, name, old)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.src = self.base / "src"
        self.out = self.base / "out"

    def _snapshot(self, folder: Path) -> dict[str, bytes]:
        return {p.name: p.read_bytes() for p in sorted(folder.iterdir())}

    def test_writes_every_variant_with_size_and_alpha(self):
        _sources(self.src, exif=True)
        written = make_avatars.build(self.src, self.out)
        self.assertEqual(len(written), 36)
        expected = {
            (f"avatar_{n:02d}_{s}.webp", s) for n in range(1, 13) for s in SIZES
        } | {(f"avatar_{n:02d}_full_{FULL}.webp", FULL) for n in range(1, 13)}
        self.assertEqual({p.name for p in written}, {name for name, _ in expected})
        for name, size in expected:
            with Image.open(self.out / name) as img:
                self.assertEqual(img.format, "WEBP")
                self.assertEqual(img.size, (size, size))
                self.assertIn("A", img.getbands())
                self.assertEqual(img.getchannel("A").getextrema()[0], 0)
                self.assertFalse(img.info.get("exif"))
                self.assertFalse(img.info.get("icc_profile"))
                self.assertFalse(img.info.get("xmp"))

    def test_source_folder_is_not_written(self):
        _sources(self.src)
        before = self._snapshot(self.src)
        make_avatars.build(self.src, self.out)
        self.assertEqual(self._snapshot(self.src), before)

    def test_rerun_overwrites_with_same_bytes(self):
        _sources(self.src)
        make_avatars.build(self.src, self.out)
        first = self._snapshot(self.out)
        make_avatars.build(self.src, self.out)
        self.assertEqual(self._snapshot(self.out), first)

    def test_refuses_output_inside_or_equal_to_source(self):
        _sources(self.src)
        before = self._snapshot(self.src)
        for out in (self.src, self.src / "inner", self.src / "a" / ".." / "b"):
            with self.assertRaises(make_avatars.AvatarError):
                make_avatars.build(self.src, out)
        self.assertEqual(self._snapshot(self.src), before)

    def test_missing_source_fails_before_writing(self):
        _sources(self.src)
        (self.src / "avatar_07_full.png").unlink()
        with self.assertRaises(make_avatars.AvatarError):
            make_avatars.build(self.src, self.out)
        self.assertFalse(self.out.exists())

    def test_wrong_size_or_mode_fails(self):
        _sources(self.src)
        _png(self.src / "avatar_03.png", size=SRC // 2)
        with self.assertRaises(make_avatars.AvatarError):
            make_avatars.build(self.src, self.out)
        _png(self.src / "avatar_03.png", mode="RGB")
        with self.assertRaises(make_avatars.AvatarError):
            make_avatars.build(self.src, self.out)

    def test_main_reports_error_with_exit_code(self):
        self.assertEqual(
            make_avatars.main(["--source", str(self.src), "--output", str(self.out)]), 1
        )


if __name__ == "__main__":
    unittest.main()
