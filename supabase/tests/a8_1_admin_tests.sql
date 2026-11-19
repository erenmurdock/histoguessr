-- A8.1 tests: private.require_admin(), public.get_admin_status(),
-- public.admin_list_images(integer, integer), private.admin_audit and the
-- "no client write path" rule of public.user_roles.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A8.1 admin tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                          -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A8.1 kuru deneme ve test sırası".
--
-- Fixture (inside the transaction, existing rows are not changed): 4 images
-- newer than everything else (1-2 real, 3 AI: published with answers and
-- 3 hints; 4 a draft without answer). Secret markers A81SECRET,
-- A81PROMPT, A81INTERNAL. Admin rows for ADM and ADMX, an anonymous user GU
-- with an admin row (must not count), a verified TOTP factor for ADM and P,
-- an unverified one for ADMX.
--
-- Actors (JWT claims; auth.users and user_roles TABLES hold the truth):
--   G   guest (anonymous), aal1           P    permanent, no role, aal1
--   PA2 = P with aal2                     GA   anonymous user with admin row, aal2
--   ADM1 admin, aal1                      ADM2 = ADM with aal2
--   ADM0 = ADM without an aal claim       ADMX admin, no verified factor, aal1
--   ADMX2 = ADMX with aal2                D    permanent, deleted in T6
--   NOSUB authenticated without sub, anon, service_role
--
-- Each scenario block ends with an intentional error (its own changes are
-- rolled back), so every block is self-contained.

