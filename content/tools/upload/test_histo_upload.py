"""Offline tests for histo_upload (no network; R2 client is a fake).

Run (from repo root): .venv\\Scripts\\python -m unittest discover -s content/tools/upload -v
"""

import csv
import io
import json
import re
import struct
import tempfile
import unittest
from pathlib import Path

from PIL import Image

import histo_upload as hu

SECRET = "TOPSECRET-key-9f3a"
SECRET_ID = "ACCESSID-77b1"


# ------------------------------------------------------------------ helpers
def base_row(**over):
    row = {c: "" for c in hu.COLUMNS}
    row.update(
        file="a.jpg", kind="real", era_id="medieval", region_id="europe", country_code="FR",
        internal_title="Test photo", year_min="1200", year_max="1250", lat="48.85", lng="2.35",
        acceptance_radius_km="5", location_label_tr="Paris", location_label_en="Paris",
        result_title_tr="Başlık", result_title_en="Title", source_url="https://example.org/x",
        author="Someone", license="CC BY 4.0",
    )
    for i in (1, 2, 3):
        for f in ("title", "body"):
            for l in ("tr", "en"):
                row[f"hint{i}_{f}_{l}"] = f"h{i} {f} {l}"
    row.update(over)
    return row


def jpeg_bytes(size=(1200, 900), mode="RGB", color=(120, 80, 40), **save):
    buf = io.BytesIO()
    Image.new(mode, size, color).save(buf, "JPEG", **save)
    return buf.getvalue()


def gps_exif(orientation=None):
    ex = Image.Exif()
    ex[0x010F] = "TestCam"
    ex[0x8825] = {1: "N", 2: (48.0, 51.0, 30.0), 3: "E", 4: (2.0, 21.0, 0.0)}
    if orientation:
        ex[0x0112] = orientation
    return ex


