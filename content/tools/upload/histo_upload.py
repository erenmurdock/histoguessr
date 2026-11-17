"""HistoGuessr image upload pipeline (A4.1).

Reads content/_local/inbox/images.csv + source images, produces metadata-free
WebP variants (full/thumb), uploads them to Cloudflare R2 and writes one SQL
file (single transaction) for images + image_answers + image_hints.
Never connects to the database. Credentials come only from environment
variables and are never printed, logged or written to disk.

Usage: python histo_upload.py [--inbox DIR] [--dry-run]

Replace mode (A4.2): re-encode an already uploaded image (optionally cropped)
and overwrite its full/ and thumb/ objects under the SAME storage_key; no new
row, no answer data, no secret SQL:
  python histo_upload.py --replace 16_kahire.jpg --crop 18,15,1010,768 [--dry-run]
  python histo_upload.py --replace-csv content/_local/out/crops/replace.csv [--dry-run]
"""

import argparse
import csv
import datetime as dt
import hashlib
import io
import math
import os
import re
import secrets
import shutil
import sys
import uuid
from dataclasses import dataclass, field
from pathlib import Path

from PIL import Image, ImageCms, ImageOps, UnidentifiedImageError

LOCAL = Path(__file__).resolve().parents[2] / "_local"
DEFAULT_INBOX = LOCAL / "inbox"

KEY_RE = re.compile(r"^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$")  # = DB rule
ID_RE = re.compile(r"^[a-z][a-z0-9_]{1,31}$")
COUNTRY_RE = re.compile(r"^[A-Z]{2}$")
URL_RE = re.compile(r"^https?://\S+$")
CONTROL_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")

ERAS = {"ancient", "medieval", "early_modern", "nineteenth_century", "early_twentieth", "modern"}
REGIONS = {"turkey", "europe", "middle_east", "asia", "africa", "americas", "oceania"}

MIN_LONG_EDGE = 1000
FULL_MAX = 1600
THUMB_MAX = 480
CACHE_CONTROL = "public, max-age=31536000, immutable"
ENV_NAMES = ("R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_BUCKET")

COLUMNS = [
    "file", "kind", "era_id", "region_id", "country_code", "internal_title",
    "year_min", "year_max", "lat", "lng", "acceptance_radius_km",
    "location_label_tr", "location_label_en", "result_title_tr", "result_title_en",
    "source_url", "author", "license", "ai_model", "ai_prompt", "ai_generated_on",
    "ai_check_clothing", "ai_check_architecture", "ai_check_objects_text",
] + [f"hint{i}_{f}_{l}" for i in (1, 2, 3) for f in ("title", "body") for l in ("tr", "en")]

Image.MAX_IMAGE_PIXELS = 200_000_000


class RowError(Exception):
    pass


# ---------------------------------------------------------------- licenses
_CC_BY = re.compile(r"^cc by(-sa)? \d\.\d$")


def license_ok(value):
    v = re.sub(r"\s+", " ", value.strip().lower().replace("_", " "))
    if v in ("public domain", "cc0", "cc0 1.0"):
        return True
    if re.search(r"\b(nc|nd)\b|-nc|-nd", v):
        return False
    return bool(_CC_BY.match(v))


# ---------------------------------------------------------------- CSV rows
def _text(row, col, errors, lo=1, hi=200, required=True):
    raw = row.get(col)
    v = (raw or "").strip()
    if not v:
        if required:
            errors.append(f"{col}: zorunlu alan boş")
        return None
    if CONTROL_RE.search(v):
        errors.append(f"{col}: kontrol karakteri içeriyor")
        return None
    if not lo <= len(v) <= hi:
        errors.append(f"{col}: uzunluk {lo}-{hi} olmalı (şu an {len(v)})")
        return None
    return v


def _num(row, col, errors, kind=float, lo=None, hi=None, lo_open=False):
    v = (row.get(col) or "").strip()
    if not v:
        errors.append(f"{col}: zorunlu alan boş")
        return None
    try:
        n = int(v) if kind is int else float(v)
    except ValueError:
        errors.append(f"{col}: sayı değil ({v!r})")
        return None
    if kind is float and not math.isfinite(n):
        errors.append(f"{col}: sonlu bir sayı olmalı")
        return None
    if (lo is not None and (n <= lo if lo_open else n < lo)) or (hi is not None and n > hi):
        errors.append(f"{col}: aralık dışı ({v})")
        return None
    return n


