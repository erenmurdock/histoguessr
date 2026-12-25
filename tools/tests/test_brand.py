"""A12.5: the product is called PastPin wherever a player can read it.

Technical names stay as they are: the Dart package, `HistoGuessrApp`, the
`histoguessr.*.v1` storage keys, Supabase / R2 names, repository folders.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OPS = ROOT / "supabase" / "ops" / "a12_5_rename_source_credit.sql"

ALLOWED = re.compile(
    r"package:histoguessr/|histoguessr\.[a-z_]+\.v1|_?HistoGuessrApp(?:State)?\b"
)


def visible_files() -> list[Path]:
    lib = ROOT / "app" / "lib"
    files = [
        p
        for ext in ("*.dart", "*.arb")
        for p in lib.rglob(ext)
        if (lib / "dev") not in p.parents
    ]
    web = ROOT / "app" / "web"
    files += [web / "index.html", web / "manifest.json"]
    landing = ROOT / "landing"
    files += [
        p
        for p in landing.iterdir()
        if p.suffix in (".html", ".js", ".css", ".svg", ".txt", ".xml")
    ]
    return files


class Brand(unittest.TestCase):
    def test_no_old_name_where_players_can_read_it(self):
        files = visible_files()
        self.assertGreater(len(files), 100)
        for path in files:
            text = ALLOWED.sub("", path.read_text(encoding="utf-8"))
            found = re.findall(r".*histoguessr.*", text, re.I)
            self.assertEqual(found, [], path.relative_to(ROOT).as_posix())

    def test_authenticator_name(self):
        gateway = ROOT / "app" / "lib" / "core" / "auth" / "auth_gateway.dart"
        text = gateway.read_text(encoding="utf-8")
        self.assertIn("friendlyName: 'PastPin admin'", text)
        self.assertIn("issuer: 'PastPin'", text)


class SourceCreditSql(unittest.TestCase):
    """The hand-run rename touches three text columns in one transaction."""

    def setUp(self):
        lines = OPS.read_text(encoding="utf-8").splitlines()
        self.sql = "\n".join(ln for ln in lines if not ln.startswith("--"))

    def test_one_transaction_with_one_update(self):
        self.assertEqual(re.findall(r"^(begin|commit);$", self.sql, re.M), ["begin", "commit"])
        body = self.sql[self.sql.index("begin;") : self.sql.index("commit;")]
        self.assertEqual(len(re.findall(r"\bupdate\b", self.sql)), 1)
        self.assertIn("update public.image_answers", body)
        self.assertEqual(
            re.findall(r"(\w+) = regexp_replace\((\w+), 'histoguessr', 'PastPin', 'gi'\)", body),
            [("author", "author"), ("source_name", "source_name"), ("ai_model", "ai_model")],
        )
        self.assertNotRegex(self.sql, r"(?i)\b(insert|delete|alter|drop|truncate|disable)\b")

    def test_queries_show_counts_only(self):
        for select in re.findall(r"^select (.*)$", self.sql, re.M):
            self.assertRegex(select, r"^(c\.column_name, )?count\(\*\)")


if __name__ == "__main__":
    unittest.main()
