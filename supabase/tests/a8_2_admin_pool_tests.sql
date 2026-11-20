-- A8.2 tests: public.admin_list_images(integer, integer, text, text, text)
-- (filters, search, total, pagination) and public.admin_pool_stats().
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A8.2 admin pool tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A8.2 kuru deneme ve test sırası".
--
-- Fixture (inside the transaction, existing rows are not changed): 6 images
-- newer than everything else (created_at in the future; 6 is the newest).
-- Every title contains the unique marker A82TEST, so a search for it finds
-- exactly the fixture. Counter and filter expectations are computed from the
-- rows that existed BEFORE the fixture plus the fixture, so the script works on
-- a database that already has images.
--   n  kind  status     country  title                        label_tr
--   1  real  published  TR       A82TEST ÇÖZÜM ŞEHÜR 100%_x   ZZ82LOC alpha
--   2  real  review     DE       A82TEST Berlin tower         Alexanderplatz
--   3  ai    published  TR       A82TEST Göbeklitepe          şanlıurfa
--   4  ai    draft      FR       A82TEST Paris 100zzx         (no answer)
--   5  real  draft      GB       A82TEST back\slash           (no answer)
--   6  real  published  TR       A82TEST plain                ZZ82LOC beta
-- plus daily_challenges rows (4000 days in the past / future, today and
-- yesterday if missing) to check daily_scheduled_days.
--
-- Actors (JWT claims; auth.users and user_roles TABLES hold the truth) are the
-- A8.1 ones:
--   G   guest (anonymous), aal1           P    permanent, no role, aal1
--   PA2 = P with aal2                     GA   anonymous user with admin row, aal2
--   ADM1 admin, aal1                      ADM2 = ADM with aal2
--   ADM0 = ADM without an aal claim       ADMX admin, no verified factor, aal1
--   D    permanent player, aal2           NOSUB authenticated without sub, anon, service_role
--
-- Each scenario block ends with an intentional error (its own changes are
-- rolled back), so every block is self-contained.
--
-- NOTE: the A8.1 test file (a8_1_admin_tests.sql) targets the two-argument
-- signature; after A8.2 it fails on purpose (T7.01 / T7.07 and the old signature).

