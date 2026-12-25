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
console.log(JSON.stringify({
  years: core.YEARS,
  changed: [core.changed('1930', '1989'), core.changed('1905', '1905')],
  normal: run(false, false, 6),
  first: run(false, false, 1),
  reduced: run(true, false, 2),
  hidden: run(false, true, 2),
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

    def test_html_starts_with_the_first_year(self) -> None:
        html = (LANDING / "index.html").read_text(encoding="utf-8")
        board = html[html.index('id="years"'):][:900]
        digits = "".join(c for c in re.sub(r"<[^>]*>", "", board[board.index(">") + 1:]) if c.isdigit())
        self.assertTrue(digits.startswith(self.out["years"][0]), digits)


if __name__ == "__main__":
    unittest.main()
