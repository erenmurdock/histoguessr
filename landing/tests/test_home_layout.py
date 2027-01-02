"""The home page in a real browser (A12.4c): the film strip fits the first
screen. Needs Node 22+ and Chrome or Edge; skipped without them."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

TESTS = Path(__file__).resolve().parent
PAGE = (TESTS.parent / "index.html").as_uri()

FIT = ("1536x730", "1366x650", "1440x800", "1920x945", "1024x768")
PHONE = ("390x664",)
OTHER = ("900x600", "2560x600", "2560x1440", "1280x560", "360x740", "768x1024")


def find_chrome():
    places = [os.environ.get("CHROME_PATH")]
    places += [shutil.which(n) for n in ("chrome", "google-chrome", "chromium")]
    for base in ("ProgramFiles", "ProgramFiles(x86)", "LocalAppData"):
        root = os.environ.get(base)
        if root:
            places.append(str(Path(root, "Google/Chrome/Application/chrome.exe")))
            places.append(str(Path(root, "Microsoft/Edge/Application/msedge.exe")))
    return next((p for p in places if p and Path(p).exists()), None)


NODE = shutil.which("node")
CHROME = find_chrome()


@unittest.skipUnless(NODE and CHROME, "needs node and Chrome")
class HomeLayout(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
            done = subprocess.run(
                [
                    NODE,
                    str(TESTS / "home_layout.cjs"),
                    CHROME,
                    profile,
                    PAGE,
                    ",".join(FIT + PHONE + OTHER),
                ],
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=120,
            )
        if done.returncode != 0:
            raise RuntimeError(done.stderr)
        cls.out = json.loads(done.stdout)

    def each(self, names=FIT + PHONE + OTHER):
        for name in names:
            with self.subTest(size=name):
                yield self.out["sizes"][name]

    def test_strip_ends_at_the_window_bottom_on_a_desktop(self):
        for m in self.each(FIT + ("900x600", "2560x600", "2560x1440")):
            self.assertAlmostEqual(m["filmBottom"], m["height"], delta=0.5)

    def test_strip_is_whole_in_the_first_screen_on_a_phone(self):
        for m in self.each(PHONE + ("360x740",)):
            self.assertLessEqual(m["filmBottom"], m["height"])
            self.assertGreaterEqual(m["photo"][1], 130)

    def test_no_sideways_overflow(self):
        for m in self.each():
            self.assertLessEqual(m["overflow"], 0)

    def test_next_section_follows_without_an_empty_band(self):
        for m in self.each():
            self.assertAlmostEqual(m["nextTop"], m["filmBottom"], delta=0.5)

    def test_low_window_flows_with_the_fixed_photo(self):
        m = self.out["sizes"]["1280x560"]
        self.assertEqual(m["photo"], [450, 300])
        self.assertGreater(m["filmBottom"], m["height"])

    def test_header_height(self):
        for m in self.each(FIT):
            want = min(88, max(64, m["height"] * 0.1))
            self.assertAlmostEqual(m["header"], want, delta=0.5)

    def test_year_board_lines_up_with_button_and_menu(self):
        for m in self.each(FIT + ("900x600",)):
            self.assertAlmostEqual(m["yearsBottom"], m["buttonBottom"], delta=0.5)
            self.assertAlmostEqual(m["yearsRight"], m["menuRight"], delta=0.5)
            self.assertTrue(m["titleAboveButton"])

    def test_photos_are_3_to_2(self):
        for m in self.each():
            self.assertAlmostEqual(m["photo"][0] / m["photo"][1], 1.5, delta=0.02)

    def test_loop_end_looks_like_its_start(self):
        for m in self.each():
            start, end = m["start"], m["end"]
            self.assertEqual([s for _, s in start], [s for _, s in end])
            for (a, _), (b, _) in zip(start, end):
                self.assertAlmostEqual(a, b, delta=0.25)

    def test_no_photo_in_view_waits_for_its_load(self):
        for m in self.each():
            self.assertEqual(m["missing"], 0)

    def test_first_load_is_what_is_in_view_then_two_frames_ahead(self):
        phone, desktop = self.out["load"]["390"], self.out["load"]["1536"]
        # Every photo fills its three frames together.
        self.assertEqual(len(phone["first"]), 2 * 3)
        self.assertEqual(set(phone["first"]), {"sidney", "ny"})
        self.assertEqual(len(set(phone["later"])), 4)
        self.assertLessEqual(len(set(desktop["first"])), 5)
        self.assertEqual(
            len(set(desktop["later"])), len(set(desktop["first"])) + 2
        )

    def test_strip_reaches_past_the_window_at_the_loop_end(self):
        for m in self.each():
            self.assertGreaterEqual(m["stripRight"], m["width"])

    def test_reduced_motion_stops_the_strip(self):
        self.assertEqual(self.out["reducedAnimations"], 0)


if __name__ == "__main__":
    unittest.main()
