-- A8.3a admin image authoring: create, edit, publish, take down and archive
-- images from the admin panel (no hand-written SQL, no local upload script).
--
-- Schema
--   * images.revision     integer, +1 on every admin write; the client sends
--                         the revision it edited (optimistic lock, 55000
--                         stale_image). An integer, not a timestamp: Flutter
--                         web keeps only milliseconds.
--   * images.archived_at  set = archived. An archived image is never
--                         published (CHECK images_archived_not_published) and
--                         keeps status 'draft'. No delete anywhere: played
--                         rounds keep their image (rounds FK restrict).
--   * image_answers       (SECRET table) story_tr / story_en (shown after the
--                         round, later part), story_source_url, source_name,
--                         theme_tags (lower-case slugs, at most 10).
--   * private.image_uploads  one row per server-generated storage key
--                         (reserve -> complete by the upload Edge Function ->
--                         used by one image). No client access at all.
--
-- RPCs (public, SECURITY DEFINER, search_path '', EXECUTE authenticated only;
-- the FIRST statement of each is private.require_admin(): admin role +
-- permanent account + aal2):
--   admin_get_image(image_id)                       STABLE, not audited (read)
--   admin_reserve_upload()                          new random key (24 h)
--   admin_complete_upload(upload_id, w, h, bytes_full, bytes_thumb, sha256)
--                                                   called by the Edge Function
--                                                   after it verified and
--                                                   stored the two WebP files
--   admin_create_image(upload_id, fields)           new draft
--   admin_update_image(image_id, revision, fields, upload_id default null)
--   admin_set_image_status(image_id, revision, status)
--                                                   draft | review | published
--                                                   | archived
-- Every write is audited with private.write_admin_audit. The audit detail
-- holds field NAMES, statuses, kind, storage key and image size only: never an
-- answer value (year, place, title, hint, story, prompt, source).
--
-- Rules
--   * fields: a JSON object; unknown key -> 22023 invalid_field; every value is
--     checked like the local upload script (content/tools/upload) and the
--     table constraints, with one fixed error code per rule.
--   * A draft needs only kind, era, region, country and internal title (plus
--     the uploaded file). The answer row is written once all its required
--     fields are given (else 22023 answer_incomplete); hints need the answer.
--   * Core fields (kind, era, region, years, coordinates, radius, file) are
--     locked (55000 image_locked) while the image is published or has been
--     used in any round: played games read the answer live. Text fields stay
--     editable. To change the core of a used image: archive it, add a new one.
--   * An edit of a published image may not add a publish problem (55000
--     not_publishable).
--   * Publish needs: not archived, answer, 3 hints, story_tr, long edge >= 1600
--     px, a whitelisted license on real photos (Public Domain, CC0, CC BY x.y,
--     CC BY-SA x.y; never NC / ND), all three AI checks on AI images.
--   * Leaving 'published' (draft, review, archived) is refused while the image
--     is in today's or an upcoming daily challenge (Istanbul date): 55000
--     image_in_daily. (The A2.2 deferred trigger stays the last line.)
--   * Archived images cannot be edited (55000 image_archived); 'draft' restores.
-- admin_list_images / admin_pool_stats (A8.2) learn 'archived': the list
-- filter accepts it ('draft' no longer contains archived rows), items carry
-- archived_at and revision, the stats gain an 'archived' counter.
--
-- No client table privilege and no policy is added.

do $$
begin
  if to_regprocedure('extensions.gen_random_bytes(integer)') is null then
    raise exception 'A8.3 needs extensions.gen_random_bytes (pgcrypto in schema extensions)';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Schema changes
-- ---------------------------------------------------------------------------
alter table public.images
  add column revision integer not null default 0,
  add column archived_at timestamptz,
  add constraint images_revision_nonnegative check (revision >= 0),
  add constraint images_archived_not_published check (archived_at is null or status <> 'published');

comment on column public.images.revision is
  'A8.3: incremented by every admin write; optimistic lock of the admin form.';
comment on column public.images.archived_at is
  'A8.3: set = archived (status stays draft, never published, never picked).';

alter table public.image_answers
  add column story_tr text,
  add column story_en text,
  add column story_source_url text,
  add column source_name text,
  add column theme_tags text[] not null default '{}',
  add constraint image_answers_story_tr_length
    check (story_tr is null or char_length(btrim(story_tr)) between 1 and 2000),
  add constraint image_answers_story_en_length
    check (story_en is null or char_length(btrim(story_en)) between 1 and 2000),
  add constraint image_answers_story_en_needs_tr
    check (story_en is null or story_tr is not null),
  add constraint image_answers_story_source_url_format
    check (story_source_url is null
           or (story_source_url ~ '^https?://\S+$' and char_length(story_source_url) <= 2000)),
  add constraint image_answers_source_name_length
    check (source_name is null or char_length(btrim(source_name)) between 1 and 200),
  -- lower-case slugs, at most 10, no NULL element, one dimension
  -- (uniqueness is checked by the RPC: a CHECK cannot run a subquery)
  add constraint image_answers_theme_tags_format
    check (cardinality(theme_tags) <= 10
           and (cardinality(theme_tags) = 0
                or (array_ndims(theme_tags) = 1
                    and array_position(theme_tags, null) is null
                    and array_to_string(theme_tags, ',') ~ '^[a-z0-9_]{2,32}(,[a-z0-9_]{2,32})*$')));

comment on column public.image_answers.story_tr is
  'A8.3 SECRET: after-round story (Turkish, required to publish).';
comment on column public.image_answers.theme_tags is
  'A8.3 SECRET: theme tags (may hint at the answer).';

-- ---------------------------------------------------------------------------
-- private.image_uploads (no client access at all)
-- ---------------------------------------------------------------------------
create table private.image_uploads (
  id uuid primary key default gen_random_uuid(),
  storage_key text not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  completed_at timestamptz,
  width integer,
  height integer,
  bytes_full integer,
  bytes_thumb integer,
  sha256 bytea,
  used_at timestamptz,
  image_id uuid references public.images (id) on delete set null,
  constraint image_uploads_storage_key_key unique (storage_key),
  constraint image_uploads_storage_key_format check (storage_key ~ '^[0-9a-f]{32}\.webp$'),
  constraint image_uploads_lifetime check (expires_at = created_at + interval '24 hours'),
  constraint image_uploads_completed_consistent check (
    (completed_at is null) = (width is null)
    and (completed_at is null) = (height is null)
    and (completed_at is null) = (bytes_full is null)
    and (completed_at is null) = (bytes_thumb is null)
    and (completed_at is null) = (sha256 is null)),
  constraint image_uploads_dimensions check (
    width is null or (width between 1 and 1600 and height between 1 and 1600
                      and greatest(width, height) >= 1000)),
  constraint image_uploads_bytes check (
    bytes_full is null or (bytes_full between 1 and 3145728 and bytes_thumb between 1 and 409600)),
  constraint image_uploads_sha256_len check (sha256 is null or octet_length(sha256) = 32),
  constraint image_uploads_used_after_complete check (used_at is null or completed_at is not null),
  constraint image_uploads_image_when_used check (image_id is null or used_at is not null)
);

