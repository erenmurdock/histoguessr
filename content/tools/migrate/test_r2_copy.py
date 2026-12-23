"""Network-free tests for r2_copy.py (A10.3d) with a fake S3 client."""

import argparse
import contextlib
import io
import os
import sys
import tempfile
import unittest
from pathlib import Path

from botocore.exceptions import ClientError

import r2_copy as rc

K1 = "a" * 32 + ".webp"
K2 = "b" * 32 + ".webp"
WEBP = "image/webp"
CC = rc.CACHE_CONTROL
SECRET_ENV = {
    "R2_ACCOUNT_ID": "acct-0000",
    "SRC_R2_ACCESS_KEY_ID": "SRCKEYID-SECRET", "SRC_R2_SECRET_ACCESS_KEY": "SRC-SECRET-VALUE",
    "SRC_R2_BUCKET": "histoguessr-dev-images",
    "DST_R2_ACCESS_KEY_ID": "DSTKEYID-SECRET", "DST_R2_SECRET_ACCESS_KEY": "DST-SECRET-VALUE",
    "DST_R2_BUCKET": "histoguessr-prod-images",
}


def client_error(code, status):
    return ClientError({"Error": {"Code": code, "Message": "detail that must not be printed"},
                        "ResponseMetadata": {"HTTPStatusCode": status}}, "op")


class Body:
    def __init__(self, data):
        self.data = data

    def read(self):
        return self.data


class FakeS3:
    def __init__(self, objects=None, fail_on=None, corrupt_put=False, race=None):
        self.objects = dict(objects or {})  # name -> (bytes, content_type, cache_control)
        self.puts = []
        self.fail_on = fail_on or set()
        self.corrupt_put = corrupt_put
        self.race = race  # name that appears between HEAD and PUT

    def head_object(self, Bucket, Key):
        if Key in self.fail_on:
            raise client_error("InternalError", 500)
        if Key not in self.objects:
            raise client_error("404", 404)
        data, ct, cc = self.objects[Key]
        return {"ContentType": ct, "CacheControl": cc, "ContentLength": len(data)}

    def get_object(self, Bucket, Key):
        if Key not in self.objects:
            raise client_error("NoSuchKey", 404)
        data, ct, cc = self.objects[Key]
        return {"Body": Body(data), "ContentType": ct, "CacheControl": cc}

    def put_object(self, Bucket, Key, Body, IfNoneMatch=None, ContentType=None, CacheControl=None):
        self.puts.append({"Key": Key, "IfNoneMatch": IfNoneMatch, "ContentType": ContentType,
                          "CacheControl": CacheControl})
        if self.race == Key:
            self.objects[Key] = (Body, ContentType, CacheControl)
        if IfNoneMatch == "*" and Key in self.objects:
            raise client_error("PreconditionFailed", 412)
        stored = Body + b"x" if self.corrupt_put else Body
        self.objects[Key] = (stored, ContentType, CacheControl)
        return {}


def obj(data):
    return (data, WEBP, CC)


def src_objects(*keys):
    out = {}
    for k in keys:
        out[f"full/{k}"] = obj(b"full-" + k.encode())
        out[f"thumb/{k}"] = obj(b"thumb-" + k.encode())
    return out


class Env:
    def __init__(self, src, dst, keys=(K1, K2)):
        self.src, self.dst = src, dst
        self.tmp = tempfile.TemporaryDirectory()
        self.keys = Path(self.tmp.name) / "keys.txt"
        self.keys.write_text("storage_key\n" + "".join(k + "\n" for k in keys), encoding="utf-8")
        self.lines = []

    def factory(self, env, side):
        return (self.src, env["SRC_R2_BUCKET"]) if side == "SRC" else (self.dst, env["DST_R2_BUCKET"])

    def run(self, copy=False, verify=False, env=None):
        args = argparse.Namespace(keys=str(self.keys), copy=copy, verify=verify)
        return rc.run(args, env=dict(SECRET_ENV) if env is None else env,
                      client_factory=self.factory, out=self.lines.append)

    @property
    def text(self):
        return "\n".join(self.lines)

    def close(self):
        self.tmp.cleanup()


class Base(unittest.TestCase):
    def make(self, src, dst, keys=(K1, K2)):
        e = Env(src, dst, keys)
        self.addCleanup(e.close)
        return e

    def assert_no_secrets(self, text):
        for name, value in SECRET_ENV.items():
            if "SECRET" in value:
                self.assertNotIn(value, text, name)
        self.assertNotIn("must not be printed", text)