begin;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'G' then '81000000-0000-4000-8000-000000000001'
    when 'P' then '81000000-0000-4000-8000-000000000002'
    when 'GU' then '81000000-0000-4000-8000-000000000003'
    when 'ADM' then '81000000-0000-4000-8000-00000000000a'
    when 'ADMX' then '81000000-0000-4000-8000-00000000000b'
    when 'D' then '81000000-0000-4000-8000-00000000000d'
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
  select ('81100000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

do $do$
declare
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_resp jsonb;
  v_item jsonb;
  v_total integer;
  v_audit_before bigint;
  v_n integer;
  v_markers constant text[] := array[
    'A81SECRET', 'A81PROMPT', 'A81INTERNAL', 'A81HINT', 'A81FACTOR',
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
    insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
    values
      (pg_temp.uid('G'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('P'), 'authenticated', 'authenticated', 'a8-1-player@example.invalid', false, now()),
      (pg_temp.uid('GU'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('ADM'), 'authenticated', 'authenticated', 'a8-1-admin@example.invalid', false, now()),
      (pg_temp.uid('ADMX'), 'authenticated', 'authenticated', 'a8-1-admin-x@example.invalid', false, now()),
      (pg_temp.uid('D'), 'authenticated', 'authenticated', 'a8-1-delete@example.invalid', false, now());

    -- roles granted "by hand", as the owner
    insert into public.user_roles (user_id, role)
    values (pg_temp.uid('ADM'), 'admin'), (pg_temp.uid('ADMX'), 'admin'), (pg_temp.uid('GU'), 'admin');

    insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
    values
      ('81200000-0000-4000-8000-000000000001', pg_temp.uid('ADM'), 'a81', 'totp', 'verified', now(), now(), 'A81FACTOR'),
      ('81200000-0000-4000-8000-000000000002', pg_temp.uid('P'), 'a81', 'totp', 'verified', now(), now(), 'A81FACTOR'),
      ('81200000-0000-4000-8000-000000000003', pg_temp.uid('ADMX'), 'a81', 'totp', 'unverified', now(), now(), 'A81FACTOR');

    insert into public.eras (id, sort_order, is_active) values ('a81_e1', 981, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a81_region', 981, true, 200);

    -- created_at in the future: these four are the newest images (4, 3, 2, 1)
    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text, created_at)
    select pg_temp.img(n),
           (case when n = 3 then 'ai' else 'real' end)::public.image_kind,
           (case when n = 4 then 'draft' else 'published' end)::public.image_status,
           'a81_e1', 'a81_region', 'TR', md5('a81-test-img-' || n) || '.webp', 1600, 1000 + n,
           'A81INTERNAL title ' || n,
           n = 3, n = 3, n = 3,
           now() + make_interval(mins => 60 + n)
    from generate_series(1, 4) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_model, ai_prompt, ai_generated_on)
    select i.id, i.kind, 1881, 1885, 41.0123, 28.9765, 3.5,
           'A81SECRET loc tr', 'A81SECRET loc en', 'A81SECRET title tr', 'A81SECRET title en',
           case when i.kind = 'real' then 'https://example.org/a81/' || i.height end,
           case when i.kind = 'real' then 'A81 author' end,
           case when i.kind = 'real' then 'CC0' end,
           case when i.kind = 'ai' then 'A81 model' end,
           case when i.kind = 'ai' then 'A81PROMPT prompt' end,
           case when i.kind = 'ai' then date '2026-01-02' end
    from public.images i
    where i.id in (pg_temp.img(1), pg_temp.img(2), pg_temp.img(3));

    -- published images need all 3 hints (A2.2); image 4 (draft) has none
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select pg_temp.img(n), p, 'A81HINT t', 'A81HINT t', 'A81HINT b', 'A81HINT b'
    from generate_series(1, 3) n
    cross join generate_series(1, 3) p;

    set constraints all immediate;
    set constraints all deferred;

    select count(*)::integer into v_total from public.images;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 get_admin_status
  -- =========================================================================
  begin
    v_step := 'T1';
    for c in select * from (values
      ('G', false, false, 'aal1', 'guest'),
      ('P', false, false, 'aal1', 'permanent player (has a verified factor: not told)'),
      ('PA2', false, false, 'aal2', 'permanent player with aal2'),
      ('GA', false, false, 'aal2', 'anonymous user with an admin row (table wins)'),
      ('NOSUB', false, false, 'aal2', 'no sub'),
      ('ADM1', true, true, 'aal1', 'admin, aal1'),
      ('ADM2', true, true, 'aal2', 'admin, aal2'),
      ('ADMX', true, false, 'aal1', 'admin with only an unverified factor')
    ) v(actor, is_admin, enrolled, aal, what)
    loop
      v_r := pg_temp.call_as(c.actor, 'select public.get_admin_status()');
      v_resp := v_r->'resp';
      v_checks := v_checks || pg_temp.mk('T1.' || c.actor, c.what || format(': {is_admin %s, mfa_enrolled %s, aal %s}',
                                                                           c.is_admin, c.enrolled, c.aal),
        pg_temp.err(v_r) = 'ok'
        and (v_resp->>'is_admin')::boolean = c.is_admin
        and (v_resp->>'mfa_enrolled')::boolean = c.enrolled
        and v_resp->>'aal' = c.aal,
        pg_temp.err(v_r) || ' ' || coalesce(v_resp::text, ''));
      v_checks := v_checks || pg_temp.mk_shape('T1.' || c.actor || '.shape', 'exactly is_admin, mfa_enrolled, aal',
        v_resp, array['is_admin', 'mfa_enrolled', 'aal']);
      v_checks := v_checks || pg_temp.mk_leak('T1.' || c.actor || '.leak', 'no image / answer / factor data',
        v_resp, v_markers);
    end loop;

    v_r := pg_temp.call_as('ADM0', 'select public.get_admin_status()');
    v_checks := v_checks || pg_temp.mk('T1.ADM0', 'admin without an aal claim: aal is null',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'aal' = 'null'::jsonb and (v_r->'resp'->>'is_admin')::boolean,
      v_r::text);
    v_r := pg_temp.call_as('anon', 'select public.get_admin_status()');
    v_checks := v_checks || pg_temp.mk('T1.anon', 'anon cannot execute (42501)', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', 'select public.get_admin_status()');
    v_checks := v_checks || pg_temp.mk('T1.service', 'service_role cannot execute (42501)', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 admin_list_images: who is refused, with which code
  -- =========================================================================
  begin
    v_step := 'T2';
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
      v_r := pg_temp.call_as(c.actor, 'select public.admin_list_images()');
      v_checks := v_checks || pg_temp.mk('T2.' || c.actor, c.what || ': ' || c.expected || ', no detail/hint, no data',
        pg_temp.err(v_r) = c.expected and v_r->'resp' is null, pg_temp.err(v_r));
      -- authorisation comes before argument checks: nothing to learn from bad arguments
      v_r := pg_temp.call_as(c.actor, 'select public.admin_list_images(-1, -1)');
      v_checks := v_checks || pg_temp.mk('T2.' || c.actor || '.args', c.what || ': bad arguments give the same ' || c.expected,
        pg_temp.err(v_r) = c.expected, pg_temp.err(v_r));
    end loop;

    v_r := pg_temp.call_as('anon', 'select public.admin_list_images()');
    v_checks := v_checks || pg_temp.mk('T2.anon', 'anon cannot execute (42501 permission denied)',
      pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', 'select public.admin_list_images()');
    v_checks := v_checks || pg_temp.mk('T2.service', 'service_role cannot execute (42501 permission denied)',
      pg_temp.st(v_r) = '42501' and v_r->>'msg' <> 'admin_required', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 admin_list_images as an aal2 admin
  -- =========================================================================
  begin
    v_step := 'T3';
    select count(*) into v_audit_before from private.admin_audit;

    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images()');
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T3.01', 'aal2 admin: ok with defaults (limit 50, offset 0)',
      pg_temp.err(v_r) = 'ok' and (v_resp->>'limit')::int = 50 and (v_resp->>'offset')::int = 0,
      pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T3.02', 'total = every image row; page size = min(50, total)',
      (v_resp->>'total')::int = v_total and jsonb_array_length(v_resp->'items') = least(50, v_total),
      format('total %s / %s, items %s', v_resp->>'total', v_total, jsonb_array_length(v_resp->'items')));

    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(2, 0)');
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T3.03', 'newest first: page (2, 0) = images 4, 3',
      pg_temp.err(v_r) = 'ok'
      and (select array_agg((e->>'id')::uuid order by o) from jsonb_array_elements(v_resp->'items') with ordinality x(e, o))
          = array[pg_temp.img(4), pg_temp.img(3)],
      coalesce((v_resp->'items')::text, pg_temp.err(v_r)));
    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(2, 2)');
    v_resp := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T3.04', 'page (2, 2) = images 2, 1; total unchanged',
      pg_temp.err(v_r) = 'ok' and (v_resp->>'total')::int = v_total and (v_resp->>'offset')::int = 2
      and (select array_agg((e->>'id')::uuid order by o) from jsonb_array_elements(v_resp->'items') with ordinality x(e, o))
          = array[pg_temp.img(2), pg_temp.img(1)],
      pg_temp.err(v_r));

    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(4, 0)');
    v_resp := v_r->'resp';
    select e into v_item from jsonb_array_elements(v_resp->'items') e where (e->>'id')::uuid = pg_temp.img(3);
    v_checks := v_checks || pg_temp.mk_shape('T3.05', 'an image with an answer has exactly the agreed fields', v_item, v_item_paths);
    v_checks := v_checks || pg_temp.mk('T3.06', 'AI image: answer incl. model and prompt, AI checks, 3 hints, internal title',
      v_item->'answer'->>'ai_prompt' = 'A81PROMPT prompt' and v_item->'answer'->>'ai_model' = 'A81 model'
      and v_item->'answer'->>'ai_generated_on' = '2026-01-02'
      and (v_item->'answer'->>'year_min')::int = 1881 and (v_item->'answer'->>'year_max')::int = 1885
      and (v_item->'answer'->>'lat')::float8 = 41.0123 and (v_item->'answer'->>'acceptance_radius_km')::float8 = 3.5
      and (v_item->'ai_checks'->>'clothing')::boolean and (v_item->>'hint_count')::int = 3
      and v_item->>'internal_title' = 'A81INTERNAL title 3' and v_item->>'kind' = 'ai',
      v_item::text);
    select e into v_item from jsonb_array_elements(v_resp->'items') e where (e->>'id')::uuid = pg_temp.img(1);
    v_checks := v_checks || pg_temp.mk('T3.07', 'real image: attribution, no AI fields, 3 hints',
      v_item->'answer'->>'author' = 'A81 author' and v_item->'answer'->>'license' = 'CC0'
      and v_item->'answer'->>'source_url' like 'https://example.org/a81/%'
      and v_item->'answer'->'ai_prompt' = 'null'::jsonb and (v_item->>'hint_count')::int = 3
      and v_item->>'status' = 'published',
      v_item::text);
    select e into v_item from jsonb_array_elements(v_resp->'items') e where (e->>'id')::uuid = pg_temp.img(4);
    v_checks := v_checks || pg_temp.mk('T3.08', 'draft without answer: answer null, 0 hints',
      v_item->'answer' = 'null'::jsonb and (v_item->>'hint_count')::int = 0 and v_item->>'status' = 'draft',
      v_item::text);

    for c in select * from (values
      ('0, 0', '22023:invalid_limit'), ('201, 0', '22023:invalid_limit'), ('null, 0', '22023:invalid_limit'),
      ('1, -1', '22023:invalid_offset'), ('1, null', '22023:invalid_offset')
    ) v(args, expected)
    loop
      v_r := pg_temp.call_as('ADM2', format('select public.admin_list_images(%s)', c.args));
      v_checks := v_checks || pg_temp.mk('T3.args(' || c.args || ')', 'aal2 admin, bad arguments: ' || c.expected,
        pg_temp.err(v_r) = c.expected, pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.call_as('ADM2', 'select public.admin_list_images(200, 100000)');
    v_checks := v_checks || pg_temp.mk('T3.09', 'limit 200 is allowed; offset past the end gives an empty page',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->'items' = '[]'::jsonb and (v_r->'resp'->>'total')::int = v_total,
      pg_temp.err(v_r));
    v_r := pg_temp.call_as('ADMX2', 'select public.admin_list_images(1, 0)');
    v_checks := v_checks || pg_temp.mk('T3.10', 'the other admin with aal2 is allowed too',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_checks := v_checks || pg_temp.mk('T3.11', 'reads are not logged: admin_audit unchanged',
      (select count(*) from private.admin_audit) = v_audit_before);
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 private helpers: closed to clients; behaviour as the owner
  -- =========================================================================
  begin
    v_step := 'T4';
    for c in select * from (values
      ('require_admin', 'select to_jsonb(private.require_admin())'),
      ('is_admin', format('select to_jsonb(private.is_admin(%L))', pg_temp.uid('ADM'))),
      ('mfa_enrolled', format('select to_jsonb(private.mfa_enrolled(%L))', pg_temp.uid('ADM'))),
      ('session_aal', 'select to_jsonb(private.session_aal())'),
      ('write_admin_audit', 'select to_jsonb(private.write_admin_audit(''image.update'', ''x'', ''{}'')::text)')
    ) v(fn, q)
    loop
      for v_n in 1..4 loop
        v_r := pg_temp.call_as((array['P', 'ADM2', 'anon', 'service_role'])[v_n], c.q);
        v_checks := v_checks || pg_temp.mk('T4.' || c.fn || '.' || (array['P', 'ADM2', 'anon', 'service_role'])[v_n],
          'private.' || c.fn || ' cannot be called by ' || (array['P', 'ADM2', 'anon', 'service_role'])[v_n] || ' (42501)',
          pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
      end loop;
    end loop;

    for c in select * from (values
      ('ADM2', 'ok'), ('ADM1', '42501:mfa_required'), ('ADM0', '42501:mfa_required'),
      ('P', '42501:admin_required'), ('PA2', '42501:admin_required'), ('GA', '42501:admin_required'),
      ('G', '42501:admin_required'), ('NOSUB', '42501:admin_required'), ('NONE', '42501:admin_required')
    ) v(actor, expected)
    loop
      v_r := pg_temp.call_owner(c.actor, 'select to_jsonb(private.require_admin())');
      v_checks := v_checks || pg_temp.mk('T4.require_admin.' || c.actor, 'require_admin as ' || c.actor || ': ' || c.expected,
        pg_temp.err(v_r) = c.expected
        and (c.expected <> 'ok' or (v_r->>'resp')::uuid = pg_temp.uid('ADM')),
        pg_temp.err(v_r));
    end loop;
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 user_roles: no client write path
  -- =========================================================================
  begin
    v_step := 'T5';
    for c in select * from (values
      ('P', 'insert', format('with x as (insert into public.user_roles (user_id, role) values (%L, ''admin'') returning 1) select to_jsonb(count(*)) from x', pg_temp.uid('P'))),
      ('PA2', 'insert', format('with x as (insert into public.user_roles (user_id, role) values (%L, ''admin'') returning 1) select to_jsonb(count(*)) from x', pg_temp.uid('P'))),
      ('G', 'insert', format('with x as (insert into public.user_roles (user_id, role) values (%L, ''admin'') returning 1) select to_jsonb(count(*)) from x', pg_temp.uid('G'))),
      ('ADM2', 'insert', format('with x as (insert into public.user_roles (user_id, role, granted_by) values (%L, ''admin'', %L) returning 1) select to_jsonb(count(*)) from x', pg_temp.uid('P'), pg_temp.uid('ADM'))),
      ('ADM2', 'update', format('with x as (update public.user_roles set granted_by = %L returning 1) select to_jsonb(count(*)) from x', pg_temp.uid('ADM'))),
      ('ADM2', 'delete', 'with x as (delete from public.user_roles returning 1) select to_jsonb(count(*)) from x'),
      ('P', 'delete', 'with x as (delete from public.user_roles returning 1) select to_jsonb(count(*)) from x'),
      ('anon', 'insert', format('with x as (insert into public.user_roles (user_id, role) values (%L, ''admin'') returning 1) select to_jsonb(count(*)) from x', pg_temp.uid('P')))
    ) v(actor, op, q)
    loop
      v_r := pg_temp.call_as(c.actor, c.q);
      v_checks := v_checks || pg_temp.mk('T5.' || c.actor || '.' || c.op, c.actor || ' cannot ' || c.op || ' user_roles (42501)',
        pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    end loop;
    v_checks := v_checks || pg_temp.mk('T5.01', 'roles unchanged after the attempts: ADM, ADMX, GU admin; P not',
      (select count(*) from public.user_roles where user_id in (pg_temp.uid('ADM'), pg_temp.uid('ADMX'), pg_temp.uid('GU'))) = 3
      and not exists (select 1 from public.user_roles where user_id = pg_temp.uid('P'))
      and (select count(*) from public.user_roles where granted_by is not null and user_id::text like '81000000-%') = 0);

    v_r := pg_temp.call_as('ADM2', 'select to_jsonb(array_agg(user_id)) from public.user_roles');
    v_checks := v_checks || pg_temp.mk('T5.02', 'an admin reads only its own role row (A2.2 policy)',
      pg_temp.err(v_r) = 'ok' and v_r->'resp' = to_jsonb(array[pg_temp.uid('ADM')]), v_r::text);
    v_r := pg_temp.call_as('P', 'select to_jsonb(count(*)) from public.user_roles');
    v_checks := v_checks || pg_temp.mk('T5.03', 'a player sees no role rows',
      pg_temp.err(v_r) = 'ok' and (v_r->>'resp')::int = 0, v_r::text);
    v_checks := v_checks || pg_temp.mk('T5.04', 'no client role has a write privilege on user_roles (catalog)',
      not exists (
        select 1 from (values ('anon'), ('authenticated')) r(rolname)
        cross join (values ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE')) p(priv)
        where has_table_privilege(r.rolname, 'public.user_roles', p.priv)));
    v_checks := v_checks || pg_temp.mk('T5.05', 'the only user_roles policy is user_roles_select_own (SELECT)',
      (select array_agg(policyname || ':' || cmd) from pg_policies where schemaname = 'public' and tablename = 'user_roles')
      = array['user_roles_select_own:SELECT']);
    v_checks := v_checks || pg_temp.mk('T5.06', 'no function in public / private writes user_roles (catalog)',
      not exists (
        select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname in ('public', 'private')
          and p.prosrc ~* '(insert\s+into|update|delete\s+from|truncate(\s+table)?)\s+(only\s+)?(public\.)?user_roles\M'));
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 private.admin_audit
  -- =========================================================================
  begin
    v_step := 'T6';
    for c in select * from (values
      ('P', 'select', 'select to_jsonb(count(*)) from private.admin_audit'),
      ('ADM2', 'select', 'select to_jsonb(count(*)) from private.admin_audit'),
      ('ADM2', 'insert', 'with x as (insert into private.admin_audit (action) values (''image.update'') returning 1) select to_jsonb(count(*)) from x'),
      ('anon', 'select', 'select to_jsonb(count(*)) from private.admin_audit'),
      ('service_role', 'select', 'select to_jsonb(count(*)) from private.admin_audit'),
      ('service_role', 'insert', 'with x as (insert into private.admin_audit (action) values (''image.update'') returning 1) select to_jsonb(count(*)) from x')
    ) v(actor, op, q)
    loop
      v_r := pg_temp.call_as(c.actor, c.q);
      v_checks := v_checks || pg_temp.mk('T6.' || c.actor || '.' || c.op, c.actor || ' cannot ' || c.op || ' admin_audit (42501)',
        pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    end loop;

    -- writing through the helper (as the owner, the way A8.3 RPCs will)
    v_r := pg_temp.call_owner('ADM2', 'select to_jsonb(private.write_admin_audit(''image.update'', ''img-1'', ''{"field":"status"}'')::text)');
    v_checks := v_checks || pg_temp.mk('T6.01', 'write_admin_audit as an admin writes one row with actor, action, target, detail',
      pg_temp.err(v_r) = 'ok'
      and exists (select 1 from private.admin_audit a
                  where a.actor_user_id = pg_temp.uid('ADM') and a.action = 'image.update'
                    and a.target_id = 'img-1' and a.detail = '{"field":"status"}'::jsonb
                    and a.created_at = now()),
      pg_temp.err(v_r));
    v_r := pg_temp.call_owner('ADM2', 'select to_jsonb(private.write_admin_audit(''daily.create'', null, null)::text)');
    v_checks := v_checks || pg_temp.mk('T6.02', 'null target and null detail are allowed (detail stored as {})',
      pg_temp.err(v_r) = 'ok'
      and exists (select 1 from private.admin_audit a where a.action = 'daily.create' and a.target_id is null and a.detail = '{}'::jsonb),
      pg_temp.err(v_r));
    v_r := pg_temp.call_owner('NONE', 'select to_jsonb(private.write_admin_audit(''image.update'', ''x'', ''{}'')::text)');
    v_checks := v_checks || pg_temp.mk('T6.03', 'no claims (owner, no user): 42501 not_authenticated, nothing written',
      pg_temp.err(v_r) = '42501:not_authenticated'
      and not exists (select 1 from private.admin_audit a where a.actor_user_id is null and a.target_id = 'x'),
      pg_temp.err(v_r));
    v_r := pg_temp.call_owner('NOSUB', 'select to_jsonb(private.write_admin_audit(''image.update'', ''x'', ''{}'')::text)');
    v_checks := v_checks || pg_temp.mk('T6.04', 'claims without sub: 42501 not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));

    for c in select * from (values
      ('Bad Action', '''{}''', 'action format'),
      ('ab', '''{}''', 'action too short'),
      ('image.update', '''[1,2]''', 'detail must be an object'),
      ('image.update', format('%L', jsonb_build_object('x', repeat('y', 5000))), 'detail at most 4096 bytes')
    ) v(action, detail, what)
    loop
      v_r := pg_temp.call_owner('ADM2', format('select to_jsonb(private.write_admin_audit(%L, ''t'', %s::jsonb)::text)', c.action, c.detail));
      v_checks := v_checks || pg_temp.mk('T6.check.' || c.what, c.what || ': 23514', pg_temp.st(v_r) = '23514', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.call_owner('ADM2', format('select to_jsonb(private.write_admin_audit(''image.update'', %L, ''{}'')::text)', repeat('t', 101)));
    v_checks := v_checks || pg_temp.mk('T6.check.target', 'target id at most 100 characters: 23514', pg_temp.st(v_r) = '23514', pg_temp.err(v_r));

    -- deleting the actor keeps the row and clears the actor (ON DELETE SET NULL)
    v_r := pg_temp.call_owner('D', 'select to_jsonb(private.write_admin_audit(''image.delete'', ''img-d'', ''{}'')::text)');
    v_checks := v_checks || pg_temp.mk('T6.05', 'a row by user D is written', pg_temp.err(v_r) = 'ok'
      and exists (select 1 from private.admin_audit where actor_user_id = pg_temp.uid('D')), pg_temp.err(v_r));
    perform set_config('request.jwt.claims', '', true);
    delete from auth.users where id = pg_temp.uid('D');
    v_checks := v_checks || pg_temp.mk('T6.06', 'user D can be deleted; the audit row stays with actor_user_id null',
      not exists (select 1 from auth.users where id = pg_temp.uid('D'))
      and exists (select 1 from private.admin_audit where target_id = 'img-d' and action = 'image.delete' and actor_user_id is null));
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T7 the functions and tables themselves (catalog)
  -- =========================================================================
  begin
    v_step := 'T7';
    v_checks := v_checks || pg_temp.mk('T7.01', 'two RPCs: SECURITY DEFINER, search_path empty, not strict, owner postgres, jsonb',
      (select count(*) from pg_proc p
       where p.oid in ('public.get_admin_status()'::regprocedure, 'public.admin_list_images(integer, integer)'::regprocedure)
         and p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
         and pg_get_userbyid(p.proowner) = 'postgres' and p.prorettype = 'jsonb'::regtype) = 2);
    v_checks := v_checks || pg_temp.mk('T7.02', 'EXECUTE: authenticated yes; anon, service_role no',
      has_function_privilege('authenticated', 'public.get_admin_status()', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.admin_list_images(integer, integer)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.get_admin_status()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.admin_list_images(integer, integer)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.get_admin_status()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.admin_list_images(integer, integer)', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T7.03', 'private helpers: SECURITY DEFINER, search_path empty, closed to every client role',
      (select count(*) from pg_proc p
       where p.oid in ('private.session_aal()'::regprocedure, 'private.is_admin(uuid)'::regprocedure,
                       'private.mfa_enrolled(uuid)'::regprocedure, 'private.require_admin()'::regprocedure,
                       'private.write_admin_audit(text, text, jsonb)'::regprocedure)
         and p.prosecdef and 'search_path=""' = any (p.proconfig)
         and not has_function_privilege('authenticated', p.oid, 'EXECUTE')
         and not has_function_privilege('anon', p.oid, 'EXECUTE')
         and not has_function_privilege('service_role', p.oid, 'EXECUTE')) = 5);
    v_checks := v_checks || pg_temp.mk('T7.04', 'admin_audit: RLS on, no policy, no grant to any other role',
      (select cl.relrowsecurity from pg_class cl where cl.oid = 'private.admin_audit'::regclass)
      and not exists (select 1 from pg_policies where schemaname = 'private' and tablename = 'admin_audit')
      and not exists (
        select 1 from pg_class cl
        cross join lateral aclexplode(coalesce(cl.relacl, acldefault('r', cl.relowner))) x
        where cl.oid = 'private.admin_audit'::regclass and x.grantee <> cl.relowner));
    v_checks := v_checks || pg_temp.mk('T7.05', 'admin_audit.actor_user_id is nullable and ON DELETE SET NULL',
      exists (select 1 from pg_constraint con
              where con.conrelid = 'private.admin_audit'::regclass and con.contype = 'f'
                and con.confrelid = 'auth.users'::regclass and con.confdeltype = 'n')
      and not (select a.attnotnull from pg_attribute a
               where a.attrelid = 'private.admin_audit'::regclass and a.attname = 'actor_user_id'));
    v_checks := v_checks || pg_temp.mk('T7.06', 'no new client table access: still 9 policies in public',
      (select count(*) from pg_policies where schemaname = 'public') = 9);
    v_checks := v_checks || pg_temp.mk('T7.07', 'authenticated can execute exactly 15 public functions',
      (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
         and not exists (select 1 from pg_depend d
                         where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 15,
      (select string_agg(p.oid::regprocedure::text, ', ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')));
    raise exception using errcode = 'P0001', message = '__a81_done__';
  exception when others then
    if sqlerrm <> '__a81_done__' then
      v_checks := v_checks || pg_temp.mk('T7', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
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
      E'A8.1 admin tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
