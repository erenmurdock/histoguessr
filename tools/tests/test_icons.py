"""A12.5: the icons in landing/ and app/web are the approved artwork
(docs/design/pastpin/simge), and the placeholder script never replaces it.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "docs" / "design" / "pastpin" / "simge"
WEB = ROOT / "app" / "web"
LANDING = ROOT / "landing"
SCRIPT = ROOT / "content" / "tools" / "site" / "make_placeholder_assets.py"

COPIES = {
    **{
        folder / name: name
        for folder in (LANDING, WEB)
        for name in ("favicon.svg", "favicon-16.png", "favicon-32.png", "favicon-48.png")
    },
    LANDING / "apple-touch-icon.png": "apple-touch-icon-180.png",
    WEB / "apple-touch-icon.png": "apple-touch-icon-180.png",
    WEB / "icons" / "Icon-192.png": "icon-192.png",
    WEB / "icons" / "Icon-512.png": "icon-512.png",
    WEB / "icons" / "Icon-maskable-192.png": "icon-maskable-192.png",
    WEB / "icons" / "Icon-maskable-512.png": "icon-maskable-512.png",
    LANDING / "og-image.jpg": "og-image.jpg",
}


def data(path: Path) -> bytes:
    raw = path.read_bytes()
    # Git may check a text file out with CRLF.
    return raw.replace(b"\r\n", b"\n") if path.suffix == ".svg" else raw


class Artwork(unittest.TestCase):
    def test_files_are_the_approved_artwork(self):
        for path, source in COPIES.items():
            with self.subTest(path.relative_to(ROOT).as_posix()):
                self.assertEqual(data(path), data(ART / source))

    def test_favicon_64_is_drawn_from_the_simple_icon(self):
        self.assertEqual(data(LANDING / "favicon.png"), data(WEB / "favicon.png"))
        with Image.open(LANDING / "favicon.png") as img:
            self.assertEqual(img.size, (64, 64))
            rgb = img.convert("RGB")
        self.assertEqual(rgb.getpixel((0, 0)), (0x0C, 0x15, 0x30))  # film
        self.assertEqual(rgb.getpixel((8, 32)), (0xF6, 0xC4, 0x45))  # frame
        self.assertEqual(rgb.getpixel((32, 27)), (0xFF, 0xFF, 0xFF))  # pin hole

    def test_no_placeholder_marker_and_no_old_share_image(self):
        for folder in (LANDING, WEB, WEB / "icons"):
            for path in folder.iterdir():
                if path.is_file():
                    self.assertNotIn(b"PLACEHOLDER:", path.read_bytes(), path.name)
        self.assertFalse((LANDING / "og-image.png").exists())

    def test_manifest_icons_exist_in_their_size(self):
        manifest = json.loads((WEB / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["name"], "PastPin")
        self.assertEqual(len(manifest["icons"]), 4)
        for icon in manifest["icons"]:
            with self.subTest(icon["src"]), Image.open(WEB / icon["src"]) as img:
                self.assertEqual("{}x{}".format(*img.size), icon["sizes"])


class PlaceholderScript(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        for path in [*COPIES, LANDING / "favicon.png", WEB / "favicon.png"]:
            target = self.root / path.relative_to(ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
        spec = importlib.util.spec_from_file_location("placeholders", SCRIPT)
        self.script = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.script)
        self.script.ROOT = self.root  # FONTS keeps the real folder

    def run_script(self):
        with contextlib.redirect_stdout(io.StringIO()):
            self.script.main()

    def files(self):
        return {p: p.read_bytes() for p in self.root.rglob("*") if p.is_file()}

    def test_real_artwork_is_never_replaced(self):
        before = self.files()
        self.run_script()
        self.assertEqual(self.files(), before)

    def test_a_missing_file_is_drawn_as_a_marked_placeholder(self):
        icon = self.root / "app" / "web" / "favicon.png"
        icon.unlink()
        self.run_script()
        self.assertIn(b"PLACEHOLDER:ICONS", icon.read_bytes())


if __name__ == "__main__":
    unittest.main()
