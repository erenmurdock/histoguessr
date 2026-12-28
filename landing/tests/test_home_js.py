"""Tests of the mini game page (/nasil-oynanir)'s pure core (landing/home.js, A12.4a):
the year score, the verdicts, the Istanbul countdown, the action lock and the
photo loader. Runs home.js in Node (no browser, no network); skipped when
`node` is not installed.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s landing/tests -v
"""

from __future__ import annotations

import json
import math
import shutil
import subprocess
import unittest
from datetime import datetime, timezone
from pathlib import Path

LANDING = Path(__file__).resolve().parents[1]
HOME_JS = LANDING / "home.js"
NODE = shutil.which("node")

# The checks run in one Node process; each prints one JSON value per line.
SCRIPT = r"""
const core = require(process.argv[1]);
const out = {};
out.k = [1973, 2026, 2020, 1900, 1930].map(core.scoreK);
out.scores = [
  [1973, 1968], [1973, 1973], [1973, 1950], [1973, 1900], [1930, 1950],
  [2026, 2025], [1973, 1978],
].map(([a, g]) => core.roundScore(a, g));
out.verdicts = [0, 1, 3, 4, 12, 13, 70].map(core.verdict);
out.diffs = [0, 1, 5].map(core.diffText);
out.thousands = [0, 999, 1000, 1839, 5000, 36844, 1234567].map(core.formatThousands);
out.locked = [
  [null, 0], [1000, 1000], [1000, 1599], [1000, 1600], [1000, 5000],
].map(([s, n]) => core.actionsLocked(s, n));
const ms = JSON.parse(process.argv[2]);
out.intl = ms.map((t) => core.secondsToIstanbulMidnight(t));
out.fallback = ms.map((t) => core.secondsToIstanbulMidnight(t, false));
out.countdown = [86400, 34875, 3600, 61, 1].map(core.formatCountdown);
out.labels = [86400, 34875, 3600, 61, 59].map(core.countdownLabel);
out.lock = core.ACTION_LOCK_MS;

// Photo loader with a fake Image: decode resolves, rejects, or never ends.
function fakeImage(mode) {
  return function () {
    this.decode = () => mode === 'ok' ? Promise.resolve()
      : mode === 'error' ? Promise.reject(new Error('x'))
      : new Promise(() => {});
  };
}
function onloadImage(ok) {
  return function () {
    const self = this;
    Object.defineProperty(this, 'src', { set(v) {
      self._src = v;
      setTimeout(() => (ok ? self.onload() : self.onerror(new Error('y'))), 0);
    }, get() { return self._src; } });
  };
}
const quick = (fn, ms) => setTimeout(fn, 5);
const settle = (p) => p.then((img) => 'ok:' + img.src, (e) => 'err:' + e.message);
Promise.all([
  settle(core.loadPhoto(fakeImage('ok'), 'home/sidney-800.webp', 1000)),
  settle(core.loadPhoto(fakeImage('error'), 'home/sidney-800.webp', 1000)),
  settle(core.loadPhoto(fakeImage('hang'), 'home/sidney-800.webp', 1000, quick)),
  settle(core.loadPhoto(onloadImage(true), 'home/a.webp', 1000)),
  settle(core.loadPhoto(onloadImage(false), 'home/a.webp', 1000)),
]).then((loads) => {
  out.loads = loads;
  console.log(JSON.stringify(out));
  process.exit(0);
});
"""


def utc_ms(*args: int) -> int:
    return int(datetime(*args, tzinfo=timezone.utc).timestamp() * 1000)


# (UTC instant, seconds left until 00:00 in Istanbul). Turkey is UTC+3 all
# year (no summer time since 2016): 21:00 UTC is midnight there.
MIDNIGHT_CASES = [
    (utc_ms(2026, 12, 24, 20, 0, 0), 3600),
    (utc_ms(2026, 12, 24, 21, 0, 0), 86400),
    (utc_ms(2026, 12, 24, 20, 59, 59), 1),
    (utc_ms(2026, 12, 24, 21, 0, 1), 86399),
    (utc_ms(2026, 12, 25, 11, 18, 45), 34875),
    # Summer and winter give the same offset.
    (utc_ms(2026, 7, 1, 20, 0, 0), 3600),
    (utc_ms(2026, 3, 29, 20, 30, 0), 1800),
]


