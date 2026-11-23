"""Finds (and optionally deletes) orphaned upload files in R2 (A8.3b, K8).

An orphan is a `full/<key>` or `thumb/<key>` object whose storage key is not
in the list you export from the database: e.g. the Edge Function wrote the
files but a later step failed, an upload expired unused, or an image got a
new file. The script never connects to the database; you export the keys
that must be KEPT with this read-only query in the Supabase SQL Editor and
save the result (CSV download or plain text, one key per line):

    select storage_key from public.images
    union
    select storage_key from private.image_uploads
    where used_at is null and expires_at > now()
    order by 1;

Usage (PowerShell, from the repository root; R2 credentials only from the
environment: R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET):

    .venv\\Scripts\\python content\\tools\\upload\\r2_orphans.py --keys keep.csv
    .venv\\Scripts\\python content\\tools\\upload\\r2_orphans.py --keys keep.csv --delete

Safety rules:
  - lists only; deletes only with --delete
  - the keys file must be at most 1 hour old and contain at least one key;
    any line that is not a storage key stops the script
  - only objects older than --min-age-hours (default 48, minimum 25) are
    orphan candidates (an upload reservation lives 24 hours)
  - objects whose name is not `full|thumb/<32 hex>.<ext>` are reported, never
    deleted; other prefixes are never listed
  - --delete refuses more than --max-delete objects (default 200)
Credentials and object bodies are never printed.
"""

import argparse
import datetime as dt
import os
import re
import sys
import time
from pathlib import Path

KEY_RE = re.compile(r"^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$")
OBJECT_RE = re.compile(r"^(full|thumb)/([0-9a-f]{32}\.(?:webp|jpg|jpeg|png|avif))$")
PREFIXES = ("full/", "thumb/")
MAX_KEYS_FILE_AGE_SECONDS = 3600
MIN_AGE_FLOOR_HOURS = 25


class OrphanError(Exception):
    pass


def read_keys(path, now=None):
    """Storage keys to keep. Header `storage_key`, quotes and blank lines are
    ignored; anything else that is not a key is an error."""
    p = Path(path)
    if not p.is_file():
        raise OrphanError(f"Anahtar dosyası yok: {p}")
    now = time.time() if now is None else now
    if now - p.stat().st_mtime > MAX_KEYS_FILE_AGE_SECONDS:
        raise OrphanError("Anahtar dosyası 1 saatten eski: sorguyu yeniden çalıştırıp dosyayı yenile.")
    keys = set()
    for number, raw in enumerate(p.read_text(encoding="utf-8-sig").splitlines(), start=1):
        line = raw.strip().strip('"').strip()
        if not line or line == "storage_key":
            continue
        if not KEY_RE.match(line):
            raise OrphanError(f"Satır {number} bir depolama anahtarı değil; dosyayı kontrol et.")
        keys.add(line)
    if not keys:
        raise OrphanError("Anahtar dosyası boş: hiçbir şey silinmemeli, sorgu çıktısını kontrol et.")
    return keys


def list_objects(client, bucket):
    """[(name, last_modified)] under the two variant prefixes."""
    out = []
    paginator = client.get_paginator("list_objects_v2")
    for prefix in PREFIXES:
        for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
            for obj in page.get("Contents", []) or []:
                out.append((obj["Key"], obj["LastModified"]))
    return out


def classify(objects, keep, now, min_age_hours):
    """(orphans, too_young, unknown) object names."""
    cutoff = now - dt.timedelta(hours=min_age_hours)
    orphans, too_young, unknown = [], [], []
    for name, modified in objects:
        m = OBJECT_RE.match(name)
        if not m:
            unknown.append(name)
            continue
        if m.group(2) in keep:
            continue
        if modified > cutoff:
            too_young.append(name)
        else:
            orphans.append(name)
    return sorted(orphans), sorted(too_young), sorted(unknown)


def delete_objects(client, bucket, names):
    """Deletes in batches of 1000; returns the number of failures."""
    failures = 0
    for i in range(0, len(names), 1000):
        batch = names[i:i + 1000]
        resp = client.delete_objects(
            Bucket=bucket,
            Delete={"Objects": [{"Key": n} for n in batch], "Quiet": True},
        )
        failures += len(resp.get("Errors", []) or [])
    return failures


def run(args, client_factory=None, now=None, out=print):
    if args.min_age_hours < MIN_AGE_FLOOR_HOURS:
        raise OrphanError(f"--min-age-hours en az {MIN_AGE_FLOOR_HOURS} olmalı.")
    keep = read_keys(args.keys)
    if client_factory is None:
        from histo_upload import make_r2_client
        client_factory = make_r2_client
    client, bucket = client_factory()
    now = now or dt.datetime.now(dt.timezone.utc)

    objects = list_objects(client, bucket)
    orphans, too_young, unknown = classify(objects, keep, now, args.min_age_hours)
    out(f"Saklanacak anahtar: {len(keep)}  R2 nesnesi (full/ + thumb/): {len(objects)}")
    out(f"Öksüz (>{args.min_age_hours} saat): {len(orphans)}  yeni (dokunulmaz): {len(too_young)}"
        f"  tanınmayan ad (dokunulmaz): {len(unknown)}")
    for name in orphans:
        out(f"  öksüz  {name}")
    for name in unknown:
        out(f"  tanınmayan  {name}")

    if not args.delete:
        out("Silme yapılmadı (yalnız liste). Silmek için --delete ekle.")
        return 0
    if len(orphans) > args.max_delete:
        raise OrphanError(f"{len(orphans)} öksüz > --max-delete {args.max_delete}: önce listeyi kontrol et.")
    if not orphans:
        out("Silinecek bir şey yok.")
        return 0
    failures = delete_objects(client, bucket, orphans)
    out(f"Silinen: {len(orphans) - failures}  başarısız: {failures}")
    return 1 if failures else 0


def parse_args(argv):
    p = argparse.ArgumentParser(description="R2'deki öksüz yükleme dosyalarını bulur/siler (A8.3b).")
    p.add_argument("--keys", required=True, help="SQL Editor'den indirilen saklanacak anahtarlar (CSV ya da düz metin)")
    p.add_argument("--min-age-hours", type=int, default=48)
    p.add_argument("--max-delete", type=int, default=200)
    p.add_argument("--delete", action="store_true", help="öksüzleri gerçekten sil")
    return p.parse_args(argv)


def main(argv=None):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    try:
        return run(parse_args(argv))
    except OrphanError as e:
        print(f"HATA: {e}", file=sys.stderr)
        return 2
    except Exception as e:  # noqa: BLE001 - never echo request details
        from histo_upload import safe_error
        print(f"HATA: {safe_error(e)}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
