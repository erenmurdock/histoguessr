"""Builds the dev -> production content import (A10.3d).

Input: the single-row result of `sql/a10_3d_dev_export.sql`, run in the DEV
SQL Editor and saved with "Download CSV" (header `export`) or as the plain
JSON cell. The file contains SECRET answers (years, coordinates, hints,
stories, AI prompts): it stays under `content/_local/` (git-ignored) and is
deleted after the import.

Output (all under --out-dir, which must be inside content/_local/):
  a10_3d_import.sql    one begin ... commit script for the PRODUCTION SQL
                       Editor (or psql). SECRET: contains the answers.
  a10_3d_keys.txt      the storage keys (opaque, not secret) for r2_copy.py
  a10_3d_rollback.sql  deletes the imported images again (ids only), refuses
                       if any of them has been played

Usage (PowerShell, repository root):

    .venv\\Scripts\\python content\\tools\\migrate\\build_import.py `
        --export content\\_local\\out\\a10_3d_export.csv --expect 101

The script prints counts and file names only, never a value from the file.
Errors name the image's position in the export and the field, never its value.
"""

import argparse
import csv
import datetime as dt
import io
import json
import re
import sys
from decimal import Decimal
from pathlib import Path

FORMAT = "a10_3d.v1"
REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_OUT_DIR = REPO_ROOT / "content" / "_local" / "out"
IMPORT_NAME = "a10_3d_import.sql"
KEYS_NAME = "a10_3d_keys.txt"
ROLLBACK_NAME = "a10_3d_rollback.sql"

