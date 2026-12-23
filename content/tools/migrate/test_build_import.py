"""Network-free tests for build_import.py (A10.3d). Fake data only."""

import argparse
import copy
import csv
import io
import json
import re
import tempfile
import unittest
from decimal import Decimal
from pathlib import Path

import build_import as bi

SECRET = "GIZLI-CEVAP-ISTANBUL-1453"


def make_entry(n, kind="real"):
    image_id = f"{n:08x}-0000-4000-8000-000000000000"
    image = {
        "id": image_id, "kind": kind, "status": "published", "era_id": "early_modern",
        "region_id": "turkey", "country_code": "TR", "storage_key": f"{n:032x}.webp",
        "width": 1600, "height": 1067, "internal_title": f"Başlık {n} {SECRET}",
        "ai_check_clothing": kind == "ai", "ai_check_architecture": kind == "ai",
        "ai_check_objects_text": kind == "ai",
        "created_at": "2026-11-20T10:00:00.123456+00:00",
        "updated_at": "2026-11-21T10:00:00+00:00", "revision": 3, "archived_at": None,
    }
    answer = {
        "image_id": image_id, "kind": kind, "year_min": 1450, "year_max": 1455,
        "lat": Decimal("41.00823456789"), "lng": Decimal("28.97835"),
        "acceptance_radius_km": 25,
        "location_label_tr": f"İstanbul {SECRET}", "location_label_en": "Istanbul",
        "result_title_tr": "Kuşatma", "result_title_en": "Siege",
        "source_url": "https://example.org/x" if kind == "real" else None,
        "author": "Yazar" if kind == "real" else None,
        "license": "CC BY-SA 4.0" if kind == "real" else None,
        "ai_model": "model-x" if kind == "ai" else None,
        "ai_prompt": f"prompt {SECRET}" if kind == "ai" else None,
        "ai_generated_on": "2026-11-01" if kind == "ai" else None,
        "created_at": "2026-11-20T10:00:00+00:00", "updated_at": "2026-11-20T10:00:00+00:00",
        "story_tr": "Hikâye", "story_en": None, "story_source_url": None,
        "source_name": None, "theme_tags": ["siege", "city_walls"],
    }
    hints = [{"position": p, "title_tr": f"İpucu {p}", "title_en": f"Hint {p}",
              "body_tr": f"Gövde {p}", "body_en": f"Body {p}"} for p in (3, 1, 2)]
    return {"image": image, "answer": answer, "hints": hints}


def make_export(entries):
    return {"format": bi.FORMAT, "count": len(entries), "images": entries}


def to_json(obj):
    return json.dumps(obj, default=lambda d: float(d) if isinstance(d, Decimal) else str(d),
                      ensure_ascii=False)


def to_json_exact(obj):
    """JSON with Decimals written verbatim (as Postgres does)."""
    text = json.dumps(obj, default=lambda d: f"@@{d}@@", ensure_ascii=False)
    return re.sub(r'"@@([^@]+)@@"', r"\1", text)


def as_csv(obj):
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(["export"])
    w.writerow([to_json_exact(obj)])
    return buf.getvalue()