def _bool(row, col, errors):
    v = (row.get(col) or "").strip().lower()
    if v in ("", "0", "false", "no", "hayir", "hayır"):
        return False
    if v in ("1", "true", "yes", "evet"):
        return True
    errors.append(f"{col}: true/false olmalı ({v!r})")
    return False


def validate_row(row):
    """Return (clean dict, errors list)."""
    e = []
    d = {}
    d["file"] = _text(row, "file", e, hi=300)
    kind = (row.get("kind") or "").strip()
    if kind not in ("real", "ai"):
        e.append("kind: 'real' veya 'ai' olmalı")
    d["kind"] = kind
    era = (row.get("era_id") or "").strip()
    if era not in ERAS:
        e.append(f"era_id: geçersiz ({era!r}); izinli: {', '.join(sorted(ERAS))}")
    d["era_id"] = era
    region = (row.get("region_id") or "").strip()
    if region not in REGIONS:
        e.append(f"region_id: geçersiz ({region!r}); izinli: {', '.join(sorted(REGIONS))}")
    d["region_id"] = region
    cc = (row.get("country_code") or "").strip()
    if not COUNTRY_RE.match(cc):
        e.append("country_code: iki büyük harf olmalı (ISO 3166-1 alpha-2)")
    d["country_code"] = cc
    if cc == "TR" and region != "turkey":
        e.append("region_id: Türkiye'deki görseller her zaman 'turkey' olmalı")
    d["internal_title"] = _text(row, "internal_title", e)
    d["year_min"] = _num(row, "year_min", e, int, -9999, 2100)
    d["year_max"] = _num(row, "year_max", e, int, -9999, 2100)
    if d["year_min"] is not None and d["year_max"] is not None and d["year_min"] > d["year_max"]:
        e.append("year_min, year_max'tan büyük olamaz")
    d["lat"] = _num(row, "lat", e, float, -90, 90)
    d["lng"] = _num(row, "lng", e, float, -180, 180)
    d["acceptance_radius_km"] = _num(row, "acceptance_radius_km", e, float, 0, 5000, lo_open=True)
    for c in ("location_label_tr", "location_label_en", "result_title_tr", "result_title_en"):
        d[c] = _text(row, c, e)

    real = kind == "real"
    d["source_url"] = _text(row, "source_url", e, hi=2000, required=real)
    if d["source_url"] and not URL_RE.match(d["source_url"]):
        e.append("source_url: http(s) adresi olmalı")
    d["author"] = _text(row, "author", e, hi=300, required=real)
    d["license"] = _text(row, "license", e, hi=100, required=real)
    if d["license"] and not license_ok(d["license"]):
        e.append(
            f"license: {d['license']!r} kabul edilmiyor "
            "(izinli: Public Domain, CC0, CC BY *, CC BY-SA *; NC/ND yasak)"
        )
    ai_cols = ("ai_model", "ai_prompt", "ai_generated_on")
    d["ai_model"] = _text(row, "ai_model", e, hi=100, required=kind == "ai")
    d["ai_prompt"] = _text(row, "ai_prompt", e, hi=4000, required=kind == "ai")
    d["ai_generated_on"] = _text(row, "ai_generated_on", e, hi=10, required=kind == "ai")
    if d["ai_generated_on"]:
        try:
            dt.date.fromisoformat(d["ai_generated_on"])
        except ValueError:
            e.append("ai_generated_on: YYYY-MM-DD olmalı")
    if real and any(d[c] for c in ai_cols):
        e.append("gerçek görselde ai_model/ai_prompt/ai_generated_on boş olmalı")
    flags = [_bool(row, c, e) for c in ("ai_check_clothing", "ai_check_architecture", "ai_check_objects_text")]
    d["ai_check_clothing"], d["ai_check_architecture"], d["ai_check_objects_text"] = flags
    if kind == "ai" and not all(flags):
        e.append("AI görsel yayınlanmak için üç kontrol bayrağı (kıyafet, mimari, nesne/yazı) true olmalı")
    if real and any(flags):
        e.append("gerçek görselde ai_check_* bayrakları true olamaz")
    for i in (1, 2, 3):
        for l in ("tr", "en"):
            d[f"hint{i}_title_{l}"] = _text(row, f"hint{i}_title_{l}", e, hi=80)
            d[f"hint{i}_body_{l}"] = _text(row, f"hint{i}_body_{l}", e, hi=500)
    return d, e