create index image_uploads_created_by_idx on private.image_uploads (created_by, created_at);
create index image_uploads_sha256_idx on private.image_uploads (sha256);
create index image_uploads_image_idx on private.image_uploads (image_id);

alter table private.image_uploads enable row level security;
revoke all on table private.image_uploads from public, anon, authenticated, service_role;

comment on table private.image_uploads is
  'A8.3: server-generated R2 keys for admin uploads (reserve -> complete -> used). No client access.';

-- ---------------------------------------------------------------------------
-- Pure helpers
-- ---------------------------------------------------------------------------

-- License whitelist, the same rule as content/tools/upload (license_ok):
-- Public Domain, CC0 (1.0), CC BY x.y, CC BY-SA x.y; NC / ND never.
create function private.license_allowed(p_license text)
returns boolean
language sql
immutable
security definer
set search_path = ''
as $$
  select coalesce(
    v in ('public domain', 'cc0', 'cc0 1.0')
    or (v !~ '\m(nc|nd)\M|-nc|-nd' and v ~ '^cc by(-sa)? [0-9]\.[0-9]$'),
    false)
  from (select regexp_replace(replace(lower(btrim(p_license)), '_', ' '), '\s+', ' ', 'g') as v) s
$$;

-- Text rule of the upload script: no control characters except tab, LF, CR.
create function private.admin_text_ok(p_value text, p_min integer, p_max integer)
returns boolean
language sql
immutable
security definer
set search_path = ''
as $$
  select p_value is not null
     and char_length(p_value) between p_min and p_max
     and p_value !~ ('[' || chr(1) || '-' || chr(8) || chr(11) || chr(12) || chr(14) || '-' || chr(31) || chr(127) || ']')
$$;