class Keys(unittest.TestCase):
    def write(self, text):
        tmp = tempfile.NamedTemporaryFile("w", delete=False, suffix=".csv", encoding="utf-8")
        tmp.write(text)
        tmp.close()
        self.addCleanup(os.unlink, tmp.name)
        return tmp.name

    def test_csv_with_header_quotes_bom_and_duplicates(self):
        path = self.write('﻿storage_key\n"' + K1 + '"\n\n' + K2 + "\n" + K1 + "\n")
        self.assertEqual(rc.read_keys(path), [K1, K2])
        self.assertEqual(rc.object_names([K1]), [f"full/{K1}", f"thumb/{K1}"])

    def test_bad_or_empty(self):
        for text in ("storage_key\n", "storage_key\nnot-a-key\n", "storage_key\nfull/" + K1 + "\n"):
            with self.subTest(text=text):
                with self.assertRaises(rc.CopyError):
                    rc.read_keys(self.write(text))
        with self.assertRaises(rc.CopyError):
            rc.read_keys("does-not-exist.txt")


class Config(Base):
    def test_missing_env_lists_names_only(self):
        e = self.make(FakeS3(), FakeS3())
        env = dict(SECRET_ENV)
        del env["DST_R2_SECRET_ACCESS_KEY"]
        with self.assertRaises(rc.CopyError) as cm:
            e.run(env=env)
        self.assertIn("DST_R2_SECRET_ACCESS_KEY", str(cm.exception))
        self.assert_no_secrets(str(cm.exception))

    def test_same_bucket_or_same_token_refused(self):
        e = self.make(FakeS3(), FakeS3())
        env = dict(SECRET_ENV, DST_R2_BUCKET=SECRET_ENV["SRC_R2_BUCKET"])
        with self.assertRaises(rc.CopyError):
            e.run(env=env)
        env = dict(SECRET_ENV, DST_R2_ACCESS_KEY_ID=SECRET_ENV["SRC_R2_ACCESS_KEY_ID"])
        with self.assertRaises(rc.CopyError):
            e.run(env=env)

    def test_verify_needs_only_destination(self):
        e = self.make(FakeS3(), FakeS3(src_objects(K1, K2)))
        env = {k: v for k, v in SECRET_ENV.items() if not k.startswith("SRC_")}
        self.assertEqual(e.run(verify=True, env=env), 0)

    def test_cache_control_matches_upload_tool(self):
        sys.path.insert(0, str(Path(rc.__file__).resolve().parents[1] / "upload"))
        try:
            import histo_upload
        finally:
            sys.path.pop(0)
        self.assertEqual(rc.CACHE_CONTROL, histo_upload.CACHE_CONTROL)

    def test_real_client_config(self):
        client, bucket = rc.make_client(SECRET_ENV, "DST")
        self.assertEqual(bucket, "histoguessr-prod-images")
        self.assertEqual(client.meta.endpoint_url, "https://acct-0000.r2.cloudflarestorage.com")
        self.assertEqual(client.meta.config.request_checksum_calculation, "when_required")


class DryRun(Base):
    def test_plan_changes_nothing(self):
        dst = FakeS3({f"full/{K1}": obj(b"full-" + K1.encode())})
        e = self.make(FakeS3(src_objects(K1, K2)), dst)
        self.assertEqual(e.run(), 0)
        self.assertEqual(dst.puts, [])
        self.assertIn("Kopyalanacak: 3  hedefte var: 1  kaynakta yok: 0", e.text)
        self.assert_no_secrets(e.text)

    def test_missing_source_fails(self):
        src = src_objects(K1)
        e = self.make(FakeS3(src), FakeS3())
        self.assertEqual(e.run(), 1)
        self.assertIn("kaynakta yok: 2", e.text)
        self.assertIn(f"kaynakta yok  full/{K2}", e.text)

    def test_header_anomaly_warned(self):
        src = src_objects(K1, K2)
        src[f"thumb/{K2}"] = (b"t", "application/octet-stream", None)
        e = self.make(FakeS3(src), FakeS3())
        self.assertEqual(e.run(), 0)
        self.assertIn(f"başlık  thumb/{K2}", e.text)