begin;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'G' then '82000000-0000-4000-8000-000000000001'
    when 'P' then '82000000-0000-4000-8000-000000000002'
    when 'GU' then '82000000-0000-4000-8000-000000000003'
    when 'ADM' then '82000000-0000-4000-8000-00000000000a'
    when 'ADMX' then '82000000-0000-4000-8000-00000000000b'
    when 'D' then '82000000-0000-4000-8000-00000000000d'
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
    when 'ADMX2' then jsonb_build_object('sub', pg_temp.uid('ADMX'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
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

-- Same, but stays the owner (postgres): only the JWT claims change. 'NONE' =
-- no claims at all.
create function pg_temp.call_owner(p_actor text, p_sql text)
returns jsonb
language plpgsql
as $f$
declare
  v_res jsonb;
  v_detail text;
  v_hint text;
begin
  perform set_config('request.jwt.claims', coalesce(pg_temp.claims(p_actor), ''), true);
  begin
    execute p_sql into v_res;
    return jsonb_build_object('ok', true, 'resp', v_res);
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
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
    not exists (select 1 from unnest(p_forbidden) m where position(m in coalesce(p_resp::text, '')) > 0),
    format('found %s', (select array_agg(m) from unnest(p_forbidden) m where position(m in coalesce(p_resp::text, '')) > 0)))
$f$;

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('82100000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- ids of the fixture images, sorted
create function pg_temp.fx(p_ns integer[])
returns uuid[]
language sql
as $f$
  select coalesce(array_agg(pg_temp.img(n) order by pg_temp.img(n)), '{}'::uuid[]) from unnest(p_ns) n
$f$;

-- sorted ids of the FIXTURE images found in a response
create function pg_temp.got_fx(p_resp jsonb)
returns uuid[]
language sql
as $f$
  select coalesce(array_agg((e->>'id')::uuid order by (e->>'id')::uuid), '{}'::uuid[])
  from jsonb_array_elements(coalesce(p_resp->'items', '[]'::jsonb)) e
  where (e->>'id')::uuid = any (pg_temp.fx(array[1, 2, 3, 4, 5, 6]))
$f$;

-- all ids of a response, in order
create function pg_temp.got_all(p_resp jsonb)
returns uuid[]
language sql
as $f$
  select coalesce(array_agg((e->>'id')::uuid order by o), '{}'::uuid[])
  from jsonb_array_elements(coalesce(p_resp->'items', '[]'::jsonb)) with ordinality x(e, o)
$f$;

-- admin_list_images as ADM2 (aal2 admin) with the 3 new parameters
create function pg_temp.list(p_status text, p_kind text, p_query text,
                             p_limit integer default 200, p_offset integer default 0)
returns jsonb
language sql
as $f$
  select pg_temp.call_as('ADM2',
    format('select public.admin_list_images(%s, %s, %L, %L, %L)', p_limit, p_offset, p_status, p_kind, p_query))
$f$;

do $do$
declare
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_resp jsonb;
  v_item jsonb;
  v_pre_total integer;
  v_pre_pub integer;
  v_pre_rev integer;
  v_pre_draft integer;
  v_pre_real integer;
  v_pre_ai integer;
  v_pre_days integer;
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_days_expected integer;
  v_audit_before bigint;
  v_markers constant text[] := array[
    'A82SECRET', 'A82PROMPT', 'A82TEST', 'ZZ82LOC', 'A82HINT', 'A82FACTOR',
    'storage_key', 'internal_title', 'ai_prompt', 'year_min', 'lat'];
  v_item_paths constant text[] := array[
    'id', 'kind', 'status', 'era_id', 'region_id', 'country_code', 'storage_key', 'width', 'height',
    'internal_title', 'ai_checks', 'ai_checks.clothing', 'ai_checks.architecture', 'ai_checks.objects_text',
    'created_at', 'updated_at', 'hint_count', 'answer',
    'answer.year_min', 'answer.year_max', 'answer.lat', 'answer.lng', 'answer.acceptance_radius_km',
    'answer.location_label_tr', 'answer.location_label_en', 'answer.result_title_tr', 'answer.result_title_en',
    'answer.source_url', 'answer.author', 'answer.license',
    'answer.ai_model', 'answer.ai_prompt', 'answer.ai_generated_on'];
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
begin
  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  begin
    select count(*)::integer,
           (count(*) filter (where status = 'published'))::integer,
           (count(*) filter (where status = 'review'))::integer,
           (count(*) filter (where status = 'draft'))::integer,
           (count(*) filter (where kind = 'real'))::integer,
           (count(*) filter (where kind = 'ai'))::integer
    into v_pre_total, v_pre_pub, v_pre_rev, v_pre_draft, v_pre_real, v_pre_ai
    from public.images;

    insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
    values
      (pg_temp.uid('G'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('P'), 'authenticated', 'authenticated', 'a8-2-player@example.invalid', false, now()),
      (pg_temp.uid('GU'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('ADM'), 'authenticated', 'authenticated', 'a8-2-admin@example.invalid', false, now()),
      (pg_temp.uid('ADMX'), 'authenticated', 'authenticated', 'a8-2-admin-x@example.invalid', false, now()),
      (pg_temp.uid('D'), 'authenticated', 'authenticated', 'a8-2-other@example.invalid', false, now());

    insert into public.user_roles (user_id, role)
    values (pg_temp.uid('ADM'), 'admin'), (pg_temp.uid('ADMX'), 'admin'), (pg_temp.uid('GU'), 'admin');

    insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
    values
      ('82200000-0000-4000-8000-000000000001', pg_temp.uid('ADM'), 'a82', 'totp', 'verified', now(), now(), 'A82FACTOR'),
      ('82200000-0000-4000-8000-000000000002', pg_temp.uid('P'), 'a82', 'totp', 'verified', now(), now(), 'A82FACTOR'),
      ('82200000-0000-4000-8000-000000000003', pg_temp.uid('ADMX'), 'a82', 'totp', 'unverified', now(), now(), 'A82FACTOR');

    insert into public.eras (id, sort_order, is_active) values ('a82_e1', 982, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a82_region', 982, true, 200);

    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text, created_at)
    select pg_temp.img(n),
           (case when n in (3, 4) then 'ai' else 'real' end)::public.image_kind,
           (case when n in (1, 3, 6) then 'published' when n = 2 then 'review' else 'draft' end)::public.image_status,
           'a82_e1', 'a82_region',
           (array['TR', 'DE', 'TR', 'FR', 'GB', 'TR'])[n],
           md5('a82-test-img-' || n) || '.webp', 1600, 1000 + n,
           (array['A82TEST ÇÖZÜM ŞEHÜR 100%_x', 'A82TEST Berlin tower', 'A82TEST Göbeklitepe',
                  'A82TEST Paris 100zzx', 'A82TEST back\slash', 'A82TEST plain'])[n],
           n = 3, n = 3, n = 3,
           now() + make_interval(mins => 60 + n)
    from generate_series(1, 6) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_model, ai_prompt, ai_generated_on)
    select i.id, i.kind, 1881, 1885, 41.0123, 28.9765, 3.5,
           (array['ZZ82LOC alpha', 'Alexanderplatz', 'şanlıurfa', null, null, 'ZZ82LOC beta'])[i.height - 1000],
           'A82SECRET loc en', 'A82SECRET title tr', 'A82SECRET title en',
           case when i.kind = 'real' then 'https://example.org/a82/' || i.height end,
           case when i.kind = 'real' then 'A82 author' end,
           case when i.kind = 'real' then 'CC0' end,
           case when i.kind = 'ai' then 'A82 model' end,
           case when i.kind = 'ai' then 'A82PROMPT prompt' end,
           case when i.kind = 'ai' then date '2026-01-02' end
    from public.images i
    where i.id in (pg_temp.img(1), pg_temp.img(2), pg_temp.img(3), pg_temp.img(6));

    -- published images need all 3 hints (A2.2)
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select pg_temp.img(n), p, 'A82HINT t', 'A82HINT t', 'A82HINT b', 'A82HINT b'
    from unnest(array[1, 3, 6]) n
    cross join generate_series(1, 3) p;

    -- check the deferred rules now, before the calendar fixture below
    set constraints all immediate;
    set constraints all deferred;

    -- Calendar rows are inserted LAST and without images: the deferred "exactly
    -- 5 images" rule would fire only at commit, which never happens here.
    insert into public.daily_challenges (challenge_date)
    values (v_today - 4000), (v_today - 3999), (v_today + 4000), (v_today + 4001), (v_today + 4002);
    insert into public.daily_challenges (challenge_date) values (v_today), (v_today - 1)
    on conflict do nothing;

    -- independent of private.daily_date_at: the Istanbul date computed here
    select count(*)::integer into v_days_expected
    from public.daily_challenges where challenge_date >= v_today;
    select count(*)::integer into v_pre_days from public.daily_challenges;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 admin_list_images: who is refused, with which code (new signature)
  -- =========================================================================
  begin
    v_step := 'T1';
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
      v_r := pg_temp.call_as(c.actor, 'select public.admin_list_images(10, 0, ''published'', ''real'', ''a82test'')');
      v_checks := v_checks || pg_temp.mk('T1.' || c.actor, c.what || ': ' || c.expected || ', no detail/hint, no data (valid filters)',
        pg_temp.err(v_r) = c.expected and v_r->'resp' is null, pg_temp.err(v_r));
      -- authorisation comes before every argument check: bad filters / query give the same answer
      v_r := pg_temp.call_as(c.actor,
        format('select public.admin_list_images(-1, -1, ''nope'', ''nope'', %L)', repeat('x', 101)));
      v_checks := v_checks || pg_temp.mk('T1.' || c.actor || '.args', c.what || ': bad arguments give the same ' || c.expected,
        pg_temp.err(v_r) = c.expected, pg_temp.err(v_r));
    end loop;

    v_r := pg_temp.call_as('anon', 'select public.admin_list_images()');
    v_checks := v_checks || pg_temp.mk('T1.anon', 'anon cannot execute (42501 permission denied)',
      pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', 'select public.admin_list_images()');
    v_checks := v_checks || pg_temp.mk('T1.service', 'service_role cannot execute (42501 permission denied)',
      pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a82_done__';
  exception when others then
    if sqlerrm <> '__a82_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 filters: status, kind, both, invalid values, argument order
  -- =========================================================================
  begin
    v_step := 'T2';
    select count(*) into v_audit_before from private.admin_audit;

    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images()');
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T2.01', 'old-style call (no arguments): ok, no filter, total = every image',
      pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = v_pre_total + 6
      and (v_resp->>'limit')::int = 50 and (v_resp->>'offset')::int = 0,
      pg_temp.err(v_r) || ' ' || coalesce(v_resp->>'total', ''));
    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(2, 0)');
    v_checks := v_checks || pg_temp.mk('T2.02', 'old-style call (limit, offset) still works',
      pg_temp.err(v_r) = 'ok' and jsonb_array_length(v_r->'resp'->'items') = 2
      and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(6), pg_temp.img(5)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, null);
    v_checks := v_checks || pg_temp.mk('T2.03', 'explicit nulls = no filter',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = v_pre_total + 6, pg_temp.err(v_r));

    -- one filter at a time: total = rows before + fixture rows; every returned row matches
    for c in select * from (values
      ('published', null, v_pre_pub + 3, array[1, 3, 6]),
      ('review', null, v_pre_rev + 1, array[2]),
      ('draft', null, v_pre_draft + 2, array[4, 5]),
      (null, 'real', v_pre_real + 4, array[1, 2, 5, 6]),
      (null, 'ai', v_pre_ai + 2, array[3, 4])
    ) v(status, kind, expected_total, fixture)
    loop
      v_r := pg_temp.list(c.status, c.kind, null);
      v_resp := v_r->'resp';
      v_checks := v_checks || pg_temp.mk('T2.f(' || coalesce(c.status, '-') || ',' || coalesce(c.kind, '-') || ')',
        'filter status=' || coalesce(c.status, 'none') || ' kind=' || coalesce(c.kind, 'none')
        || ': total ' || c.expected_total || ', fixture rows ' || c.fixture::text,
        pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = c.expected_total
        and pg_temp.got_fx(v_resp) = pg_temp.fx(c.fixture)
        and not exists (select 1 from jsonb_array_elements(v_resp->'items') e
                        where (c.status is not null and e->>'status' <> c.status)
                           or (c.kind is not null and e->>'kind' <> c.kind)),
        pg_temp.err(v_r) || ' total ' || coalesce(v_resp->>'total', '') || ' got ' || pg_temp.got_fx(v_resp)::text);
    end loop;

    -- both filters, with and without the marker query
    for c in select * from (values
      ('published', 'real', 'a82test', array[1, 6]),
      ('published', 'ai', 'a82test', array[3]),
      ('published', null, 'a82test', array[1, 3, 6]),
      ('draft', 'ai', 'a82test', array[4]),
      ('draft', 'real', 'a82test', array[5]),
      ('review', 'real', 'a82test', array[2]),
      ('review', 'ai', 'a82test', array[]::integer[]),
      (null, 'real', 'a82test', array[1, 2, 5, 6]),
      (null, 'ai', 'a82test', array[3, 4])
    ) v(status, kind, query, fixture)
    loop
      v_r := pg_temp.list(c.status, c.kind, c.query);
      v_resp := v_r->'resp';
      v_checks := v_checks || pg_temp.mk('T2.c(' || coalesce(c.status, '-') || ',' || coalesce(c.kind, '-') || ')',
        'status=' || coalesce(c.status, 'none') || ' + kind=' || coalesce(c.kind, 'none') || ' + marker query: exactly '
        || c.fixture::text || ', total = ' || cardinality(c.fixture),
        pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = cardinality(c.fixture)
        and pg_temp.got_all(v_resp) = (select coalesce(array_agg(pg_temp.img(n) order by n desc), '{}'::uuid[]) from unnest(c.fixture) n),
        pg_temp.err(v_r) || ' total ' || coalesce(v_resp->>'total', '') || ' got ' || pg_temp.got_all(v_resp)::text);
    end loop;

    -- invalid filter values: exact fixed code, no detail / hint
    for c in select * from (values
      ('archived', null, '22023:invalid_filter', 'unknown status'),
      ('PUBLISHED', null, '22023:invalid_filter', 'status is case-sensitive'),
      ('published ', null, '22023:invalid_filter', 'status with a trailing space'),
      ('', null, '22023:invalid_filter', 'empty status'),
      ('in_review', null, '22023:invalid_filter', 'in_review is not an enum value (review is)'),
      (null, 'photo', '22023:invalid_filter', 'unknown kind'),
      (null, 'REAL', '22023:invalid_filter', 'kind is case-sensitive'),
      (null, '', '22023:invalid_filter', 'empty kind'),
      ('published', 'nope', '22023:invalid_filter', 'valid status + invalid kind'),
      ('nope', 'real', '22023:invalid_filter', 'invalid status + valid kind')
    ) v(status, kind, expected, what)
    loop
      v_r := pg_temp.list(c.status, c.kind, null);
      v_checks := v_checks || pg_temp.mk('T2.bad(' || c.what || ')', c.what || ': ' || c.expected,
        pg_temp.err(v_r) = c.expected and v_r->'resp' is null, pg_temp.err(v_r));
    end loop;

    -- argument order: limit, offset, filter, query
    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(0, 0, ''nope'', ''nope'', null)');
    v_checks := v_checks || pg_temp.mk('T2.order1', 'bad limit is reported before a bad filter', pg_temp.err(v_r) = '22023:invalid_limit', pg_temp.err(v_r));
    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(1, -1, ''nope'', null, null)');
    v_checks := v_checks || pg_temp.mk('T2.order2', 'bad offset is reported before a bad filter', pg_temp.err(v_r) = '22023:invalid_offset', pg_temp.err(v_r));
    v_r := pg_temp.call_as('ADM2', format('select public.admin_list_images(1, 0, ''nope'', null, %L)', repeat('x', 101)));
    v_checks := v_checks || pg_temp.mk('T2.order3', 'bad filter is reported before a bad query', pg_temp.err(v_r) = '22023:invalid_filter', pg_temp.err(v_r));

    v_checks := v_checks || pg_temp.mk('T2.99', 'reads are not logged: admin_audit unchanged',
      (select count(*) from private.admin_audit) = v_audit_before);
    raise exception using errcode = 'P0001', message = '__a82_done__';
  exception when others then
    if sqlerrm <> '__a82_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 search
  -- =========================================================================
  begin
    v_step := 'T3';

    -- unique marker: exactly the six fixture rows (case-insensitive, trimmed)
    for c in select * from (values
      ('a82test', 'lower case'),
      ('A82TEST', 'upper case'),
      ('A82test', 'mixed case'),
      ('  a82test  ', 'surrounding spaces are trimmed'),
      (E'\ta82test\n', 'surrounding tab / newline are trimmed')
    ) v(q, what)
    loop
      v_r := pg_temp.list(null, null, c.q);
      v_resp := v_r->'resp';
      v_checks := v_checks || pg_temp.mk('T3.marker(' || c.what || ')', 'marker query, ' || c.what || ': the 6 fixture rows, total 6, newest first',
        pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = 6
        and pg_temp.got_all(v_resp) = array[pg_temp.img(6), pg_temp.img(5), pg_temp.img(4), pg_temp.img(3), pg_temp.img(2), pg_temp.img(1)],
        pg_temp.err(v_r) || ' total ' || coalesce(v_resp->>'total', ''));
    end loop;

    -- blank / null query = no filter
    for c in select * from (values ('', 'empty'), ('   ', 'only spaces'), (E' \t\n ', 'only whitespace')) v(q, what)
    loop
      v_r := pg_temp.list(null, null, c.q);
      v_checks := v_checks || pg_temp.mk('T3.blank(' || c.what || ')', 'query ' || c.what || ' = no filter (total = every image)',
        pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = v_pre_total + 6, pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.list(null, null, null);
    v_checks := v_checks || pg_temp.mk('T3.null', 'null query = no filter', pg_temp.err(v_r) = 'ok'
      and (v_r->'resp'->>'total')::int = v_pre_total + 6, pg_temp.err(v_r));

    -- Turkish characters. Exact-case matches always work; case folding of
    -- Ç Ö Ü Ş depends on the database collation (see the migration header).
    v_r := pg_temp.list(null, null, 'a82test ÇÖZÜM ŞEHÜR');
    v_checks := v_checks || pg_temp.mk('T3.tr.exact', 'Turkish characters, same case: exactly image 1',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 1 and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(1)],
      pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'a82test çözüm şehür');
    v_checks := v_checks || pg_temp.mk('T3.tr.fold', 'Turkish characters, lower-case query finds the upper-case title (Ç Ö Ü Ş fold): exactly image 1',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 1 and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(1)],
      pg_temp.err(v_r) || ' total ' || coalesce(v_r->'resp'->>'total', ''));
    v_r := pg_temp.list(null, null, 'ŞAN');
    v_checks := v_checks || pg_temp.mk('T3.tr.label', 'upper-case Ş finds the lower-case location label "şanlıurfa" (image 3)',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') @> pg_temp.fx(array[3]), pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'a82test göbekli');
    v_checks := v_checks || pg_temp.mk('T3.tr.ö', 'ö in the middle of a word: image 3',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(3)], pg_temp.err(v_r));

    -- the four searched fields
    v_r := pg_temp.list(null, null, 'a82test berlin');
    v_checks := v_checks || pg_temp.mk('T3.field.title', 'internal_title: "a82test berlin" = image 2',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(2)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'zz82loc');
    v_checks := v_checks || pg_temp.mk('T3.field.label', 'location_label_tr: "zz82loc" = images 6, 1',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 2
      and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(6), pg_temp.img(1)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'ZZ82LOC beta');
    v_checks := v_checks || pg_temp.mk('T3.field.label2', 'location_label_tr: "ZZ82LOC beta" = image 6',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(6)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'alexander');
    v_checks := v_checks || pg_temp.mk('T3.field.label3', 'location_label_tr: "alexander" finds image 2',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') = pg_temp.fx(array[2]), pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'fr');
    v_checks := v_checks || pg_temp.mk('T3.field.country', 'country_code: "fr" finds image 4 (FR)',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') @> pg_temp.fx(array[4]), pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'GB');
    v_checks := v_checks || pg_temp.mk('T3.field.country2', 'country_code: "GB" finds image 5 (GB)',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') @> pg_temp.fx(array[5]), pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, pg_temp.img(3)::text);
    v_checks := v_checks || pg_temp.mk('T3.field.id', 'id as text: the full id finds exactly that image',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 1 and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(3)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, upper(left(pg_temp.img(2)::text, 13)));
    v_checks := v_checks || pg_temp.mk('T3.field.id2', 'id as text: an upper-case id prefix finds the image',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') @> pg_temp.fx(array[2]), pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'a82secret');
    v_checks := v_checks || pg_temp.mk('T3.nosecret', 'only the four searched fields count: answer text "A82SECRET" and the AI prompt are not searched',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 0
      and (pg_temp.list(null, null, 'a82prompt')->'resp'->>'total')::int = 0,
      pg_temp.err(v_r));

    -- escaping: % _ and \ match themselves
    v_r := pg_temp.list(null, null, '100%_x');
    v_checks := v_checks || pg_temp.mk('T3.esc.both', '"100%_x" matches the literal text: exactly image 1 (an unescaped pattern would also match image 4 "100zzx")',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') = pg_temp.fx(array[1]), pg_temp.err(v_r) || ' got ' || pg_temp.got_fx(v_r->'resp')::text);
    v_r := pg_temp.list(null, null, '%');
    v_checks := v_checks || pg_temp.mk('T3.esc.percent', '"%" alone matches only titles that contain a percent sign: image 1, none of 2..6',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') = pg_temp.fx(array[1]), pg_temp.err(v_r) || ' got ' || pg_temp.got_fx(v_r->'resp')::text);
    v_r := pg_temp.list(null, null, 'a82test_b');
    v_checks := v_checks || pg_temp.mk('T3.esc.underscore', '"a82test_b" matches nothing (an unescaped _ would match the space: images 2, 5)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 0 and v_r->'resp'->'items' = '[]'::jsonb, pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'a82test b');
    v_checks := v_checks || pg_temp.mk('T3.esc.space', '"a82test b" (a real space) = images 5, 2',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(5), pg_temp.img(2)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'back\slash');
    v_checks := v_checks || pg_temp.mk('T3.esc.backslash', '"back\slash" matches the literal backslash: exactly image 5',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 1 and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(5)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, 'a82test back\');
    v_checks := v_checks || pg_temp.mk('T3.esc.trailing', 'a trailing backslash is escaped too (no 22025 error): image 5',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_all(v_r->'resp') = array[pg_temp.img(5)], pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, '\');
    v_checks := v_checks || pg_temp.mk('T3.esc.only', 'a lone backslash is a valid query: finds image 5',
      pg_temp.err(v_r) = 'ok' and pg_temp.got_fx(v_r->'resp') @> pg_temp.fx(array[5]), pg_temp.err(v_r));

    -- length: 100 characters (after trimming) are allowed, 101 are not
    v_r := pg_temp.list(null, null, repeat('a', 100));
    v_checks := v_checks || pg_temp.mk('T3.len.100', '100 characters: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, '  ' || repeat('a', 100) || '  ');
    v_checks := v_checks || pg_temp.mk('T3.len.100sp', '100 characters plus surrounding spaces: ok (the length is measured after trimming)',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, repeat('a', 101));
    v_checks := v_checks || pg_temp.mk('T3.len.101', '101 characters: 22023:invalid_query, no data',
      pg_temp.err(v_r) = '22023:invalid_query' and v_r->'resp' is null, pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, repeat('Ş', 101));
    v_checks := v_checks || pg_temp.mk('T3.len.101ş', '101 multi-byte characters: 22023:invalid_query (characters, not bytes)',
      pg_temp.err(v_r) = '22023:invalid_query', pg_temp.err(v_r));
    v_r := pg_temp.list(null, null, repeat('Ş', 100));
    v_checks := v_checks || pg_temp.mk('T3.len.100ş', '100 multi-byte characters: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a82_done__';
  exception when others then
    if sqlerrm <> '__a82_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 pagination with filters, response shape
  -- =========================================================================
  begin
    v_step := 'T4';
    v_r := pg_temp.list('published', null, 'a82test', 2, 0);
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T4.01', 'published + marker, page (2, 0): images 6, 3; total 3 (filtered, not page size)',
      pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = 3 and (v_resp->>'limit')::int = 2 and (v_resp->>'offset')::int = 0
      and pg_temp.got_all(v_resp) = array[pg_temp.img(6), pg_temp.img(3)], pg_temp.err(v_r));
    v_r := pg_temp.list('published', null, 'a82test', 2, 2);
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T4.02', 'published + marker, page (2, 2): image 1; total still 3',
      pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = 3 and (v_resp->>'offset')::int = 2
      and pg_temp.got_all(v_resp) = array[pg_temp.img(1)], pg_temp.err(v_r));
    v_r := pg_temp.list('published', null, 'a82test', 2, 100);
    v_checks := v_checks || pg_temp.mk('T4.03', 'offset past the end: empty page, total unchanged',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'items' = '[]'::jsonb and (v_r->'resp'->>'total')::int = 3, pg_temp.err(v_r));
    v_r := pg_temp.list('review', 'ai', 'a82test');
    v_checks := v_checks || pg_temp.mk('T4.04', 'a filter that matches nothing: total 0, empty items',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'total')::int = 0 and v_r->'resp'->'items' = '[]'::jsonb,
      pg_temp.err(v_r));

    -- the item shape did not change
    v_r := pg_temp.list(null, null, 'a82test');
    select e into v_item from jsonb_array_elements(v_r->'resp'->'items') e where (e->>'id')::uuid = pg_temp.img(3);
    v_checks := v_checks || pg_temp.mk_shape('T4.05', 'an image with an answer has exactly the agreed fields', v_item, v_item_paths);
    v_checks := v_checks || pg_temp.mk('T4.06', 'AI image: answer incl. model and prompt, AI checks, 3 hints',
      v_item->'answer'->>'ai_prompt' = 'A82PROMPT prompt' and v_item->'answer'->>'ai_model' = 'A82 model'
      and (v_item->'ai_checks'->>'clothing')::boolean and (v_item->>'hint_count')::int = 3
      and v_item->>'kind' = 'ai' and v_item->>'status' = 'published', v_item::text);
    select e into v_item from jsonb_array_elements(v_r->'resp'->'items') e where (e->>'id')::uuid = pg_temp.img(4);
    v_checks := v_checks || pg_temp.mk('T4.07', 'draft without answer: answer null (a text search does not need an answer row), 0 hints',
      v_item->'answer' = 'null'::jsonb and (v_item->>'hint_count')::int = 0 and v_item->>'status' = 'draft', v_item::text);
    select e into v_item from jsonb_array_elements(v_r->'resp'->'items') e where (e->>'id')::uuid = pg_temp.img(1);
    v_checks := v_checks || pg_temp.mk('T4.08', 'real image: license and label are in the answer',
      v_item->'answer'->>'license' = 'CC0' and v_item->'answer'->>'location_label_tr' = 'ZZ82LOC alpha', v_item::text);

    -- a label join must not duplicate rows: every id appears once
    v_checks := v_checks || pg_temp.mk('T4.09', 'no duplicate rows (one answer per image)',
      cardinality(pg_temp.got_all(v_r->'resp')) = (select count(distinct x) from unnest(pg_temp.got_all(v_r->'resp')) x));
    raise exception using errcode = 'P0001', message = '__a82_done__';
  exception when others then
    if sqlerrm <> '__a82_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 admin_pool_stats
  -- =========================================================================
  begin
    v_step := 'T5';
    select count(*) into v_audit_before from private.admin_audit;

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
      v_r := pg_temp.call_as(c.actor, 'select public.admin_pool_stats()');
      v_checks := v_checks || pg_temp.mk('T5.' || c.actor, c.what || ': ' || c.expected || ', no detail/hint, no data',
        pg_temp.err(v_r) = c.expected and v_r->'resp' is null, pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.call_as('anon', 'select public.admin_pool_stats()');
    v_checks := v_checks || pg_temp.mk('T5.anon', 'anon cannot execute (42501 permission denied)',
      pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', 'select public.admin_pool_stats()');
    v_checks := v_checks || pg_temp.mk('T5.service', 'service_role cannot execute (42501 permission denied)',
      pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));

    v_r := pg_temp.call_as('ADM2', 'select public.admin_pool_stats()');
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T5.ok', 'aal2 admin: ok', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_shape('T5.shape', 'exactly published, in_review, draft, target, daily_scheduled_days', v_resp,
      array['published', 'in_review', 'draft', 'target', 'daily_scheduled_days']);
    v_checks := v_checks || pg_temp.mk_leak('T5.leak', 'no image / answer / hint / factor data', v_resp, v_markers);
    v_checks := v_checks || pg_temp.mk('T5.types', 'every value is a number',
      not exists (select 1 from jsonb_each(v_resp) e where jsonb_typeof(e.value) <> 'number'), v_resp::text);
    v_checks := v_checks || pg_temp.mk('T5.counts', 'published / in_review / draft = rows before + fixture (3 / 1 / 2)',
      (v_resp->>'published')::int = v_pre_pub + 3 and (v_resp->>'in_review')::int = v_pre_rev + 1
      and (v_resp->>'draft')::int = v_pre_draft + 2, v_resp::text);
    v_checks := v_checks || pg_temp.mk('T5.sum', 'the three counters add up to every image',
      (v_resp->>'published')::int + (v_resp->>'in_review')::int + (v_resp->>'draft')::int
      = (select count(*) from public.images), v_resp::text);
    v_checks := v_checks || pg_temp.mk('T5.target', 'target = 300', (v_resp->>'target')::int = 300, v_resp::text);
    v_checks := v_checks || pg_temp.mk('T5.days', 'daily_scheduled_days = calendar rows dated today (Istanbul) or later',
      (v_resp->>'daily_scheduled_days')::int = v_days_expected,
      format('got %s, expected %s', v_resp->>'daily_scheduled_days', v_days_expected));
    v_checks := v_checks || pg_temp.mk('T5.days2', 'past days are not counted (the fixture has past rows, so the count is below the table size)',
      v_days_expected < v_pre_days and v_days_expected >= 3 and (v_resp->>'daily_scheduled_days')::int < v_pre_days,
      format('expected %s of %s rows', v_days_expected, v_pre_days));
    v_checks := v_checks || pg_temp.mk('T5.days3', 'calendar fixture sanity: exactly 3 future rows 4000+ days ahead were inserted',
      (select count(*) from public.daily_challenges where challenge_date >= v_today + 4000) = 3);

    v_r := pg_temp.call_as('ADMX', 'select public.admin_pool_stats()');
    v_checks := v_checks || pg_temp.mk('T5.admx', 'admin without a verified factor (aal1) is still refused (mfa_required)',
      pg_temp.err(v_r) = '42501:mfa_required', pg_temp.err(v_r));
    v_r := pg_temp.call_as('ADMX2', 'select public.admin_pool_stats()');
    v_checks := v_checks || pg_temp.mk('T5.admx2', 'the other admin with aal2 is allowed too', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_checks := v_checks || pg_temp.mk('T5.audit', 'reads are not logged: admin_audit unchanged',
      (select count(*) from private.admin_audit) = v_audit_before);
    raise exception using errcode = 'P0001', message = '__a82_done__';
  exception when others then
    if sqlerrm <> '__a82_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 the functions themselves (catalog)
  -- =========================================================================
  begin
    v_step := 'T6';
    v_checks := v_checks || pg_temp.mk('T6.01', 'the two-argument admin_list_images is gone; exactly one overload exists',
      to_regprocedure('public.admin_list_images(integer, integer)') is null
      and (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = 'admin_list_images') = 1);
    v_checks := v_checks || pg_temp.mk('T6.02', 'both RPCs: SECURITY DEFINER, search_path empty, STABLE, not strict, owner postgres, jsonb',
      (select count(*) from pg_proc p
       where p.oid in ('public.admin_list_images(integer, integer, text, text, text)'::regprocedure,
                       'public.admin_pool_stats()'::regprocedure)
         and p.prosecdef and not p.proisstrict and p.provolatile = 's' and 'search_path=""' = any (p.proconfig)
         and pg_get_userbyid(p.proowner) = 'postgres' and p.prorettype = 'jsonb'::regtype) = 2);
    v_checks := v_checks || pg_temp.mk('T6.03', 'EXECUTE: authenticated yes; anon, service_role no',
      has_function_privilege('authenticated', 'public.admin_list_images(integer, integer, text, text, text)', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.admin_pool_stats()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.admin_list_images(integer, integer, text, text, text)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.admin_pool_stats()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.admin_list_images(integer, integer, text, text, text)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.admin_pool_stats()', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T6.04', 'PUBLIC has no EXECUTE on either',
      not exists (
        select 1 from pg_proc p
        cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
        where p.oid in ('public.admin_list_images(integer, integer, text, text, text)'::regprocedure,
                        'public.admin_pool_stats()'::regprocedure)
          and x.grantee = 0 and x.privilege_type = 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T6.05', 'bodies: require_admin first, never audit',
      (select count(*) from pg_proc p
       where p.oid in ('public.admin_list_images(integer, integer, text, text, text)'::regprocedure,
                       'public.admin_pool_stats()'::regprocedure)
         and p.prosrc ~* 'perform\s+private\.require_admin\(\)'
         and p.prosrc !~* 'admin_audit') = 2);
    v_checks := v_checks || pg_temp.mk('T6.06', 'admin_pool_stats touches no answer / hint / secret column',
      not exists (select 1 from pg_proc p where p.oid = 'public.admin_pool_stats()'::regprocedure
                  and p.prosrc ~* '(image_answers|image_hints|storage_key|internal_title|ai_prompt|location_label)'));
    v_checks := v_checks || pg_temp.mk('T6.07', 'no new client table access: still 9 policies in public',
      (select count(*) from pg_policies where schemaname = 'public') = 9);
    v_checks := v_checks || pg_temp.mk('T6.08', 'authenticated can execute exactly 16 public functions',
      (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
         and not exists (select 1 from pg_depend d
                         where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 16,
      (select string_agg(p.oid::regprocedure::text, ', ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')));
    raise exception using errcode = 'P0001', message = '__a82_done__';
  exception when others then
    if sqlerrm <> '__a82_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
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
      E'A8.2 admin pool tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
