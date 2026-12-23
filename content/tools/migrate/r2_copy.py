"""Copies image files from the dev R2 bucket to the production bucket (A10.3d).

For every storage key: `full/<key>` and `thumb/<key>`, the same name, the same
Content-Type and Cache-Control as the source. Never overwrites: an object that
already exists in production is compared by SHA-256 and reported.

Keys: `a10_3d_keys.txt` from build_import.py (or, for --verify, the CSV of
`sql/a10_3d_prod_keys.sql`); header `storage_key`, one key per line.

Credentials only from the environment (two separate R2 API tokens), never
printed:
    R2_ACCOUNT_ID
    SRC_R2_ACCESS_KEY_ID, SRC_R2_SECRET_ACCESS_KEY, SRC_R2_BUCKET   dev, read-only
    DST_R2_ACCESS_KEY_ID, DST_R2_SECRET_ACCESS_KEY, DST_R2_BUCKET   production

Usage (PowerShell, repository root):
    .venv\\Scripts\\python content\\tools\\migrate\\r2_copy.py --keys content\\_local\\out\\a10_3d_keys.txt
    .venv\\Scripts\\python content\\tools\\migrate\\r2_copy.py --keys ... --copy
    .venv\\Scripts\\python content\\tools\\migrate\\r2_copy.py --keys prod_keys.csv --verify

Modes:
  (default)  dry run: HEAD in both buckets, prints the plan, changes nothing
  --copy     copies the missing objects (PUT with If-None-Match: *), then
             downloads each copy and compares SHA-256 and headers
  --verify   production only: every object exists with image/webp (for
             .webp keys) and the immutable Cache-Control

Output: counts and the names of problem objects (opaque keys). Exit code 0 =
all good, 1 = some object failed, 2 = usage or configuration error.
"""

import argparse
import hashlib
import os
import re
import sys
from pathlib import Path

KEY_RE = re.compile(r"^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$")
VARIANTS = ("full", "thumb")
# Same value as content/tools/upload/histo_upload.py CACHE_CONTROL and the
# admin-upload Edge Function (a test keeps them equal).
CACHE_CONTROL = "public, max-age=31536000, immutable"
WEBP = "image/webp"
MAX_KEYS = 5000
COMMON_ENV = ("R2_ACCOUNT_ID",)
SIDE_ENV = ("R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_BUCKET")


class CopyError(Exception):
    """Usage/configuration problem. Never contains a credential."""


# ---------------------------------------------------------------- helpers
def safe_error(ex):
    """Exception name + S3 error code, without any message body."""
    code = ""
    resp = getattr(ex, "response", None)
    if isinstance(resp, dict):
        code = resp.get("Error", {}).get("Code", "")
    return f"{type(ex).__name__}{(' ' + code) if code else ''}"


def _error_code(ex):
    resp = getattr(ex, "response", None)
    if not isinstance(resp, dict):
        return ""
    code = str(resp.get("Error", {}).get("Code", ""))
    status = resp.get("ResponseMetadata", {}).get("HTTPStatusCode")
    return code or (str(status) if status else "")


def is_not_found(ex):
    return _error_code(ex) in ("404", "NoSuchKey", "NotFound")


def is_precondition_failed(ex):
    return _error_code(ex) in ("412", "PreconditionFailed")


def read_keys(path):
    p = Path(path)
    if not p.is_file():
        raise CopyError(f"Anahtar dosyası yok: {p}")
    keys = []
    seen = set()
    for number, raw in enumerate(p.read_text(encoding="utf-8-sig").splitlines(), start=1):
        line = raw.strip().strip('"').strip()
        if not line or line == "storage_key":
            continue
        if not KEY_RE.match(line):
            raise CopyError(f"Satır {number} bir depolama anahtarı değil; dosyayı kontrol et.")
        if line not in seen:
            seen.add(line)
            keys.append(line)
    if not keys:
        raise CopyError("Anahtar dosyası boş.")
    if len(keys) > MAX_KEYS:
        raise CopyError(f"En çok {MAX_KEYS} anahtar.")
    return keys


def object_names(keys):
    return [f"{v}/{k}" for k in keys for v in VARIANTS]


def check_env(env, sides):
    names = list(COMMON_ENV) + [f"{s}_{n}" for s in sides for n in SIDE_ENV]
    missing = [n for n in names if not env.get(n)]
    if missing:
        raise CopyError("Eksik ortam değişkenleri: " + ", ".join(missing))
    if "SRC" in sides and "DST" in sides:
        if env["SRC_R2_BUCKET"] == env["DST_R2_BUCKET"]:
            raise CopyError("SRC_R2_BUCKET ve DST_R2_BUCKET aynı: kaynak ve hedef farklı bucket olmalı.")
        if env["SRC_R2_ACCESS_KEY_ID"] == env["DST_R2_ACCESS_KEY_ID"]:
            raise CopyError("SRC ve DST aynı jetonu kullanıyor: dev için salt-okur ayrı bir jeton oluştur.")