def js_round(x: float) -> int:
    return math.floor(x + 0.5)


def expected_score(answer: int, guess: int) -> int:
    k = max(12.0, (2026 - answer) * 0.10)
    return js_round(5000 * math.exp(-((abs(guess - answer) / k) ** 1.5)))


@unittest.skipUnless(NODE, "node is not installed")
class HomeScriptCore(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        stamps = json.dumps([t for t, _ in MIDNIGHT_CASES])
        done = subprocess.run(
            [NODE, "-e", SCRIPT, str(HOME_JS), stamps],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=60,
            check=True,
        )
        cls.out = json.loads(done.stdout.strip().splitlines()[-1])

    def test_k_has_a_floor_of_12_and_grows_with_age(self):
        # 1973: 53 * 0.10 = 5.3 -> 12; 1930: 96 * 0.10 = 9.6 -> 12;
        # 1900: 126 * 0.10 = 12.6 (older photos are scored more leniently).
        k = self.out["k"]
        self.assertEqual(k[0], 12)
        self.assertEqual(k[1], 12)
        self.assertEqual(k[2], 12)
        self.assertAlmostEqual(k[3], 12.6)
        self.assertEqual(k[4], 12)

    def test_scores_match_the_game_formula(self):
        pairs = [(1973, 1968), (1973, 1973), (1973, 1950), (1973, 1900),
                 (1930, 1950), (2026, 2025), (1973, 1978)]
        self.assertEqual(self.out["scores"], [expected_score(a, g) for a, g in pairs])
        # Answer 1973, guess 1968: 5 years off -> 3.821 points (A3.5 curve).
        self.assertEqual(self.out["scores"][0], 3821)
        self.assertEqual(self.out["scores"][1], 5000)
        # Off by the same amount either way.
        self.assertEqual(self.out["scores"][0], self.out["scores"][6])

    def test_verdict_thresholds(self):
        self.assertEqual(
            self.out["verdicts"],
            [
                "Tam isabet!",
                "Çok yaklaştın!",
                "Çok yaklaştın!",
                "Fena değil.",
                "Fena değil.",
                "Zor kareydi. Oyunda ipuçların da var.",
                "Zor kareydi. Oyunda ipuçların da var.",
            ],
        )
        self.assertEqual(self.out["diffs"], ["Fark yok", "1 yıl fark", "5 yıl fark"])

    def test_thousands_separator(self):
        self.assertEqual(
            self.out["thousands"],
            ["0", "999", "1.000", "1.839", "5.000", "36.844", "1.234.567"],
        )

    def test_result_actions_are_locked_for_600_ms(self):
        self.assertEqual(self.out["lock"], 600)
        self.assertEqual(self.out["locked"], [False, True, True, False, False])

    def test_countdown_to_istanbul_midnight(self):
        expected = [left for _, left in MIDNIGHT_CASES]
        self.assertEqual(self.out["intl"], expected)
        # Without time zone data in Intl: the fixed UTC+3 fallback agrees.
        self.assertEqual(self.out["fallback"], expected)

    def test_countdown_text(self):
        self.assertEqual(
            self.out["countdown"],
            ["24:00:00", "09:41:15", "01:00:00", "00:01:01", "00:00:01"],
        )
        self.assertEqual(
            self.out["labels"],
            [
                "Sonraki oyuna 24 saat kaldı",
                "Sonraki oyuna 9 saat 41 dakika kaldı",
                "Sonraki oyuna 1 saat kaldı",
                "Sonraki oyuna 1 dakika kaldı",
                "Sonraki oyuna 0 dakika kaldı",
            ],
        )

    def test_photo_loader_waits_for_decode_and_reports_failures(self):
        self.assertEqual(
            self.out["loads"],
            [
                "ok:home/sidney-800.webp",
                "err:x",
                "err:timeout",
                "ok:home/a.webp",
                "err:y",
            ],
        )


if __name__ == "__main__":
    unittest.main()