# The A3.4 dev seed: never leaves dev.
SEED_ID_RE = re.compile(r"^a3400000-0000-4000-8000-0000000000\d\d$")
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
KEY_RE = re.compile(r"^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$")
SLUG_RE = re.compile(r"^[a-z0-9_]{1,64}$")
COUNTRY_RE = re.compile(r"^[A-Z]{2}$")
TAG_RE = re.compile(r"^[a-z0-9_]{2,32}$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
TIMESTAMP_RE = re.compile(r"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(\.\d{1,6})?([+-]\d{2}(:?\d{2})?|Z)$")

# Exact column sets of the tables (A2.1 + A8.3). Any difference means the
# schema changed since this tool was written: stop instead of dropping data.
IMAGE_KEYS = frozenset({
    "id", "kind", "status", "era_id", "region_id", "country_code", "storage_key",
    "width", "height", "internal_title", "ai_check_clothing", "ai_check_architecture",
    "ai_check_objects_text", "created_at", "updated_at", "revision", "archived_at",
})
ANSWER_KEYS = frozenset({
    "image_id", "kind", "year_min", "year_max", "lat", "lng", "acceptance_radius_km",
    "location_label_tr", "location_label_en", "result_title_tr", "result_title_en",
    "source_url", "author", "license", "ai_model", "ai_prompt", "ai_generated_on",
    "created_at", "updated_at", "story_tr", "story_en", "story_source_url",
    "source_name", "theme_tags",
})
HINT_KEYS = frozenset({"position", "title_tr", "title_en", "body_tr", "body_en"})

ANSWER_REQUIRED_TEXT = ("location_label_tr", "location_label_en", "result_title_tr", "result_title_en")
ANSWER_OPTIONAL_TEXT = ("source_url", "author", "license", "ai_model", "ai_prompt",
                        "story_tr", "story_en", "story_source_url", "source_name")


class BuildError(Exception):
    """A problem with the export. The message never contains a value."""


# ---------------------------------------------------------------- reading
def _no_constant(name):
    raise BuildError("Dışa aktarmada NaN/Infinity var: dosya bozuk.")


# The export is ONE CSV cell (~2 KB per image, ~220 KB for 101 images); the
# csv module's default per-field limit is 131072 characters.
CSV_FIELD_LIMIT = 64 * 1024 * 1024
TOP_KEYS = frozenset({"format", "count", "images"})


def _read_csv_rows(text):
    old_limit = csv.field_size_limit()
    csv.field_size_limit(CSV_FIELD_LIMIT)
    try:
        rows = list(csv.reader(io.StringIO(text)))
    except csv.Error:
        # csv.Error text is fixed (no file content), but keep the message ours.
        raise BuildError(
            "CSV ayrıştırılamadı (tırnak/satır yapısı bozuk ya da alan 64 MiB'tan büyük): "
            "dosyayı SQL Editor'den 'Download CSV' ile yeniden indir."
        ) from None
    finally:
        csv.field_size_limit(old_limit)
    return [r for r in rows if any(c.strip() for c in r)]


def parse_export_text(text):
    """The export object from the file text: plain JSON or the SQL Editor CSV.

    SQL Editor "Download CSV": header line `export`, one data line, the JSON
    cell quoted with doubled inner quotes, CRLF line ends, no BOM (a BOM is
    accepted too)."""
    text = text.lstrip("\ufeff")
    stripped = text.strip()
    if not stripped:
        raise BuildError("Dışa aktarma dosyası boş.")
    if stripped.startswith("{"):
        raw = stripped
    else:
        rows = _read_csv_rows(text)
        header = [c.strip() for c in rows[0]] if rows else []
        if "export" not in header:
            raise BuildError(
                f"'export' sütunu yok (başlıkta {len(header)} sütun): "
                "dev'de a10_3d_dev_export.sql mi çalıştırıldı?"
            )
        if len(header) != 1:
            raise BuildError(f"Başlıkta {len(header)} sütun var, yalnız 'export' olmalı.")
        if len(rows) != 2:
            raise BuildError(f"CSV'de başlık + 1 veri satırı olmalı, {len(rows) - 1} veri satırı var.")
        if len(rows[1]) != 1:
            raise BuildError(f"Veri satırında {len(rows[1])} alan var, 1 olmalı (tırnaklama bozuk olabilir).")
        raw = rows[1][0]
    try:
        data = json.loads(raw, parse_float=Decimal, parse_constant=_no_constant)
    except json.JSONDecodeError as e:
        raise BuildError(
            f"JSON ayrıştırılamadı (karakter {e.pos} / {len(raw)}; kopyalarken ya da indirirken kesilmiş olabilir)."
        ) from None
    if not isinstance(data, dict):
        raise BuildError("Dışa aktarma bir JSON nesnesi değil.")
    unknown = sorted(k for k in data if k not in TOP_KEYS)
    if unknown:
        names = [k if re.match(r"^[a-z_]{1,40}$", k) else "<?>" for k in unknown]
        raise BuildError("Dışa aktarmada bilinmeyen anahtar: " + ", ".join(names))
    return data


def read_export(path):
    p = Path(path)
    if not p.is_file():
        raise BuildError(f"Dışa aktarma dosyası yok: {p}")
    return parse_export_text(p.read_text(encoding="utf-8"))


# ---------------------------------------------------------------- validation
def _fail(n, what):
    raise BuildError(f"görsel #{n}: {what}")


def _is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def _is_number(v):
    return (_is_int(v) or isinstance(v, Decimal)) and (not isinstance(v, Decimal) or v.is_finite())


def _check_text(n, obj, field, required):
    v = obj.get(field)
    if v is None:
        if required:
            _fail(n, f"'{field}' boş")
        return
    if not isinstance(v, str):
        _fail(n, f"'{field}' metin değil")
    if "\x00" in v:
        _fail(n, f"'{field}' NUL karakter içeriyor")


def _check_keys(n, obj, expected, label):
    if not isinstance(obj, dict):
        _fail(n, f"'{label}' bir nesne değil")
    keys = set(obj)
    missing = sorted(expected - keys)
    extra = sorted(keys - expected)
    if missing or extra:
        parts = []
        if missing:
            parts.append("eksik: " + ", ".join(missing))
        if extra:
            parts.append("beklenmeyen: " + ", ".join(extra))
        _fail(n, f"'{label}' sütunları şemayla uyuşmuyor ({'; '.join(parts)}). "
                 "Şema değişmiş: betik güncellenmeden taşıma yapılmaz.")


def validate_entry(n, entry):
    if not isinstance(entry, dict) or set(entry) != {"image", "answer", "hints"}:
        _fail(n, "kayıt 'image', 'answer', 'hints' alanlarından oluşmalı")
    img, ans, hints = entry["image"], entry["answer"], entry["hints"]

    if ans is None:
        _fail(n, "cevap satırı yok")
    _check_keys(n, img, IMAGE_KEYS, "image")
    _check_keys(n, ans, ANSWER_KEYS, "answer")

    # image
    if not isinstance(img["id"], str) or not UUID_RE.match(img["id"]):
        _fail(n, "'id' UUID değil")
    if SEED_ID_RE.match(img["id"]):
        _fail(n, "dev seed görseli (A3.4) taşınamaz")
    if img["status"] != "published":
        _fail(n, "'status' published değil")
    if img["archived_at"] is not None:
        _fail(n, "görsel arşivde")
    if img["kind"] not in ("real", "ai"):
        _fail(n, "'kind' real|ai değil")
    for f in ("era_id", "region_id"):
        if not isinstance(img[f], str) or not SLUG_RE.match(img[f]):
            _fail(n, f"'{f}' geçersiz")
    if not isinstance(img["country_code"], str) or not COUNTRY_RE.match(img["country_code"]):
        _fail(n, "'country_code' geçersiz")
    if not isinstance(img["storage_key"], str) or not KEY_RE.match(img["storage_key"]):
        _fail(n, "'storage_key' biçimi geçersiz")
    for f in ("width", "height"):
        if not _is_int(img[f]) or img[f] <= 0:
            _fail(n, f"'{f}' pozitif tamsayı değil")
    if not _is_int(img["revision"]) or img["revision"] < 0:
        _fail(n, "'revision' geçersiz")
    _check_text(n, img, "internal_title", True)
    for f in ("ai_check_clothing", "ai_check_architecture", "ai_check_objects_text"):
        if not isinstance(img[f], bool):
            _fail(n, f"'{f}' boolean değil")
    if not isinstance(img["created_at"], str) or not TIMESTAMP_RE.match(img["created_at"]):
        _fail(n, "'created_at' zaman damgası değil")

    # answer
    if ans["image_id"] != img["id"]:
        _fail(n, "cevap başka bir görsele ait")
    if ans["kind"] != img["kind"]:
        _fail(n, "cevabın türü görselle aynı değil")
    for f in ("year_min", "year_max"):
        if not _is_int(ans[f]):
            _fail(n, f"'{f}' tamsayı değil")
    for f in ("lat", "lng", "acceptance_radius_km"):
        if not _is_number(ans[f]):
            _fail(n, f"'{f}' sayı değil")
    for f in ANSWER_REQUIRED_TEXT:
        _check_text(n, ans, f, True)
    for f in ANSWER_OPTIONAL_TEXT:
        _check_text(n, ans, f, False)
    gen = ans["ai_generated_on"]
    if gen is not None and (not isinstance(gen, str) or not DATE_RE.match(gen)):
        _fail(n, "'ai_generated_on' tarih değil")
    tags = ans["theme_tags"]
    if not isinstance(tags, list) or not all(isinstance(t, str) and TAG_RE.match(t) for t in tags):
        _fail(n, "'theme_tags' geçersiz")

    # hints: a published image has exactly hints 1, 2, 3
    if not isinstance(hints, list) or len(hints) != 3:
        _fail(n, "tam 3 ipucu yok")
    positions = []
    for h in hints:
        _check_keys(n, h, HINT_KEYS, "hint")
        if not _is_int(h["position"]):
            _fail(n, "ipucu 'position' tamsayı değil")
        positions.append(h["position"])
        for f in ("title_tr", "title_en", "body_tr", "body_en"):
            _check_text(n, h, f, True)
    if sorted(positions) != [1, 2, 3]:
        _fail(n, "ipucu konumları 1, 2, 3 değil")


def validate_export(data, expect=None):
    """The list of image entries; raises BuildError on any problem."""
    if data.get("format") != FORMAT:
        raise BuildError(f"Dışa aktarma biçimi '{FORMAT}' değil: doğru sorgu mu çalıştırıldı?")
    images = data.get("images")
    count = data.get("count")
    if not isinstance(images, list) or not _is_int(count):
        raise BuildError("Dışa aktarmada 'images' listesi ya da 'count' yok.")
    if len(images) != count:
        raise BuildError(f"count uyuşmuyor: count {count}, gelen görsel {len(images)} (dışa aktarma eksik).")
    if expect is not None and count != expect:
        raise BuildError(f"Beklenen {expect} görsel, dışa aktarmada {count} var.")
    if count == 0:
        raise BuildError("Dışa aktarmada görsel yok.")
    ids, keys = set(), set()
    for n, entry in enumerate(images, start=1):
        validate_entry(n, entry)
        img = entry["image"]
        if img["id"] in ids:
            _fail(n, "aynı id iki kez")
        if img["storage_key"] in keys:
            _fail(n, "aynı storage_key iki kez")
        ids.add(img["id"])
        keys.add(img["storage_key"])
    return images


# ---------------------------------------------------------------- SQL
def sql_text(v):
    if v is None:
        return "null"
    return "'" + v.replace("'", "''") + "'"


def sql_num(v):
    s = str(v)
    if not re.match(r"^-?\d+(\.\d+)?([eE][-+]?\d+)?$", s):
        raise BuildError("Sayı SQL'e çevrilemedi.")
    return s


def sql_bool(v):
    return "true" if v else "false"


def sql_typed(v, cast):
    return "null" if v is None else f"{sql_text(v)}::{cast}"


def sql_tags(tags):
    if not tags:
        return "'{}'::text[]"
    return "array[" + ", ".join(sql_text(t) for t in tags) + "]::text[]"


def _values(rows):
    return ",\n".join("  (" + ", ".join(r) + ")" for r in rows)


IMPORT_TEMPLATE = """\
-- A10.3d content import (dev -> production). GENERATED by
-- content/tools/migrate/build_import.py at {generated}.
--
-- SECRET: this file contains the answers of {count} images (years,
-- coordinates, hints, stories, AI prompts). Never commit, paste into a chat,
-- an issue or a log. Delete it after the import; delete the query from the
-- SQL Editor history.
--
-- Run ONCE in the PRODUCTION SQL Editor (or psql with -v ON_ERROR_STOP=1),
-- AFTER the R2 files were copied (r2_copy.py). One transaction: any error
-- rolls back everything. Re-running is safe: images that already exist with
-- the same id and storage key are skipped.

begin;

create temp table _a10_3d_images (
  id uuid primary key,
  kind public.image_kind not null,
  era_id text not null,
  region_id text not null,
  country_code text not null,
  storage_key text not null unique,
  width integer not null,
  height integer not null,
  internal_title text not null,
  ai_check_clothing boolean not null,
  ai_check_architecture boolean not null,
  ai_check_objects_text boolean not null,
  created_at timestamptz not null,
  revision integer not null
) on commit drop;

insert into _a10_3d_images values
{image_values};

create temp table _a10_3d_answers (
  image_id uuid primary key,
  kind public.image_kind not null,
  year_min integer not null,
  year_max integer not null,
  lat double precision not null,
  lng double precision not null,
  acceptance_radius_km double precision not null,
  location_label_tr text not null,
  location_label_en text not null,
  result_title_tr text not null,
  result_title_en text not null,
  source_url text,
  author text,
  license text,
  ai_model text,
  ai_prompt text,
  ai_generated_on date,
  story_tr text,
  story_en text,
  story_source_url text,
  source_name text,
  theme_tags text[] not null,
  created_at timestamptz not null
) on commit drop;

insert into _a10_3d_answers values
{answer_values};

create temp table _a10_3d_hints (
  image_id uuid not null,
  position smallint not null,
  title_tr text not null,
  title_en text not null,
  body_tr text not null,
  body_en text not null,
  primary key (image_id, position)
) on commit drop;

insert into _a10_3d_hints values
{hint_values};

do $a10_3d$
declare
  v_total integer;
  v_unknown text;
  v_conflict integer;
  v_skipped integer;
  v_new integer;
begin
  select count(*) into v_total from _a10_3d_images;
  if v_total <> {count} then
    raise exception 'a10_3d: staged % images, expected {count}', v_total;
  end if;

  -- Era and region ids come from the same migrations on both sides.
  select string_agg(x, ', ' order by x) into v_unknown from (
    select distinct 'era ' || t.era_id as x from _a10_3d_images t
    where not exists (select 1 from public.eras e where e.id = t.era_id)
    union
    select distinct 'region ' || t.region_id from _a10_3d_images t
    where not exists (select 1 from public.regions r where r.id = t.region_id)
  ) u;
  if v_unknown is not null then
    raise exception 'a10_3d: unknown ids in production: %', v_unknown;
  end if;

  -- A storage key used by another image, or an id with another file, means
  -- production does not match dev: stop instead of guessing.
  select count(*) into v_conflict
  from _a10_3d_images t
  join public.images i on (i.storage_key = t.storage_key and i.id <> t.id)
                       or (i.id = t.id and i.storage_key <> t.storage_key);
  if v_conflict > 0 then
    raise exception 'a10_3d: % image(s) conflict with production (same storage key on another id, or same id with another key); nothing imported', v_conflict;
  end if;

  select count(*) into v_skipped
  from _a10_3d_images t
  where exists (select 1 from public.images i where i.id = t.id);

  create temp table _a10_3d_new (id uuid primary key) on commit drop;

  with ins as (
    insert into public.images (
      id, kind, status, era_id, region_id, country_code, storage_key, width, height,
      internal_title, ai_check_clothing, ai_check_architecture, ai_check_objects_text,
      created_at, revision
    )
    select t.id, t.kind, 'published', t.era_id, t.region_id, t.country_code, t.storage_key,
           t.width, t.height, t.internal_title, t.ai_check_clothing, t.ai_check_architecture,
           t.ai_check_objects_text, t.created_at, t.revision
    from _a10_3d_images t
    where not exists (select 1 from public.images i where i.id = t.id)
    returning id
  )
  insert into _a10_3d_new select id from ins;
  get diagnostics v_new = row_count;

  insert into public.image_answers (
    image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
    location_label_tr, location_label_en, result_title_tr, result_title_en,
    source_url, author, license, ai_model, ai_prompt, ai_generated_on,
    story_tr, story_en, story_source_url, source_name, theme_tags, created_at
  )
  select a.image_id, a.kind, a.year_min, a.year_max, a.lat, a.lng, a.acceptance_radius_km,
         a.location_label_tr, a.location_label_en, a.result_title_tr, a.result_title_en,
         a.source_url, a.author, a.license, a.ai_model, a.ai_prompt, a.ai_generated_on,
         a.story_tr, a.story_en, a.story_source_url, a.source_name, a.theme_tags, a.created_at
  from _a10_3d_answers a
  join _a10_3d_new n on n.id = a.image_id;

  insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
  select h.image_id, h.position, h.title_tr, h.title_en, h.body_tr, h.body_en
  from _a10_3d_hints h
  join _a10_3d_new n on n.id = h.image_id;

  -- One summary row, counts only (no id, no value). Not a migration.
  if v_new > 0 then
    perform private.write_system_audit('image.import', jsonb_build_object(
      'images', v_new, 'skipped_existing', v_skipped, 'source', 'dev', 'tool', 'a10_3d'));
  end if;

  raise notice 'a10_3d: imported %, skipped (already present) %', v_new, v_skipped;
end;
$a10_3d$;

-- Deferred rules (answer + hints 1-3 for every published image) are checked here.
commit;
"""

ROLLBACK_TEMPLATE = """\
-- A10.3d ROLLBACK: deletes the images imported by a10_3d_import.sql
-- (GENERATED by content/tools/migrate/build_import.py at {generated};
-- ids only, no answer). Run in the PRODUCTION SQL Editor (or psql).
--
-- Refuses (deletes nothing) if any of these images was used in a round or a
-- daily set: then unpublish/archive them from the admin panel instead.
-- Images created from the admin panel (audit 'image.create') are never
-- touched. Answers and hints go with the image (ON DELETE CASCADE). The R2
-- files stay; remove them later with content/tools/upload/r2_orphans.py.

begin;

create temp table _a10_3d_ids (id uuid primary key) on commit drop;

insert into _a10_3d_ids values
{id_values};

do $a10_3d$
declare
  v_used integer;
  v_deleted integer;
begin
  select count(*) into v_used
  from _a10_3d_ids t
  where exists (select 1 from public.rounds r where r.image_id = t.id)
     or exists (select 1 from public.daily_challenge_images d where d.image_id = t.id);
  if v_used > 0 then
    raise exception 'a10_3d rollback: % image(s) in use (rounds or daily sets); nothing deleted', v_used;
  end if;

  delete from public.images i
  using _a10_3d_ids t
  where i.id = t.id
    and not exists (select 1 from private.admin_audit au
                    where au.action = 'image.create' and au.target_id = i.id::text);
  get diagnostics v_deleted = row_count;

  if v_deleted > 0 then
    perform private.write_system_audit('image.import_rollback', jsonb_build_object(
      'images', v_deleted, 'tool', 'a10_3d'));
  end if;

  raise notice 'a10_3d rollback: deleted %', v_deleted;
end;
$a10_3d$;

commit;
"""


def build_import_sql(images, generated):
    image_rows, answer_rows, hint_rows = [], [], []
    for e in images:
        img, ans = e["image"], e["answer"]
        image_rows.append([
            sql_typed(img["id"], "uuid"), sql_typed(img["kind"], "public.image_kind"),
            sql_text(img["era_id"]), sql_text(img["region_id"]), sql_text(img["country_code"]),
            sql_text(img["storage_key"]), sql_num(img["width"]), sql_num(img["height"]),
            sql_text(img["internal_title"]), sql_bool(img["ai_check_clothing"]),
            sql_bool(img["ai_check_architecture"]), sql_bool(img["ai_check_objects_text"]),
            sql_typed(img["created_at"], "timestamptz"), sql_num(img["revision"]),
        ])
        answer_rows.append([
            sql_typed(ans["image_id"], "uuid"), sql_typed(ans["kind"], "public.image_kind"),
            sql_num(ans["year_min"]), sql_num(ans["year_max"]),
            sql_num(ans["lat"]) + "::double precision", sql_num(ans["lng"]) + "::double precision",
            sql_num(ans["acceptance_radius_km"]) + "::double precision",
            *(sql_text(ans[f]) for f in ANSWER_REQUIRED_TEXT),
            sql_text(ans["source_url"]), sql_text(ans["author"]), sql_text(ans["license"]),
            sql_text(ans["ai_model"]), sql_text(ans["ai_prompt"]),
            sql_typed(ans["ai_generated_on"], "date"),
            sql_text(ans["story_tr"]), sql_text(ans["story_en"]),
            sql_text(ans["story_source_url"]), sql_text(ans["source_name"]),
            sql_tags(ans["theme_tags"]), sql_typed(ans["created_at"], "timestamptz"),
        ])
        for h in sorted(e["hints"], key=lambda h: h["position"]):
            hint_rows.append([
                sql_typed(img["id"], "uuid"), sql_num(h["position"]),
                sql_text(h["title_tr"]), sql_text(h["title_en"]),
                sql_text(h["body_tr"]), sql_text(h["body_en"]),
            ])
    return IMPORT_TEMPLATE.format(
        generated=generated, count=len(images),
        image_values=_values(image_rows), answer_values=_values(answer_rows),
        hint_values=_values(hint_rows),
    )


def build_rollback_sql(images, generated):
    rows = [[sql_typed(e["image"]["id"], "uuid")] for e in images]
    return ROLLBACK_TEMPLATE.format(generated=generated, id_values=_values(rows))


def build_keys_text(images):
    return "storage_key\n" + "".join(e["image"]["storage_key"] + "\n" for e in images)


# ---------------------------------------------------------------- output
def check_out_dir(out_dir, local_root=None):
    """The output directory must be inside content/_local/ (git-ignored)."""
    local_root = (REPO_ROOT / "content" / "_local") if local_root is None else Path(local_root)
    resolved = Path(out_dir).resolve()
    root = local_root.resolve()
    if resolved != root and root not in resolved.parents:
        raise BuildError(
            "Çıktı klasörü content/_local/ altında olmalı (git dışı); gizli cevaplar başka yere yazılmaz."
        )
    return resolved


def write_outputs(images, out_dir, force=False, generated=None, local_root=None):
    out = check_out_dir(out_dir, local_root)
    generated = generated or dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    files = {
        IMPORT_NAME: build_import_sql(images, generated),
        KEYS_NAME: build_keys_text(images),
        ROLLBACK_NAME: build_rollback_sql(images, generated),
    }
    existing = [name for name in files if (out / name).exists()]
    if existing and not force:
        raise BuildError("Çıktı dosyaları zaten var (" + ", ".join(existing) + "): üzerine yazmak için --force.")
    out.mkdir(parents=True, exist_ok=True)
    for name, text in files.items():
        # newline="\n": the same bytes on every OS; utf-8 without BOM for SQL Editor/psql.
        with open(out / name, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    return out, files


def run(args, out=print, local_root=None):
    data = read_export(args.export)
    images = validate_export(data, expect=args.expect)
    real = sum(1 for e in images if e["image"]["kind"] == "real")
    folder, files = write_outputs(images, args.out_dir, force=args.force, local_root=local_root)
    out(f"Dışa aktarma geçerli: {len(images)} görsel (real {real}, ai {len(images) - real}), "
        f"{3 * len(images)} ipucu.")
    out(f"Yazıldı ({folder}):")
    out(f"  {IMPORT_NAME}    GİZLİ: canlı SQL Editor'de çalıştır, sonra sil")
    out(f"  {KEYS_NAME}      {len(images)} anahtar ({2 * len(images)} R2 nesnesi), r2_copy.py için")
    out(f"  {ROLLBACK_NAME}  geri alma (yalnız id'ler)")
    out("Sıra: önce r2_copy.py (kuru -> --copy -> kuru), sonra içe aktarma SQL'i.")
    return 0


def parse_args(argv):
    p = argparse.ArgumentParser(description="Dev dışa aktarmasından canlı içe aktarma SQL'i üretir (A10.3d).")
    p.add_argument("--export", required=True, help="dev SQL Editor'den indirilen CSV (ya da JSON) dosyası")
    p.add_argument("--expect", type=int, help="dev sayım sorgusunun verdiği görsel sayısı")
    p.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="çıktı klasörü (content/_local/ altında)")
    p.add_argument("--force", action="store_true", help="var olan çıktı dosyalarının üzerine yaz")
    return p.parse_args(argv)


def main(argv=None):
    try:
        return run(parse_args(argv))
    except BuildError as e:
        print(f"HATA: {e}", file=sys.stderr)
        return 2
    except UnicodeDecodeError:
        print("HATA: dosya UTF-8 değil (SQL Editor CSV'si UTF-8'dir; Excel'de açıp kaydetme).", file=sys.stderr)
        return 2
    except Exception as e:  # noqa: BLE001 - never echo file content (only the class)
        print(f"HATA: beklenmeyen hata ({type(e).__module__}.{type(e).__name__}); "
              "dosya içeriği gösterilmez. Hata sürerse bu sınıf adını bildir.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