class Copy(Base):
    def test_copies_with_same_headers_and_if_none_match(self):
        src_data = src_objects(K1, K2)
        src_data[f"thumb/{K2}"] = (b"t2", "image/webp", "public, max-age=60")
        src, dst = FakeS3(src_data), FakeS3()
        e = self.make(src, dst)
        self.assertEqual(e.run(copy=True), 0)
        self.assertEqual(len(dst.puts), 4)
        self.assertTrue(all(p["IfNoneMatch"] == "*" for p in dst.puts))
        for name, value in src_data.items():
            self.assertEqual(dst.objects[name], value, name)
        self.assertEqual(src.puts, [])
        self.assertIn("Kopyalandı (SHA-256 doğrulandı): 4", e.text)
        self.assert_no_secrets(e.text)

    def test_rerun_skips_existing_same(self):
        src, dst = FakeS3(src_objects(K1, K2)), FakeS3()
        self.make(src, dst).run(copy=True)
        dst.puts.clear()
        e = self.make(src, dst)
        self.assertEqual(e.run(copy=True), 0)
        self.assertEqual(dst.puts, [])
        self.assertIn("zaten var, aynı: 4", e.text)

    def test_existing_different_is_never_overwritten(self):
        dst = FakeS3({f"full/{K1}": obj(b"other content")})
        e = self.make(FakeS3(src_objects(K1, K2)), dst)
        self.assertEqual(e.run(copy=True), 1)
        self.assertEqual(dst.objects[f"full/{K1}"][0], b"other content")
        self.assertNotIn(f"full/{K1}", [p["Key"] for p in dst.puts])
        self.assertIn(f"exists_different  full/{K1}", e.text)
        self.assertIn("ÇALIŞTIRMA", e.text)

    def test_412_race_compares_instead_of_overwriting(self):
        src = FakeS3(src_objects(K1))
        dst = FakeS3(race=f"full/{K1}")
        e = self.make(src, dst, keys=(K1,))
        self.assertEqual(e.run(copy=True), 0)
        self.assertIn("zaten var, aynı: 1", e.text)

    def test_verify_failure_after_put(self):
        e = self.make(FakeS3(src_objects(K1)), FakeS3(corrupt_put=True), keys=(K1,))
        self.assertEqual(e.run(copy=True), 1)
        self.assertIn("doğrulama başarısız: 2", e.text)

    def test_errors_continue_and_are_safe(self):
        src = src_objects(K1, K2)
        dst = FakeS3(fail_on={f"full/{K1}"})
        e = self.make(FakeS3(src), dst)
        self.assertEqual(e.run(copy=True), 1)
        self.assertIn(f"error:ClientError InternalError  full/{K1}", e.text)
        self.assertIn("Kopyalandı (SHA-256 doğrulandı): 3", e.text)
        self.assert_no_secrets(e.text)

    def test_missing_source_in_copy(self):
        e = self.make(FakeS3(src_objects(K1)), FakeS3())
        self.assertEqual(e.run(copy=True), 1)
        self.assertIn(f"missing_source  full/{K2}", e.text)


class Verify(Base):
    def test_all_present(self):
        e = self.make(FakeS3(), FakeS3(src_objects(K1, K2)))
        self.assertEqual(e.run(verify=True), 0)
        self.assertIn("Var ve doğru: 4  yok: 0  sorunlu: 0", e.text)

    def test_missing_and_wrong_headers(self):
        dst = src_objects(K1, K2)
        del dst[f"thumb/{K1}"]
        dst[f"full/{K2}"] = (b"x", WEBP, "no-cache")
        e = self.make(FakeS3(), FakeS3(dst))
        self.assertEqual(e.run(verify=True), 1)
        self.assertIn(f"yok  thumb/{K1}", e.text)
        self.assertIn(f"başlık  full/{K2}", e.text)


class Main(unittest.TestCase):
    def test_usage_error_exit_2_without_secrets(self):
        err = io.StringIO()
        env_backup = {k: os.environ.pop(k, None) for k in SECRET_ENV}
        try:
            with tempfile.NamedTemporaryFile("w", delete=False, suffix=".txt") as f:
                f.write(K1 + "\n")
            self.addCleanup(os.unlink, f.name)
            with contextlib.redirect_stderr(err):
                code = rc.main(["--keys", f.name])
        finally:
            for k, v in env_backup.items():
                if v is not None:
                    os.environ[k] = v
        self.assertEqual(code, 2)
        self.assertIn("Eksik ortam değişkenleri", err.getvalue())

    def test_copy_and_verify_exclusive(self):
        with contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                rc.parse_args(["--keys", "k", "--copy", "--verify"])


if __name__ == "__main__":
    unittest.main()