def write_inbox(root, rows, files):
    inbox = Path(root) / "inbox"
    inbox.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (inbox / name).write_bytes(data)
    with open(inbox / "images.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=hu.COLUMNS)
        w.writeheader()
        w.writerows(rows)
    return inbox


class FakeClient:
    def __init__(self, fail=False):
        self.calls = []
        self.fail = fail

    def put_object(self, **kw):
        if self.fail:
            raise RuntimeError(f"boom {SECRET} {SECRET_ID}")
        self.calls.append(kw)


def run_pipeline(inbox, client, dry_run=False, factory=None):
    out = io.StringIO()
    code, stats, sql = hu.run(
        inbox, dry_run=dry_run, client_factory=factory or (lambda: (client, "bucket")), stdout=out
    )
    return code, stats, sql, out.getvalue()


def minimal_rgb_matrix_profile(gamma_u8f8=0x0100):
    """Hand-built RGB matrix ICC profile: sRGB primaries, linear TRC (gamma 1.0)."""

    def s15(x):
        return struct.pack(">i", round(x * 65536))

    def xyz(x, y, z):
        return b"XYZ \0\0\0\0" + s15(x) + s15(y) + s15(z)

    curv = b"curv\0\0\0\0" + struct.pack(">I", 1) + struct.pack(">H", gamma_u8f8) + b"\0\0"
    text = b"Linear Test RGB\0"
    desc = b"desc\0\0\0\0" + struct.pack(">I", len(text)) + text + b"\0" * (4 + 4 + 2 + 1 + 67)
    cprt = b"text\0\0\0\0" + b"none\0"
    cprt += b"\0" * (-len(cprt) % 4)
    desc += b"\0" * (-len(desc) % 4)
    tags = [
        (b"desc", desc), (b"cprt", cprt), (b"wtpt", xyz(0.9642, 1.0, 0.8249)),
        (b"rXYZ", xyz(0.4360, 0.2225, 0.0139)), (b"gXYZ", xyz(0.3851, 0.7169, 0.0971)),
        (b"bXYZ", xyz(0.1431, 0.0606, 0.7141)),
        (b"rTRC", curv), (b"gTRC", curv), (b"bTRC", curv),
    ]
    off = 128 + 4 + 12 * len(tags)
    table, body = b"", b""
    for sig, data in tags:
        table += sig + struct.pack(">II", off + len(body), len(data))
        body += data
    size = off + len(body)
    header = struct.pack(">I4sI4s4s4s", size, b"none", 0x02100000, b"mntr", b"RGB ", b"XYZ ")
    header += b"\0" * 12 + b"acsp" + b"\0" * (4 + 4 + 4 + 4 + 8) + b"\0\0\0\0"  # up to intent
    header += struct.pack(">I", 0)  # intent
    header = header[:64] + struct.pack(">I", 0) + s15(0.9642) + s15(1.0) + s15(0.8249)
    header += b"\0" * (128 - len(header))
    return header + struct.pack(">I", len(tags)) + table + body


# ------------------------------------------------------------------ tests
class StorageKeyTests(unittest.TestCase):
    def test_format_and_uniqueness(self):
        keys = {hu.new_storage_key() for _ in range(200)}
        self.assertEqual(len(keys), 200)
        for k in keys:
            self.assertRegex(k, r"^[0-9a-f]{32}\.webp$")
            self.assertTrue(hu.KEY_RE.match(k))


class LicenseTests(unittest.TestCase):
    def test_allowed(self):
        for v in ("Public Domain", "public domain", "CC0", "CC0 1.0", "CC BY 4.0", "CC BY 2.0", "CC BY-SA 3.0", "cc by-sa 4.0"):
            self.assertTrue(hu.license_ok(v), v)

    def test_rejected(self):
        for v in ("CC BY-NC 4.0", "CC BY-ND 4.0", "CC BY-NC-SA 4.0", "CC BY-NC-ND 2.0", "All rights reserved",
                  "CC BY", "GPL", "unknown", "CC BY-SA"):
            self.assertFalse(hu.license_ok(v), v)


class CsvValidationTests(unittest.TestCase):
    def errs(self, **over):
        return hu.validate_row(base_row(**over))[1]

    def test_valid_real(self):
        self.assertEqual(self.errs(), [])

    def test_valid_ai(self):
        e = self.errs(kind="ai", source_url="", author="", license="", ai_model="m", ai_prompt="p",
                      ai_generated_on="2026-01-02", ai_check_clothing="true",
                      ai_check_architecture="true", ai_check_objects_text="true")
        self.assertEqual(e, [])

    def test_ai_requires_flags_and_metadata(self):
        e = self.errs(kind="ai", source_url="", author="", license="")
        self.assertTrue(any("ai_model" in x for x in e))
        self.assertTrue(any("kontrol bayrağı" in x for x in e))

    def test_real_requires_attribution_and_no_ai(self):
        self.assertTrue(any("author" in x for x in self.errs(author="")))
        self.assertTrue(any("ai_model" in x for x in self.errs(ai_model="x")))

    def test_license_rejected(self):
        self.assertTrue(any("license" in x for x in self.errs(license="CC BY-NC 4.0")))

    def test_ranges(self):
        for over in (
            dict(year_min="1300", year_max="1200"), dict(year_min="-10000"), dict(year_max="2101"),
            dict(lat="91"), dict(lat="nan"), dict(lng="-181"), dict(acceptance_radius_km="0"),
            dict(acceptance_radius_km="5001"), dict(acceptance_radius_km="inf"), dict(year_min="12.5"),
        ):
            self.assertTrue(self.errs(**over), over)

    def test_ids_and_country(self):
        for over in (dict(era_id="stone"), dict(region_id="mars"), dict(country_code="fr"),
                     dict(country_code="FRA"), dict(kind="photo")):
            self.assertTrue(self.errs(**over), over)

    def test_turkey_region_rule(self):
        self.assertTrue(any("turkey" in x for x in self.errs(country_code="TR", region_id="europe")))
        self.assertEqual(self.errs(country_code="TR", region_id="turkey"), [])

    def test_hints_required_and_lengths(self):
        self.assertTrue(any("hint2_body_en" in x for x in self.errs(hint2_body_en="")))
        self.assertTrue(any("hint1_title_tr" in x for x in self.errs(hint1_title_tr="x" * 81)))
        self.assertTrue(any("hint3_body_tr" in x for x in self.errs(hint3_body_tr="x" * 501)))

    def test_control_chars_and_url(self):
        self.assertTrue(self.errs(internal_title="a\x00b"))
        self.assertTrue(self.errs(source_url="ftp://x"))

    def test_missing_columns(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "images.csv"
            p.write_text("file,kind\na.jpg,real\n", encoding="utf-8")
            with self.assertRaises(hu.RowError):
                hu.read_csv(p)


class ImageProcessingTests(unittest.TestCase):
    def process(self, data, name="x.jpg"):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / name
            p.write_bytes(data)
            return hu.process_image(p)

    def test_gps_exif_removed(self):
        src = jpeg_bytes((2000, 1500), exif=gps_exif().tobytes())
        with Image.open(io.BytesIO(src)) as im:
            self.assertIn(0x8825, im.getexif())  # source really has GPS
        proc = self.process(src)
        for data in (proc.full, proc.thumb):
            with Image.open(io.BytesIO(data)) as im:
                self.assertFalse(im.getexif())
                self.assertFalse(im.info.get("exif") or im.info.get("icc_profile") or im.info.get("xmp"))
            for tag in (b"EXIF", b"XMP ", b"ICCP"):
                self.assertNotIn(tag, hu.riff_chunks(data))

    def test_sizes_downscale_and_no_upscale(self):
        proc = self.process(jpeg_bytes((3200, 2400)))
        with Image.open(io.BytesIO(proc.full)) as f, Image.open(io.BytesIO(proc.thumb)) as t:
            self.assertEqual(f.size, (1600, 1200))
            self.assertEqual(t.size, (480, 360))
        self.assertEqual((proc.width, proc.height), (1600, 1200))
        # 1200 px: warned, never enlarged; thumb keeps ratio
        proc = self.process(jpeg_bytes((1200, 900)))
        with Image.open(io.BytesIO(proc.full)) as f, Image.open(io.BytesIO(proc.thumb)) as t:
            self.assertEqual(f.size, (1200, 900))
            self.assertEqual(t.size, (480, 360))
        self.assertTrue(proc.warnings)

    def test_exactly_1600_no_warning(self):
        self.assertEqual(self.process(jpeg_bytes((1600, 1000))).warnings, [])

    def test_small_rejected(self):
        with self.assertRaisesRegex(hu.RowError, "çok küçük"):
            self.process(jpeg_bytes((999, 700)))
        self.process(jpeg_bytes((1000, 700)))  # boundary accepted

    def test_orientation_applied(self):
        im = Image.new("RGB", (1200, 1000), (0, 0, 255))
        im.paste((255, 0, 0), (0, 0, 200, 200))  # red block top-left of STORED image
        buf = io.BytesIO()
        im.save(buf, "JPEG", quality=95, exif=gps_exif(orientation=6).tobytes())
        proc = self.process(buf.getvalue())
        with Image.open(io.BytesIO(proc.full)) as out:
            self.assertEqual(out.size, (1000, 1200))
            px = out.convert("RGB")
            self.assertGreater(px.getpixel((out.width - 50, 50))[0], 200)  # red moved to top-right
            self.assertLess(px.getpixel((50, 50))[0], 60)

    def test_non_srgb_profile_converted_then_stripped(self):
        icc = minimal_rgb_matrix_profile()
        src = Image.new("RGB", (1200, 900), (100, 150, 200))
        buf = io.BytesIO()
        src.save(buf, "PNG", icc_profile=icc)
        raw = buf.getvalue()
        with Image.open(io.BytesIO(raw)) as chk:
            self.assertEqual(chk.info.get("icc_profile"), icc)
        proc = self.process(raw, "p.png")
        with Image.open(io.BytesIO(proc.full)) as out:
            self.assertFalse(out.info.get("icc_profile"))
            self.assertNotIn(b"ICCP", hu.riff_chunks(proc.full))
            r, g, b = out.convert("RGB").getpixel((600, 450))
        # linear-encoded source values are brightened when re-encoded as sRGB
        self.assertGreater(r, 100 + 40)
        self.assertGreater(g, 150 + 25)
        self.assertGreater(b, 200 + 10)
        # a naive "just strip" would keep ~ (100,150,200)
        self.assertNotAlmostEqual(r, 100, delta=20)

    def test_srgb_profile_not_converted(self):
        from PIL import ImageCms
        icc = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
        buf = io.BytesIO()
        Image.new("RGB", (1200, 900), (100, 150, 200)).save(buf, "PNG", icc_profile=icc)
        proc = self.process(buf.getvalue(), "s.png")
        with Image.open(io.BytesIO(proc.full)) as out:
            r, g, b = out.convert("RGB").getpixel((600, 450))
        self.assertAlmostEqual(r, 100, delta=6)
        self.assertAlmostEqual(g, 150, delta=6)
        self.assertAlmostEqual(b, 200, delta=6)
        self.assertNotIn(b"ICCP", hu.riff_chunks(proc.full))

    def test_no_profile_not_converted(self):
        proc = self.process(jpeg_bytes((1200, 900), color=(100, 150, 200), quality=95))
        with Image.open(io.BytesIO(proc.full)) as out:
            r, g, b = out.convert("RGB").getpixel((600, 450))
        self.assertAlmostEqual(r, 100, delta=8)
        self.assertAlmostEqual(b, 200, delta=8)

    def test_grayscale_to_rgb(self):
        buf = io.BytesIO()
        Image.new("L", (1200, 900), 128).save(buf, "PNG")
        proc = self.process(buf.getvalue(), "g.png")
        with Image.open(io.BytesIO(proc.full)) as out:
            self.assertEqual(out.mode, "RGB")
            r, g, b = out.getpixel((600, 450))
        self.assertEqual(r, g)
        self.assertEqual(g, b)
        self.assertAlmostEqual(r, 128, delta=4)

    def test_grayscale_with_gray_profile(self):
        # "L" mode with an embedded (non-RGB) profile must not crash and stays gray
        buf = io.BytesIO()
        Image.new("L", (1200, 900), 90).save(buf, "PNG", icc_profile=b"not a real profile")
        proc = self.process(buf.getvalue(), "g2.png")
        with Image.open(io.BytesIO(proc.full)) as out:
            r, g, b = out.getpixel((600, 450))
        self.assertEqual((r, g), (g, b))

    def test_alpha_composited_on_white(self):
        buf = io.BytesIO()
        Image.new("RGBA", (1200, 900), (0, 0, 0, 0)).save(buf, "PNG")
        proc = self.process(buf.getvalue(), "a.png")
        with Image.open(io.BytesIO(proc.full)) as out:
            self.assertGreater(out.getpixel((10, 10))[0], 245)

    def test_unreadable_formats(self):
        with self.assertRaisesRegex(hu.RowError, "HEIC"):
            self.process(b"\x00\x00\x00\x18ftypheic" + b"\0" * 100, "x.heic")
        with self.assertRaisesRegex(hu.RowError, "okunamadı"):
            self.process(b"garbage", "x.jpg")


class SqlTests(unittest.TestCase):
    def entry(self, **over):
        d, errs = hu.validate_row(base_row(**over))
        self.assertEqual(errs, [])
        return {"image_id": "00000000-0000-4000-8000-000000000001", "storage_key": "a" * 32 + ".webp",
                "width": 1600, "height": 1200, "data": d}

    def test_escaping(self):
        nasty = "It's a \\ back\\slash $1 $$ $tag$ x''y"
        sql = hu.build_sql([self.entry(internal_title=nasty, location_label_en=nasty, hint1_body_en=nasty)])
        self.assertIn(hu.q(nasty), sql)
        self.assertIn("It''s a \\ back\\slash $1 $$ $tag$ x''''y", sql)
        # no unescaped single quote inside a literal: strip all valid literals, nothing quote-like remains
        stripped = re.sub(r"'(?:[^']|'')*'", "", sql.replace("-- ", "", 1))
        self.assertNotIn("'", re.sub(r"--.*", "", stripped))

    def test_structure(self):
        sql = hu.build_sql([self.entry()])
        self.assertTrue(re.search(r"^begin;\nset local standard_conforming_strings = on;", sql, re.M))
        self.assertTrue(sql.rstrip().endswith("commit;"))
        self.assertEqual(sql.count("insert into public.images "), 1)
        self.assertEqual(sql.count("insert into public.image_answers "), 1)
        self.assertEqual(sql.count("insert into public.image_hints "), 3)
        self.assertIn("'published'", sql)
        self.assertLess(sql.index("public.images "), sql.index("public.image_answers"))
        self.assertLess(sql.index("public.image_answers"), sql.index("public.image_hints"))
        self.assertIn("null", sql)  # ai fields of a real image

    def test_ai_entry(self):
        sql = hu.build_sql([self.entry(
            kind="ai", source_url="", author="", license="", ai_model="m", ai_prompt="p",
            ai_generated_on="2026-01-02", ai_check_clothing="true", ai_check_architecture="1",
            ai_check_objects_text="yes")])
        self.assertIn("'2026-01-02'::date", sql)
        self.assertIn("true, true, true", sql)


class PipelineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def inbox(self, rows=None, files=None):
        return write_inbox(
            self.root,
            rows if rows is not None else [base_row()],
            files if files is not None else {"a.jpg": jpeg_bytes((1800, 1200), exif=gps_exif().tobytes())},
        )

    def test_full_run_uploads_and_writes_sql(self):
        inbox, client = self.inbox(), FakeClient()
        code, stats, sql, out = run_pipeline(inbox, client)
        self.assertEqual(code, 0, out)
        self.assertEqual((stats["uploaded"], stats["rejected"]), (1, 0))
        keys = [c["Key"] for c in client.calls]
        self.assertEqual(len(keys), 2)
        self.assertRegex(keys[0], r"^full/[0-9a-f]{32}\.webp$")
        self.assertEqual(keys[1], keys[0].replace("full/", "thumb/"))
        for c in client.calls:
            self.assertEqual(c["ContentType"], "image/webp")
            self.assertIn("immutable", c["CacheControl"])
            self.assertEqual(c["Bucket"], "bucket")
            self.assertNotIn(b"EXIF", hu.riff_chunks(c["Body"]))
        self.assertTrue(sql.exists())
        self.assertIn(keys[0][5:], sql.read_text(encoding="utf-8"))
        # original moved, name not leaked into key
        self.assertFalse((inbox / "a.jpg").exists())
        self.assertTrue((self.root / "originals" / "a.jpg").exists())
        self.assertNotIn("a.jpg", keys[0])

    def test_rerun_does_not_upload_again(self):
        inbox, client = self.inbox(), FakeClient()
        run_pipeline(inbox, client)
        # put the same original back
        (inbox / "a.jpg").write_bytes(
            (self.root / "originals" / "a.jpg").read_bytes())
        client2 = FakeClient()
        code, stats, sql, out = run_pipeline(inbox, client2)
        self.assertEqual(client2.calls, [])
        self.assertEqual(stats["skipped"], 1)
        self.assertIsNone(sql)  # already in an SQL file

    def test_unapplied_rows_included_in_next_sql(self):
        inbox = self.inbox()
        run_pipeline(inbox, FakeClient())
        manifest = json.loads((self.root / "out" / "manifest.json").read_text(encoding="utf-8"))
        h = next(iter(manifest))
        manifest[h]["sql_file"] = None  # pretend SQL was lost
        hu.save_manifest(self.root / "out" / "manifest.json", manifest)
        (inbox / "a.jpg").write_bytes(b"x")  # not needed; skipped by hash? different bytes -> new row
        rows = [base_row(file="b.jpg")]
        write_inbox(self.root, rows, {"b.jpg": jpeg_bytes((1300, 1000))})
        _, _, sql, _ = run_pipeline(inbox, FakeClient())
        text = sql.read_text(encoding="utf-8")
        self.assertEqual(text.count("insert into public.images "), 2)

    def test_dry_run_does_nothing_external(self):
        inbox = self.inbox()

        def boom():
            raise AssertionError("client must not be created in dry-run")

        code, stats, sql, out = run_pipeline(inbox, None, dry_run=True, factory=boom)
        self.assertEqual(code, 0, out)
        self.assertIsNone(sql)
        self.assertEqual(stats["uploaded"], 0)
        self.assertEqual(stats["processed"], 1)
        self.assertFalse((self.root / "out").exists())
        self.assertFalse((self.root / "originals").exists())
        self.assertTrue((inbox / "a.jpg").exists())
        self.assertIn("dry-run", out)

    def test_rejections_reported_with_reasons(self):
        rows = [base_row(), base_row(file="bad.jpg", license="CC BY-NC 4.0"),
                base_row(file="small.jpg"), base_row(file="missing.jpg")]
        files = {"a.jpg": jpeg_bytes((1200, 900)), "bad.jpg": jpeg_bytes((1200, 900)),
                 "small.jpg": jpeg_bytes((500, 400))}
        code, stats, sql, out = run_pipeline(self.inbox(rows, files), FakeClient())
        self.assertEqual(code, 1)
        self.assertEqual((stats["uploaded"], stats["rejected"]), (1, 3))
        self.assertIn("license", out)
        self.assertIn("çok küçük", out)
        self.assertIn("bulunamadı", out)
        self.assertEqual(sql.read_text(encoding="utf-8").count("insert into public.images "), 1)

    def test_duplicate_file_rows_rejected(self):
        code, stats, _, out = run_pipeline(self.inbox([base_row(), base_row()], {"a.jpg": jpeg_bytes()}), FakeClient())
        self.assertEqual(stats["rejected"], 1)
        self.assertIn("birden çok kez", out)

    def test_path_traversal_rejected(self):
        (self.root / "evil.jpg").write_bytes(jpeg_bytes())
        inbox = self.inbox([base_row(file="../evil.jpg")], {})
        client = FakeClient()
        code, stats, _, out = run_pipeline(inbox, client)
        self.assertEqual(stats["rejected"], 1)
        self.assertEqual(client.calls, [])

    def test_upload_failure_excluded_from_sql_and_does_not_leak(self):
        inbox = self.inbox()
        code, stats, sql, out = run_pipeline(inbox, FakeClient(fail=True))
        self.assertEqual(code, 1)
        self.assertIsNone(sql)
        self.assertNotIn(SECRET, out)
        self.assertNotIn(SECRET_ID, out)
        self.assertTrue((inbox / "a.jpg").exists())

    def test_missing_credentials(self):
        inbox = self.inbox()

        def factory():
            return hu.make_r2_client({"R2_ACCOUNT_ID": "acc", "R2_SECRET_ACCESS_KEY": SECRET})

        code, stats, sql, out = run_pipeline(inbox, None, factory=factory)
        self.assertEqual(code, 1)
        self.assertIn("R2_ACCESS_KEY_ID", out)
        self.assertIn("R2_BUCKET", out)
        self.assertNotIn(SECRET, out)
        self.assertFalse((self.root / "out").exists())

    def test_secrets_never_in_any_output(self):
        env = {"R2_ACCOUNT_ID": "acc123", "R2_ACCESS_KEY_ID": SECRET_ID,
               "R2_SECRET_ACCESS_KEY": SECRET, "R2_BUCKET": "bk"}
        client = hu.make_r2_client(env)[0]  # real boto3 client object, never used for I/O
        self.assertNotIn(SECRET, repr(client))

        class Capture(FakeClient):
            pass

        inbox = self.inbox()
        code, _, sql, out = run_pipeline(inbox, Capture(), factory=lambda: (Capture(), env["R2_BUCKET"]))
        blobs = [out, sql.read_text(encoding="utf-8")]
        blobs += [p.read_text(encoding="utf-8") for p in (self.root / "out").glob("*.json")]
        for b in blobs:
            self.assertNotIn(SECRET, b)
            self.assertNotIn(SECRET_ID, b)

    def test_main_dry_run_cli(self):
        inbox = self.inbox()
        import contextlib
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = hu.main(["--inbox", str(inbox), "--dry-run"])
        self.assertEqual(code, 0)
        self.assertIn("Özet", buf.getvalue())


class ReplaceClient(FakeClient):
    def __init__(self, fail=False, missing=False):
        super().__init__(fail)
        self.missing = missing
        self.heads = []

    def head_object(self, **kw):
        self.heads.append(kw["Key"])
        if self.missing:
            raise RuntimeError("NoSuchKey")


class ReplaceModeTests(unittest.TestCase):
    """--replace / --replace-csv (A4.2): same storage_key, cropped, no new row."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        inbox = write_inbox(self.root, [base_row()], {"a.jpg": jpeg_bytes((1800, 1200))})
        code, _, _, out = run_pipeline(inbox, FakeClient())
        self.assertEqual(code, 0, out)
        self.out_dir = self.root / "out"
        self.manifest = json.loads((self.out_dir / "manifest.json").read_text(encoding="utf-8"))
        self.entry = next(iter(self.manifest.values()))

    def replace(self, crop="100,50,1700,1150", client=None, dry_run=False, min_edge=1000, name="a.jpg"):
        out = io.StringIO()
        client = client or ReplaceClient()
        code, stats, sql = hu.run_replace(
            [{"name": name, "crop": crop, "file": None}], dry_run=dry_run,
            client_factory=lambda: (client, "bucket"), out_dir=self.out_dir,
            originals_dir=self.root / "originals", stdout=out, min_edge=min_edge,
        )
        return code, stats, sql, out.getvalue(), client

    def test_parse_crop(self):
        self.assertEqual(hu.parse_crop("1, 2,30,40"), (1, 2, 30, 40))
        for bad in ("1,2,3", "a,b,c,d", ""):
            with self.assertRaises(hu.RowError):
                hu.parse_crop(bad)

    def test_replaces_same_key_with_cropped_pair(self):
        code, stats, sql, out, client = self.replace()
        self.assertEqual((code, stats["replaced"]), (0, 1), out)
        key = self.entry["storage_key"]
        self.assertEqual([c["Key"] for c in client.calls], [f"full/{key}", f"thumb/{key}"])
        self.assertEqual(client.heads, [f"full/{key}"])
        with Image.open(io.BytesIO(client.calls[0]["Body"])) as im:
            self.assertEqual(im.size, (1600, 1100))
        for c in client.calls:
            self.assertEqual(c["ContentType"], "image/webp")
            self.assertNotIn(b"EXIF", hu.riff_chunks(c["Body"]))
        # manifest updated, key unchanged, optional dimension SQL written (no answers)
        m = json.loads((self.out_dir / "manifest.json").read_text(encoding="utf-8"))
        e = next(iter(m.values()))
        self.assertEqual((e["storage_key"], e["width"], e["height"]), (key, 1600, 1100))
        text = sql.read_text(encoding="utf-8")
        self.assertIn(f"where storage_key = '{key}'", text)
        self.assertNotIn("image_answers", text)

    def test_dry_run_uploads_and_writes_nothing(self):
        before = (self.out_dir / "manifest.json").read_bytes()
        code, stats, sql, out, client = self.replace(dry_run=True, client=None)
        self.assertEqual((code, stats["processed"], stats["replaced"]), (0, 1, 0), out)
        self.assertEqual(client.calls, [])
        self.assertIsNone(sql)
        self.assertEqual((self.out_dir / "manifest.json").read_bytes(), before)
        self.assertIn("dry-run", out)
        self.assertIn("1600x1067 -> 1600x1100", out)

    def test_no_crop_keeps_size_and_needs_no_sql(self):
        code, _, sql, out, client = self.replace(crop=None)
        self.assertEqual(code, 0, out)
        self.assertIsNone(sql)
        self.assertEqual(len(client.calls), 2)

    def test_rejections(self):
        for kwargs, text in (
            ({"crop": "0,0,5000,5000"}, "görsel dışında"),
            ({"crop": "0,0,500,500"}, "çok küçük"),
            ({"name": "nope.jpg"}, "0 kayıt"),
            ({"crop": "10,10,5,5"}, "görsel dışında"),
        ):
            code, stats, _, out, client = self.replace(**kwargs)
            self.assertEqual((code, stats["replaced"]), (1, 0), out)
            self.assertIn(text, out)
            self.assertEqual(client.calls, [])

    def test_min_edge_override(self):
        code, _, _, out, _ = self.replace(crop="0,0,900,700", min_edge=900)
        self.assertEqual(code, 0, out)

    def test_missing_object_is_not_created(self):
        code, stats, _, out, client = self.replace(client=ReplaceClient(missing=True))
        self.assertEqual((code, stats["replaced"]), (1, 0), out)
        self.assertEqual(client.calls, [])

    def test_upload_failure_does_not_leak_secrets(self):
        code, _, _, out, _ = self.replace(client=ReplaceClient(fail=True))
        self.assertEqual(code, 1)
        self.assertNotIn(SECRET, out)

    def test_cli_dry_run_csv(self):
        csv_path = self.root / "replace.csv"
        csv_path.write_text('name,crop,file\na.jpg,"100,50,1700,1150",\n', encoding="utf-8")
        import contextlib
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = hu.main(["--replace-csv", str(csv_path), "--dry-run"])
        # default manifest/originals are the real _local ones: a.jpg is not there
        self.assertEqual(code, 1)
        self.assertIn("RED", buf.getvalue())


if __name__ == "__main__":
    unittest.main()