def read_csv(path):
    with open(path, newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        missing = [c for c in COLUMNS if c not in (reader.fieldnames or [])]
        if missing:
            raise RowError("CSV'de eksik sütunlar: " + ", ".join(missing))
        return list(reader)


# ---------------------------------------------------------------- imaging
_SRGB = None


def _srgb():
    global _SRGB
    if _SRGB is None:
        _SRGB = ImageCms.createProfile("sRGB")
    return _SRGB


def _is_srgb(profile):
    try:
        desc = ImageCms.getProfileDescription(profile) or ""
    except ImageCms.PyCMSError:
        return False
    return "srgb" in desc.lower()


def to_srgb_rgb(img):
    """Orientation applied, colour managed to sRGB, plain RGB, no profile."""
    img = ImageOps.exif_transpose(img)
    icc = img.info.get("icc_profile")
    if img.mode == "P":
        img = img.convert("RGBA")
    if img.mode in ("LA", "PA"):
        img = img.convert("RGBA")
    if img.mode == "RGBA":
        bg = Image.new("RGB", img.size, (255, 255, 255))
        bg.paste(img, mask=img.getchannel("A"))
        img = bg
    if icc and img.mode in ("RGB", "L", "CMYK"):
        try:
            src = ImageCms.ImageCmsProfile(io.BytesIO(icc))
            if not _is_srgb(src):
                img = ImageCms.profileToProfile(img, src, _srgb(), outputMode="RGB")
        except (ImageCms.PyCMSError, OSError):
            pass  # unreadable profile: fall back to plain conversion
    if img.mode != "RGB":
        img = img.convert("RGB")  # L (grayscale), CMYK without profile, I;16 ...
    img.info.pop("icc_profile", None)
    return img


def _resized(img, max_edge):
    w, h = img.size
    long_edge = max(w, h)
    if long_edge <= max_edge:
        return img.copy()
    s = max_edge / long_edge
    return img.resize((max(1, round(w * s)), max(1, round(h * s))), Image.LANCZOS)


def encode_webp(img, quality, method=6):
    buf = io.BytesIO()
    img.save(buf, "WEBP", quality=quality, method=method)  # no exif/icc/xmp passed
    return buf.getvalue()


def assert_no_metadata(data):
    with Image.open(io.BytesIO(data)) as chk:
        if chk.getexif() or chk.info.get("icc_profile") or chk.info.get("xmp") or chk.info.get("exif"):
            raise RowError("çıktıda metadata bulundu")
    for tag in riff_chunks(data):
        if tag in (b"EXIF", b"XMP ", b"ICCP"):
            raise RowError(f"çıktıda {tag.decode().strip()} bloğu bulundu")


def riff_chunks(data):
    """FourCC tags of the top-level chunks of a RIFF/WebP file."""
    if data[:4] != b"RIFF" or data[8:12] != b"WEBP":
        raise RowError("çıktı geçerli bir WebP değil")
    pos, tags = 12, []
    while pos + 8 <= len(data):
        tags.append(data[pos:pos + 4])
        size = int.from_bytes(data[pos + 4:pos + 8], "little")
        pos += 8 + size + (size & 1)
    return tags


@dataclass
class Processed:
    full: bytes
    thumb: bytes
    width: int
    height: int
    warnings: list = field(default_factory=list)


def parse_crop(text):
    """'left,top,right,bottom' (pixels, right/bottom exclusive) -> 4 ints."""
    try:
        box = tuple(int(x) for x in str(text).split(","))
    except ValueError:
        raise RowError(f"kırpma kutusu 'sol,üst,sağ,alt' (tam sayı) olmalı: {text!r}")
    if len(box) != 4:
        raise RowError(f"kırpma kutusu 4 sayı olmalı: {text!r}")
    return box


def apply_crop(img, crop):
    left, top, right, bottom = crop
    w, h = img.size
    if not (0 <= left < right <= w and 0 <= top < bottom <= h):
        raise RowError(f"kırpma kutusu görsel dışında: {crop} (görsel {w}x{h}, yönlendirme uygulanmış)")
    return img.crop(crop)


def process_image(path, crop=None, min_edge=MIN_LONG_EDGE):
    try:
        img = Image.open(path)
        img.load()
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as ex:
        ext = Path(path).suffix.lower()
        hint = " (HEIC/HEIF desteklenmiyor; JPEG ya da PNG'ye çevirin)" if ext in (".heic", ".heif") else ""
        raise RowError(f"görsel okunamadı{hint}: {type(ex).__name__}")
    with img:
        rgb = to_srgb_rgb(img)  # orientation applied first: the crop box is in these pixels
    if crop is not None:
        rgb = apply_crop(rgb, crop)
    long_edge = max(rgb.size)
    if long_edge < min_edge:
        raise RowError(f"görsel çok küçük: uzun kenar {long_edge} px (en az {min_edge})")
    warnings = []
    if long_edge < FULL_MAX:
        warnings.append(f"uzun kenar {long_edge} px (1600'den küçük; büyütülmez)")
    full_img = _resized(rgb, FULL_MAX)
    thumb_img = _resized(rgb, THUMB_MAX)
    full, thumb = encode_webp(full_img, 82), encode_webp(thumb_img, 80)
    assert_no_metadata(full)
    assert_no_metadata(thumb)
    return Processed(full, thumb, full_img.width, full_img.height, warnings)


def new_storage_key():
    key = secrets.token_hex(16) + ".webp"
    assert KEY_RE.match(key)
    return key


# ---------------------------------------------------------------- SQL
def q(value):
    """SQL string literal (standard_conforming_strings = on)."""
    return "'" + str(value).replace("'", "''") + "'"


def _n(v):
    return repr(float(v)) if isinstance(v, float) else str(int(v))


def _opt(v):
    return "null" if v is None else q(v)


def image_sql(entry):
    d, iid = entry["data"], entry["image_id"]
    out = [
        "insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, "
        "width, height, internal_title, ai_check_clothing, ai_check_architecture, ai_check_objects_text) values ("
        f"{q(iid)}, {q(d['kind'])}, 'published', {q(d['era_id'])}, {q(d['region_id'])}, {q(d['country_code'])}, "
        f"{q(entry['storage_key'])}, {entry['width']}, {entry['height']}, {q(d['internal_title'])}, "
        f"{str(d['ai_check_clothing']).lower()}, {str(d['ai_check_architecture']).lower()}, "
        f"{str(d['ai_check_objects_text']).lower()});",
        "insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km, "
        "location_label_tr, location_label_en, result_title_tr, result_title_en, source_url, author, license, "
        "ai_model, ai_prompt, ai_generated_on) values ("
        f"{q(iid)}, {q(d['kind'])}, {_n(d['year_min'])}, {_n(d['year_max'])}, {_n(d['lat'])}, {_n(d['lng'])}, "
        f"{_n(d['acceptance_radius_km'])}, {q(d['location_label_tr'])}, {q(d['location_label_en'])}, "
        f"{q(d['result_title_tr'])}, {q(d['result_title_en'])}, {_opt(d['source_url'])}, {_opt(d['author'])}, "
        f"{_opt(d['license'])}, {_opt(d['ai_model'])}, {_opt(d['ai_prompt'])}, "
        f"{'null' if not d['ai_generated_on'] else q(d['ai_generated_on']) + '::date'});",
    ]
    for i in (1, 2, 3):
        out.append(
            "insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en) values ("
            f"{q(iid)}, {i}, {q(d[f'hint{i}_title_tr'])}, {q(d[f'hint{i}_title_en'])}, "
            f"{q(d[f'hint{i}_body_tr'])}, {q(d[f'hint{i}_body_en'])});"
        )
    return "\n".join(out)


def build_sql(entries):
    parts = [
        "-- Generated by content/tools/upload/histo_upload.py (A4.1). CONTAINS SECRET ANSWERS: never commit.",
        "begin;",
        "set local standard_conforming_strings = on;",
        "",
    ]
    for e in entries:
        parts.append(f"-- {e['storage_key']}")
        parts.append(image_sql(e))
        parts.append("")
    parts.append("commit;")
    return "\n".join(parts) + "\n"


# ---------------------------------------------------------------- manifest
def load_manifest(path):
    if not path.exists():
        return {}
    import json
    return json.loads(path.read_text(encoding="utf-8"))


def save_manifest(path, manifest):
    import json
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    tmp.replace(path)


# ---------------------------------------------------------------- R2
class MissingCredentials(Exception):
    pass


def make_r2_client(env=None):
    """Returns (s3 client, bucket). Reads credentials only from the environment."""
    env = os.environ if env is None else env
    missing = [n for n in ENV_NAMES if not env.get(n)]
    if missing:
        raise MissingCredentials("Eksik ortam değişkenleri: " + ", ".join(missing))
    import boto3
    client = boto3.client(
        "s3",
        endpoint_url=f"https://{env['R2_ACCOUNT_ID']}.r2.cloudflarestorage.com",
        aws_access_key_id=env["R2_ACCESS_KEY_ID"],
        aws_secret_access_key=env["R2_SECRET_ACCESS_KEY"],
        region_name="auto",
    )
    return client, env["R2_BUCKET"]


def safe_error(ex):
    """Exception text without any message body (could echo request details)."""
    code = ""
    resp = getattr(ex, "response", None)
    if isinstance(resp, dict):
        code = resp.get("Error", {}).get("Code", "")
    return f"{type(ex).__name__}{(' ' + code) if code else ''}"


def upload_pair(client, bucket, key, proc):
    for prefix, data in (("full", proc.full), ("thumb", proc.thumb)):
        client.put_object(
            Bucket=bucket, Key=f"{prefix}/{key}", Body=data,
            ContentType="image/webp", CacheControl=CACHE_CONTROL,
        )


# ---------------------------------------------------------------- main flow
def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def run(inbox, dry_run=False, client_factory=make_r2_client, out_dir=None, originals_dir=None,
        stdout=None, now=None):
    out = stdout or sys.stdout
    inbox = Path(inbox)
    out_dir = Path(out_dir) if out_dir else inbox.parent / "out"
    originals_dir = Path(originals_dir) if originals_dir else inbox.parent / "originals"
    manifest_path = out_dir / "manifest.json"
    stats = {"processed": 0, "uploaded": 0, "rejected": 0, "skipped": 0}
    sql_path = None

    def say(msg):
        print(msg, file=out)

    csv_path = inbox / "images.csv"
    if not csv_path.exists():
        say(f"HATA: {csv_path} bulunamadı")
        return 1, stats, None
    try:
        rows = read_csv(csv_path)
    except RowError as ex:
        say(f"HATA: {ex}")
        return 1, stats, None

    client = bucket = None
    if not dry_run:
        try:
            client, bucket = client_factory()
        except MissingCredentials as ex:
            say(f"HATA: {ex}")
            return 1, stats, None

    manifest = load_manifest(manifest_path)  # dry-run only reads it
    seen_files = set()
    ready = []  # entries uploaded (or would be) in this run

    for n, row in enumerate(rows, start=2):  # row 1 = header
        label = f"satır {n} ({(row.get('file') or '?').strip()})"
        d, errors = validate_row(row)
        if d["file"]:
            if d["file"] in seen_files:
                errors.append("file: CSV'de birden çok kez geçiyor")
            seen_files.add(d["file"])
        src = inbox / d["file"] if d["file"] else None
        if src is not None and (not src.is_file() or src.resolve().parent != inbox.resolve()):
            errors.append(f"file: {d['file']!r} inbox içinde bulunamadı")
        if errors:
            stats["rejected"] += 1
            say(f"RED  {label}:")
            for er in errors:
                say(f"       - {er}")
            continue
        digest = sha256_file(src)
        if digest in manifest:
            stats["skipped"] += 1
            say(f"ATLA {label}: zaten yüklenmiş")
            continue
        try:
            proc = process_image(src)
        except RowError as ex:
            stats["rejected"] += 1
            say(f"RED  {label}: {ex}")
            continue
        stats["processed"] += 1
        for w in proc.warnings:
            say(f"UYARI {label}: {w}")
        key = new_storage_key()
        used = {m["storage_key"] for m in manifest.values()}
        while key in used:
            key = new_storage_key()
        entry = {
            "image_id": str(uuid.uuid4()), "storage_key": key, "width": proc.width,
            "height": proc.height, "data": d, "sql_file": None,
            "source_name": d["file"],
        }
        if dry_run:
            say(f"TAMAM {label}: {proc.width}x{proc.height}, full {len(proc.full)} B, thumb {len(proc.thumb)} B, metadata yok (dry-run)")
            continue
        try:
            upload_pair(client, bucket, key, proc)
        except Exception as ex:  # noqa: BLE001 - never echo message bodies
            stats["rejected"] += 1
            say(f"HATA {label}: yükleme başarısız ({safe_error(ex)})")
            continue
        stats["uploaded"] += 1
        manifest[digest] = entry
        save_manifest(manifest_path, manifest)
        ready.append(digest)
        say(f"YÜKLENDİ {label}: {key} ({proc.width}x{proc.height})")

    if not dry_run:
        pending = [(h, m) for h, m in manifest.items() if m.get("sql_file") is None]
        if pending:
            stamp = (now or dt.datetime.now(dt.timezone.utc)).strftime("%Y%m%d_%H%M%S")
            sql_path = out_dir / f"images_{stamp}.sql"
            sql_path.write_text(build_sql([m for _, m in pending]), encoding="utf-8")
            for h, _ in pending:
                manifest[h]["sql_file"] = sql_path.name
            save_manifest(manifest_path, manifest)
        originals_dir.mkdir(parents=True, exist_ok=True)
        for h in ready:
            src = inbox / manifest[h]["source_name"]
            if src.exists():
                shutil.move(str(src), str(originals_dir / src.name))

    say("")
    say(
        f"Özet: işlendi {stats['processed']}, yüklendi {stats['uploaded']}, "
        f"reddedildi {stats['rejected']}, atlandı {stats['skipped']}"
        + (" (dry-run: yükleme ve SQL yok)" if dry_run else "")
    )
    if sql_path:
        say(f"SQL dosyası: {sql_path}")
    return (1 if stats["rejected"] else 0), stats, sql_path


# ---------------------------------------------------------------- replace mode
def read_replace_csv(path):
    """Columns: name (manifest source file name), crop ('l,t,r,b', may be empty), file (optional path)."""
    with open(path, newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        if "name" not in (reader.fieldnames or []):
            raise RowError("replace CSV'de 'name' sütunu yok (sütunlar: name, crop, file)")
        items = []
        for row in reader:
            file = (row.get("file") or "").strip()
            items.append({
                "name": (row.get("name") or "").strip(),
                "crop": (row.get("crop") or "").strip() or None,
                "file": Path(path).parent / file if file else None,
            })
        return items


def run_replace(items, dry_run=False, client_factory=make_r2_client, out_dir=None,
                originals_dir=None, stdout=None, now=None, min_edge=MIN_LONG_EDGE):
    """Overwrite full/ + thumb/ of already uploaded images (same storage_key).

    The database row is untouched, except that width/height (full-size pixel
    size) differ after a crop: the matching UPDATEs are printed and, outside
    dry-run, written to out/replace_dims_<time>.sql (optional, no secrets).
    """
    out = stdout or sys.stdout
    out_dir = Path(out_dir) if out_dir else LOCAL / "out"
    originals_dir = Path(originals_dir) if originals_dir else LOCAL / "originals"
    manifest_path = out_dir / "manifest.json"
    stats = {"processed": 0, "replaced": 0, "rejected": 0}
    updates = []

    def say(msg):
        print(msg, file=out)

    manifest = load_manifest(manifest_path)
    client = bucket = None
    if not dry_run:
        try:
            client, bucket = client_factory()
        except MissingCredentials as ex:
            say(f"HATA: {ex}")
            return 1, stats, None

    seen = set()
    for item in items:
        name = item["name"]
        label = f"değiştir ({name or '?'})"
        try:
            if not name:
                raise RowError("name boş")
            if name in seen:
                raise RowError("aynı görsel birden çok kez listelenmiş")
            seen.add(name)
            matches = [m for m in manifest.values() if m.get("source_name") == name]
            if len(matches) != 1:
                raise RowError(f"manifest'te {len(matches)} kayıt bulundu (tam 1 olmalı); önce yüklenmiş olmalı")
            entry = matches[0]
            crop = parse_crop(item["crop"]) if item["crop"] else None
            src = item["file"] or (originals_dir / name)
            if not Path(src).is_file():
                raise RowError(f"kaynak dosya bulunamadı: {src}")
            proc = process_image(src, crop=crop, min_edge=min_edge)
        except RowError as ex:
            stats["rejected"] += 1
            say(f"RED  {label}: {ex}")
            continue
        stats["processed"] += 1
        for w in proc.warnings:
            say(f"UYARI {label}: {w}")
        key = entry["storage_key"]
        box = ",".join(map(str, crop)) if crop else "yok"
        changed = (proc.width, proc.height) != (entry["width"], entry["height"])
        update = (
            f"update public.images set width = {proc.width}, height = {proc.height} "
            f"where storage_key = {q(key)};"
        )
        detail = (
            f"{key}: kırpma {box}; boyut {entry['width']}x{entry['height']} -> "
            f"{proc.width}x{proc.height}; full {len(proc.full)} B, thumb {len(proc.thumb)} B"
        )
        if dry_run:
            say(f"TAMAM {label}: {detail} (dry-run)")
            if changed:
                updates.append(update)
            continue
        try:
            client.head_object(Bucket=bucket, Key=f"full/{key}")  # must exist: never create orphans
            upload_pair(client, bucket, key, proc)
        except Exception as ex:  # noqa: BLE001 - never echo message bodies
            stats["rejected"] += 1
            say(f"HATA {label}: yükleme başarısız ({safe_error(ex)})")
            continue
        stats["replaced"] += 1
        entry["width"], entry["height"] = proc.width, proc.height
        entry["replaced_crop"] = box
        save_manifest(manifest_path, manifest)
        if changed:
            updates.append(update)
        say(f"DEĞİŞTİRİLDİ {label}: {detail}")

    sql_path = None
    if updates:
        say("")
        say("Boyut değişti: DB'deki images.width/height artık eski. İsteğe bağlı SQL (cevap verisi içermez):")
        for u in updates:
            say("  " + u)
        if not dry_run:
            stamp = (now or dt.datetime.now(dt.timezone.utc)).strftime("%Y%m%d_%H%M%S")
            sql_path = out_dir / f"replace_dims_{stamp}.sql"
            sql_path.write_text("begin;\n" + "\n".join(updates) + "\ncommit;\n", encoding="utf-8")
            say(f"SQL dosyası: {sql_path}")
    say("")
    say(
        f"Özet: işlendi {stats['processed']}, değiştirildi {stats['replaced']}, "
        f"reddedildi {stats['rejected']}" + (" (dry-run: yükleme yok)" if dry_run else "")
    )
    return (1 if stats["rejected"] else 0), stats, sql_path


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--inbox", default=str(DEFAULT_INBOX))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--replace", metavar="NAME", help="replace mode: manifest source file name")
    ap.add_argument("--crop", metavar="L,T,R,B", help="replace mode: crop box in pixels (right/bottom exclusive)")
    ap.add_argument("--replace-csv", metavar="FILE", help="replace mode: CSV with columns name,crop[,file]")
    ap.add_argument("--min-edge", type=int, default=MIN_LONG_EDGE, help="replace mode: smallest long edge (px)")
    args = ap.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    if args.replace or args.replace_csv:
        if args.replace and args.replace_csv:
            print("HATA: --replace ve --replace-csv birlikte kullanılamaz")
            return 1
        try:
            items = (
                read_replace_csv(args.replace_csv)
                if args.replace_csv
                else [{"name": args.replace, "crop": args.crop, "file": None}]
            )
        except (RowError, OSError) as ex:
            print(f"HATA: {ex}")
            return 1
        code, _, _ = run_replace(items, dry_run=args.dry_run, min_edge=args.min_edge)
        return code
    code, _, _ = run(args.inbox, dry_run=args.dry_run)
    return code


if __name__ == "__main__":
    sys.exit(main())
