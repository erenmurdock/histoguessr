"""Network-free tests for r2_orphans.py (A8.3b)."""

import argparse
import datetime as dt
import os
import tempfile
import time
import unittest
from pathlib import Path

import r2_orphans as ro

NOW = dt.datetime(2026, 11, 23, 12, 0, tzinfo=dt.timezone.utc)
K1 = "a" * 32 + ".webp"
K2 = "b" * 32 + ".webp"
K3 = "c" * 32 + ".webp"


class FakePaginator:
    def __init__(self, objects):
        self.objects = objects

    def paginate(self, Bucket, Prefix):
        items = [o for o in self.objects if o["Key"].startswith(Prefix)]
        # two pages to exercise pagination
        half = len(items) // 2
        yield {"Contents": items[:half]}
        yield {"Contents": items[half:]}


class FakeClient:
    def __init__(self, objects, errors=0):
        self.objects = objects
        self.deleted = []
        self.errors = errors
        self.prefixes_listed = []

    def get_paginator(self, name):
        assert name == "list_objects_v2"
        return FakePaginator(self.objects)

    def delete_objects(self, Bucket, Delete):
        names = [o["Key"] for o in Delete["Objects"]]
        self.deleted.extend(names)
        return {"Errors": [{"Key": n} for n in names[: self.errors]]}


def obj(name, hours_old):
    return {"Key": name, "LastModified": NOW - dt.timedelta(hours=hours_old)}


class OrphanTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def keys_file(self, text, age_seconds=0):
        p = Path(self.tmp.name) / "keep.csv"
        p.write_text(text, encoding="utf-8")
        t = time.time() - age_seconds
        os.utime(p, (t, t))
        return str(p)

    def args(self, keys, delete=False, min_age=48, max_delete=200):
        return argparse.Namespace(keys=keys, delete=delete, min_age_hours=min_age, max_delete=max_delete)

    def run_with(self, client, args):
        lines = []
        code = ro.run(args, client_factory=lambda: (client, "bucket"), now=NOW, out=lines.append)
        return code, "\n".join(lines)

    def objects(self):
        return [
            obj(f"full/{K1}", 100), obj(f"thumb/{K1}", 100),   # kept
            obj(f"full/{K2}", 100), obj(f"thumb/{K2}", 100),   # orphan
            obj(f"full/{K3}", 2), obj(f"thumb/{K3}", 2),       # orphan but too young
            obj("full/README.txt", 100),                       # unknown name
        ]

    def test_lists_without_deleting(self):
        client = FakeClient(self.objects())
        code, out = self.run_with(client, self.args(self.keys_file(f"storage_key\n{K1}\n")))
        self.assertEqual(code, 0)
        self.assertEqual(client.deleted, [])
        self.assertIn(f"öksüz  full/{K2}", out)
        self.assertIn(f"öksüz  thumb/{K2}", out)
        self.assertNotIn(f"öksüz  full/{K3}", out)
        self.assertIn("tanınmayan  full/README.txt", out)

    def test_deletes_only_old_orphans(self):
        client = FakeClient(self.objects())
        code, _ = self.run_with(client, self.args(self.keys_file(f'"{K1}"\n\n'), delete=True))
        self.assertEqual(code, 0)
        self.assertEqual(sorted(client.deleted), [f"full/{K2}", f"thumb/{K2}"])

    def test_reports_delete_failures(self):
        client = FakeClient(self.objects(), errors=1)
        code, out = self.run_with(client, self.args(self.keys_file(K1), delete=True))
        self.assertEqual(code, 1)
        self.assertIn("başarısız: 1", out)

    def test_refuses_stale_keys_file(self):
        with self.assertRaises(ro.OrphanError):
            ro.read_keys(self.keys_file(K1, age_seconds=2 * 3600))

    def test_refuses_empty_keys_file(self):
        with self.assertRaises(ro.OrphanError):
            ro.read_keys(self.keys_file("storage_key\n\n"))

    def test_refuses_garbage_line(self):
        with self.assertRaises(ro.OrphanError):
            ro.read_keys(self.keys_file(f"{K1}\nnot-a-key\n"))

    def test_refuses_short_min_age(self):
        with self.assertRaises(ro.OrphanError):
            self.run_with(FakeClient([]), self.args(self.keys_file(K1), min_age=24))

    def test_refuses_too_many_deletes(self):
        client = FakeClient(self.objects())
        with self.assertRaises(ro.OrphanError):
            self.run_with(client, self.args(self.keys_file(K1), delete=True, max_delete=1))
        self.assertEqual(client.deleted, [])

    def test_classify_keeps_unknown_and_young(self):
        listed = [(o["Key"], o["LastModified"]) for o in self.objects()]
        orphans, young, unknown = ro.classify(listed, {K1}, NOW, 48)
        self.assertEqual(orphans, [f"full/{K2}", f"thumb/{K2}"])
        self.assertEqual(young, [f"full/{K3}", f"thumb/{K3}"])
        self.assertEqual(unknown, ["full/README.txt"])

    def test_delete_batches_of_1000(self):
        names = [f"full/{i:032x}.webp" for i in range(2500)]
        client = FakeClient([])
        self.assertEqual(ro.delete_objects(client, "bucket", names), 0)
        self.assertEqual(len(client.deleted), 2500)


if __name__ == "__main__":
    unittest.main()
