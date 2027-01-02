"""Tests of the home page year board (landing/years.js, A12.4b). Runs the
script in Node with a fake document and clock; skipped without `node`.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s landing/tests -v
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

LANDING = Path(__file__).resolve().parents[1]
YEARS_JS = LANDING / "years.js"
NODE = shutil.which("node")

SCRIPT = r"""
const core = require(process.argv[1]);
function run(reduced, hidden, ticks) {
  const digits = [...'1930'].map((d) => ({
    turns: 0,
    firstElementChild: { textContent: d },
    animate() { this.turns++; },
  }));
  let tick = null;
  let every = null;
  const doc = {
    hidden,
    getElementById: () => ({ querySelectorAll: () => digits }),
  };
  core.start(doc, {
    matchMedia: () => ({ matches: reduced }),
    setInterval: (f, ms) => { tick = f; every = ms; },
  });
  const seen = [];
  for (let i = 0; i < ticks; i++) {
    tick();
    seen.push(digits.map((d) => d.firstElementChild.textContent).join(''));
  }
  return { seen, every, turns: digits.map((d) => d.turns) };
}
function F(name, left) { return { name, left, right: left + 200 }; }
/* Six frames (three photos twice), 200 px each, in a 300 px window. */
function strip(reduced) {
  let shift = 0;
  const log = [];
  const boxes = ['a', 'b', 'c', 'a', 'b', 'c'].map((name, i) => ({
    firstElementChild: null,
    getAttribute: () => name,
    getBoundingClientRect: () => ({ left: i * 210 - shift, right: i * 210 + 200 - shift }),
    appendChild(img) { this.firstElementChild = img; log.push(name + i + ' ' + img.src); },
  }));
  const first = { sizes: '375px', src: 'home/a-800.webp' };
  boxes[0].firstElementChild = first;
  let tick = null;
  core.startStrip({
    hidden: false,
    querySelector: () => first,
    querySelectorAll: () => boxes,
    createElement: () => ({}),
  }, {
    innerWidth: 300,
    matchMedia: () => ({ matches: reduced }),
    addEventListener: () => {},
    setInterval: (f) => { tick = f; },
  });
  const start = log.length;
  tick();
  tick();
  return { log, start, sizes: boxes[1].firstElementChild.sizes, srcset: boxes[1].firstElementChild.srcset };
}
console.log(JSON.stringify({
  years: core.YEARS,
  changed: [core.changed('1930', '1989'), core.changed('1905', '1905')],
  normal: run(false, false, 6),
  first: run(false, false, 1),
  reduced: run(true, false, 2),
  hidden: run(false, true, 2),
  strip: strip(false),
  stripStill: strip(true),
  wanted: [
    // Twice in view: once. Left of the window and loaded ones: not.
    core.wanted([F('a', -300), F('b', -100), F('c', 110), F('b', 320)], 400, {}, 2),
    core.wanted([F('a', 0), F('b', 210), F('c', 420), F('d', 630)], 400, { a: 1, b: 1 }, 2),
    core.wanted([F('a', 0), F('b', 210), F('c', 420), F('d', 630)], 400, { a: 1, b: 1, c: 1 }, 2),
    core.wanted([F('a', 0), F('d', 830)], 400, { a: 1 }, 2),
    core.wanted([F('a', 0), F('b', 420)], 400, { a: 1 }, 0),
  ],
}));
"""


@unittest.skipUnless(NODE, "node is not installed")
class YearsJs(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        done = subprocess.run(
            [NODE, "-e", SCRIPT, str(YEARS_JS)],
            capture_output=True, text=True, check=True, timeout=30,
        )
        cls.out = json.loads(done.stdout)

    def test_board_runs_through_the_years_and_starts_over(self) -> None:
        years = self.out["years"]
        self.assertEqual(self.out["normal"]["seen"], years[1:] + years[:2])
        self.assertEqual(self.out["normal"]["every"], 2600)

    def test_only_changed_digits_turn(self) -> None:
        self.assertEqual(self.out["changed"], [[2, 3], []])
        self.assertEqual(self.out["first"]["turns"], [0, 0, 1, 1])

    def test_stands_still_with_reduced_motion_or_in_a_hidden_tab(self) -> None:
        for case in ("reduced", "hidden"):
            self.assertEqual(self.out[case]["seen"], ["1930", "1930"])
            self.assertEqual(self.out[case]["turns"], [0, 0, 0, 0])

    def test_strip_loads_what_is_in_view_then_the_next_frames(self) -> None:
        strip = self.out["strip"]
        self.assertEqual(
            strip["log"],
            [
                "a3 home/a-800.webp",
                "b1 home/b-800.webp",
                "b4 home/b-800.webp",
                "c2 home/c-800.webp",
                "c5 home/c-800.webp",
            ],
        )
        self.assertEqual(strip["start"], 3)
        self.assertEqual(strip["sizes"], "375px")
        self.assertEqual(strip["srcset"], "home/b-800.webp 800w, home/b-1600.webp 1600w")

    def test_strip_loads_nothing_ahead_when_it_stands_still(self) -> None:
        self.assertEqual(len(self.out["stripStill"]["log"]), 3)

    def test_wanted_photos(self) -> None:
        self.assertEqual(self.out["wanted"], [["b", "c"], ["c"], ["d"], [], []])

    def test_html_starts_with_the_first_year(self) -> None:
        html = (LANDING / "index.html").read_text(encoding="utf-8")
        board = html[html.index('id="years"'):][:900]
        digits = "".join(c for c in re.sub(r"<[^>]*>", "", board[board.index(">") + 1:]) if c.isdigit())
        self.assertTrue(digits.startswith(self.out["years"][0]), digits)


if __name__ == "__main__":
    unittest.main()