class Reading(unittest.TestCase):
    def test_csv_and_json_both_parse_with_exact_decimals(self):
        data = make_export([make_entry(1)])
        for text in (as_csv(data), "﻿" + as_csv(data), to_json_exact(data)):
            parsed = bi.parse_export_text(text)
            lat = parsed["images"][0]["answer"]["lat"]
            self.assertIsInstance(lat, Decimal)
            self.assertEqual(str(lat), "41.00823456789")

    def test_truncated_or_wrong_files_fail(self):
        good = as_csv(make_export([make_entry(1)]))
        cases = ["", "a,b\n1,2\n", good[: len(good) // 2] + '"\n', "export\n", '{"format": NaN}']
        for text in cases:
            with self.subTest(text=text[:20]):
                with self.assertRaises(bi.BuildError):
                    bi.parse_export_text(text)

    def test_error_messages_never_contain_values(self):
        bad = make_entry(1)
        bad["answer"]["lat"] = SECRET
        with self.assertRaises(bi.BuildError) as cm:
            bi.validate_export(make_export([bad]))
        self.assertNotIn(SECRET, str(cm.exception))
        self.assertIn("lat", str(cm.exception))


class SupabaseCsv(unittest.TestCase):
    """The SQL Editor "Download CSV" shape: header `export`, one quoted cell
    with doubled inner quotes, CRLF, no BOM; the real cell is ~220 KB."""

    def big_export(self, n=101):
        entries = []
        for i in range(1, n + 1):
            e = make_entry(i, "ai" if i % 2 else "real")
            e["answer"]["story_tr"] = ("Uzun \"hikâye\", virgül; " * 40)[:1990]
            entries.append(e)
        return make_export(entries)

    def supabase_csv(self, data):
        cell = to_json_exact(data)
        return "export\r\n" + '"' + cell.replace('"', '""') + '"' + "\r\n"

    def test_cell_larger_than_csv_default_limit(self):
        data = self.big_export()
        text = self.supabase_csv(data)
        self.assertGreater(len(text), 131072 * 2)
        self.assertGreater(len(to_json_exact(data)), csv.field_size_limit())
        parsed = bi.parse_export_text(text)
        self.assertEqual(len(bi.validate_export(parsed, expect=101)), 101)
        # the global csv limit is restored
        self.assertEqual(csv.field_size_limit(), 131072)

    def test_run_end_to_end_with_large_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "content" / "_local"
            out_dir = root / "out"
            out_dir.mkdir(parents=True)
            export = out_dir / "a10_3d_export.csv"
            export.write_bytes(self.supabase_csv(self.big_export()).encode("utf-8"))
            args = argparse.Namespace(export=str(export), expect=101, out_dir=str(out_dir), force=False)
            lines = []
            self.assertEqual(bi.run(args, out=lines.append, local_root=root), 0)
            self.assertIn("101 görsel", "\n".join(lines))

    def assert_message(self, text, *parts):
        with self.assertRaises(bi.BuildError) as cm:
            bi.parse_export_text(text)
        for part in parts:
            self.assertIn(part, str(cm.exception))
        self.assertNotIn(SECRET, str(cm.exception))

    def test_specific_messages(self):
        cell = to_json_exact(make_export([make_entry(1)]))
        quoted = '"' + cell.replace('"', '""') + '"'
        self.assert_message("storage_key\r\n" + K_CSV, "'export' sütunu yok")
        self.assert_message("export,x\r\n" + quoted + ",1\r\n", "Başlıkta 2 sütun")
        self.assert_message("export\r\n" + quoted + "\r\n" + quoted + "\r\n", "2 veri satırı")
        self.assert_message("export\r\n" + quoted + ",extra\r\n", "2 alan")
        self.assert_message("export\r\n" + '"' + cell[:500].replace('"', '""') + '"\r\n',
                            "JSON ayrıştırılamadı", "/ 500")
        data = make_export([make_entry(1)])
        data["internal_title"] = SECRET
        self.assert_message(to_json_exact(data), "bilinmeyen anahtar: internal_title")
        data = make_export([make_entry(1)])
        data[SECRET] = 1
        self.assert_message(to_json_exact(data), "bilinmeyen anahtar: <?>")

    def test_count_mismatch_message(self):
        data = make_export([make_entry(1)])
        data["count"] = 2
        with self.assertRaises(bi.BuildError) as cm:
            bi.validate_export(data)
        self.assertIn("count uyuşmuyor", str(cm.exception))

    def test_main_messages(self):
        import contextlib
        with tempfile.TemporaryDirectory() as tmp:
            bad = Path(tmp) / "x.csv"
            bad.write_bytes(b"export\r\n\xff\xfe" + SECRET.encode())
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                self.assertEqual(bi.main(["--export", str(bad)]), 2)
            self.assertIn("UTF-8 değil", err.getvalue())
            self.assertNotIn(SECRET, err.getvalue())

            good = Path(tmp) / "y.csv"
            good.write_text(as_csv(make_export([make_entry(1)])), encoding="utf-8")
            err = io.StringIO()
            original = bi.validate_export
            bi.validate_export = lambda *a, **k: (_ for _ in ()).throw(RuntimeError(SECRET))
            try:
                with contextlib.redirect_stderr(err):
                    self.assertEqual(bi.main(["--export", str(good), "--out-dir", tmp]), 1)
            finally:
                bi.validate_export = original
            self.assertIn("beklenmeyen hata (builtins.RuntimeError)", err.getvalue())
            self.assertNotIn(SECRET, err.getvalue())


K_CSV = "a" * 32 + ".webp\r\n"


class Validation(unittest.TestCase):
    def assert_rejects(self, mutate, expect=None):
        entries = [make_entry(1), make_entry(2, "ai")]
        mutate(entries)
        with self.assertRaises(bi.BuildError) as cm:
            bi.validate_export(make_export(entries), expect=expect)
        self.assertNotIn(SECRET, str(cm.exception))
        return str(cm.exception)

    def test_valid_export_passes(self):
        images = bi.validate_export(make_export([make_entry(1), make_entry(2, "ai")]), expect=2)
        self.assertEqual(len(images), 2)

    def test_rejections(self):
        cases = {
            "seed": lambda e: e[0]["image"].update(id="a3400000-0000-4000-8000-000000000001"),
            "draft": lambda e: e[0]["image"].update(status="draft"),
            "archived": lambda e: e[0]["image"].update(archived_at="2026-11-20T10:00:00+00:00"),
            "bad key": lambda e: e[0]["image"].update(storage_key="istanbul_1453.webp"),
            "no answer": lambda e: e[0].update(answer=None),
            "two hints": lambda e: e[0]["hints"].pop(),
            "hint positions": lambda e: e[0]["hints"][0].update(position=4),
            "extra column": lambda e: e[0]["image"].update(new_column=1),
            "missing column": lambda e: e[0]["answer"].pop("story_tr"),
            "answer other image": lambda e: e[0]["answer"].update(image_id=e[1]["image"]["id"]),
            "kind mismatch": lambda e: e[0]["answer"].update(kind="ai"),
            "duplicate id": lambda e: e[1]["image"].update(id=e[0]["image"]["id"]),
            "duplicate key": lambda e: e[1]["image"].update(storage_key=e[0]["image"]["storage_key"]),
            "bool year": lambda e: e[0]["answer"].update(year_min=True),
            "nul char": lambda e: e[0]["answer"].update(result_title_tr="a\x00b"),
            "bad tag": lambda e: e[0]["answer"].update(theme_tags=["Bad Tag"]),
            "bad date": lambda e: e[1]["answer"].update(ai_generated_on="dün"),
            "bad era": lambda e: e[0]["image"].update(era_id="x'; drop table images; --"),
        }
        for name, mutate in cases.items():
            with self.subTest(name):
                self.assert_rejects(mutate)

    def test_schema_drift_names_columns(self):
        msg = self.assert_rejects(lambda e: e[0]["image"].update(new_column=1))
        self.assertIn("new_column", msg)

    def test_count_and_expect(self):
        data = make_export([make_entry(1)])
        data["count"] = 2
        with self.assertRaises(bi.BuildError):
            bi.validate_export(data)
        with self.assertRaises(bi.BuildError):
            bi.validate_export(make_export([make_entry(1)]), expect=101)
        with self.assertRaises(bi.BuildError):
            bi.validate_export(make_export([]))
        data = make_export([make_entry(1)])
        data["format"] = "other"
        with self.assertRaises(bi.BuildError):
            bi.validate_export(data)


class Sql(unittest.TestCase):
    def setUp(self):
        self.entries = [make_entry(1), make_entry(2, "ai")]
        self.sql = bi.build_import_sql(self.entries, "2026-12-23 10:00 UTC")

    def statements_outside_do(self):
        body = re.sub(r"\$a10_3d\$.*?\$a10_3d\$", "", self.sql, flags=re.S)
        lines = [l for l in body.splitlines() if l.strip() and not l.lstrip().startswith("--")]
        return lines

    def test_structure(self):
        lines = self.statements_outside_do()
        self.assertEqual(lines[0], "begin;")
        self.assertEqual(lines[-1], "commit;")
        self.assertEqual(self.sql.count("begin;"), 1)
        self.assertEqual(self.sql.count("commit;"), 1)
        for table in ("public.images", "public.image_answers", "public.image_hints"):
            self.assertEqual(self.sql.count(f"insert into {table} ("), 1, table)
        self.assertIn("perform private.write_system_audit('image.import'", self.sql)
        self.assertIn("if v_total <> 2 then", self.sql)
        self.assertIn("'published'", self.sql)
        # only newly inserted images get answers and hints
        self.assertEqual(self.sql.count("join _a10_3d_new n"), 2)
        self.assertIn("where not exists (select 1 from public.images i where i.id = t.id)", self.sql)

    def test_audit_detail_has_counts_only(self):
        audit = self.sql[self.sql.index("write_system_audit"):]
        audit = audit[: audit.index(";")]
        self.assertNotIn("id::text", audit)
        self.assertNotIn(SECRET, audit)
        self.assertIn("'images', v_new", audit)

    def test_rows(self):
        def block(table):
            start = self.sql.index(f"insert into {table} values\n") + len(f"insert into {table} values\n")
            return self.sql[start: self.sql.index(";\n", start)]
        self.assertEqual(block("_a10_3d_images").count("\n  (") + 1, 2)
        self.assertEqual(block("_a10_3d_answers").count("\n  (") + 1, 2)
        hints = block("_a10_3d_hints")
        self.assertEqual(hints.count("\n  (") + 1, 6)
        # hint rows sorted by position
        first = [l for l in hints.splitlines() if self.entries[0]["image"]["id"] in l]
        self.assertEqual([re.search(r"::uuid, (\d)", l).group(1) for l in first], ["1", "2", "3"])

    def test_values_exact_and_typed(self):
        self.assertIn("41.00823456789::double precision", self.sql)
        self.assertIn("25::double precision", self.sql)
        self.assertIn("'2026-11-20T10:00:00.123456+00:00'::timestamptz", self.sql)
        self.assertIn("'2026-11-01'::date", self.sql)
        self.assertIn("array['siege', 'city_walls']::text[]", self.sql)
        self.assertIn("'real'::public.image_kind", self.sql)

    def test_quoting(self):
        e = make_entry(3)
        e["answer"]["story_tr"] = "O'nun \\ hikâyesi\nikinci satır; $a10_3d$ -- değil"
        e["answer"]["theme_tags"] = []
        sql = bi.build_import_sql([e], "t")
        self.assertIn("'O''nun \\ hikâyesi\nikinci satır; $a10_3d$ -- değil'", sql)
        self.assertIn("'{}'::text[]", sql)
        # the DO block body is fixed text: data never sits inside the dollar quote
        do_body = sql[sql.index("do $a10_3d$"):]
        self.assertNotIn("hikâyesi", do_body)

    def test_nulls(self):
        e = make_entry(4)
        sql = bi.build_import_sql([e], "t")
        row = [l for l in sql.splitlines() if l.startswith("  (") and "'İstanbul" in l][0]
        # real photo: ai_model, ai_prompt, ai_generated_on, story_en, story_source_url, source_name
        self.assertEqual(row.count("null"), 6)

    def test_rollback_ids_only(self):
        sql = bi.build_rollback_sql(self.entries, "t")
        self.assertNotIn(SECRET, sql)
        self.assertNotIn("storage_key", sql.split("begin;")[1])
        for e in self.entries:
            self.assertIn(f"'{e['image']['id']}'::uuid", sql)
        self.assertIn("public.rounds", sql)
        self.assertIn("public.daily_challenge_images", sql)
        self.assertIn("'image.create'", sql)
        self.assertIn("'image.import_rollback'", sql)
        self.assertTrue(sql.rstrip().endswith("commit;"))

    def test_keys(self):
        text = bi.build_keys_text(self.entries)
        self.assertEqual(text.splitlines(), ["storage_key"] + [e["image"]["storage_key"] for e in self.entries])


class Outputs(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / "content" / "_local"
        self.out_dir = self.root / "out"
        self.out_dir.mkdir(parents=True)
        self.export = self.out_dir / "a10_3d_export.csv"
        self.export.write_text(as_csv(make_export([make_entry(1), make_entry(2, "ai")])), encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def args(self, **kw):
        base = {"export": str(self.export), "expect": None, "out_dir": str(self.out_dir), "force": False}
        base.update(kw)
        return argparse.Namespace(**base)

    def test_run_writes_files_and_prints_no_values(self):
        lines = []
        code = bi.run(self.args(expect=2), out=lines.append, local_root=self.root)
        self.assertEqual(code, 0)
        printed = "\n".join(lines)
        self.assertNotIn(SECRET, printed)
        self.assertIn("2 görsel (real 1, ai 1)", printed)
        for name in (bi.IMPORT_NAME, bi.KEYS_NAME, bi.ROLLBACK_NAME):
            path = self.out_dir / name
            self.assertTrue(path.is_file(), name)
            self.assertFalse(path.read_bytes().startswith(b"\xef\xbb\xbf"))
            self.assertNotIn(b"\r\n", path.read_bytes())
        self.assertIn(SECRET, (self.out_dir / bi.IMPORT_NAME).read_text(encoding="utf-8"))
        self.assertNotIn(SECRET, (self.out_dir / bi.KEYS_NAME).read_text(encoding="utf-8"))
        self.assertNotIn(SECRET, (self.out_dir / bi.ROLLBACK_NAME).read_text(encoding="utf-8"))

    def test_no_overwrite_without_force(self):
        bi.run(self.args(), out=lambda *_: None, local_root=self.root)
        with self.assertRaises(bi.BuildError):
            bi.run(self.args(), out=lambda *_: None, local_root=self.root)
        self.assertEqual(bi.run(self.args(force=True), out=lambda *_: None, local_root=self.root), 0)

    def test_out_dir_must_be_under_local(self):
        outside = Path(self.tmp.name) / "elsewhere"
        with self.assertRaises(bi.BuildError):
            bi.run(self.args(out_dir=str(outside)), out=lambda *_: None, local_root=self.root)
        sneaky = self.root / ".." / "leak"
        with self.assertRaises(bi.BuildError):
            bi.run(self.args(out_dir=str(sneaky)), out=lambda *_: None, local_root=self.root)
        self.assertFalse(outside.exists())

    def test_default_out_dir_is_git_ignored_local(self):
        self.assertEqual(bi.DEFAULT_OUT_DIR, bi.REPO_ROOT / "content" / "_local" / "out")
        gitignore = (bi.REPO_ROOT / ".gitignore").read_text(encoding="utf-8").splitlines()
        self.assertIn("content/_local/", gitignore)

    def test_main_exit_code_and_stderr(self):
        import contextlib
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = bi.main(["--export", str(self.out_dir / "missing.csv")])
        self.assertEqual(code, 2)
        self.assertIn("HATA", err.getvalue())


class ExportQuery(unittest.TestCase):
    """The dev export query matches what build_import.py expects."""

    def setUp(self):
        self.sql = (Path(bi.__file__).parent / "sql" / "a10_3d_dev_export.sql").read_text(encoding="utf-8")

    def test_filters_and_shape(self):
        self.assertIn(f"'format', '{bi.FORMAT}'", self.sql)
        self.assertIn("i.status = 'published'", self.sql)
        self.assertIn("i.archived_at is null", self.sql)
        self.assertIn("not like 'a3400000-0000-4000-8000-0000000000__'", self.sql)
        for key in bi.HINT_KEYS:
            self.assertIn(f"'{key}', h.{key}", self.sql)
        self.assertIn("to_jsonb(i)", self.sql)
        self.assertIn("to_jsonb(a)", self.sql)
        code = "\n".join(l for l in self.sql.splitlines() if not l.lstrip().startswith("--")).lower()
        for word in ("insert", "update", "delete", "truncate", "alter", "drop", "create"):
            self.assertNotRegex(code, rf"\b{word}\b", word)

    def test_schema_key_sets_match_migrations(self):
        """IMAGE_KEYS / ANSWER_KEYS = the columns created by the migrations."""
        mig = bi.REPO_ROOT / "supabase" / "migrations"
        text = "".join(p.read_text(encoding="utf-8") for p in sorted(mig.glob("*.sql")))

        def columns(table):
            m = re.search(rf"create table public\.{table} \((.*?)\n\);", text, flags=re.S)
            cols = set()
            for line in m.group(1).splitlines():
                m1 = re.match(r"^  ([a-z_]+) ", line)  # column lines; continuations are indented deeper
                if m1 and m1.group(1) != "constraint":
                    cols.add(m1.group(1))
            for m2 in re.finditer(rf"alter table public\.{table}\b(.*?);", text, flags=re.S):
                cols.update(re.findall(r"add column ([a-z_]+)", m2.group(1)))
                cols.difference_update(re.findall(r"drop column ([a-z_]+)", m2.group(1)))
            return cols

        self.assertEqual(columns("images"), set(bi.IMAGE_KEYS))
        self.assertEqual(columns("image_answers"), set(bi.ANSWER_KEYS))
        self.assertEqual(columns("image_hints") - {"image_id", "created_at", "updated_at"}, set(bi.HINT_KEYS))


if __name__ == "__main__":
    unittest.main()