def make_client(env, side):
    """(s3 client, bucket) for side 'SRC' or 'DST'."""
    import boto3
    from botocore.config import Config

    client = boto3.client(
        "s3",
        endpoint_url=f"https://{env['R2_ACCOUNT_ID']}.r2.cloudflarestorage.com",
        aws_access_key_id=env[f"{side}_R2_ACCESS_KEY_ID"],
        aws_secret_access_key=env[f"{side}_R2_SECRET_ACCESS_KEY"],
        region_name="auto",
        config=Config(
            # R2 does not need (and older R2 rejected) the default CRC checksums
            # newer boto3 sends.
            request_checksum_calculation="when_required",
            response_checksum_validation="when_required",
            retries={"max_attempts": 5, "mode": "standard"},
            connect_timeout=10,
            read_timeout=60,
        ),
    )
    return client, env[f"{side}_R2_BUCKET"]


def head(client, bucket, name):
    """Metadata dict or None if the object does not exist."""
    try:
        r = client.head_object(Bucket=bucket, Key=name)
    except Exception as ex:  # noqa: BLE001
        if is_not_found(ex):
            return None
        raise
    return {"content_type": r.get("ContentType"), "cache_control": r.get("CacheControl"),
            "length": r.get("ContentLength")}


def fetch(client, bucket, name):
    """(body bytes, content_type, cache_control)."""
    r = client.get_object(Bucket=bucket, Key=name)
    body = r["Body"].read()
    return body, r.get("ContentType"), r.get("CacheControl")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def expected_type(name):
    return WEBP if name.endswith(".webp") else None


# ---------------------------------------------------------------- modes
def plan(src, src_bucket, dst, dst_bucket, names):
    """{name: 'copy' | 'exists' | 'missing_source'} and header anomalies."""
    result, odd = {}, []
    for name in names:
        s = head(src, src_bucket, name)
        d = head(dst, dst_bucket, name)
        if d is not None:
            result[name] = "exists"
        elif s is None:
            result[name] = "missing_source"
        else:
            result[name] = "copy"
        if s is not None:
            want = expected_type(name)
            if (want and s["content_type"] != want) or s["cache_control"] != CACHE_CONTROL:
                odd.append(name)
    return result, odd


def compare_existing(src, src_bucket, dst, dst_bucket, name):
    """'exists_same' | 'exists_different' (by SHA-256 of both bodies)."""
    a, _, _ = fetch(src, src_bucket, name)
    b, _, _ = fetch(dst, dst_bucket, name)
    return "exists_same" if sha256(a) == sha256(b) else "exists_different"


def copy_one(src, src_bucket, dst, dst_bucket, name):
    """'copied' | 'exists_same' | 'exists_different' | 'missing_source' | 'verify_failed'."""
    if head(dst, dst_bucket, name) is not None:
        return compare_existing(src, src_bucket, dst, dst_bucket, name)
    try:
        body, content_type, cache_control = fetch(src, src_bucket, name)
    except Exception as ex:  # noqa: BLE001
        if is_not_found(ex):
            return "missing_source"
        raise
    digest = sha256(body)
    put = {"Bucket": dst_bucket, "Key": name, "Body": body, "IfNoneMatch": "*"}
    if content_type:
        put["ContentType"] = content_type
    if cache_control:
        put["CacheControl"] = cache_control
    try:
        dst.put_object(**put)
    except Exception as ex:  # noqa: BLE001
        if is_precondition_failed(ex):
            # Appeared between HEAD and PUT: never overwrite, compare instead.
            return compare_existing(src, src_bucket, dst, dst_bucket, name)
        raise
    copy, ct, cc = fetch(dst, dst_bucket, name)
    if sha256(copy) != digest or ct != content_type or cc != cache_control:
        return "verify_failed"
    return "copied"


def run_dry(env, names, client_factory, out):
    src, src_bucket = client_factory(env, "SRC")
    dst, dst_bucket = client_factory(env, "DST")
    out(f"Kaynak: {src_bucket}  Hedef: {dst_bucket}  Nesne: {len(names)} (kuru çalışma, değişiklik yok)")
    result, odd = plan(src, src_bucket, dst, dst_bucket, names)
    counts = {k: sum(1 for v in result.values() if v == k) for k in ("copy", "exists", "missing_source")}
    out(f"Kopyalanacak: {counts['copy']}  hedefte var: {counts['exists']}  kaynakta yok: {counts['missing_source']}")
    for name, state in result.items():
        if state == "missing_source":
            out(f"  kaynakta yok  {name}")
    if odd:
        out(f"Uyarı: {len(odd)} kaynak nesnenin Content-Type/Cache-Control'ü beklenenden farklı "
            "(olduğu gibi kopyalanır):")
        for name in odd:
            out(f"  başlık  {name}")
    if counts["missing_source"]:
        return 1
    if counts["copy"]:
        out("Kopyalamak için --copy ekle.")
    else:
        out("Kopyalanacak nesne yok: hepsi hedefte. (İçerik eşitliği --copy ile karşılaştırılır.)")
    return 0


