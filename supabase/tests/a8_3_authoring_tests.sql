-- A8.3 tests: admin image authoring (admin_get_image, admin_reserve_upload,
-- admin_complete_upload, admin_create_image, admin_update_image,
-- admin_set_image_status) and the 'archived' changes of admin_list_images /
-- admin_pool_stats.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A8.3 authoring tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                 -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A8.3 kuru deneme ve test sırası".
--
-- Fixture (inside the transaction, existing rows are not changed): 7 fake
-- users, admin rows, MFA factors, three eras / regions of its own (a83_*), a
-- published "legacy" image without a story (as the local upload script made
-- them). Images made by the tests carry the markers A83SECRET (answer text),
-- A83STORY, A83SOURCE, a83tag, A83HINT, A83PROMPT and A83INTERNAL.
--
-- Actors (JWT claims; auth.users and user_roles TABLES hold the truth):
--   G   guest (anonymous), aal1           P    permanent, no role, aal1
--   PA2 = P with aal2                     GA   anonymous user with admin row, aal2
--   ADM1 admin, aal1                      ADM2 = ADM with aal2 (the admin of the tests)
--   ADM0 = ADM without an aal claim       ADMX admin, no verified factor, aal1
--   ADMB2 a second admin with aal2        D    permanent player, aal2
--   NOSUB authenticated without sub, anon, service_role
--
-- Each scenario block ends with an intentional error (its own changes are
-- rolled back), so every block is self-contained.
--
-- NOTE: after A8.3 the A8.2 files (a8_2_admin_pool_tests.sql,
-- a8_2_schema_check.sql) fail on purpose ("16 RPCs", 'archived' was an invalid
-- filter, item / stats shapes); these files replace them.

begin;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'G' then '83000000-0000-4000-8000-000000000001'
    when 'P' then '83000000-0000-4000-8000-000000000002'
    when 'GU' then '83000000-0000-4000-8000-000000000003'
    when 'ADM' then '83000000-0000-4000-8000-00000000000a'
    when 'ADMX' then '83000000-0000-4000-8000-00000000000b'
    when 'ADMB' then '83000000-0000-4000-8000-00000000000c'
    when 'D' then '83000000-0000-4000-8000-00000000000d'
  end::uuid
$f$;