-- A string field of p_fields, trimmed. JSON null -> NULL when p_nullable,
-- otherwise p_code. Wrong type, bad length or control characters -> p_code.
create function private.admin_val_text(
  p_value jsonb, p_min integer, p_max integer, p_code text, p_nullable boolean
)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v text;
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then
    if p_nullable then
      return null;
    end if;
    perform private.raise_error('22023', p_code);
  end if;
  if jsonb_typeof(p_value) <> 'string' then
    perform private.raise_error('22023', p_code);
  end if;
  v := btrim(p_value #>> '{}', E' \t\r\n');
  if not private.admin_text_ok(v, p_min, p_max) then
    perform private.raise_error('22023', p_code);
  end if;
  return v;
end;
$$;

create function private.admin_val_url(p_value jsonb)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v text := private.admin_val_text(p_value, 1, 2000, 'invalid_url', true);
begin
  if v is not null and v !~ '^https?://\S+$' then
    perform private.raise_error('22023', 'invalid_url');
  end if;
  return v;
end;
$$;

create function private.admin_val_number(
  p_value jsonb, p_min double precision, p_max double precision, p_min_exclusive boolean, p_code text
)
returns double precision
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v double precision;
begin
  if p_value is null or jsonb_typeof(p_value) <> 'number' then
    perform private.raise_error('22023', p_code);
  end if;
  v := (p_value #>> '{}')::double precision;
  if v < p_min or v > p_max or (p_min_exclusive and v = p_min) then
    perform private.raise_error('22023', p_code);
  end if;
  return v;
end;
$$;

create function private.admin_val_year(p_value jsonb)
returns integer
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v numeric;
begin
  if p_value is null or jsonb_typeof(p_value) <> 'number' then
    perform private.raise_error('22023', 'invalid_year');
  end if;
  v := (p_value #>> '{}')::numeric;
  if v <> trunc(v) or v < -9999 or v > 2100 then
    perform private.raise_error('22023', 'invalid_year');
  end if;
  return v::integer;
end;
$$;

create function private.admin_val_bool(p_value jsonb, p_code text)
returns boolean
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_value is null or jsonb_typeof(p_value) <> 'boolean' then
    perform private.raise_error('22023', p_code);
  end if;
  return (p_value #>> '{}')::boolean;
end;
$$;

-- ISO date (YYYY-MM-DD), a real calendar day, not after tomorrow.
create function private.admin_val_date(p_value jsonb)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v text;
  d date;
begin
  if p_value is null or jsonb_typeof(p_value) <> 'string' then
    perform private.raise_error('22023', 'invalid_ai_date');
  end if;
  v := p_value #>> '{}';
  if v !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    perform private.raise_error('22023', 'invalid_ai_date');
  end if;
  begin
    d := to_date(v, 'YYYY-MM-DD');
    if to_char(d, 'YYYY-MM-DD') <> v then
      raise exception using errcode = '22008';
    end if;
  exception when others then
    perform private.raise_error('22023', 'invalid_ai_date');
  end;
  if d < date '2000-01-01' or d > (now() at time zone 'Europe/Istanbul')::date + 1 then
    perform private.raise_error('22023', 'invalid_ai_date');
  end if;
  return d;
end;
$$;

create function private.admin_val_kind(p_value jsonb)
returns public.image_kind
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_value is null or jsonb_typeof(p_value) <> 'string'
     or (p_value #>> '{}') not in ('real', 'ai') then
    perform private.raise_error('22023', 'invalid_kind');
  end if;
  return (p_value #>> '{}')::public.image_kind;
end;
$$;

create function private.admin_val_era(p_value jsonb)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_value is null or jsonb_typeof(p_value) <> 'string'
     or not exists (select 1 from public.eras e where e.id = p_value #>> '{}' and e.is_active) then
    perform private.raise_error('22023', 'invalid_era');
  end if;
  return p_value #>> '{}';
end;
$$;

create function private.admin_val_region(p_value jsonb)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_value is null or jsonb_typeof(p_value) <> 'string'
     or not exists (select 1 from public.regions r where r.id = p_value #>> '{}' and r.is_active) then
    perform private.raise_error('22023', 'invalid_region');
  end if;
  return p_value #>> '{}';
end;
$$;

create function private.admin_val_country(p_value jsonb)
returns text
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_value is null or jsonb_typeof(p_value) <> 'string' or (p_value #>> '{}') !~ '^[A-Z]{2}$' then
    perform private.raise_error('22023', 'invalid_country');
  end if;
  return p_value #>> '{}';
end;
$$;

-- JSON null -> no tags; else an array of distinct slugs, at most 10.
create function private.admin_val_tags(p_value jsonb)
returns text[]
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v text[];
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then
    return '{}';
  end if;
  if jsonb_typeof(p_value) <> 'array' or jsonb_array_length(p_value) > 10
     or exists (select 1 from jsonb_array_elements(p_value) e
                where jsonb_typeof(e) <> 'string' or (e #>> '{}') !~ '^[a-z0-9_]{2,32}$') then
    perform private.raise_error('22023', 'invalid_tags');
  end if;
  select coalesce(array_agg(e #>> '{}' order by o), '{}') into v
  from jsonb_array_elements(p_value) with ordinality x(e, o);
  if cardinality(v) <> (select count(distinct t) from unnest(v) t) then
    perform private.raise_error('22023', 'invalid_tags');
  end if;
  return v;
end;
$$;

-- An array of 0..3 hint objects with exactly title_tr, title_en, body_tr,
-- body_en -> the same array with "position" 1..n (trimmed texts).
create function private.admin_val_hints(p_value jsonb)
returns jsonb
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  e jsonb;
  o bigint;
  v jsonb := '[]';
begin
  if p_value is null or jsonb_typeof(p_value) <> 'array' or jsonb_array_length(p_value) > 3 then
    perform private.raise_error('22023', 'invalid_hints');
  end if;
  for e, o in select x.e, x.o from jsonb_array_elements(p_value) with ordinality x(e, o)
  loop
    if jsonb_typeof(e) <> 'object'
       or (select array_agg(k order by k) from jsonb_object_keys(e) k)
          is distinct from array['body_en', 'body_tr', 'title_en', 'title_tr'] then
      perform private.raise_error('22023', 'invalid_hints');
    end if;
    v := v || jsonb_build_array(jsonb_build_object(
      'position', o,
      'title_tr', private.admin_val_text(e -> 'title_tr', 1, 80, 'invalid_hints', false),
      'title_en', private.admin_val_text(e -> 'title_en', 1, 80, 'invalid_hints', false),
      'body_tr', private.admin_val_text(e -> 'body_tr', 1, 500, 'invalid_hints', false),
      'body_en', private.admin_val_text(e -> 'body_en', 1, 500, 'invalid_hints', false)));
  end loop;
  return v;
end;
$$;

-- ---------------------------------------------------------------------------
-- Image state helpers
-- ---------------------------------------------------------------------------

-- Used in any round (played games read the answer live).
create function private.image_in_use(p_image_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.rounds r where r.image_id = p_image_id)
$$;

-- In today's or an upcoming daily challenge (Istanbul date).
create function private.image_daily_locked(p_image_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.daily_challenge_images d
    where d.image_id = p_image_id
      and d.challenge_date >= private.daily_date_at(now()))
$$;

-- Why the image may not be published (empty = publishable). Fixed codes.
create function private.admin_publish_problems(p_image_id uuid)
returns text[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  i public.images%rowtype;
  a public.image_answers%rowtype;
  v_has_answer boolean;
  v text[] := '{}';
begin
  select * into i from public.images x where x.id = p_image_id;
  if not found then
    return array['image_not_found'];
  end if;
  select * into a from public.image_answers x where x.image_id = p_image_id;
  v_has_answer := found;

  if i.archived_at is not null then
    v := v || 'archived'::text;
  end if;
  if not v_has_answer then
    v := v || 'answer_missing'::text;
  end if;
  if (select count(*) from public.image_hints h where h.image_id = p_image_id and h.position between 1 and 3) <> 3 then
    v := v || 'hints_missing'::text;
  end if;
  if v_has_answer and a.story_tr is null then
    v := v || 'story_missing'::text;
  end if;
  if greatest(i.width, i.height) < 1600 then
    v := v || 'resolution_too_low'::text;
  end if;
  if i.kind = 'real' and v_has_answer and not private.license_allowed(a.license) then
    v := v || 'license_not_allowed'::text;
  end if;
  if i.kind = 'ai' and not (i.ai_check_clothing and i.ai_check_architecture and i.ai_check_objects_text) then
    v := v || 'ai_checks_missing'::text;
  end if;
  return v;
end;
$$;

-- The admin view of one image (secret answer included). NULL when missing.
create function private.admin_image_detail(p_image_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', i.id,
    'kind', i.kind,
    'status', i.status,
    'archived_at', i.archived_at,
    'revision', i.revision,
    'era_id', i.era_id,
    'region_id', i.region_id,
    'country_code', i.country_code,
    'storage_key', i.storage_key,
    'width', i.width,
    'height', i.height,
    'internal_title', i.internal_title,
    'ai_checks', jsonb_build_object(
      'clothing', i.ai_check_clothing,
      'architecture', i.ai_check_architecture,
      'objects_text', i.ai_check_objects_text),
    'created_at', i.created_at,
    'updated_at', i.updated_at,
    'in_use', private.image_in_use(i.id),
    'daily_locked', private.image_daily_locked(i.id),
    'publish_problems', to_jsonb(private.admin_publish_problems(i.id)),
    'answer', (
      select jsonb_build_object(
        'year_min', a.year_min, 'year_max', a.year_max,
        'lat', a.lat, 'lng', a.lng,
        'acceptance_radius_km', a.acceptance_radius_km,
        'location_label_tr', a.location_label_tr, 'location_label_en', a.location_label_en,
        'result_title_tr', a.result_title_tr, 'result_title_en', a.result_title_en,
        'source_url', a.source_url, 'author', a.author, 'license', a.license,
        'source_name', a.source_name,
        'ai_model', a.ai_model, 'ai_prompt', a.ai_prompt, 'ai_generated_on', a.ai_generated_on,
        'story_tr', a.story_tr, 'story_en', a.story_en, 'story_source_url', a.story_source_url,
        'theme_tags', to_jsonb(a.theme_tags))
      from public.image_answers a where a.image_id = i.id),
    'hints', coalesce((
      select jsonb_agg(jsonb_build_object(
               'position', h.position,
               'title_tr', h.title_tr, 'title_en', h.title_en,
               'body_tr', h.body_tr, 'body_en', h.body_en) order by h.position)
      from public.image_hints h where h.image_id = i.id), '[]'::jsonb)
  )
  from public.images i
  where i.id = p_image_id
$$;

-- Locks the image for an admin write and checks the edited revision.
create function private.admin_lock_image(p_image_id uuid, p_expected_revision integer)
returns public.images
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v public.images%rowtype;
begin
  select * into v from public.images i where i.id = p_image_id for update;
  if not found then
    perform private.raise_error('P0002', 'image_not_found');
  end if;
  if p_expected_revision is null or v.revision <> p_expected_revision then
    perform private.raise_error('55000', 'stale_image');
  end if;
  return v;
end;
$$;

-- A completed, unused, unexpired upload of the caller (locked), else P0002
-- upload_invalid (one answer for every reason). Also refuses a file that an
-- existing image already uses (55000 duplicate_image).
create function private.admin_take_upload(p_upload_id uuid, p_uid uuid)
returns private.image_uploads
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v private.image_uploads%rowtype;
begin
  select * into v from private.image_uploads u where u.id = p_upload_id for update;
  if not found
     or v.created_by is distinct from p_uid
     or v.completed_at is null
     or v.used_at is not null
     or v.expires_at <= now() then
    perform private.raise_error('P0002', 'upload_invalid');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('histoguessr:upload-sha:' || encode(v.sha256, 'hex'), 0));
  if exists (
    select 1 from private.image_uploads u
    join public.images i on i.storage_key = u.storage_key
    where u.sha256 = v.sha256 and u.id <> v.id
  ) then
    perform private.raise_error('55000', 'duplicate_image');
  end if;
  return v;
end;
$$;

-- ---------------------------------------------------------------------------
-- The one place that validates and writes image fields.
-- p_file_*: a new file (storage key + size) or NULL. Returns the names of the
-- fields that really changed ('hints', 'file' included); writes nothing and
-- leaves the revision alone when nothing changed. The caller has locked the
-- image row and checked that it is not archived.
-- ---------------------------------------------------------------------------
create function private.admin_apply_image_fields(
  p_image_id uuid,
  p_fields jsonb,
  p_file_key text,
  p_file_width integer,
  p_file_height integer
)
returns text[]
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  c_image_keys constant text[] := array[
    'kind', 'era_id', 'region_id', 'country_code', 'internal_title',
    'ai_check_clothing', 'ai_check_architecture', 'ai_check_objects_text'];
  c_answer_keys constant text[] := array[
    'year_min', 'year_max', 'lat', 'lng', 'acceptance_radius_km',
    'location_label_tr', 'location_label_en', 'result_title_tr', 'result_title_en',
    'source_url', 'author', 'license', 'source_name',
    'ai_model', 'ai_prompt', 'ai_generated_on',
    'story_tr', 'story_en', 'story_source_url', 'theme_tags'];
  c_core constant text[] := array[
    'kind', 'era_id', 'region_id', 'year_min', 'year_max', 'lat', 'lng', 'acceptance_radius_km', 'file'];
  v_key text;
  v_img public.images%rowtype;
  v_new public.images%rowtype;
  v_ans public.image_answers%rowtype;
  v_na public.image_answers%rowtype;
  v_has_ans boolean;
  v_answer_given boolean;
  v_write_answer boolean;
  v_hints_given boolean;
  v_hints jsonb;
  v_old_hints jsonb;
  v_old_img jsonb;
  v_new_img jsonb;
  v_old_ans jsonb;
  v_new_ans jsonb;
  v_changed text[] := '{}';
  v_before text[];
  v_after text[];
begin
  if p_fields is null or jsonb_typeof(p_fields) <> 'object' then
    perform private.raise_error('22023', 'invalid_field');
  end if;
  for v_key in select jsonb_object_keys(p_fields)
  loop
    if v_key <> all (c_image_keys || c_answer_keys || array['hints']) then
      perform private.raise_error('22023', 'invalid_field');
    end if;
  end loop;

  select * into v_img from public.images i where i.id = p_image_id;
  select * into v_ans from public.image_answers a where a.image_id = p_image_id;
  v_has_ans := found;
  v_old_hints := coalesce((
    select jsonb_agg(jsonb_build_object(
             'position', h.position, 'title_tr', h.title_tr, 'title_en', h.title_en,
             'body_tr', h.body_tr, 'body_en', h.body_en) order by h.position)
    from public.image_hints h where h.image_id = p_image_id), '[]'::jsonb);

  -- image fields
  v_new := v_img;
  if p_fields ? 'kind' then v_new.kind := private.admin_val_kind(p_fields -> 'kind'); end if;
  if p_fields ? 'era_id' then v_new.era_id := private.admin_val_era(p_fields -> 'era_id'); end if;
  if p_fields ? 'region_id' then v_new.region_id := private.admin_val_region(p_fields -> 'region_id'); end if;
  if p_fields ? 'country_code' then v_new.country_code := private.admin_val_country(p_fields -> 'country_code'); end if;
  if p_fields ? 'internal_title' then
    v_new.internal_title := private.admin_val_text(p_fields -> 'internal_title', 1, 200, 'invalid_internal_title', false);
  end if;
  if p_fields ? 'ai_check_clothing' then
    v_new.ai_check_clothing := private.admin_val_bool(p_fields -> 'ai_check_clothing', 'invalid_ai_checks');
  end if;
  if p_fields ? 'ai_check_architecture' then
    v_new.ai_check_architecture := private.admin_val_bool(p_fields -> 'ai_check_architecture', 'invalid_ai_checks');
  end if;
  if p_fields ? 'ai_check_objects_text' then
    v_new.ai_check_objects_text := private.admin_val_bool(p_fields -> 'ai_check_objects_text', 'invalid_ai_checks');
  end if;
  if p_file_key is not null then
    v_new.storage_key := p_file_key;
    v_new.width := p_file_width;
    v_new.height := p_file_height;
  end if;

  -- answer fields (merged over the current row, if any)
  v_answer_given := exists (select 1 from jsonb_object_keys(p_fields) k where k = any (c_answer_keys));
  if v_has_ans then
    v_na := v_ans;
  else
    v_na.image_id := p_image_id;
    v_na.theme_tags := '{}';
  end if;
  if p_fields ? 'year_min' then v_na.year_min := private.admin_val_year(p_fields -> 'year_min'); end if;
  if p_fields ? 'year_max' then v_na.year_max := private.admin_val_year(p_fields -> 'year_max'); end if;
  if p_fields ? 'lat' then v_na.lat := private.admin_val_number(p_fields -> 'lat', -90, 90, false, 'invalid_latitude'); end if;
  if p_fields ? 'lng' then v_na.lng := private.admin_val_number(p_fields -> 'lng', -180, 180, false, 'invalid_longitude'); end if;
  if p_fields ? 'acceptance_radius_km' then
    v_na.acceptance_radius_km := private.admin_val_number(p_fields -> 'acceptance_radius_km', 0, 5000, true, 'invalid_radius');
  end if;
  if p_fields ? 'location_label_tr' then
    v_na.location_label_tr := private.admin_val_text(p_fields -> 'location_label_tr', 1, 200, 'invalid_location_label', false);
  end if;
  if p_fields ? 'location_label_en' then
    v_na.location_label_en := private.admin_val_text(p_fields -> 'location_label_en', 1, 200, 'invalid_location_label', false);
  end if;
  if p_fields ? 'result_title_tr' then
    v_na.result_title_tr := private.admin_val_text(p_fields -> 'result_title_tr', 1, 200, 'invalid_result_title', false);
  end if;
  if p_fields ? 'result_title_en' then
    v_na.result_title_en := private.admin_val_text(p_fields -> 'result_title_en', 1, 200, 'invalid_result_title', false);
  end if;
  if p_fields ? 'source_url' then v_na.source_url := private.admin_val_url(p_fields -> 'source_url'); end if;
  if p_fields ? 'author' then v_na.author := private.admin_val_text(p_fields -> 'author', 1, 300, 'invalid_author', true); end if;
  if p_fields ? 'license' then
    v_na.license := private.admin_val_text(p_fields -> 'license', 1, 100, 'invalid_license', true);
    if v_na.license is not null and not private.license_allowed(v_na.license) then
      perform private.raise_error('22023', 'invalid_license');
    end if;
  end if;
  if p_fields ? 'source_name' then
    v_na.source_name := private.admin_val_text(p_fields -> 'source_name', 1, 200, 'invalid_source_name', true);
  end if;
  if p_fields ? 'ai_model' then v_na.ai_model := private.admin_val_text(p_fields -> 'ai_model', 1, 100, 'invalid_ai_model', true); end if;
  if p_fields ? 'ai_prompt' then v_na.ai_prompt := private.admin_val_text(p_fields -> 'ai_prompt', 1, 4000, 'invalid_ai_prompt', true); end if;
  if p_fields ? 'ai_generated_on' then
    v_na.ai_generated_on := case when jsonb_typeof(p_fields -> 'ai_generated_on') = 'null' then null
                                 else private.admin_val_date(p_fields -> 'ai_generated_on') end;
  end if;
  if p_fields ? 'story_tr' then v_na.story_tr := private.admin_val_text(p_fields -> 'story_tr', 1, 2000, 'invalid_story', true); end if;
  if p_fields ? 'story_en' then v_na.story_en := private.admin_val_text(p_fields -> 'story_en', 1, 2000, 'invalid_story', true); end if;
  if p_fields ? 'story_source_url' then v_na.story_source_url := private.admin_val_url(p_fields -> 'story_source_url'); end if;
  if p_fields ? 'theme_tags' then v_na.theme_tags := private.admin_val_tags(p_fields -> 'theme_tags'); end if;
  v_na.kind := v_new.kind;

  v_hints_given := p_fields ? 'hints';
  if v_hints_given then
    v_hints := private.admin_val_hints(p_fields -> 'hints');
  end if;

  -- what really changed (field names only)
  v_old_img := to_jsonb(v_img);
  v_new_img := to_jsonb(v_new);
  foreach v_key in array c_image_keys
  loop
    if p_fields ? v_key and (v_new_img -> v_key) is distinct from (v_old_img -> v_key) then
      v_changed := v_changed || v_key;
    end if;
  end loop;
  v_old_ans := case when v_has_ans then to_jsonb(v_ans) else '{}'::jsonb end;
  v_new_ans := to_jsonb(v_na);
  foreach v_key in array c_answer_keys
  loop
    if p_fields ? v_key and (not v_has_ans or (v_new_ans -> v_key) is distinct from (v_old_ans -> v_key)) then
      v_changed := v_changed || v_key;
    end if;
  end loop;
  if v_hints_given and v_hints <> v_old_hints then
    v_changed := v_changed || 'hints'::text;
  end if;
  if p_file_key is not null and p_file_key is distinct from v_img.storage_key then
    v_changed := v_changed || 'file'::text;
  end if;

  if cardinality(v_changed) = 0 then
    return v_changed;
  end if;

  -- core fields of a published or played image never change (checked before
  -- the cross-field rules: "locked" is the useful answer)
  if (v_img.status = 'published' or private.image_in_use(p_image_id)) and v_changed && c_core then
    perform private.raise_error('55000', 'image_locked');
  end if;

  -- cross-field rules
  if v_new.kind = 'real' and (v_new.ai_check_clothing or v_new.ai_check_architecture or v_new.ai_check_objects_text) then
    perform private.raise_error('22023', 'invalid_ai_checks');
  end if;
  if v_new.country_code = 'TR' and v_new.region_id <> 'turkey' then
    perform private.raise_error('22023', 'region_country_mismatch');
  end if;
  v_write_answer := v_has_ans or v_answer_given;
  if v_write_answer then
    if v_na.year_min is null or v_na.year_max is null or v_na.lat is null or v_na.lng is null
       or v_na.acceptance_radius_km is null
       or v_na.location_label_tr is null or v_na.location_label_en is null
       or v_na.result_title_tr is null or v_na.result_title_en is null then
      perform private.raise_error('22023', 'answer_incomplete');
    end if;
    if v_na.year_min > v_na.year_max then
      perform private.raise_error('22023', 'invalid_year');
    end if;
    if v_new.kind = 'real' then
      if v_na.ai_model is not null or v_na.ai_prompt is not null or v_na.ai_generated_on is not null then
        perform private.raise_error('22023', 'kind_mismatch');
      end if;
      if v_na.source_url is null or v_na.author is null or v_na.license is null then
        perform private.raise_error('22023', 'answer_incomplete');
      end if;
    elsif v_na.ai_model is null or v_na.ai_prompt is null or v_na.ai_generated_on is null then
      perform private.raise_error('22023', 'answer_incomplete');
    end if;
    if v_na.story_en is not null and v_na.story_tr is null then
      perform private.raise_error('22023', 'invalid_story');
    end if;
  end if;
  if v_hints_given and jsonb_array_length(v_hints) > 0 and not v_write_answer then
    perform private.raise_error('22023', 'answer_incomplete');
  end if;

  v_before := private.admin_publish_problems(p_image_id);

  -- write. A kind change with an existing answer: the composite FK would
  -- cascade the new kind into a row whose kind-specific CHECKs still describe
  -- the old kind, so the answer (and its hints) are written anew.
  if v_has_ans and v_new.kind <> v_img.kind then
    if not v_hints_given then
      v_hints := v_old_hints;
      v_hints_given := true;
    end if;
    delete from public.image_answers a where a.image_id = p_image_id;
    v_has_ans := false;
  end if;

  update public.images i
  set kind = v_new.kind,
      era_id = v_new.era_id,
      region_id = v_new.region_id,
      country_code = v_new.country_code,
      internal_title = v_new.internal_title,
      ai_check_clothing = v_new.ai_check_clothing,
      ai_check_architecture = v_new.ai_check_architecture,
      ai_check_objects_text = v_new.ai_check_objects_text,
      storage_key = v_new.storage_key,
      width = v_new.width,
      height = v_new.height,
      revision = i.revision + 1
  where i.id = p_image_id;

  if v_write_answer then
    if v_has_ans then
      update public.image_answers a
      set year_min = v_na.year_min, year_max = v_na.year_max,
          lat = v_na.lat, lng = v_na.lng, acceptance_radius_km = v_na.acceptance_radius_km,
          location_label_tr = v_na.location_label_tr, location_label_en = v_na.location_label_en,
          result_title_tr = v_na.result_title_tr, result_title_en = v_na.result_title_en,
          source_url = v_na.source_url, author = v_na.author, license = v_na.license,
          source_name = v_na.source_name,
          ai_model = v_na.ai_model, ai_prompt = v_na.ai_prompt, ai_generated_on = v_na.ai_generated_on,
          story_tr = v_na.story_tr, story_en = v_na.story_en, story_source_url = v_na.story_source_url,
          theme_tags = v_na.theme_tags
      where a.image_id = p_image_id;
    else
      insert into public.image_answers (
        image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
        location_label_tr, location_label_en, result_title_tr, result_title_en,
        source_url, author, license, source_name, ai_model, ai_prompt, ai_generated_on,
        story_tr, story_en, story_source_url, theme_tags)
      values (
        p_image_id, v_new.kind, v_na.year_min, v_na.year_max, v_na.lat, v_na.lng, v_na.acceptance_radius_km,
        v_na.location_label_tr, v_na.location_label_en, v_na.result_title_tr, v_na.result_title_en,
        v_na.source_url, v_na.author, v_na.license, v_na.source_name,
        v_na.ai_model, v_na.ai_prompt, v_na.ai_generated_on,
        v_na.story_tr, v_na.story_en, v_na.story_source_url, v_na.theme_tags);
    end if;
  end if;

  if v_hints_given then
    delete from public.image_hints h where h.image_id = p_image_id;
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select p_image_id, (e ->> 'position')::smallint, e ->> 'title_tr', e ->> 'title_en', e ->> 'body_tr', e ->> 'body_en'
    from jsonb_array_elements(v_hints) e;
  end if;

  -- a published image may not gain a publish problem through an edit
  if v_img.status = 'published' then
    v_after := private.admin_publish_problems(p_image_id);
    if exists (select 1 from unnest(v_after) p where p <> all (v_before)) then
      perform private.raise_error('55000', 'not_publishable');
    end if;
  end if;

  return v_changed;
end;
$$;

-- ---------------------------------------------------------------------------
-- public.admin_get_image(image_id)
-- ---------------------------------------------------------------------------
create function public.admin_get_image(p_image_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb;
begin
  perform private.require_admin();

  v := private.admin_image_detail(p_image_id);
  if v is null then
    perform private.raise_error('P0002', 'image_not_found');
  end if;
  return v;
end;
$$;

comment on function public.admin_get_image(uuid) is
  'A8.3 RPC (admin + aal2): one image with its secret answer, hints, story and tags, the publish problems, in_use and daily_locked. Not audited (read).';

-- ---------------------------------------------------------------------------
-- public.admin_reserve_upload()
-- ---------------------------------------------------------------------------
create function public.admin_reserve_upload()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_recent integer;
  v_open integer;
  v_key text;
  v_row private.image_uploads%rowtype;
begin
  v_uid := private.require_admin();

  -- one reservation at a time per admin: the counts below stay exact
  perform pg_advisory_xact_lock(hashtextextended('histoguessr:upload-reserve:' || v_uid::text, 0));
  select count(*) filter (where u.created_at > now() - interval '1 hour'),
         count(*) filter (where u.used_at is null and u.expires_at > now())
  into v_recent, v_open
  from private.image_uploads u
  where u.created_by = v_uid;
  if v_recent >= 60 or v_open >= 20 then
    perform private.raise_error('55000', 'too_many_uploads');
  end if;

  loop
    v_key := encode(extensions.gen_random_bytes(16), 'hex') || '.webp';
    exit when not exists (select 1 from public.images i where i.storage_key = v_key)
          and not exists (select 1 from private.image_uploads u where u.storage_key = v_key);
  end loop;

  insert into private.image_uploads (storage_key, created_by, created_at, expires_at)
  values (v_key, v_uid, now(), now() + interval '24 hours')
  returning * into v_row;

  perform private.write_admin_audit('image.upload_reserve', v_row.id::text,
                                    jsonb_build_object('storage_key', v_key));

  return jsonb_build_object('upload_id', v_row.id, 'storage_key', v_key, 'expires_at', v_row.expires_at);
end;
$$;

comment on function public.admin_reserve_upload() is
  'A8.3 RPC (admin + aal2): a new random storage key for one upload (24 hours; at most 20 open and 60 per hour per admin). Audited.';

-- ---------------------------------------------------------------------------
-- public.admin_complete_upload(...)  (called by the upload Edge Function)
-- ---------------------------------------------------------------------------
create function public.admin_complete_upload(
  p_upload_id uuid,
  p_width integer,
  p_height integer,
  p_bytes_full integer,
  p_bytes_thumb integer,
  p_sha256 text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_row private.image_uploads%rowtype;
begin
  v_uid := private.require_admin();

  if p_width is null or p_height is null
     or p_width not between 1 and 1600 or p_height not between 1 and 1600
     or greatest(p_width, p_height) < 1000
     or p_bytes_full is null or p_bytes_full not between 1 and 3145728
     or p_bytes_thumb is null or p_bytes_thumb not between 1 and 409600
     or p_sha256 is null or p_sha256 !~ '^[0-9a-f]{64}$' then
    perform private.raise_error('22023', 'invalid_upload');
  end if;

  select * into v_row from private.image_uploads u where u.id = p_upload_id for update;
  if not found
     or v_row.created_by is distinct from v_uid
     or v_row.completed_at is not null
     or v_row.expires_at <= now() then
    perform private.raise_error('P0002', 'upload_invalid');
  end if;

  perform pg_advisory_xact_lock(hashtextextended('histoguessr:upload-sha:' || p_sha256, 0));
  if exists (
    select 1 from private.image_uploads u
    join public.images i on i.storage_key = u.storage_key
    where u.sha256 = decode(p_sha256, 'hex')
  ) then
    perform private.raise_error('55000', 'duplicate_image');
  end if;

  update private.image_uploads u
  set completed_at = now(), width = p_width, height = p_height,
      bytes_full = p_bytes_full, bytes_thumb = p_bytes_thumb, sha256 = decode(p_sha256, 'hex')
  where u.id = v_row.id;

  perform private.write_admin_audit('image.upload_complete', v_row.id::text,
    jsonb_build_object('storage_key', v_row.storage_key, 'width', p_width, 'height', p_height));

  return jsonb_build_object('upload_id', v_row.id, 'storage_key', v_row.storage_key,
                            'width', p_width, 'height', p_height);
end;
$$;

comment on function public.admin_complete_upload(uuid, integer, integer, integer, integer, text) is
  'A8.3 RPC (admin + aal2): marks the caller''s reservation as uploaded (full size, byte counts, sha256). Called by the upload Edge Function after it verified the files. Audited.';

-- ---------------------------------------------------------------------------
-- public.admin_create_image(upload_id, fields)
-- ---------------------------------------------------------------------------
create function public.admin_create_image(p_upload_id uuid, p_fields jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_up private.image_uploads%rowtype;
  v_id uuid;
  v_key text;
begin
  v_uid := private.require_admin();

  if p_fields is null or jsonb_typeof(p_fields) <> 'object' then
    perform private.raise_error('22023', 'invalid_field');
  end if;
  foreach v_key in array array['kind', 'era_id', 'region_id', 'country_code', 'internal_title']
  loop
    if not p_fields ? v_key then
      perform private.raise_error('22023', 'required_field_missing');
    end if;
  end loop;

  v_up := private.admin_take_upload(p_upload_id, v_uid);

  insert into public.images (kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
  values (
    private.admin_val_kind(p_fields -> 'kind'),
    'draft',
    private.admin_val_era(p_fields -> 'era_id'),
    private.admin_val_region(p_fields -> 'region_id'),
    private.admin_val_country(p_fields -> 'country_code'),
    v_up.storage_key, v_up.width, v_up.height,
    private.admin_val_text(p_fields -> 'internal_title', 1, 200, 'invalid_internal_title', false))
  returning id into v_id;

  perform private.admin_apply_image_fields(v_id, p_fields, null, null, null);

  update private.image_uploads u set used_at = now(), image_id = v_id where u.id = v_up.id;

  perform private.write_admin_audit('image.create', v_id::text, jsonb_build_object(
    'changed', (select to_jsonb(array_agg(k order by k)) from jsonb_object_keys(p_fields) k),
    'kind', p_fields ->> 'kind',
    'storage_key', v_up.storage_key));

  return private.admin_image_detail(v_id);
end;
$$;

comment on function public.admin_create_image(uuid, jsonb) is
  'A8.3 RPC (admin + aal2): a new draft image from a completed upload and the form fields. Audited (field names only).';

-- ---------------------------------------------------------------------------
-- public.admin_update_image(image_id, revision, fields, upload_id)
-- ---------------------------------------------------------------------------
create function public.admin_update_image(
  p_image_id uuid,
  p_expected_revision integer,
  p_fields jsonb,
  p_upload_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_img public.images%rowtype;
  v_up private.image_uploads%rowtype;
  v_changed text[];
begin
  v_uid := private.require_admin();

  v_img := private.admin_lock_image(p_image_id, p_expected_revision);
  if v_img.archived_at is not null then
    perform private.raise_error('55000', 'image_archived');
  end if;

  if p_upload_id is not null then
    v_up := private.admin_take_upload(p_upload_id, v_uid);
  end if;

  v_changed := private.admin_apply_image_fields(
    p_image_id, coalesce(p_fields, '{}'::jsonb), v_up.storage_key, v_up.width, v_up.height);

  if p_upload_id is not null then
    update private.image_uploads u set used_at = now(), image_id = p_image_id where u.id = v_up.id;
  end if;

  if cardinality(v_changed) > 0 then
    perform private.write_admin_audit('image.update', p_image_id::text, jsonb_build_object(
      'changed', to_jsonb(v_changed),
      'storage_key', case when 'file' = any (v_changed) then v_up.storage_key end));
  end if;

  return private.admin_image_detail(p_image_id);
end;
$$;

comment on function public.admin_update_image(uuid, integer, jsonb, uuid) is
  'A8.3 RPC (admin + aal2): changes the given fields (and optionally the file) of a non-archived image at the edited revision; core fields are locked while published or used. Audited (field names only).';

-- ---------------------------------------------------------------------------
-- public.admin_set_image_status(image_id, revision, status)
-- ---------------------------------------------------------------------------
create function public.admin_set_image_status(
  p_image_id uuid,
  p_expected_revision integer,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_img public.images%rowtype;
  v_from text;
begin
  v_uid := private.require_admin();

  if p_status is null or p_status not in ('draft', 'review', 'published', 'archived') then
    perform private.raise_error('22023', 'invalid_status');
  end if;

  v_img := private.admin_lock_image(p_image_id, p_expected_revision);
  v_from := case when v_img.archived_at is not null then 'archived' else v_img.status::text end;

  if v_from = p_status then
    return private.admin_image_detail(p_image_id);
  end if;

  if p_status = 'published' then
    if v_from = 'archived' then
      perform private.raise_error('55000', 'image_archived');
    end if;
    if cardinality(private.admin_publish_problems(p_image_id)) > 0 then
      perform private.raise_error('55000', 'not_publishable');
    end if;
    update public.images i set status = 'published', revision = i.revision + 1 where i.id = p_image_id;
  else
    -- leaving 'published': not while today's or an upcoming daily uses it
    if v_from = 'published' and private.image_daily_locked(p_image_id) then
      perform private.raise_error('55000', 'image_in_daily');
    end if;
    if p_status = 'archived' then
      update public.images i
      set status = 'draft', archived_at = now(), revision = i.revision + 1
      where i.id = p_image_id;
    else
      update public.images i
      set status = p_status::public.image_status, archived_at = null, revision = i.revision + 1
      where i.id = p_image_id;
    end if;
  end if;

  perform private.write_admin_audit('image.status', p_image_id::text,
    jsonb_build_object('status_from', v_from, 'status_to', p_status));

  return private.admin_image_detail(p_image_id);
end;
$$;

comment on function public.admin_set_image_status(uuid, integer, text) is
  'A8.3 RPC (admin + aal2): publish (no publish problems), take down (draft / review), archive or restore (draft) an image at the edited revision; never while it must stay in a daily challenge. Audited.';

-- ---------------------------------------------------------------------------
-- A8.2 list and stats learn 'archived' (same signatures: privileges kept and
-- restated below).
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_images(
  p_limit integer default 50,
  p_offset integer default 0,
  p_status text default null,
  p_kind text default null,
  p_query text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_total integer;
  v_items jsonb;
  v_query text;
  v_pattern text;
begin
  perform private.require_admin();

  if p_limit is null or p_limit < 1 or p_limit > 200 then
    perform private.raise_error('22023', 'invalid_limit');
  end if;
  if p_offset is null or p_offset < 0 then
    perform private.raise_error('22023', 'invalid_offset');
  end if;
  -- the enum labels plus the A8.3 pseudo status 'archived'
  if p_status is not null and p_status <> all (enum_range(null::public.image_status)::text[] || 'archived'::text) then
    perform private.raise_error('22023', 'invalid_filter');
  end if;
  if p_kind is not null and p_kind <> all (enum_range(null::public.image_kind)::text[]) then
    perform private.raise_error('22023', 'invalid_filter');
  end if;

  v_query := btrim(p_query, E' \t\r\n');
  if char_length(v_query) > 100 then
    perform private.raise_error('22023', 'invalid_query');
  end if;
  if v_query is not null and v_query <> '' then
    -- escape the escape character first, then the two wildcards
    v_pattern := '%' || replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  end if;

  with f as (
    select i.*
    from public.images i
    where (p_status is null
           or (p_status = 'archived' and i.archived_at is not null)
           or (p_status <> 'archived' and i.archived_at is null and i.status = p_status::public.image_status))
      and (p_kind is null or i.kind = p_kind::public.image_kind)
      and (v_pattern is null
           or i.internal_title ilike v_pattern escape '\'
           or i.id::text ilike v_pattern escape '\'
           or i.country_code::text ilike v_pattern escape '\'
           or exists (
             select 1 from public.image_answers a
             where a.image_id = i.id and a.location_label_tr ilike v_pattern escape '\'))
  )
  select (select count(*) from f)::integer,
         coalesce((
           select jsonb_agg(t.j order by t.created_at desc, t.id)
           from (
             select f.id, f.created_at,
                    jsonb_build_object(
                      'id', f.id,
                      'kind', f.kind,
                      'status', f.status,
                      'archived_at', f.archived_at,
                      'revision', f.revision,
                      'era_id', f.era_id,
                      'region_id', f.region_id,
                      'country_code', f.country_code,
                      'storage_key', f.storage_key,
                      'width', f.width,
                      'height', f.height,
                      'internal_title', f.internal_title,
                      'ai_checks', jsonb_build_object(
                        'clothing', f.ai_check_clothing,
                        'architecture', f.ai_check_architecture,
                        'objects_text', f.ai_check_objects_text),
                      'created_at', f.created_at,
                      'updated_at', f.updated_at,
                      'hint_count', (select count(*)::integer from public.image_hints h where h.image_id = f.id),
                      'answer', (
                        select jsonb_build_object(
                                 'year_min', a.year_min, 'year_max', a.year_max,
                                 'lat', a.lat, 'lng', a.lng,
                                 'acceptance_radius_km', a.acceptance_radius_km,
                                 'location_label_tr', a.location_label_tr, 'location_label_en', a.location_label_en,
                                 'result_title_tr', a.result_title_tr, 'result_title_en', a.result_title_en,
                                 'source_url', a.source_url, 'author', a.author, 'license', a.license,
                                 'ai_model', a.ai_model, 'ai_prompt', a.ai_prompt, 'ai_generated_on', a.ai_generated_on)
                        from public.image_answers a where a.image_id = f.id)
                    ) as j
             from f
             order by f.created_at desc, f.id
             limit p_limit offset p_offset
           ) t), '[]'::jsonb)
  into v_total, v_items;

  return jsonb_build_object('total', v_total, 'limit', p_limit, 'offset', p_offset, 'items', v_items);
end;
$$;

comment on function public.admin_list_images(integer, integer, text, text, text) is
  'A8.2/A8.3 RPC (admin + aal2): one page of images with their answers, newest first, optionally filtered by status (draft, review, published, archived), kind and a text query; total = filtered count. Not audited (read).';

create or replace function public.admin_pool_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.require_admin();

  return (
    select jsonb_build_object(
      'published', (count(*) filter (where i.status = 'published'))::integer,
      'in_review', (count(*) filter (where i.status = 'review' and i.archived_at is null))::integer,
      'draft', (count(*) filter (where i.status = 'draft' and i.archived_at is null))::integer,
      'archived', (count(*) filter (where i.archived_at is not null))::integer,
      'target', 300,
      'daily_scheduled_days', (
        select count(*)::integer from public.daily_challenges d
        where d.challenge_date >= private.daily_date_at(now())))
    from public.images i
  );
end;
$$;

comment on function public.admin_pool_stats() is
  'A8.2/A8.3 RPC (admin + aal2): image counts per status (archived counted apart), the pool target (300) and the number of daily challenge days scheduled from today (Istanbul date) on. Numbers only. Not audited (read).';

-- ---------------------------------------------------------------------------
-- Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function private.license_allowed(text) from public, anon, authenticated, service_role;
revoke all on function private.admin_text_ok(text, integer, integer) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_text(jsonb, integer, integer, text, boolean) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_url(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_number(jsonb, double precision, double precision, boolean, text) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_year(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_bool(jsonb, text) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_date(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_kind(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_era(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_region(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_country(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_tags(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.admin_val_hints(jsonb) from public, anon, authenticated, service_role;
revoke all on function private.image_in_use(uuid) from public, anon, authenticated, service_role;
revoke all on function private.image_daily_locked(uuid) from public, anon, authenticated, service_role;
revoke all on function private.admin_publish_problems(uuid) from public, anon, authenticated, service_role;
revoke all on function private.admin_image_detail(uuid) from public, anon, authenticated, service_role;
revoke all on function private.admin_lock_image(uuid, integer) from public, anon, authenticated, service_role;
revoke all on function private.admin_take_upload(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.admin_apply_image_fields(uuid, jsonb, text, integer, integer) from public, anon, authenticated, service_role;

revoke all on function public.admin_get_image(uuid) from public, anon, authenticated, service_role;
revoke all on function public.admin_reserve_upload() from public, anon, authenticated, service_role;
revoke all on function public.admin_complete_upload(uuid, integer, integer, integer, integer, text) from public, anon, authenticated, service_role;
revoke all on function public.admin_create_image(uuid, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.admin_update_image(uuid, integer, jsonb, uuid) from public, anon, authenticated, service_role;
revoke all on function public.admin_set_image_status(uuid, integer, text) from public, anon, authenticated, service_role;
revoke all on function public.admin_list_images(integer, integer, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.admin_pool_stats() from public, anon, authenticated, service_role;

grant execute on function public.admin_get_image(uuid) to authenticated;
grant execute on function public.admin_reserve_upload() to authenticated;
grant execute on function public.admin_complete_upload(uuid, integer, integer, integer, integer, text) to authenticated;
grant execute on function public.admin_create_image(uuid, jsonb) to authenticated;
grant execute on function public.admin_update_image(uuid, integer, jsonb, uuid) to authenticated;
grant execute on function public.admin_set_image_status(uuid, integer, text) to authenticated;
grant execute on function public.admin_list_images(integer, integer, text, text, text) to authenticated;
grant execute on function public.admin_pool_stats() to authenticated;