def run_copy(env, names, client_factory, out):
    src, src_bucket = client_factory(env, "SRC")
    dst, dst_bucket = client_factory(env, "DST")
    out(f"Kaynak: {src_bucket}  Hedef: {dst_bucket}  Nesne: {len(names)} (kopyalama)")
    states = {}
    for i, name in enumerate(names, start=1):
        try:
            states[name] = copy_one(src, src_bucket, dst, dst_bucket, name)
        except Exception as ex:  # noqa: BLE001
            states[name] = "error:" + safe_error(ex)
        if i % 50 == 0:
            out(f"  ... {i}/{len(names)}")
    order = ("copied", "exists_same", "exists_different", "missing_source", "verify_failed")
    counts = {k: sum(1 for v in states.values() if v == k) for k in order}
    errors = {n: s for n, s in states.items() if s.startswith("error:")}
    out(f"Kopyalandı (SHA-256 doğrulandı): {counts['copied']}  zaten var, aynı: {counts['exists_same']}")
    out(f"Zaten var, FARKLI: {counts['exists_different']}  kaynakta yok: {counts['missing_source']}  "
        f"doğrulama başarısız: {counts['verify_failed']}  hata: {len(errors)}")
    for name, state in states.items():
        if state in ("exists_different", "missing_source", "verify_failed"):
            out(f"  {state}  {name}")
    for name, state in errors.items():
        out(f"  {state}  {name}")
    bad = counts["exists_different"] + counts["missing_source"] + counts["verify_failed"] + len(errors)
    if bad:
        out("Sorunlu nesneler var: içe aktarma SQL'ini ÇALIŞTIRMA. Nedeni gider, betiği yeniden çalıştır "
            "(başarılı kopyalar atlanır).")
        return 1
    out("Tamam: tüm nesneler hedefte ve kaynakla aynı.")
    return 0


def run_verify(env, names, client_factory, out):
    dst, dst_bucket = client_factory(env, "DST")
    out(f"Hedef: {dst_bucket}  Nesne: {len(names)} (doğrulama)")
    missing, wrong = [], []
    for name in names:
        try:
            meta = head(dst, dst_bucket, name)
        except Exception as ex:  # noqa: BLE001
            wrong.append((name, safe_error(ex)))
            continue
        if meta is None:
            missing.append(name)
            continue
        want = expected_type(name)
        if (want and meta["content_type"] != want) or meta["cache_control"] != CACHE_CONTROL:
            wrong.append((name, "başlık"))
    out(f"Var ve doğru: {len(names) - len(missing) - len(wrong)}  yok: {len(missing)}  sorunlu: {len(wrong)}")
    for name in missing:
        out(f"  yok  {name}")
    for name, why in wrong:
        out(f"  {why}  {name}")
    return 1 if missing or wrong else 0


def run(args, env=None, client_factory=None, out=print):
    env = os.environ if env is None else env
    client_factory = client_factory or make_client
    keys = read_keys(args.keys)
    names = object_names(keys)
    check_env(env, ("DST",) if args.verify else ("SRC", "DST"))
    out(f"Anahtar: {len(keys)}  ({len(names)} nesne: full/ + thumb/)")
    if args.verify:
        return run_verify(env, names, client_factory, out)
    if args.copy:
        return run_copy(env, names, client_factory, out)
    return run_dry(env, names, client_factory, out)


def parse_args(argv):
    p = argparse.ArgumentParser(description="Dev R2 bucket'ından canlıya görsel dosyası kopyalar (A10.3d).")
    p.add_argument("--keys", required=True, help="a10_3d_keys.txt ya da canlı anahtar CSV'si")
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--copy", action="store_true", help="eksik nesneleri gerçekten kopyala")
    mode.add_argument("--verify", action="store_true", help="yalnız hedefte varlık ve başlıkları denetle")
    return p.parse_args(argv)


def main(argv=None):
    try:
        return run(parse_args(argv))
    except CopyError as e:
        print(f"HATA: {e}", file=sys.stderr)
        return 2
    except Exception as e:  # noqa: BLE001 - never echo request details
        print(f"HATA: {safe_error(e)}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