create function pg_temp.claims(p_actor text)
returns text
language sql
as $f$
  select case p_actor
    when 'G' then jsonb_build_object('sub', pg_temp.uid('G'), 'role', 'authenticated', 'is_anonymous', true, 'aal', 'aal1')
    when 'P' then jsonb_build_object('sub', pg_temp.uid('P'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal1')
    when 'PA2' then jsonb_build_object('sub', pg_temp.uid('P'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
    when 'GA' then jsonb_build_object('sub', pg_temp.uid('GU'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
    when 'ADM1' then jsonb_build_object('sub', pg_temp.uid('ADM'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal1')
    when 'ADM2' then jsonb_build_object('sub', pg_temp.uid('ADM'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
    when 'ADM0' then jsonb_build_object('sub', pg_temp.uid('ADM'), 'role', 'authenticated', 'is_anonymous', false)
    when 'ADMX' then jsonb_build_object('sub', pg_temp.uid('ADMX'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal1')
    when 'ADMB2' then jsonb_build_object('sub', pg_temp.uid('ADMB'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
    when 'D' then jsonb_build_object('sub', pg_temp.uid('D'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
    when 'NOSUB' then jsonb_build_object('role', 'authenticated', 'aal', 'aal2')
    when 'NONE' then null
    else jsonb_build_object('role', p_actor)
  end::text
$f$;

-- Runs p_sql (must return one jsonb value) as the client role of p_actor.
create function pg_temp.call_as(p_actor text, p_sql text)
returns jsonb
language plpgsql
as $f$
declare
  v_role text;
  v_res jsonb;
  v_detail text;
  v_hint text;
begin
  v_role := case when p_actor in ('anon', 'service_role') then p_actor else 'authenticated' end;
  perform set_config('request.jwt.claims', coalesce(pg_temp.claims(p_actor), ''), true);
  begin
    execute format('set local role %I', v_role);
    execute p_sql into v_res;
    set local role none;
    return jsonb_build_object('ok', true, 'resp', v_res);
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
    set local role none;
    return jsonb_build_object('ok', false, 'state', sqlstate, 'msg', sqlerrm,
                              'detail', coalesce(v_detail, ''), 'hint', coalesce(v_hint, ''));
  end;
end;
$f$;

-- 'ok', or 'SQLSTATE:message' (+ marker when detail/hint are not empty).
create function pg_temp.err(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then 'ok'
         else (p_r->>'state') || ':' || (p_r->>'msg')
              || case when p_r->>'detail' <> '' or p_r->>'hint' <> '' then ' [detail/hint present]' else '' end
         end
$f$;

create function pg_temp.st(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then 'ok' else p_r->>'state' end
$f$;

create function pg_temp.mk(p_id text, p_label text, p_ok boolean, p_info text default '')
returns jsonb
language sql
as $f$
  select jsonb_build_array(jsonb_build_object(
    'id', p_id, 'label', p_label, 'ok', coalesce(p_ok, false), 'info', coalesce(p_info, '')))
$f$;

-- All key paths of a JSON document (objects: a.b, array elements: a[]).
create function pg_temp.paths(p_j jsonb)
returns text[]
language sql
as $f$
  with recursive kp(path, val) as (
    select e.k, e.v from jsonb_each(p_j) e(k, v)
    union all
    select kp.path || s.suffix, s.v
    from kp
    cross join lateral (
      select '.' || o.k as suffix, o.v
      from jsonb_each(case when jsonb_typeof(kp.val) = 'object' then kp.val else '{}'::jsonb end) o(k, v)
      union all
      select '[]', a.v
      from jsonb_array_elements(case when jsonb_typeof(kp.val) = 'array' then kp.val else '[]'::jsonb end) a(v)
    ) s
  )
  select coalesce(array_agg(distinct kp.path order by kp.path), '{}') from kp
$f$;

create function pg_temp.mk_shape(p_id text, p_label text, p_resp jsonb, p_expected text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, p_label,
    pg_temp.paths(p_resp) = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(p_expected) x),
    format('extra %s, missing %s',
           (select array_agg(x) from unnest(pg_temp.paths(p_resp)) x where x <> all (p_expected)),
           (select array_agg(x) from unnest(p_expected) x where x <> all (pg_temp.paths(p_resp)))))
$f$;

create function pg_temp.mk_leak(p_id text, p_label text, p_resp jsonb, p_forbidden text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, p_label,
    not exists (select 1 from unnest(p_forbidden) m where position(lower(m) in lower(coalesce(p_resp::text, ''))) > 0),
    format('found %s', (select array_agg(m) from unnest(p_forbidden) m
                        where position(lower(m) in lower(coalesce(p_resp::text, ''))) > 0)))
$f$;

-- ---- admin call helpers (as ADM2 unless told otherwise) -------------------

create function pg_temp.adm(p_sql text, p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, p_sql)
$f$;

-- hex sha256 of a seed text (stands for the file's hash)
create function pg_temp.sha(p_seed text)
returns text
language sql
as $f$
  select encode(sha256(convert_to('a83-file-' || p_seed, 'utf8')), 'hex')
$f$;

create function pg_temp.reserve(p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, 'select public.admin_reserve_upload()')
$f$;

create function pg_temp.complete(p_upload uuid, p_w integer, p_h integer, p_sha text, p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.admin_complete_upload(%L, %s, %s, 250000, 30000, %L)',
                                         p_upload, p_w, p_h, p_sha))
$f$;

-- reserve + complete; returns the upload id (raises when either step fails)
create function pg_temp.upload(p_seed text, p_w integer default 1600, p_h integer default 1067, p_actor text default 'ADM2')
returns uuid
language plpgsql
as $f$
declare
  r jsonb;
  c jsonb;
begin
  r := pg_temp.reserve(p_actor);
  if not (r->>'ok')::boolean then
    raise exception 'upload fixture: reserve failed: %', pg_temp.err(r);
  end if;
  c := pg_temp.complete((r->'resp'->>'upload_id')::uuid, p_w, p_h, pg_temp.sha(p_seed), p_actor);
  if not (c->>'ok')::boolean then
    raise exception 'upload fixture: complete failed: %', pg_temp.err(c);
  end if;
  return (r->'resp'->>'upload_id')::uuid;
end;
$f$;

-- a complete, publishable real-photo payload (country DE, own era / region)
create function pg_temp.real_fields()
returns jsonb
language sql
as $f$
  select jsonb_build_object(
    'kind', 'real', 'era_id', 'a83_e1', 'region_id', 'a83_region', 'country_code', 'DE',
    'internal_title', 'A83INTERNAL real photo',
    'year_min', 1881, 'year_max', 1885, 'lat', 41.0123, 'lng', 28.9765, 'acceptance_radius_km', 3.5,
    'location_label_tr', '  A83SECRET yer  ', 'location_label_en', 'A83SECRET place',
    'result_title_tr', 'A83SECRET başlık', 'result_title_en', 'A83SECRET title',
    'source_url', 'https://example.org/a83/source', 'author', 'A83 author', 'license', 'CC BY 4.0',
    'source_name', 'A83SOURCE archive',
    'story_tr', E'A83STORY hikâye\nikinci satır', 'story_en', 'A83STORY story',
    'story_source_url', 'https://example.org/a83/story',
    'theme_tags', jsonb_build_array('a83tag', 'harbour'),
    'hints', jsonb_build_array(
      jsonb_build_object('title_tr', 'A83HINT 1', 'title_en', 'A83HINT 1', 'body_tr', 'A83HINT b1', 'body_en', 'A83HINT b1'),
      jsonb_build_object('title_tr', 'A83HINT 2', 'title_en', 'A83HINT 2', 'body_tr', 'A83HINT b2', 'body_en', 'A83HINT b2'),
      jsonb_build_object('title_tr', 'A83HINT 3', 'title_en', 'A83HINT 3', 'body_tr', 'A83HINT b3', 'body_en', 'A83HINT b3')))
$f$;

-- the same for an AI image
create function pg_temp.ai_fields()
returns jsonb
language sql
as $f$
  select (pg_temp.real_fields() - 'source_url' - 'author' - 'license' - 'source_name')
         || jsonb_build_object(
              'kind', 'ai', 'internal_title', 'A83INTERNAL ai image',
              'ai_model', 'A83 model', 'ai_prompt', 'A83PROMPT a harbour in 1883', 'ai_generated_on', '2026-01-02',
              'ai_check_clothing', true, 'ai_check_architecture', true, 'ai_check_objects_text', true)
$f$;

-- only the five fields a draft needs
create function pg_temp.min_fields(p_title text default 'A83INTERNAL draft')
returns jsonb
language sql
as $f$
  select jsonb_build_object('kind', 'real', 'era_id', 'a83_e1', 'region_id', 'a83_region',
                            'country_code', 'DE', 'internal_title', p_title)
$f$;

create function pg_temp.create(p_upload uuid, p_fields jsonb, p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.admin_create_image(%L, %L::jsonb)', p_upload, p_fields))
$f$;

-- creates an image (raises when it fails); returns its id
create function pg_temp.new_image(p_seed text, p_fields jsonb, p_w integer default 1600)
returns uuid
language plpgsql
as $f$
declare
  r jsonb;
begin
  r := pg_temp.create(pg_temp.upload(p_seed, p_w), p_fields);
  if not (r->>'ok')::boolean then
    raise exception 'image fixture: create failed: %', pg_temp.err(r);
  end if;
  return (r->'resp'->>'id')::uuid;
end;
$f$;

create function pg_temp.rev(p_image uuid)
returns integer
language sql
as $f$
  select revision from public.images where id = p_image
$f$;

create function pg_temp.upd(p_image uuid, p_fields jsonb, p_upload uuid default null, p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.admin_update_image(%L, %s, %L::jsonb, %L)',
                                         p_image, coalesce(pg_temp.rev(p_image)::text, 'null'), p_fields, p_upload))
$f$;

create function pg_temp.set_status(p_image uuid, p_status text, p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.admin_set_image_status(%L, %s, %L)',
                                         p_image, coalesce(pg_temp.rev(p_image)::text, 'null'), p_status))
$f$;

create function pg_temp.audit_count()
returns bigint
language sql
as $f$
  select count(*) from private.admin_audit
$f$;

do $do$
declare
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_resp jsonb;
  v_up uuid;
  v_up2 uuid;
  v_img uuid;
  v_img2 uuid;
  v_legacy uuid := '83100000-0000-4000-8000-000000000001';
  v_game uuid;
  v_round uuid;
  v_rev integer;
  v_audit bigint;
  v_n integer;
  v_key text;
  v_row record;
  v_fields jsonb;
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_pre record;
  v_secret_markers constant text[] := array[
    'A83SECRET', 'A83STORY', 'A83SOURCE', 'a83tag', 'A83HINT', 'A83PROMPT', 'A83INTERNAL',
    'example.org/a83', 'A83 author', 'A83 model'];
  v_player_forbidden constant text[] := array[
    'A83STORY', 'A83SOURCE', 'a83tag', 'A83PROMPT', 'A83INTERNAL', 'story', 'theme_tags', 'source_name',
    'example.org/a83/story', 'internal_title', 'ai_prompt', 'revision', 'archived', 'upload'];
  -- A11.1: a CLOSED round (submit_guess, get_game_summary) shows the story;
  -- tags, source name and internal fields stay hidden.
  v_closed_round_forbidden constant text[] := array[
    'A83SOURCE', 'a83tag', 'A83PROMPT', 'A83INTERNAL', 'theme_tags', 'source_name',
    'internal_title', 'ai_prompt', 'revision', 'archived', 'upload'];
  v_detail_paths constant text[] := array[
    'id', 'kind', 'status', 'archived_at', 'revision', 'era_id', 'region_id', 'country_code', 'storage_key',
    'width', 'height', 'internal_title', 'ai_checks', 'ai_checks.clothing', 'ai_checks.architecture',
    'ai_checks.objects_text', 'created_at', 'updated_at', 'in_use', 'daily_locked', 'publish_problems',
    'answer', 'hints', 'hints[]', 'hints[].position', 'hints[].title_tr',
    'hints[].title_en', 'hints[].body_tr', 'hints[].body_en',
    'answer.year_min', 'answer.year_max', 'answer.lat', 'answer.lng', 'answer.acceptance_radius_km',
    'answer.location_label_tr', 'answer.location_label_en', 'answer.result_title_tr', 'answer.result_title_en',
    'answer.source_url', 'answer.author', 'answer.license', 'answer.source_name',
    'answer.ai_model', 'answer.ai_prompt', 'answer.ai_generated_on',
    'answer.story_tr', 'answer.story_en', 'answer.story_source_url', 'answer.theme_tags', 'answer.theme_tags[]'];
  v_allowed_changed constant text[] := array[
    'kind', 'era_id', 'region_id', 'country_code', 'internal_title',
    'ai_check_clothing', 'ai_check_architecture', 'ai_check_objects_text',
    'year_min', 'year_max', 'lat', 'lng', 'acceptance_radius_km',
    'location_label_tr', 'location_label_en', 'result_title_tr', 'result_title_en',
    'source_url', 'author', 'license', 'source_name', 'ai_model', 'ai_prompt', 'ai_generated_on',
    'story_tr', 'story_en', 'story_source_url', 'theme_tags', 'hints', 'file'];
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
begin
  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  begin
    insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
    values
      (pg_temp.uid('G'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('P'), 'authenticated', 'authenticated', 'a8-3-player@example.invalid', false, now()),
      (pg_temp.uid('GU'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('ADM'), 'authenticated', 'authenticated', 'a8-3-admin@example.invalid', false, now()),
      (pg_temp.uid('ADMX'), 'authenticated', 'authenticated', 'a8-3-admin-x@example.invalid', false, now()),
      (pg_temp.uid('ADMB'), 'authenticated', 'authenticated', 'a8-3-admin-b@example.invalid', false, now()),
      (pg_temp.uid('D'), 'authenticated', 'authenticated', 'a8-3-other@example.invalid', false, now());

    insert into public.user_roles (user_id, role)
    values (pg_temp.uid('ADM'), 'admin'), (pg_temp.uid('ADMX'), 'admin'),
           (pg_temp.uid('GU'), 'admin'), (pg_temp.uid('ADMB'), 'admin');

    insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
    values
      ('83200000-0000-4000-8000-000000000001', pg_temp.uid('ADM'), 'a83', 'totp', 'verified', now(), now(), 'A83FACTOR'),
      ('83200000-0000-4000-8000-000000000002', pg_temp.uid('P'), 'a83', 'totp', 'verified', now(), now(), 'A83FACTOR'),
      ('83200000-0000-4000-8000-000000000003', pg_temp.uid('ADMX'), 'a83', 'totp', 'unverified', now(), now(), 'A83FACTOR'),
      ('83200000-0000-4000-8000-000000000004', pg_temp.uid('ADMB'), 'a83', 'totp', 'verified', now(), now(), 'A83FACTOR');

    insert into public.eras (id, sort_order, is_active)
    values ('a83_e1', 983, true), ('a83_e2', 984, true), ('a83_off', 985, false);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a83_region', 983, true, 200), ('a83_region2', 984, true, 200), ('a83_roff', 985, false, 200);

    -- a published image made by the local script (A4.1): no story, no upload
    -- row, 1200 px, a license outside today's whitelist
    insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
    values (v_legacy, 'real', 'draft', 'a83_e1', 'a83_region', 'DE', md5('a83-legacy') || '.webp', 1200, 800, 'A83INTERNAL legacy');
    insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
      location_label_tr, location_label_en, result_title_tr, result_title_en, source_url, author, license)
    values (v_legacy, 'real', 1900, 1910, 39.9, 32.8, 10, 'A83SECRET l', 'A83SECRET l', 'A83SECRET t', 'A83SECRET t',
            'https://example.org/a83/legacy', 'A83 author', 'Attribution required');
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select v_legacy, p, 'A83HINT', 'A83HINT', 'A83HINT', 'A83HINT' from generate_series(1, 3) p;
    update public.images set status = 'published' where id = v_legacy;

    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 who is refused (before any argument check), nothing is written
  -- =========================================================================
  begin
    v_step := 'T1';
    v_audit := pg_temp.audit_count();
    select count(*) into v_n from private.image_uploads;
    for c in select * from (values
      ('G', '42501:admin_required', 'guest'),
      ('P', '42501:admin_required', 'permanent player'),
      ('PA2', '42501:admin_required', 'permanent player with aal2'),
      ('GA', '42501:admin_required', 'anonymous user with an admin row and aal2 (table wins)'),
      ('NOSUB', '42501:admin_required', 'authenticated without sub'),
      ('D', '42501:admin_required', 'another permanent player with aal2'),
      ('ADM1', '42501:mfa_required', 'admin with aal1'),
      ('ADM0', '42501:mfa_required', 'admin without aal claim'),
      ('ADMX', '42501:mfa_required', 'admin without a verified factor, aal1')
    ) v(actor, expected, what)
    loop
      for v_row in select * from (values
        ('get', format('select public.admin_get_image(%L)', v_legacy)),
        ('get.bad', 'select public.admin_get_image(null)'),
        ('reserve', 'select public.admin_reserve_upload()'),
        ('complete.bad', 'select public.admin_complete_upload(null, -1, -1, -1, -1, ''x'')'),
        ('create.bad', 'select public.admin_create_image(null, ''"x"''::jsonb)'),
        ('update', format('select public.admin_update_image(%L, 1, %L::jsonb)', v_legacy, '{"result_title_tr":"x"}')),
        ('update.bad', 'select public.admin_update_image(null, null, null, null)'),
        ('status', format('select public.admin_set_image_status(%L, 1, ''draft'')', v_legacy)),
        ('status.bad', 'select public.admin_set_image_status(null, null, ''nope'')')
      ) x(name, sql)
      loop
        v_r := pg_temp.call_as(c.actor, v_row.sql);
        v_checks := v_checks || pg_temp.mk('T1.' || c.actor || '.' || v_row.name,
          c.what || ', ' || v_row.name || ': ' || c.expected || ', no detail/hint, no data',
          pg_temp.err(v_r) = c.expected and v_r->'resp' is null, pg_temp.err(v_r));
      end loop;
    end loop;

    for c in select * from (values ('anon'), ('service_role')) v(actor)
    loop
      for v_row in select * from (values
        ('get', 'select public.admin_get_image(null)'),
        ('reserve', 'select public.admin_reserve_upload()'),
        ('complete', 'select public.admin_complete_upload(null, 1, 1, 1, 1, null)'),
        ('create', 'select public.admin_create_image(null, null)'),
        ('update', 'select public.admin_update_image(null, null, null)'),
        ('status', 'select public.admin_set_image_status(null, null, null)')
      ) x(name, sql)
      loop
        v_r := pg_temp.call_as(c.actor, v_row.sql);
        v_checks := v_checks || pg_temp.mk('T1.' || c.actor || '.' || v_row.name,
          c.actor || ' cannot execute ' || v_row.name || ' (42501 permission denied)',
          pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));
      end loop;
    end loop;

    v_checks := v_checks || pg_temp.mk('T1.nowrite', 'refused calls write nothing: no upload row, no audit row, legacy image unchanged',
      (select count(*) from private.image_uploads) = v_n and pg_temp.audit_count() = v_audit
      and (select status from public.images where id = v_legacy) = 'published'
      and (select revision from public.images where id = v_legacy) = 0);
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 reserve and complete
  -- =========================================================================
  begin
    v_step := 'T2';
    v_audit := pg_temp.audit_count();
    v_r := pg_temp.reserve();
    v_resp := v_r->'resp';
    v_up := (v_resp->>'upload_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T2.01', 'reserve: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_shape('T2.02', 'reserve: exactly upload_id, storage_key, expires_at', v_resp,
      array['upload_id', 'storage_key', 'expires_at']);
    v_checks := v_checks || pg_temp.mk('T2.03', 'the key is 32 random hex characters + .webp (opaque, no date / place)',
      v_resp->>'storage_key' ~ '^[0-9a-f]{32}\.webp$', v_resp->>'storage_key');
    select * into v_row from private.image_uploads where id = v_up;
    v_checks := v_checks || pg_temp.mk('T2.04', 'reservation row: caller, open, 24 hours, not completed, not used',
      v_row.created_by = pg_temp.uid('ADM') and v_row.completed_at is null and v_row.used_at is null
      and v_row.expires_at = v_row.created_at + interval '24 hours' and v_row.storage_key = v_resp->>'storage_key');
    v_checks := v_checks || pg_temp.mk('T2.05', 'a second reservation gets another key',
      (pg_temp.reserve()->'resp'->>'storage_key') <> (v_resp->>'storage_key'));
    v_checks := v_checks || pg_temp.mk('T2.06', 'reserve is audited (image.upload_reserve, the admin, the upload id, only the key)',
      exists (select 1 from private.admin_audit a where a.action = 'image.upload_reserve' and a.target_id = v_up::text
              and a.actor_user_id = pg_temp.uid('ADM')
              and (select array_agg(k order by k) from jsonb_object_keys(a.detail) k) = array['storage_key']));

    -- complete: bad file facts first (the reservation stays usable)
    for c in select * from (values
      (0, 1067, 250000, 30000, pg_temp.sha('x'), 'width 0'),
      (1601, 1067, 250000, 30000, pg_temp.sha('x'), 'width 1601'),
      (1600, 0, 250000, 30000, pg_temp.sha('x'), 'height 0'),
      (999, 800, 250000, 30000, pg_temp.sha('x'), 'long edge 999 (< 1000)'),
      (1600, 1067, 0, 30000, pg_temp.sha('x'), 'no bytes'),
      (1600, 1067, 3145729, 30000, pg_temp.sha('x'), 'full > 3 MiB'),
      (1600, 1067, 250000, 409601, pg_temp.sha('x'), 'thumb > 400 KiB'),
      (1600, 1067, 250000, 30000, 'abc', 'short hash'),
      (1600, 1067, 250000, 30000, upper(pg_temp.sha('x')), 'upper-case hash'),
      (1600, 1067, 250000, 30000, null, 'no hash')
    ) v(w, h, bf, bt, sha, what)
    loop
      v_r := pg_temp.adm(format('select public.admin_complete_upload(%L, %s, %s, %s, %s, %L)', v_up, c.w, c.h, c.bf, c.bt, c.sha));
      v_checks := v_checks || pg_temp.mk('T2.bad(' || c.what || ')', 'complete with ' || c.what || ': 22023:invalid_upload',
        pg_temp.err(v_r) = '22023:invalid_upload', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.adm(format('select public.admin_complete_upload(%L, null, 1067, 250000, 30000, %L)', v_up, pg_temp.sha('x')));
    v_checks := v_checks || pg_temp.mk('T2.bad(null width)', 'complete with a null width: 22023:invalid_upload',
      pg_temp.err(v_r) = '22023:invalid_upload', pg_temp.err(v_r));

    v_r := pg_temp.complete(v_up, 1600, 1067, pg_temp.sha('t2'), 'ADMB2');
    v_checks := v_checks || pg_temp.mk('T2.07', 'another admin cannot complete my reservation: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));
    v_r := pg_temp.complete('83999999-0000-4000-8000-000000000000', 1600, 1067, pg_temp.sha('t2'));
    v_checks := v_checks || pg_temp.mk('T2.08', 'unknown reservation: P0002:upload_invalid (same answer)',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));

    v_r := pg_temp.complete(v_up, 1600, 1067, pg_temp.sha('t2'));
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T2.09', 'complete: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_shape('T2.10', 'complete: exactly upload_id, storage_key, width, height', v_resp,
      array['upload_id', 'storage_key', 'width', 'height']);
    select * into v_row from private.image_uploads where id = v_up;
    v_checks := v_checks || pg_temp.mk('T2.11', 'the row holds the size, the byte counts and the hash',
      v_row.completed_at is not null and v_row.width = 1600 and v_row.height = 1067
      and v_row.bytes_full = 250000 and v_row.bytes_thumb = 30000 and encode(v_row.sha256, 'hex') = pg_temp.sha('t2'));
    v_r := pg_temp.complete(v_up, 1600, 1067, pg_temp.sha('t2'));
    v_checks := v_checks || pg_temp.mk('T2.12', 'complete twice: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T2.13', 'complete is audited with key and size only',
      exists (select 1 from private.admin_audit a where a.action = 'image.upload_complete' and a.target_id = v_up::text
              and (select array_agg(k order by k) from jsonb_object_keys(a.detail) k) = array['height', 'storage_key', 'width']));

    -- expired reservation
    v_up2 := (pg_temp.reserve()->'resp'->>'upload_id')::uuid;
    update private.image_uploads set created_at = now() - interval '25 hours', expires_at = now() - interval '1 hour'
    where id = v_up2;
    v_r := pg_temp.complete(v_up2, 1600, 1067, pg_temp.sha('t2-exp'));
    v_checks := v_checks || pg_temp.mk('T2.14', 'an expired reservation: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));

    -- a file that an image already uses
    v_img := pg_temp.new_image('t2-used', pg_temp.min_fields());
    v_up2 := (pg_temp.reserve()->'resp'->>'upload_id')::uuid;
    v_r := pg_temp.complete(v_up2, 1600, 1067, pg_temp.sha('t2-used'));
    v_checks := v_checks || pg_temp.mk('T2.15', 'the same file (hash) as an existing image: 55000:duplicate_image',
      pg_temp.err(v_r) = '55000:duplicate_image', pg_temp.err(v_r));
    v_r := pg_temp.complete(v_up2, 1600, 1067, pg_temp.sha('t2-other'));
    v_checks := v_checks || pg_temp.mk('T2.16', 'the reservation is still usable for another file',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T2.17', 'smallest allowed: long edge 1000 (draft only)',
      pg_temp.err(pg_temp.complete((pg_temp.reserve()->'resp'->>'upload_id')::uuid, 800, 1000, pg_temp.sha('t2-1000'))) = 'ok');
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- T2b / T2c rate limits (per admin; A8.6: 200 open, 1000 per hour)
  begin
    v_step := 'T2b';
    select count(*) into v_n from private.image_uploads
    where created_by = pg_temp.uid('ADM') and used_at is null and expires_at > now();
    insert into private.image_uploads (storage_key, created_by, created_at, expires_at)
    select md5('a83-open-' || g) || '.webp', pg_temp.uid('ADM'), now() - interval '2 hours', now() + interval '22 hours'
    from generate_series(1, greatest(0, 199 - v_n)) g;
    v_r := pg_temp.reserve();
    v_checks := v_checks || pg_temp.mk('T2b.00', '199 open reservations: one more is allowed',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_r := pg_temp.reserve();
    v_checks := v_checks || pg_temp.mk('T2b.01', '200 open reservations: 55000:too_many_uploads',
      pg_temp.err(v_r) = '55000:too_many_uploads', pg_temp.err(v_r));
    v_r := pg_temp.reserve('ADMB2');
    v_checks := v_checks || pg_temp.mk('T2b.02', 'the limit is per admin: another admin can still reserve',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T2b', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  begin
    v_step := 'T2c';
    select count(*) into v_n from private.image_uploads
    where created_by = pg_temp.uid('ADM') and created_at > now() - interval '1 hour';
    insert into private.image_uploads (storage_key, created_by, created_at, expires_at, completed_at,
                                       width, height, bytes_full, bytes_thumb, sha256, used_at)
    select md5('a83-hour-' || g) || '.webp', pg_temp.uid('ADM'), now() - interval '10 minutes',
           now() - interval '10 minutes' + interval '24 hours', now(), 1600, 1000, 10, 10,
           sha256(convert_to('a83-hour-' || g, 'utf8')), now()
    from generate_series(1, greatest(0, 999 - v_n)) g;
    v_r := pg_temp.reserve();
    v_checks := v_checks || pg_temp.mk('T2c.00', '999 reservations in the last hour: one more is allowed',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_r := pg_temp.reserve();
    v_checks := v_checks || pg_temp.mk('T2c.01', '1000 reservations in the last hour: 55000:too_many_uploads',
      pg_temp.err(v_r) = '55000:too_many_uploads', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T2c', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 create
  -- =========================================================================
  begin
    v_step := 'T3';
    v_up := pg_temp.upload('t3');

    foreach v_key in array array['kind', 'era_id', 'region_id', 'country_code', 'internal_title']
    loop
      v_r := pg_temp.create(v_up, pg_temp.min_fields() - v_key);
      v_checks := v_checks || pg_temp.mk('T3.req(' || v_key || ')', 'without ' || v_key || ': 22023:required_field_missing',
        pg_temp.err(v_r) = '22023:required_field_missing', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.create(v_up, '[]'::jsonb);
    v_checks := v_checks || pg_temp.mk('T3.notobj', 'fields not an object: 22023:invalid_field',
      pg_temp.err(v_r) = '22023:invalid_field', pg_temp.err(v_r));
    v_r := pg_temp.adm(format('select public.admin_create_image(%L, null)', v_up));
    v_checks := v_checks || pg_temp.mk('T3.null', 'fields null: 22023:invalid_field',
      pg_temp.err(v_r) = '22023:invalid_field', pg_temp.err(v_r));

    -- keys that must never be settable through the form
    foreach v_key in array array['status', 'storage_key', 'width', 'height', 'id', 'revision', 'archived_at',
                                 'created_at', 'internal', 'image_id', 'kind ']
    loop
      v_r := pg_temp.create(v_up, pg_temp.min_fields() || jsonb_build_object(v_key, 'published'));
      v_checks := v_checks || pg_temp.mk('T3.key(' || v_key || ')', 'unknown key "' || v_key || '": 22023:invalid_field',
        pg_temp.err(v_r) = '22023:invalid_field', pg_temp.err(v_r));
    end loop;

    -- every field rule, on top of a valid real payload
    for c in select * from (values
      ('kind photo', '{"kind":"photo"}', '22023:invalid_kind'),
      ('kind null', '{"kind":null}', '22023:invalid_kind'),
      ('era unknown', '{"era_id":"nope"}', '22023:invalid_era'),
      ('era inactive', '{"era_id":"a83_off"}', '22023:invalid_era'),
      ('era number', '{"era_id":5}', '22023:invalid_era'),
      ('region unknown', '{"region_id":"nope"}', '22023:invalid_region'),
      ('region inactive', '{"region_id":"a83_roff"}', '22023:invalid_region'),
      ('country lower case', '{"country_code":"de"}', '22023:invalid_country'),
      ('country 3 letters', '{"country_code":"DEU"}', '22023:invalid_country'),
      ('TR outside turkey', '{"country_code":"TR"}', '22023:region_country_mismatch'),
      ('title empty', '{"internal_title":"   "}', '22023:invalid_internal_title'),
      ('title control char', '{"internal_title":"a\u0001b"}', '22023:invalid_internal_title'),
      ('title number', '{"internal_title":12}', '22023:invalid_internal_title'),
      ('year fraction', '{"year_min":1881.5}', '22023:invalid_year'),
      ('year string', '{"year_min":"1881"}', '22023:invalid_year'),
      ('year too small', '{"year_min":-10000}', '22023:invalid_year'),
      ('year too big', '{"year_max":2101}', '22023:invalid_year'),
      ('year order', '{"year_min":1890}', '22023:invalid_year'),
      ('lat 91', '{"lat":91}', '22023:invalid_latitude'),
      ('lat string', '{"lat":"41"}', '22023:invalid_latitude'),
      ('lng -181', '{"lng":-181}', '22023:invalid_longitude'),
      ('radius 0', '{"acceptance_radius_km":0}', '22023:invalid_radius'),
      ('radius 5000.1', '{"acceptance_radius_km":5000.1}', '22023:invalid_radius'),
      ('label null', '{"location_label_tr":null}', '22023:invalid_location_label'),
      ('label 201', format('{"location_label_en":"%s"}', repeat('x', 201)), '22023:invalid_location_label'),
      ('result title empty', '{"result_title_en":""}', '22023:invalid_result_title'),
      ('source url ftp', '{"source_url":"ftp://example.org/x"}', '22023:invalid_url'),
      ('source url javascript', '{"source_url":"javascript:alert(1)"}', '22023:invalid_url'),
      ('source url with space', '{"source_url":"https://exa mple.org"}', '22023:invalid_url'),
      ('author 301', format('{"author":"%s"}', repeat('x', 301)), '22023:invalid_author'),
      ('license NC', '{"license":"CC BY-NC 4.0"}', '22023:invalid_license'),
      ('license ND', '{"license":"CC BY-ND 4.0"}', '22023:invalid_license'),
      ('license GPL', '{"license":"GPL"}', '22023:invalid_license'),
      ('source name empty', '{"source_name":""}', '22023:invalid_source_name'),
      ('story 2001', format('{"story_tr":"%s"}', repeat('x', 2001)), '22023:invalid_story'),
      ('story en without tr', '{"story_tr":null}', '22023:invalid_story'),
      ('story url', '{"story_source_url":"example.org"}', '22023:invalid_url'),
      ('tag upper case', '{"theme_tags":["Harbour"]}', '22023:invalid_tags'),
      ('tag too short', '{"theme_tags":["a"]}', '22023:invalid_tags'),
      ('tag duplicate', '{"theme_tags":["dock","dock"]}', '22023:invalid_tags'),
      ('11 tags', '{"theme_tags":["t01","t02","t03","t04","t05","t06","t07","t08","t09","t10","t11"]}', '22023:invalid_tags'),
      ('tags a string', '{"theme_tags":"dock"}', '22023:invalid_tags'),
      ('tag a number', '{"theme_tags":[12]}', '22023:invalid_tags'),
      ('4 hints', '{"hints":[{"title_tr":"a","title_en":"a","body_tr":"a","body_en":"a"},{"title_tr":"a","title_en":"a","body_tr":"a","body_en":"a"},{"title_tr":"a","title_en":"a","body_tr":"a","body_en":"a"},{"title_tr":"a","title_en":"a","body_tr":"a","body_en":"a"}]}', '22023:invalid_hints'),
      ('hint extra key', '{"hints":[{"title_tr":"a","title_en":"a","body_tr":"a","body_en":"a","position":3}]}', '22023:invalid_hints'),
      ('hint missing key', '{"hints":[{"title_tr":"a","title_en":"a","body_tr":"a"}]}', '22023:invalid_hints'),
      ('hint title 81', format('{"hints":[{"title_tr":"%s","title_en":"a","body_tr":"a","body_en":"a"}]}', repeat('x', 81)), '22023:invalid_hints'),
      ('hints not array', '{"hints":"x"}', '22023:invalid_hints'),
      ('AI check on a real photo', '{"ai_check_clothing":true}', '22023:invalid_ai_checks'),
      ('AI check not boolean', '{"ai_check_clothing":"yes"}', '22023:invalid_ai_checks'),
      ('real photo with an AI model', '{"ai_model":"x"}', '22023:kind_mismatch'),
      ('real photo without license', '{"license":null}', '22023:answer_incomplete')
    ) v(what, patch, expected)
    loop
      v_r := pg_temp.create(v_up, pg_temp.real_fields() || c.patch::jsonb);
      v_checks := v_checks || pg_temp.mk('T3.field(' || c.what || ')', c.what || ': ' || c.expected || ', no detail/hint',
        pg_temp.err(v_r) = c.expected, pg_temp.err(v_r));
    end loop;
    for c in select * from (values
      ('AI date not a day', '{"ai_generated_on":"2026-02-30"}', '22023:invalid_ai_date'),
      ('AI date format', '{"ai_generated_on":"02.01.2026"}', '22023:invalid_ai_date'),
      ('AI date in the future', '{"ai_generated_on":"2099-01-01"}', '22023:invalid_ai_date'),
      ('AI without prompt', '{"ai_prompt":null}', '22023:answer_incomplete'),
      ('AI prompt 4001', format('{"ai_prompt":"%s"}', repeat('x', 4001)), '22023:invalid_ai_prompt'),
      ('AI model empty', '{"ai_model":""}', '22023:invalid_ai_model')
    ) v(what, patch, expected)
    loop
      v_r := pg_temp.create(v_up, pg_temp.ai_fields() || c.patch::jsonb);
      v_checks := v_checks || pg_temp.mk('T3.ai(' || c.what || ')', c.what || ': ' || c.expected,
        pg_temp.err(v_r) = c.expected, pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.create(v_up, pg_temp.real_fields() - 'lat');
    v_checks := v_checks || pg_temp.mk('T3.partial', 'answer fields without lat: 22023:answer_incomplete',
      pg_temp.err(v_r) = '22023:answer_incomplete', pg_temp.err(v_r));
    v_r := pg_temp.create(v_up, pg_temp.min_fields() || jsonb_build_object('hints', pg_temp.real_fields()->'hints'));
    v_checks := v_checks || pg_temp.mk('T3.hintsnoanswer', 'hints without an answer: 22023:answer_incomplete',
      pg_temp.err(v_r) = '22023:answer_incomplete', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T3.untouched', 'after all refused attempts the upload is unused and no image has its key',
      (select used_at is null from private.image_uploads where id = v_up)
      and not exists (select 1 from public.images i join private.image_uploads u on u.storage_key = i.storage_key where u.id = v_up));

    -- minimal draft
    v_audit := pg_temp.audit_count();
    v_r := pg_temp.create(v_up, pg_temp.min_fields());
    v_resp := v_r->'resp';
    v_img := (v_resp->>'id')::uuid;
    v_checks := v_checks || pg_temp.mk('T3.min', 'the five draft fields are enough: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T3.min2', 'draft: status draft, no answer, no hints, key and size from the upload',
      v_resp->>'status' = 'draft' and v_resp->'answer' = 'null'::jsonb and v_resp->'hints' = '[]'::jsonb
      and v_resp->>'storage_key' = (select storage_key from private.image_uploads where id = v_up)
      and (v_resp->>'width')::int = 1600 and (v_resp->>'height')::int = 1067
      and v_resp->'archived_at' = 'null'::jsonb and not (v_resp->>'in_use')::boolean
      and not (v_resp->>'daily_locked')::boolean, v_resp::text);
    v_checks := v_checks || pg_temp.mk('T3.min3', 'draft publish problems: answer_missing and hints_missing only',
      v_resp->'publish_problems' = '["answer_missing", "hints_missing"]'::jsonb, v_resp->>'publish_problems');
    v_checks := v_checks || pg_temp.mk('T3.min4', 'the upload is used by this image',
      (select used_at is not null and image_id = v_img from private.image_uploads where id = v_up));
    v_checks := v_checks || pg_temp.mk('T3.min5', 'one audit row image.create with field names, kind and key only',
      pg_temp.audit_count() = v_audit + 1
      and exists (select 1 from private.admin_audit a where a.action = 'image.create' and a.target_id = v_img::text
                  and a.actor_user_id = pg_temp.uid('ADM')
                  and a.detail->'changed' = '["country_code", "era_id", "internal_title", "kind", "region_id"]'::jsonb
                  and a.detail->>'kind' = 'real'
                  and (select array_agg(k order by k) from jsonb_object_keys(a.detail) k) = array['changed', 'kind', 'storage_key']));
    v_r := pg_temp.create(v_up, pg_temp.min_fields());
    v_checks := v_checks || pg_temp.mk('T3.reuse', 'an upload is used once: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));

    -- full real photo
    v_r := pg_temp.create(pg_temp.upload('t3-real'), pg_temp.real_fields());
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T3.real', 'full real photo: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_shape('T3.shape', 'detail has exactly the agreed fields', v_resp, v_detail_paths);
    v_checks := v_checks || pg_temp.mk('T3.real2', 'answer stored trimmed, story keeps its line break, tags in order, 3 hints at 1..3',
      v_resp->'answer'->>'location_label_tr' = 'A83SECRET yer'
      and v_resp->'answer'->>'story_tr' = E'A83STORY hikâye\nikinci satır'
      and v_resp->'answer'->'theme_tags' = '["a83tag", "harbour"]'::jsonb
      and v_resp->'answer'->>'source_name' = 'A83SOURCE archive'
      and (select array_agg((h->>'position')::int order by (h->>'position')::int) from jsonb_array_elements(v_resp->'hints') h) = array[1, 2, 3]
      and v_resp->'hints'->0->>'title_tr' = 'A83HINT 1', v_resp::text);
    v_checks := v_checks || pg_temp.mk('T3.real3', 'a complete 1600 px real photo has no publish problem, status still draft',
      v_resp->'publish_problems' = '[]'::jsonb and v_resp->>'status' = 'draft', v_resp->>'publish_problems');
    v_checks := v_checks || pg_temp.mk('T3.real4', 'the secret answer went to image_answers / image_hints (not images)',
      exists (select 1 from public.image_answers a where a.image_id = (v_resp->>'id')::uuid and a.story_tr like 'A83STORY%')
      and (select count(*) from public.image_hints h where h.image_id = (v_resp->>'id')::uuid) = 3);

    v_r := pg_temp.create(pg_temp.upload('t3-small', 1200, 800), pg_temp.real_fields());
    v_checks := v_checks || pg_temp.mk('T3.small', 'a 1200 px image is a valid draft but has resolution_too_low',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'publish_problems' = '["resolution_too_low"]'::jsonb, pg_temp.err(v_r));

    v_r := pg_temp.create(pg_temp.upload('t3-ai'), pg_temp.ai_fields());
    v_checks := v_checks || pg_temp.mk('T3.ai', 'full AI image: ok, model / prompt / date stored, no publish problem',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'answer'->>'ai_prompt' like 'A83PROMPT%'
      and v_r->'resp'->'answer'->>'ai_generated_on' = '2026-01-02'
      and v_r->'resp'->'answer'->'license' = 'null'::jsonb
      and v_r->'resp'->'publish_problems' = '[]'::jsonb, pg_temp.err(v_r));
    v_r := pg_temp.create(pg_temp.upload('t3-ai2'), pg_temp.ai_fields() || '{"ai_check_architecture":false}');
    v_checks := v_checks || pg_temp.mk('T3.ai2', 'AI image with a check missing: a draft with ai_checks_missing',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'publish_problems' = '["ai_checks_missing"]'::jsonb, pg_temp.err(v_r));

    -- foreign / open uploads
    v_up2 := pg_temp.upload('t3-b', 1600, 1067, 'ADMB2');
    v_r := pg_temp.create(v_up2, pg_temp.min_fields());
    v_checks := v_checks || pg_temp.mk('T3.foreign', 'another admin''s upload: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));
    v_up2 := (pg_temp.reserve()->'resp'->>'upload_id')::uuid;
    v_r := pg_temp.create(v_up2, pg_temp.min_fields());
    v_checks := v_checks || pg_temp.mk('T3.open', 'a reservation that was never completed: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));
    v_r := pg_temp.create('83999999-0000-4000-8000-000000000000', pg_temp.min_fields());
    v_checks := v_checks || pg_temp.mk('T3.unknown', 'unknown upload: P0002:upload_invalid',
      pg_temp.err(v_r) = 'P0002:upload_invalid', pg_temp.err(v_r));

    -- two completed uploads of the same file: the second cannot become an image
    v_up := pg_temp.upload('t3-twice');
    v_up2 := pg_temp.upload('t3-twice');
    v_checks := v_checks || pg_temp.mk('T3.dup1', 'the first of two same-file uploads becomes an image',
      pg_temp.err(pg_temp.create(v_up, pg_temp.min_fields())) = 'ok');
    v_r := pg_temp.create(v_up2, pg_temp.min_fields());
    v_checks := v_checks || pg_temp.mk('T3.dup2', 'the second: 55000:duplicate_image',
      pg_temp.err(v_r) = '55000:duplicate_image', pg_temp.err(v_r));

    v_r := pg_temp.adm(format('select public.admin_get_image(%L)', '83999999-0000-4000-8000-000000000000'));
    v_checks := v_checks || pg_temp.mk('T3.get404', 'admin_get_image of an unknown id: P0002:image_not_found',
      pg_temp.err(v_r) = 'P0002:image_not_found', pg_temp.err(v_r));
    v_audit := pg_temp.audit_count();
    v_r := pg_temp.adm(format('select public.admin_get_image(%L)', v_legacy));
    v_checks := v_checks || pg_temp.mk('T3.get', 'admin_get_image of the legacy image: ok, legacy problems listed, not audited',
      pg_temp.err(v_r) = 'ok' and pg_temp.audit_count() = v_audit
      and v_r->'resp'->'publish_problems' = '["story_missing", "resolution_too_low", "license_not_allowed"]'::jsonb
      and v_r->'resp'->>'status' = 'published', pg_temp.err(v_r) || ' ' || coalesce(v_r->'resp'->>'publish_problems', ''));
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 update
  -- =========================================================================
  begin
    v_step := 'T4';
    v_img := pg_temp.new_image('t4-draft', pg_temp.min_fields());
    v_rev := pg_temp.rev(v_img);

    v_r := pg_temp.adm(format('select public.admin_update_image(%L, %s, %L::jsonb)', v_img, v_rev + 7, '{"internal_title":"x"}'));
    v_checks := v_checks || pg_temp.mk('T4.stale', 'an old revision: 55000:stale_image, nothing changed',
      pg_temp.err(v_r) = '55000:stale_image' and pg_temp.rev(v_img) = v_rev, pg_temp.err(v_r));
    v_r := pg_temp.adm(format('select public.admin_update_image(%L, null, %L::jsonb)', v_img, '{"internal_title":"x"}'));
    v_checks := v_checks || pg_temp.mk('T4.stale2', 'no revision: 55000:stale_image', pg_temp.err(v_r) = '55000:stale_image', pg_temp.err(v_r));
    v_r := pg_temp.adm(format('select public.admin_update_image(%L, 0, %L::jsonb)', '83999999-0000-4000-8000-000000000000', '{}'));
    v_checks := v_checks || pg_temp.mk('T4.404', 'unknown image: P0002:image_not_found', pg_temp.err(v_r) = 'P0002:image_not_found', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img, '{"status":"published"}');
    v_checks := v_checks || pg_temp.mk('T4.key', 'status cannot be set through the fields: 22023:invalid_field',
      pg_temp.err(v_r) = '22023:invalid_field' and (select status from public.images where id = v_img) = 'draft', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img, '{"revision":99}');
    v_checks := v_checks || pg_temp.mk('T4.key2', 'revision cannot be set through the fields: 22023:invalid_field',
      pg_temp.err(v_r) = '22023:invalid_field', pg_temp.err(v_r));

    v_audit := pg_temp.audit_count();
    v_r := pg_temp.upd(v_img, '{}');
    v_checks := v_checks || pg_temp.mk('T4.noop', 'no change: ok, same revision, no audit row',
      pg_temp.err(v_r) = 'ok' and pg_temp.rev(v_img) = v_rev and pg_temp.audit_count() = v_audit, pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img, pg_temp.min_fields());
    v_checks := v_checks || pg_temp.mk('T4.same', 'the same values again: ok, no change, no audit row',
      pg_temp.err(v_r) = 'ok' and pg_temp.rev(v_img) = v_rev and pg_temp.audit_count() = v_audit, pg_temp.err(v_r));

    v_r := pg_temp.upd(v_img, '{"year_min":1800,"year_max":1810}');
    v_checks := v_checks || pg_temp.mk('T4.partial', 'part of an answer on a draft without one: 22023:answer_incomplete',
      pg_temp.err(v_r) = '22023:answer_incomplete', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img, pg_temp.real_fields() - 'kind' - 'era_id' - 'region_id' - 'country_code' - 'internal_title');
    v_checks := v_checks || pg_temp.mk('T4.answer', 'the full answer: ok, answer + 3 hints, revision + 1',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'answer' <> 'null'::jsonb and jsonb_array_length(v_r->'resp'->'hints') = 3
      and pg_temp.rev(v_img) = v_rev + 1 and (v_r->'resp'->>'revision')::int = v_rev + 1, pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T4.audit', 'the update is audited with the changed field NAMES only',
      exists (select 1 from private.admin_audit a where a.action = 'image.update' and a.target_id = v_img::text
              and a.detail->'changed' @> '["year_min", "hints", "story_tr"]'::jsonb
              and not (a.detail::text ~ 'A83SECRET|A83STORY|A83HINT|1881|41\.01')));

    v_audit := pg_temp.audit_count();
    v_r := pg_temp.upd(v_img, '{"result_title_tr":"A83SECRET yeni başlık"}');
    v_checks := v_checks || pg_temp.mk('T4.text', 'one text field: ok, only that field changed',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'answer'->>'result_title_tr' = 'A83SECRET yeni başlık'
      and (select detail->'changed' from private.admin_audit order by id desc limit 1) = '["result_title_tr"]'::jsonb
      and pg_temp.audit_count() = v_audit + 1, pg_temp.err(v_r));

    -- kind change real -> AI keeps the hints and the story
    v_r := pg_temp.upd(v_img, '{"kind":"ai","source_url":null,"author":null,"license":null,"source_name":null,
      "ai_model":"A83 model","ai_prompt":"A83PROMPT x","ai_generated_on":"2026-01-02",
      "ai_check_clothing":true,"ai_check_architecture":true,"ai_check_objects_text":true}');
    v_checks := v_checks || pg_temp.mk('T4.kind', 'real -> AI with the AI fields: ok, hints and story kept',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'kind' = 'ai' and jsonb_array_length(v_r->'resp'->'hints') = 3
      and v_r->'resp'->'answer'->>'story_tr' like 'A83STORY%' and v_r->'resp'->'answer'->'source_url' = 'null'::jsonb
      and (select kind from public.image_answers where image_id = v_img) = 'ai', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img, '{"kind":"real","source_url":"https://example.org/a83/x","author":"A83 author","license":"CC0",
      "ai_check_clothing":false,"ai_check_architecture":false,"ai_check_objects_text":false}');
    v_checks := v_checks || pg_temp.mk('T4.kind2', 'AI -> real keeping the AI fields: 22023:kind_mismatch',
      pg_temp.err(v_r) = '22023:kind_mismatch', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img, '{"kind":"real"}');
    v_checks := v_checks || pg_temp.mk('T4.kind3', 'AI -> real with the AI checks still on: 22023:invalid_ai_checks',
      pg_temp.err(v_r) = '22023:invalid_ai_checks', pg_temp.err(v_r));

    -- new file on a draft
    v_up := pg_temp.upload('t4-new-file', 1400, 1000);
    v_key := (select storage_key from private.image_uploads where id = v_up);
    v_r := pg_temp.upd(v_img, '{}', v_up);
    v_checks := v_checks || pg_temp.mk('T4.file', 'a new file on a draft: ok, new key and size, audited as "file"',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'storage_key' = v_key and (v_r->'resp'->>'width')::int = 1400
      and (select detail->'changed' from private.admin_audit order by id desc limit 1) = '["file"]'::jsonb
      and (select image_id = v_img and used_at is not null from private.image_uploads where id = v_up), pg_temp.err(v_r));
    v_up := pg_temp.upload('t4-twice');
    v_up2 := pg_temp.upload('t4-twice');
    perform pg_temp.create(v_up, pg_temp.min_fields());
    v_r := pg_temp.upd(v_img, '{}', v_up2);
    v_checks := v_checks || pg_temp.mk('T4.file2', 'a file another image already uses: 55000:duplicate_image',
      pg_temp.err(v_r) = '55000:duplicate_image', pg_temp.err(v_r));

    -- a published image: core locked, text editable, no new publish problem
    v_img2 := pg_temp.new_image('t4-pub', pg_temp.real_fields());
    v_r := pg_temp.set_status(v_img2, 'published');
    v_checks := v_checks || pg_temp.mk('T4.pub', 'fixture: a complete image is published', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    for c in select * from (values
      ('year', '{"year_min":1870}'), ('lat', '{"lat":40}'), ('lng', '{"lng":30}'),
      ('radius', '{"acceptance_radius_km":50}'), ('era', '{"era_id":"a83_e2"}'),
      ('region', '{"region_id":"a83_region2"}'), ('kind', '{"kind":"ai"}')
    ) v(what, patch)
    loop
      v_r := pg_temp.upd(v_img2, c.patch::jsonb);
      v_checks := v_checks || pg_temp.mk('T4.lock(' || c.what || ')', 'published image, ' || c.what || ' change: 55000:image_locked',
        pg_temp.err(v_r) = '55000:image_locked', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.upd(v_img2, '{}', pg_temp.upload('t4-pub-file'));
    v_checks := v_checks || pg_temp.mk('T4.lock(file)', 'published image, new file: 55000:image_locked',
      pg_temp.err(v_r) = '55000:image_locked', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img2, '{"year_min":1881,"location_label_en":"A83SECRET fixed"}');
    v_checks := v_checks || pg_temp.mk('T4.text2', 'published image, a text fix (core value sent unchanged): ok',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'answer'->>'location_label_en' = 'A83SECRET fixed'
      and v_r->'resp'->>'status' = 'published', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img2, '{"story_tr":null,"story_en":null}');
    v_checks := v_checks || pg_temp.mk('T4.pubrule', 'published image, removing the story: 55000:not_publishable',
      pg_temp.err(v_r) = '55000:not_publishable'
      and (select story_tr from public.image_answers where image_id = v_img2) is not null, pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img2, '{"hints":[]}');
    v_checks := v_checks || pg_temp.mk('T4.pubrule2', 'published image, removing the hints: 55000:not_publishable, hints kept',
      pg_temp.err(v_r) = '55000:not_publishable'
      and (select count(*) from public.image_hints where image_id = v_img2) = 3, pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img2, '{"hints":[{"title_tr":"A83HINT n","title_en":"A83HINT n","body_tr":"A83HINT n","body_en":"A83HINT n"},
      {"title_tr":"A83HINT n","title_en":"A83HINT n","body_tr":"A83HINT n","body_en":"A83HINT n"},
      {"title_tr":"A83HINT n","title_en":"A83HINT n","body_tr":"A83HINT n","body_en":"A83HINT n"}]}');
    v_checks := v_checks || pg_temp.mk('T4.hints', 'published image, three new hint texts: ok',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'hints'->2->>'body_tr' = 'A83HINT n', pg_temp.err(v_r));

    -- the legacy image keeps its old problems but text stays editable
    v_r := pg_temp.upd(v_legacy, '{"location_label_en":"A83SECRET legacy fixed"}');
    v_checks := v_checks || pg_temp.mk('T4.legacy', 'legacy published image (no story, 1200 px, odd license): a text fix is ok',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_legacy, '{"license":"Attribution required"}');
    v_checks := v_checks || pg_temp.mk('T4.legacy2', 'but sending a license outside the whitelist again: 22023:invalid_license',
      pg_temp.err(v_r) = '22023:invalid_license', pg_temp.err(v_r));

    -- a draft that was played: core locked as well
    v_img2 := pg_temp.new_image('t4-used', pg_temp.real_fields());
    insert into public.games (user_id, mode) values (pg_temp.uid('P'), 'free') returning id into v_game;
    insert into public.rounds (game_id, round_number, image_id) values (v_game, 1, v_img2);
    v_r := pg_temp.upd(v_img2, '{"year_max":1886}');
    v_checks := v_checks || pg_temp.mk('T4.used', 'a draft used in a round: core change 55000:image_locked',
      pg_temp.err(v_r) = '55000:image_locked', pg_temp.err(v_r));
    v_r := pg_temp.upd(v_img2, '{"result_title_en":"A83SECRET t2"}');
    v_checks := v_checks || pg_temp.mk('T4.used2', 'a draft used in a round: text change ok, in_use true',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'in_use')::boolean, pg_temp.err(v_r));

    -- archived images cannot be edited
    v_img2 := pg_temp.new_image('t4-arch', pg_temp.min_fields());
    perform pg_temp.set_status(v_img2, 'archived');
    v_r := pg_temp.upd(v_img2, '{"internal_title":"x"}');
    v_checks := v_checks || pg_temp.mk('T4.archived', 'an archived image: 55000:image_archived',
      pg_temp.err(v_r) = '55000:image_archived', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 status: publish, take down, daily lock, archive, restore
  -- =========================================================================
  begin
    v_step := 'T5';
    v_img := pg_temp.new_image('t5', pg_temp.real_fields());

    for c in select * from (values ('nope'), ('PUBLISHED'), ('archive'), ('restore'), (''), (null)) v(s)
    loop
      v_r := pg_temp.set_status(v_img, c.s);
      v_checks := v_checks || pg_temp.mk('T5.bad(' || coalesce(c.s, 'null') || ')', 'status "' || coalesce(c.s, 'null') || '": 22023:invalid_status',
        pg_temp.err(v_r) = '22023:invalid_status', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.adm(format('select public.admin_set_image_status(%L, %s, ''published'')', v_img, pg_temp.rev(v_img) + 1));
    v_checks := v_checks || pg_temp.mk('T5.stale', 'publish with an old revision: 55000:stale_image', pg_temp.err(v_r) = '55000:stale_image', pg_temp.err(v_r));

    -- publish problems, one by one
    v_img2 := pg_temp.new_image('t5-min', pg_temp.min_fields());
    v_r := pg_temp.set_status(v_img2, 'published');
    v_checks := v_checks || pg_temp.mk('T5.prob.draft', 'a bare draft cannot be published: 55000:not_publishable',
      pg_temp.err(v_r) = '55000:not_publishable' and (select status from public.images where id = v_img2) = 'draft', pg_temp.err(v_r));
    v_img2 := pg_temp.new_image('t5-small', pg_temp.real_fields(), 1200);
    v_checks := v_checks || pg_temp.mk('T5.prob.size', '1200 px: 55000:not_publishable',
      pg_temp.err(pg_temp.set_status(v_img2, 'published')) = '55000:not_publishable');
    v_img2 := pg_temp.new_image('t5-story', pg_temp.real_fields() || '{"story_tr":null,"story_en":null}');
    v_checks := v_checks || pg_temp.mk('T5.prob.story', 'no Turkish story: 55000:not_publishable',
      pg_temp.err(pg_temp.set_status(v_img2, 'published')) = '55000:not_publishable');
    v_img2 := pg_temp.new_image('t5-hints', pg_temp.real_fields() || jsonb_build_object('hints', (pg_temp.real_fields()->'hints') - 2));
    v_checks := v_checks || pg_temp.mk('T5.prob.hints', 'two hints: 55000:not_publishable',
      pg_temp.err(pg_temp.set_status(v_img2, 'published')) = '55000:not_publishable');
    v_img2 := pg_temp.new_image('t5-aicheck', pg_temp.ai_fields() || '{"ai_check_objects_text":false}');
    v_checks := v_checks || pg_temp.mk('T5.prob.ai', 'AI image with a check missing: 55000:not_publishable',
      pg_temp.err(pg_temp.set_status(v_img2, 'published')) = '55000:not_publishable');
    v_img2 := pg_temp.new_image('t5-lic', pg_temp.real_fields());
    update public.image_answers set license = 'CC BY-NC 4.0' where image_id = v_img2;
    v_checks := v_checks || pg_temp.mk('T5.prob.license', 'a stored NC license (by hand): 55000:not_publishable',
      pg_temp.err(pg_temp.set_status(v_img2, 'published')) = '55000:not_publishable');

    v_audit := pg_temp.audit_count();
    v_rev := pg_temp.rev(v_img);
    v_r := pg_temp.set_status(v_img, 'published');
    v_checks := v_checks || pg_temp.mk('T5.pub', 'publish a complete image: ok, published, revision + 1',
      pg_temp.err(v_r) = 'ok' and v_r->>'ok' = 'true' and v_r->'resp'->>'status' = 'published'
      and pg_temp.rev(v_img) = v_rev + 1, pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T5.pub2', 'audited as image.status draft -> published (no other detail)',
      pg_temp.audit_count() = v_audit + 1
      and exists (select 1 from private.admin_audit a where a.action = 'image.status' and a.target_id = v_img::text
                  and a.detail = '{"status_from": "draft", "status_to": "published"}'::jsonb));
    v_rev := pg_temp.rev(v_img);
    v_audit := pg_temp.audit_count();
    v_r := pg_temp.set_status(v_img, 'published');
    v_checks := v_checks || pg_temp.mk('T5.same', 'the same status again: ok, nothing changes, no audit row',
      pg_temp.err(v_r) = 'ok' and pg_temp.rev(v_img) = v_rev and pg_temp.audit_count() = v_audit, pg_temp.err(v_r));

    -- daily lock: today, an upcoming day, a past day
    insert into public.daily_challenges (challenge_date) values (v_today) on conflict do nothing;
    delete from public.daily_challenge_images where challenge_date = v_today and position = 5;
    insert into public.daily_challenge_images (challenge_date, position, image_id) values (v_today, 5, v_img);
    for c in select * from (values ('draft'), ('review'), ('archived')) v(s)
    loop
      v_r := pg_temp.set_status(v_img, c.s);
      v_checks := v_checks || pg_temp.mk('T5.daily(' || c.s || ')', 'in today''s daily, published -> ' || c.s || ': 55000:image_in_daily',
        pg_temp.err(v_r) = '55000:image_in_daily' and (select status from public.images where id = v_img) = 'published', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.adm(format('select public.admin_get_image(%L)', v_img));
    v_checks := v_checks || pg_temp.mk('T5.daily2', 'admin_get_image says daily_locked', (v_r->'resp'->>'daily_locked')::boolean, pg_temp.err(v_r));
    delete from public.daily_challenge_images where challenge_date = v_today and image_id = v_img;
    insert into public.daily_challenges (challenge_date) values (v_today + 3) on conflict do nothing;
    delete from public.daily_challenge_images where challenge_date = v_today + 3 and position = 5;
    insert into public.daily_challenge_images (challenge_date, position, image_id) values (v_today + 3, 5, v_img);
    v_r := pg_temp.set_status(v_img, 'draft');
    v_checks := v_checks || pg_temp.mk('T5.daily3', 'in an upcoming daily: 55000:image_in_daily', pg_temp.err(v_r) = '55000:image_in_daily', pg_temp.err(v_r));
    delete from public.daily_challenge_images where challenge_date = v_today + 3 and image_id = v_img;
    insert into public.daily_challenges (challenge_date) values (v_today - 3) on conflict do nothing;
    delete from public.daily_challenge_images where challenge_date = v_today - 3 and position = 5;
    insert into public.daily_challenge_images (challenge_date, position, image_id) values (v_today - 3, 5, v_img);
    v_r := pg_temp.set_status(v_img, 'review');
    v_checks := v_checks || pg_temp.mk('T5.daily4', 'only in a past daily: published -> review ok (takedown)',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'status' = 'review', pg_temp.err(v_r));
    v_r := pg_temp.set_status(v_img, 'draft');
    v_checks := v_checks || pg_temp.mk('T5.down', 'review -> draft ok', pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'status' = 'draft', pg_temp.err(v_r));

    -- archive straight from published (quick takedown), restore
    perform pg_temp.set_status(v_img, 'published');
    v_r := pg_temp.set_status(v_img, 'archived');
    v_checks := v_checks || pg_temp.mk('T5.arch', 'published -> archived (not in a daily): ok, status draft, archived_at set',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'status' = 'draft' and v_r->'resp'->'archived_at' <> 'null'::jsonb
      and v_r->'resp'->'publish_problems' ? 'archived', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T5.arch2', 'audited as published -> archived',
      exists (select 1 from private.admin_audit a where a.action = 'image.status' and a.target_id = v_img::text
              and a.detail = '{"status_from": "published", "status_to": "archived"}'::jsonb));
    v_r := pg_temp.set_status(v_img, 'published');
    v_checks := v_checks || pg_temp.mk('T5.arch3', 'archived -> published: 55000:image_archived', pg_temp.err(v_r) = '55000:image_archived', pg_temp.err(v_r));
    v_r := pg_temp.set_status(v_img, 'draft');
    v_checks := v_checks || pg_temp.mk('T5.restore', 'archived -> draft restores (archived_at null)',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'archived_at' = 'null'::jsonb and v_r->'resp'->>'status' = 'draft', pg_temp.err(v_r));
    perform pg_temp.set_status(v_img, 'archived');
    v_r := pg_temp.set_status(v_img, 'review');
    v_checks := v_checks || pg_temp.mk('T5.restore2', 'archived -> review restores into review',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'archived_at' = 'null'::jsonb and v_r->'resp'->>'status' = 'review', pg_temp.err(v_r));

    -- the table rule stays the last line: archived can never be published
    begin
      update public.images set archived_at = now(), status = 'published' where id = v_img;
      v_checks := v_checks || pg_temp.mk('T5.check', 'CHECK images_archived_not_published refuses archived + published', false);
    exception when check_violation then
      v_checks := v_checks || pg_temp.mk('T5.check', 'CHECK images_archived_not_published refuses archived + published', true);
    end;
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 player paths: the new secret fields never reach a player
  -- =========================================================================
  begin
    v_step := 'T6';
    -- today's daily set already fixed (an empty calendar row is enough), so
    -- Free Play does not pull the fixture images into it
    insert into public.daily_challenges (challenge_date) values (v_today) on conflict do nothing;

    for v_n in 1..6
    loop
      v_img := pg_temp.new_image('t6-' || v_n, pg_temp.real_fields()
        || '{"era_id":"a83_e2","region_id":"a83_region2"}'::jsonb);
      perform pg_temp.set_status(v_img, 'published');
    end loop;
    -- the sixth one is archived: it must leave the pool
    v_r := pg_temp.set_status(v_img, 'archived');
    v_checks := v_checks || pg_temp.mk('T6.00', 'fixture: 6 published, the last one archived', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_r := pg_temp.call_as('P', 'select public.count_free_game_images(array[''a83_e2''], ''a83_region2'', null)');
    v_checks := v_checks || pg_temp.mk('T6.01', 'Free Play counts 5 (the archived image is out of the pool)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'count')::int = 5, pg_temp.err(v_r) || ' ' || coalesce(v_r->>'resp', ''));
    v_r := pg_temp.call_as('P', 'select public.create_free_game(array[''a83_e2''], ''a83_region2'', null, null)');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T6.02', 'a permanent player creates the game', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_leak('T6.03', 'create_free_game: no secret field', v_r->'resp', v_player_forbidden || v_secret_markers);

    for v_n in 1..5
    loop
      v_r := pg_temp.call_as('P', format('select public.start_round(%L)', v_game));
      v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
      v_checks := v_checks || pg_temp.mk_leak('T6.start' || v_n, 'start_round ' || v_n || ': no answer, story, tag, source or internal data',
        v_r->'resp', v_player_forbidden || v_secret_markers);
      v_checks := v_checks || pg_temp.mk('T6.arch' || v_n, 'round ' || v_n || ' never shows the archived image',
        (v_r->'resp'->'round'->'image'->>'storage_key') <> (select storage_key from public.images where id = v_img), pg_temp.err(v_r));
      if v_n = 1 then
        v_r := pg_temp.call_as('P', format('select public.reveal_hint(%L)', v_round));
        v_checks := v_checks || pg_temp.mk_leak('T6.hint', 'reveal_hint: only the hint card (no story / tags / source)',
          v_r->'resp', v_player_forbidden);
      end if;
      v_r := pg_temp.call_as('P', format('select public.submit_guess(%L, 1900, 41, 29)', v_round));
      v_checks := v_checks || pg_temp.mk_leak('T6.guess' || v_n,
        'submit_guess ' || v_n || ': the answer (+ story since A11.1), but no tags / source name / internal title',
        v_r->'resp', v_closed_round_forbidden);
      v_checks := v_checks || pg_temp.mk('T6.ans' || v_n, 'submit_guess ' || v_n || ' does return the agreed answer (label, title)',
        pg_temp.err(v_r) = 'ok' and v_r->'resp'->'answer'->>'location_label_tr' like 'A83SECRET%', pg_temp.err(v_r));
    end loop;

    v_r := pg_temp.call_as('P', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T6.sum', 'the game is finished: summary ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_leak('T6.sum2', 'get_game_summary: story allowed (A11.2), no tags / source name / internal title',
      v_r->'resp', v_closed_round_forbidden);
    v_r := pg_temp.call_as('P', 'select public.export_my_data()');
    v_checks := v_checks || pg_temp.mk_leak('T6.export', 'export_my_data: no story / tags / source name / internal title',
      v_r->'resp', v_player_forbidden);
    v_r := pg_temp.call_as('P', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk_leak('T6.profile', 'get_profile_overview: no secret field', v_r->'resp', v_player_forbidden || v_secret_markers);
    v_r := pg_temp.call_as('P', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk_leak('T6.daily', 'get_daily_status: no secret field', v_r->'resp', v_player_forbidden || v_secret_markers);

    -- tables stay closed to players
    for v_row in select * from (values
      ('select to_jsonb(count(*)) from public.image_answers'),
      ('select to_jsonb(count(*)) from public.image_hints'),
      ('select to_jsonb(count(*)) from public.images'),
      ('select to_jsonb(count(*)) from private.image_uploads'),
      ('select to_jsonb(count(*)) from private.admin_audit')
    ) x(sql)
    loop
      v_r := pg_temp.call_as('ADM2', v_row.sql);
      v_checks := v_checks || pg_temp.mk('T6.tbl(' || v_row.sql || ')', 'even an aal2 admin cannot read the table directly (42501): ' || v_row.sql,
        pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    end loop;
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T7 audit log: one row per write, names only, never answer values
  -- =========================================================================
  begin
    v_step := 'T7';
    v_audit := pg_temp.audit_count();
    v_up := pg_temp.upload('t7');                                    -- 2 rows
    v_img := (pg_temp.create(v_up, pg_temp.real_fields())->'resp'->>'id')::uuid;   -- 1
    perform pg_temp.upd(v_img, '{"story_en":"A83STORY changed","theme_tags":["a83tag","quay"]}'); -- 1
    perform pg_temp.set_status(v_img, 'published');                 -- 1
    perform pg_temp.set_status(v_img, 'archived');                  -- 1
    perform pg_temp.adm(format('select public.admin_get_image(%L)', v_img));            -- 0
    perform pg_temp.adm('select public.admin_list_images(10, 0, null, null, ''a83'')'); -- 0
    perform pg_temp.adm('select public.admin_pool_stats()');                            -- 0
    v_checks := v_checks || pg_temp.mk('T7.01', 'six writes = six audit rows; reads add none',
      pg_temp.audit_count() = v_audit + 6, format('%s new rows', pg_temp.audit_count() - v_audit));
    v_checks := v_checks || pg_temp.mk('T7.02', 'actions in order: upload_reserve, upload_complete, create, update, status, status',
      (select array_agg(action order by id) from (select * from private.admin_audit order by id desc limit 6) a)
      = array['image.upload_reserve', 'image.upload_complete', 'image.create', 'image.update', 'image.status', 'image.status']);
    v_checks := v_checks || pg_temp.mk('T7.03', 'every new row: the admin as actor, a target id',
      not exists (select 1 from (select * from private.admin_audit order by id desc limit 6) a
                  where a.actor_user_id is distinct from pg_temp.uid('ADM') or a.target_id is null));
    v_checks := v_checks || pg_temp.mk('T7.04', 'detail keys only from {changed, kind, storage_key, width, height, status_from, status_to}',
      not exists (select 1 from (select * from private.admin_audit order by id desc limit 6) a,
                  jsonb_object_keys(a.detail) k
                  where k not in ('changed', 'kind', 'storage_key', 'width', 'height', 'status_from', 'status_to')));
    v_checks := v_checks || pg_temp.mk('T7.05', '"changed" lists field names only',
      not exists (select 1 from (select * from private.admin_audit order by id desc limit 6) a,
                  jsonb_array_elements_text(coalesce(a.detail->'changed', '[]')) f
                  where f <> all (v_allowed_changed)));
    v_checks := v_checks || pg_temp.mk_leak('T7.06', 'no answer value, story, tag, hint, prompt, source or title in any audit detail',
      (select jsonb_agg(detail) from (select * from private.admin_audit order by id desc limit 6) a),
      v_secret_markers || array['harbour', 'quay', '41.0123', '28.9765', 'CC BY']);
    v_checks := v_checks || pg_temp.mk('T7.07', 'the update row names exactly the two changed fields',
      (select detail->'changed' from private.admin_audit where action = 'image.update' order by id desc limit 1)
      = '["story_en", "theme_tags"]'::jsonb);
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T7', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T8 admin_list_images / admin_pool_stats know 'archived'
  -- =========================================================================
  begin
    v_step := 'T8';
    select count(*) filter (where status = 'published') as pub,
           count(*) filter (where status = 'review' and archived_at is null) as rev,
           count(*) filter (where status = 'draft' and archived_at is null) as draft,
           count(*) filter (where archived_at is not null) as arch
    into v_pre from public.images;

    v_img := pg_temp.new_image('t8-d', pg_temp.min_fields('A83LIST draft'));
    v_img2 := pg_temp.new_image('t8-a', pg_temp.min_fields('A83LIST archived'));
    perform pg_temp.set_status(v_img2, 'archived');
    v_up := pg_temp.upload('t8-r');
    perform pg_temp.set_status((pg_temp.create(v_up, pg_temp.min_fields('A83LIST review'))->'resp'->>'id')::uuid, 'review');

    v_r := pg_temp.adm('select public.admin_list_images(50, 0, ''archived'', null, ''A83LIST'')');
    v_checks := v_checks || pg_temp.mk('T8.01', 'filter archived: exactly the archived image, archived_at set',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 1
      and (v_r->'resp'->'items'->0->>'id')::uuid = v_img2 and v_r->'resp'->'items'->0->'archived_at' <> 'null'::jsonb,
      pg_temp.err(v_r) || ' ' || coalesce(v_r->'resp'->>'total', ''));
    v_r := pg_temp.adm('select public.admin_list_images(50, 0, ''draft'', null, ''A83LIST'')');
    v_checks := v_checks || pg_temp.mk('T8.02', 'filter draft: the draft only (archived rows are not drafts)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 1 and (v_r->'resp'->'items'->0->>'id')::uuid = v_img,
      pg_temp.err(v_r));
    v_r := pg_temp.adm('select public.admin_list_images(50, 0, null, null, ''A83LIST'')');
    v_checks := v_checks || pg_temp.mk('T8.03', 'no filter: all three', pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 3, pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_shape('T8.04', 'list item: the A8.2 fields + archived_at + revision',
      v_r->'resp'->'items'->0,
      array['id', 'kind', 'status', 'archived_at', 'revision', 'era_id', 'region_id', 'country_code', 'storage_key',
            'width', 'height', 'internal_title', 'ai_checks', 'ai_checks.clothing', 'ai_checks.architecture',
            'ai_checks.objects_text', 'created_at', 'updated_at', 'hint_count', 'answer']);
    for c in select * from (values ('archive'), ('ARCHIVED'), ('deleted')) v(s)
    loop
      v_r := pg_temp.adm(format('select public.admin_list_images(50, 0, %L)', c.s));
      v_checks := v_checks || pg_temp.mk('T8.bad(' || c.s || ')', 'filter "' || c.s || '": 22023:invalid_filter',
        pg_temp.err(v_r) = '22023:invalid_filter', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.adm('select public.admin_list_images(50, 0, ''archived'')');
    v_checks := v_checks || pg_temp.mk('T8.05', 'refusal order unchanged: a guest still gets admin_required for the archived filter',
      pg_temp.err(pg_temp.call_as('G', 'select public.admin_list_images(50, 0, ''archived'')')) = '42501:admin_required'
      and pg_temp.err(v_r) = 'ok');

    v_r := pg_temp.adm('select public.admin_pool_stats()');
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk_shape('T8.06', 'stats: published, in_review, draft, archived, target, daily_scheduled_days', v_resp,
      array['published', 'in_review', 'draft', 'archived', 'target', 'daily_scheduled_days']);
    v_checks := v_checks || pg_temp.mk('T8.07', 'counts = rows before + fixture (draft +1, review +1, archived +1)',
      (v_resp->>'published')::int = v_pre.pub and (v_resp->>'in_review')::int = v_pre.rev + 1
      and (v_resp->>'draft')::int = v_pre.draft + 1 and (v_resp->>'archived')::int = v_pre.arch + 1, v_resp::text);
    v_checks := v_checks || pg_temp.mk('T8.08', 'the four counters add up to every image',
      (v_resp->>'published')::int + (v_resp->>'in_review')::int + (v_resp->>'draft')::int + (v_resp->>'archived')::int
      = (select count(*) from public.images), v_resp::text);
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T8', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T9 the functions themselves (catalog)
  -- =========================================================================
  begin
    v_step := 'T9';
    v_checks := v_checks || pg_temp.mk('T9.01', 'six new RPCs: SECURITY DEFINER, search_path empty, not strict, owner postgres, jsonb',
      (select count(*) from pg_proc p
       where p.oid in ('public.admin_get_image(uuid)'::regprocedure, 'public.admin_reserve_upload()'::regprocedure,
                       'public.admin_complete_upload(uuid, integer, integer, integer, integer, text)'::regprocedure,
                       'public.admin_create_image(uuid, jsonb)'::regprocedure,
                       'public.admin_update_image(uuid, integer, jsonb, uuid)'::regprocedure,
                       'public.admin_set_image_status(uuid, integer, text)'::regprocedure)
         and p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
         and pg_get_userbyid(p.proowner) = 'postgres' and p.prorettype = 'jsonb'::regtype) = 6);
    v_checks := v_checks || pg_temp.mk('T9.02', 'authenticated can execute exactly 28 public functions (A11.1: + resume_game; A11.0a: + set_profile, check_nickname; A8.5: + 3 draft delete / cleanup RPCs)',
      (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
         and not exists (select 1 from pg_depend d
                         where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 28,
      (select string_agg(p.oid::regprocedure::text, ', ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')));
    v_checks := v_checks || pg_temp.mk('T9.03', 'no new client table access: still 9 policies in public, none in private',
      (select count(*) from pg_policies where schemaname = 'public') = 9
      and not exists (select 1 from pg_policies where schemaname = 'private'));
    v_checks := v_checks || pg_temp.mk('T9.04', 'private.image_uploads: no privilege for any client role (service_role included)',
      not exists (select 1 from (values ('anon'), ('authenticated'), ('service_role')) v(r)
                  where has_table_privilege(v.r, 'private.image_uploads', 'SELECT')
                     or has_table_privilege(v.r, 'private.image_uploads', 'INSERT')
                     or has_table_privilege(v.r, 'private.image_uploads', 'UPDATE')
                     or has_table_privilege(v.r, 'private.image_uploads', 'DELETE')));
    v_checks := v_checks || pg_temp.mk('T9.05', 'the new private helpers cannot be executed by any client role',
      not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  cross join (values ('anon'), ('authenticated'), ('service_role')) v(r)
                  where n.nspname = 'private' and p.proname like any (array['admin_%', 'image_in_use', 'image_daily_locked', 'license_allowed'])
                    and has_function_privilege(v.r, p.oid, 'EXECUTE')));
    raise exception using errcode = 'P0001', message = '__a83_done__';
  exception when others then
    if sqlerrm <> '__a83_done__' then
      v_checks := v_checks || pg_temp.mk('T9', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- Report
  -- =========================================================================
  for c in select e from jsonb_array_elements(v_checks) with ordinality x(e, ord) order by ord
  loop
    if (c.e->>'ok')::boolean is true then
      v_passed := v_passed + 1;
      v_report := v_report || format(E'PASS %s %s\n', c.e->>'id', c.e->>'label');
    else
      v_failed := v_failed + 1;
      v_report := v_report || format(E'FAIL %s %s: %s\n', c.e->>'id', c.e->>'label', c.e->>'info');
    end if;
  end loop;

  raise notice '%', v_report;

  raise exception using
    errcode = 'P0001',
    message = format(
      E'A8.3 authoring tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
