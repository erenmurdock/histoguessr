-- A8.5 tests: draft image delete (admin_delete_draft_images,
-- admin_list_file_removals, admin_finish_file_removals).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A8.5 draft delete tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                  -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A8.5 kuru deneme ve test sırası".
--
-- Images are made through the real RPCs (admin_reserve_upload ->
-- admin_complete_upload -> admin_create_image), the same path the form and the
-- A8.4 bulk import use, so the audit trail is the real one. Rows made directly
-- (a "script" draft without audit, a round) cover the refusals.
-- Actors: G guest, P permanent player, PA2 = P with aal2, GA anonymous user
-- with an admin row, ADM1 admin aal1, ADM0 admin without aal claim, ADMX admin
-- without verified factor, ADM2 admin aal2 (the admin of the tests), D other
-- player, NOSUB / NONE / anon / service_role.
-- Concurrency (delete vs publish) cannot be raced in one session: the lock order
-- is checked statically (T8.05 / T8.06), the two-session trial is in the README.

begin;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'G' then '85000000-0000-4000-8000-000000000001'
    when 'P' then '85000000-0000-4000-8000-000000000002'
    when 'GU' then '85000000-0000-4000-8000-000000000003'
    when 'ADM' then '85000000-0000-4000-8000-00000000000a'
    when 'ADMX' then '85000000-0000-4000-8000-00000000000b'
    when 'ADMB' then '85000000-0000-4000-8000-00000000000c'
    when 'D' then '85000000-0000-4000-8000-00000000000d'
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
  select encode(sha256(convert_to('a85-file-' || p_seed, 'utf8')), 'hex')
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
    'kind', 'real', 'era_id', 'a85_e1', 'region_id', 'a85_region', 'country_code', 'DE',
    'internal_title', 'A85INTERNAL real photo',
    'year_min', 1881, 'year_max', 1885, 'lat', 41.0123, 'lng', 28.9765, 'acceptance_radius_km', 3.5,
    'location_label_tr', '  A85SECRET yer  ', 'location_label_en', 'A85SECRET place',
    'result_title_tr', 'A85SECRET başlık', 'result_title_en', 'A85SECRET title',
    'source_url', 'https://example.org/a85/source', 'author', 'A85 author', 'license', 'CC BY 4.0',
    'source_name', 'A85SOURCE archive',
    'story_tr', E'A85STORY hikâye\nikinci satır', 'story_en', 'A85STORY story',
    'story_source_url', 'https://example.org/a85/story',
    'theme_tags', jsonb_build_array('a85tag', 'harbour'),
    'hints', jsonb_build_array(
      jsonb_build_object('title_tr', 'A85HINT 1', 'title_en', 'A85HINT 1', 'body_tr', 'A85HINT b1', 'body_en', 'A85HINT b1'),
      jsonb_build_object('title_tr', 'A85HINT 2', 'title_en', 'A85HINT 2', 'body_tr', 'A85HINT b2', 'body_en', 'A85HINT b2'),
      jsonb_build_object('title_tr', 'A85HINT 3', 'title_en', 'A85HINT 3', 'body_tr', 'A85HINT b3', 'body_en', 'A85HINT b3')))
$f$;

-- the same for an AI image
create function pg_temp.ai_fields()
returns jsonb
language sql
as $f$
  select (pg_temp.real_fields() - 'source_url' - 'author' - 'license' - 'source_name')
         || jsonb_build_object(
              'kind', 'ai', 'internal_title', 'A85INTERNAL ai image',
              'ai_model', 'A85 model', 'ai_prompt', 'A85PROMPT a harbour in 1883', 'ai_generated_on', '2026-01-02',
              'ai_check_clothing', true, 'ai_check_architecture', true, 'ai_check_objects_text', true)
$f$;

-- only the five fields a draft needs
create function pg_temp.min_fields(p_title text default 'A85INTERNAL draft')
returns jsonb
language sql
as $f$
  select jsonb_build_object('kind', 'real', 'era_id', 'a85_e1', 'region_id', 'a85_region',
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


-- delete as p_actor
create function pg_temp.del(p_ids uuid[], p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.admin_delete_draft_images(%L::uuid[])', p_ids))
$f$;

create function pg_temp.del1(p_id uuid, p_actor text default 'ADM2')
returns jsonb
language sql
as $f$
  select pg_temp.del(array[p_id], p_actor)
$f$;

-- code of the single skipped image of a one-image call ('deleted' when it went)
create function pg_temp.res1(p_r jsonb)
returns text
language sql
as $f$
  select case when not (p_r->>'ok')::boolean then 'ERR ' || pg_temp.err(p_r)
              when jsonb_array_length(p_r->'resp'->'deleted') = 1 then 'deleted'
              else p_r->'resp'->'skipped'->0->>'code' end
$f$;

create function pg_temp.exists_img(p_id uuid)
returns boolean
language sql
as $f$
  select exists (select 1 from public.images where id = p_id)
$f$;

create function pg_temp.queue_n()
returns bigint
language sql
as $f$
  select count(*) from private.file_cleanup_queue
$f$;

do $do$
declare
  v_checks jsonb := '[]';
  v_r jsonb;
  v_up uuid;
  v_up2 uuid;
  v_img uuid;
  v_img2 uuid;
  v_img3 uuid;
  v_ids uuid[];
  v_key text;
  v_key2 text;
  v_n bigint;
  v_n2 bigint;
  v_audit bigint;
  v_game uuid;
  v_round_n integer;
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
  v_fn_names constant text[] := array[
    'public.admin_delete_draft_images(uuid[])', 'public.admin_list_file_removals()',
    'public.admin_finish_file_removals(text[])'];
  v_actors constant text[] := array['NONE', 'anon', 'service_role', 'NOSUB', 'G', 'P', 'PA2', 'GA', 'ADM1', 'ADM0', 'ADMX', 'D'];
  v_actor text;
  v_fn text;
  v_call text;
  v_expect text;
begin
  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
  values
    (pg_temp.uid('G'), 'authenticated', 'authenticated', null, true, now()),
    (pg_temp.uid('P'), 'authenticated', 'authenticated', 'a8-5-player@example.invalid', false, now()),
    (pg_temp.uid('GU'), 'authenticated', 'authenticated', null, true, now()),
    (pg_temp.uid('ADM'), 'authenticated', 'authenticated', 'a8-5-admin@example.invalid', false, now()),
    (pg_temp.uid('ADMX'), 'authenticated', 'authenticated', 'a8-5-admin-x@example.invalid', false, now()),
    (pg_temp.uid('ADMB'), 'authenticated', 'authenticated', 'a8-5-admin-b@example.invalid', false, now()),
    (pg_temp.uid('D'), 'authenticated', 'authenticated', 'a8-5-other@example.invalid', false, now());

  insert into public.user_roles (user_id, role)
  values (pg_temp.uid('ADM'), 'admin'), (pg_temp.uid('ADMX'), 'admin'),
         (pg_temp.uid('GU'), 'admin'), (pg_temp.uid('ADMB'), 'admin');

  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
  values
    ('85200000-0000-4000-8000-000000000001', pg_temp.uid('ADM'), 'a85', 'totp', 'verified', now(), now(), 'A85FACTOR'),
    ('85200000-0000-4000-8000-000000000002', pg_temp.uid('P'), 'a85', 'totp', 'verified', now(), now(), 'A85FACTOR'),
    ('85200000-0000-4000-8000-000000000003', pg_temp.uid('ADMX'), 'a85', 'totp', 'unverified', now(), now(), 'A85FACTOR'),
    ('85200000-0000-4000-8000-000000000004', pg_temp.uid('ADMB'), 'a85', 'totp', 'verified', now(), now(), 'A85FACTOR');

  insert into public.eras (id, sort_order, is_active) values ('a85_e1', 985, true);
  insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a85_region', 985, true, 200);

  -- =========================================================================
  -- T1. Who may call (all three RPCs)
  -- =========================================================================
  foreach v_fn in array v_fn_names
  loop
    v_call := case v_fn
      when 'public.admin_delete_draft_images(uuid[])'
        then format('select public.admin_delete_draft_images(array[%L]::uuid[])', gen_random_uuid())
      when 'public.admin_list_file_removals()' then 'select public.admin_list_file_removals()'
      else 'select public.admin_finish_file_removals(array[repeat(''a'', 32) || ''.webp''])' end;
    foreach v_actor in array v_actors
    loop
      v_r := pg_temp.call_as(v_actor, v_call);
      v_expect := case
        when v_actor in ('anon', 'service_role') then '42501:permission denied'
        when v_actor = 'ADM1' then '42501:mfa_required'
        when v_actor = 'ADM0' then '42501:mfa_required'
        when v_actor = 'ADMX' then '42501:mfa_required'
        else '42501:admin_required' end;
      v_checks := v_checks || pg_temp.mk(
        'T1.' || v_fn || '.' || v_actor,
        format('%s refused for %s', v_fn, v_actor),
        pg_temp.err(v_r) like v_expect || '%',
        pg_temp.err(v_r));
    end loop;
  end loop;

  -- =========================================================================
  -- T2. A clean draft (full payload: answer, 3 hints, story, tags) goes
  -- =========================================================================
  v_up := pg_temp.upload('t2');
  v_r := pg_temp.create(v_up, pg_temp.real_fields());
  v_img := (v_r->'resp'->>'id')::uuid;
  select storage_key into v_key from public.images where id = v_img;
  v_checks := v_checks || pg_temp.mk('T2.01', 'fixture: admin_create_image made a draft with answer + hints',
    (v_r->>'ok')::boolean and v_r->'resp'->>'status' = 'draft'
    and exists (select 1 from public.image_answers where image_id = v_img)
    and (select count(*) from public.image_hints where image_id = v_img) = 3,
    pg_temp.err(v_r));
  v_checks := v_checks || pg_temp.mk('T2.02', 'audit has image.create for it',
    exists (select 1 from private.admin_audit where action = 'image.create' and target_id = v_img::text));

  v_n := pg_temp.queue_n();
  v_audit := pg_temp.audit_count();
  v_r := pg_temp.del1(v_img);
  v_checks := v_checks || pg_temp.mk('T2.03', 'the draft is deleted',
    pg_temp.res1(v_r) = 'deleted' and not pg_temp.exists_img(v_img), pg_temp.res1(v_r));
  v_checks := v_checks || pg_temp.mk_shape('T2.04', 'response shape', v_r->'resp',
    array['deleted', 'deleted[]', 'skipped', 'cleanup_pending']);
  v_checks := v_checks || pg_temp.mk('T2.05', 'answer, hints, story, tags and the upload row are gone',
    not exists (select 1 from public.image_answers where image_id = v_img)
    and not exists (select 1 from public.image_hints where image_id = v_img)
    and not exists (select 1 from private.image_uploads where image_id = v_img or id = v_up));
  v_checks := v_checks || pg_temp.mk('T2.06', 'the R2 key is queued exactly once',
    pg_temp.queue_n() = v_n + 1 and exists (select 1 from private.file_cleanup_queue where storage_key = v_key));
  v_checks := v_checks || pg_temp.mk('T2.07', 'cleanup_pending counts the queue',
    (v_r->'resp'->>'cleanup_pending')::bigint = pg_temp.queue_n());
  v_checks := v_checks || pg_temp.mk('T2.08', 'exactly one audit row image.draft_delete: id + file count only',
    pg_temp.audit_count() = v_audit + 1
    and (select count(*) from private.admin_audit
         where action = 'image.draft_delete' and target_id = v_img::text
           and actor_user_id = pg_temp.uid('ADM')
           and (select array_agg(k order by k) from jsonb_object_keys(detail) k) = array['files']
           and detail = '{"files": 1}'::jsonb) = 1);
  v_checks := v_checks || pg_temp.mk('T2.09', 'no answer, story, tag or title text reaches the audit table',
    not exists (select 1 from private.admin_audit a
                where a.created_at >= now() - interval '1 hour'
                  and a.detail::text ~* 'A85(SECRET|STORY|SOURCE|HINT|PROMPT|INTERNAL)|a85tag|harbour'));
  v_checks := v_checks || pg_temp.mk('T2.10', 'the response leaks no answer text',
    not exists (select 1 from regexp_matches(v_r::text, 'A85|a85tag|harbour|lat|lng|year', 'i')));

  -- deferred integrity triggers must not object to the delete
  begin
    set constraints all immediate;
    v_checks := v_checks || pg_temp.mk('T2.11', 'deferred constraint triggers accept the delete', true);
    set constraints all deferred;
  exception when others then
    v_checks := v_checks || pg_temp.mk('T2.11', 'deferred constraint triggers accept the delete', false, sqlerrm);
  end;

  -- =========================================================================
  -- T3. The same file / title can be uploaded again afterwards
  -- =========================================================================
  v_up := pg_temp.upload('t2');
  v_r := pg_temp.create(v_up, pg_temp.real_fields());
  v_checks := v_checks || pg_temp.mk('T3.01', 'same sha256 + internal title + source url can be created again',
    (v_r->>'ok')::boolean, pg_temp.err(v_r));
  v_img := (v_r->'resp'->>'id')::uuid;
  v_r := pg_temp.reserve();
  v_up2 := (v_r->'resp'->>'upload_id')::uuid;
  v_r := pg_temp.complete(v_up2, 1600, 1067, pg_temp.sha('t2'));
  v_checks := v_checks || pg_temp.mk('T3.02', 'while the draft is alive the same file is still a duplicate',
    pg_temp.err(v_r) like '55000:duplicate_image%', pg_temp.err(v_r));
  v_checks := v_checks || pg_temp.mk('T3.03', 'a deleted draft frees the file again',
    pg_temp.res1(pg_temp.del1(v_img)) = 'deleted'
    and (pg_temp.complete(v_up2, 1600, 1067, pg_temp.sha('t2'))->>'ok')::boolean);

  -- =========================================================================
  -- T4. Refusals (every image keeps existing)
  -- =========================================================================
  v_n := pg_temp.queue_n();
  -- 4a published
  v_img := pg_temp.new_image('t4a', pg_temp.real_fields());
  v_r := pg_temp.set_status(v_img, 'published');
  v_checks := v_checks || pg_temp.mk('T4.00', 'fixture: image published', (v_r->>'ok')::boolean and v_r->'resp'->>'status' = 'published', pg_temp.err(v_r));
  v_checks := v_checks || pg_temp.mk('T4.01', 'published image: image_not_deletable',
    pg_temp.res1(pg_temp.del1(v_img)) = 'image_not_deletable' and pg_temp.exists_img(v_img));
  -- 4b published, then taken down: history keeps it
  v_r := pg_temp.set_status(v_img, 'draft');
  v_checks := v_checks || pg_temp.mk('T4.02', 'published then taken down to draft: image_not_deletable (publish history)',
    (v_r->>'ok')::boolean and (select status::text from public.images where id = v_img) = 'draft'
    and pg_temp.res1(pg_temp.del1(v_img)) = 'image_not_deletable' and pg_temp.exists_img(v_img));
  -- 4c published then archived
  v_r := pg_temp.set_status(v_img, 'published');
  v_r := pg_temp.set_status(v_img, 'archived');
  v_checks := v_checks || pg_temp.mk('T4.03', 'published then archived: image_not_deletable',
    (select archived_at is not null from public.images where id = v_img)
    and pg_temp.res1(pg_temp.del1(v_img)) = 'image_not_deletable' and pg_temp.exists_img(v_img));
  -- 4d review
  v_img2 := pg_temp.new_image('t4d', pg_temp.real_fields());
  v_r := pg_temp.set_status(v_img2, 'review');
  v_checks := v_checks || pg_temp.mk('T4.04', 'review image: image_not_deletable',
    (v_r->>'ok')::boolean and pg_temp.res1(pg_temp.del1(v_img2)) = 'image_not_deletable' and pg_temp.exists_img(v_img2));
  -- 4e archived, never published
  v_r := pg_temp.set_status(v_img2, 'archived');
  v_checks := v_checks || pg_temp.mk('T4.05', 'archived (never published) draft: image_not_deletable',
    (v_r->>'ok')::boolean and (select archived_at is not null and status = 'draft' from public.images where id = v_img2)
    and pg_temp.res1(pg_temp.del1(v_img2)) = 'image_not_deletable' and pg_temp.exists_img(v_img2));
  -- 4f script-made image: draft row, no audit, no upload row
  v_img3 := '85100000-0000-4000-8000-000000000001';
  insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
  values (v_img3, 'real', 'draft', 'a85_e1', 'a85_region', 'DE', md5('a85-script') || '.webp', 1200, 800, 'A85INTERNAL script');
  -- it even has an upload record, so only the missing audit trail refuses it
  v_up := pg_temp.upload('t4f');
  update private.image_uploads set used_at = now(), image_id = v_img3 where id = v_up;
  v_checks := v_checks || pg_temp.mk('T4.06', 'draft without audit trail (script / SQL made): image_not_deletable',
    pg_temp.res1(pg_temp.del1(v_img3)) = 'image_not_deletable' and pg_temp.exists_img(v_img3));
  -- 4g audit says created, but no upload record
  v_img3 := pg_temp.new_image('t4g', pg_temp.min_fields());
  delete from private.image_uploads where image_id = v_img3;
  v_checks := v_checks || pg_temp.mk('T4.07', 'draft without an upload record: image_not_deletable',
    pg_temp.res1(pg_temp.del1(v_img3)) = 'image_not_deletable' and pg_temp.exists_img(v_img3));
  -- 4h a clean draft that a round references
  v_img3 := pg_temp.new_image('t4h', pg_temp.min_fields());
  insert into public.games (id, user_id, mode) values ('85100000-0000-4000-8000-0000000000a1', pg_temp.uid('P'), 'free');
  insert into public.rounds (game_id, round_number, image_id) values ('85100000-0000-4000-8000-0000000000a1', 1, v_img3);
  v_checks := v_checks || pg_temp.mk('T4.08', 'draft used by a round: image_in_use',
    pg_temp.res1(pg_temp.del1(v_img3)) = 'image_in_use' and pg_temp.exists_img(v_img3));
  v_checks := v_checks || pg_temp.mk('T4.09', 'nothing is queued by any refusal', pg_temp.queue_n() = v_n,
    pg_temp.queue_n()::text);
  -- 4j unknown id, twice
  v_checks := v_checks || pg_temp.mk('T4.10', 'unknown id: image_not_found',
    pg_temp.res1(pg_temp.del1('85100000-0000-4000-8000-0000000000ff')) = 'image_not_found');
  -- 4k double delete
  v_img3 := pg_temp.new_image('t4k', pg_temp.min_fields());
  v_checks := v_checks || pg_temp.mk('T4.11', 'second delete of the same image: image_not_found',
    pg_temp.res1(pg_temp.del1(v_img3)) = 'deleted' and pg_temp.res1(pg_temp.del1(v_img3)) = 'image_not_found');
  -- 4l the refusal is an ordinary result (no error), audit stays silent
  v_audit := pg_temp.audit_count();
  v_r := pg_temp.del1(v_img);
  v_checks := v_checks || pg_temp.mk('T4.12', 'a refused image writes no audit row and raises no error',
    (v_r->>'ok')::boolean and pg_temp.audit_count() = v_audit);

  -- =========================================================================
  -- T5. Batches: partial success, de-duplication, argument checks
  -- =========================================================================
  v_img := pg_temp.new_image('t5a', pg_temp.min_fields('A85INTERNAL b1'));
  v_img2 := pg_temp.new_image('t5b', pg_temp.min_fields('A85INTERNAL b2'));
  v_img3 := pg_temp.new_image('t5c', pg_temp.real_fields());
  v_r := pg_temp.set_status(v_img3, 'published');
  v_n := pg_temp.queue_n();
  v_r := pg_temp.del(array[v_img, v_img3, '85100000-0000-4000-8000-0000000000fe', v_img2, v_img]::uuid[]);
  v_checks := v_checks || pg_temp.mk('T5.01', 'batch: the good ones go, the others are reported (partial success)',
    (v_r->>'ok')::boolean
    and (select array_agg(x order by x) from jsonb_array_elements_text(v_r->'resp'->'deleted') x)
        = (select array_agg(x::text order by x) from unnest(array[v_img, v_img2]) x)
    and jsonb_array_length(v_r->'resp'->'skipped') = 2
    and not pg_temp.exists_img(v_img) and not pg_temp.exists_img(v_img2) and pg_temp.exists_img(v_img3),
    v_r::text);
  v_checks := v_checks || pg_temp.mk('T5.02', 'skipped entries carry id + code only',
    (select bool_and((select array_agg(k order by k) from jsonb_object_keys(s) k) = array['code', 'id'])
     from jsonb_array_elements(v_r->'resp'->'skipped') s)
    and (select array_agg(s->>'code' order by s->>'code') from jsonb_array_elements(v_r->'resp'->'skipped') s)
        = array['image_not_deletable', 'image_not_found']);
  v_checks := v_checks || pg_temp.mk('T5.03', 'a duplicated id is handled once (queue +2)', pg_temp.queue_n() = v_n + 2,
    pg_temp.queue_n()::text);

  v_ids := array(select gen_random_uuid() from generate_series(1, 100));
  v_checks := v_checks || pg_temp.mk('T5.04', '100 ids are accepted',
    (pg_temp.del(v_ids)->>'ok')::boolean);
  v_ids := array(select gen_random_uuid() from generate_series(1, 101));
  v_checks := v_checks || pg_temp.mk('T5.05', '101 ids: 22023 invalid_ids',
    pg_temp.err(pg_temp.del(v_ids)) like '22023:invalid_ids%');
  v_checks := v_checks || pg_temp.mk('T5.06', 'empty array: 22023 invalid_ids',
    pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_delete_draft_images(''{}''::uuid[])')) like '22023:invalid_ids%');
  v_checks := v_checks || pg_temp.mk('T5.07', 'null: 22023 invalid_ids',
    pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_delete_draft_images(null)')) like '22023:invalid_ids%');
  v_checks := v_checks || pg_temp.mk('T5.08', 'array with a null element: 22023 invalid_ids, nothing deleted',
    pg_temp.err(pg_temp.call_as('ADM2', format('select public.admin_delete_draft_images(array[%L, null]::uuid[])', v_img3)))
      like '22023:invalid_ids%' and pg_temp.exists_img(v_img3));
  v_checks := v_checks || pg_temp.mk('T5.09', 'argument errors expose no detail / hint',
    pg_temp.err(pg_temp.del(v_ids)) = '22023:invalid_ids');

  -- =========================================================================
  -- T6. A replaced file: every key of the image is queued
  -- =========================================================================
  v_up := pg_temp.upload('t6a');
  v_r := pg_temp.create(v_up, pg_temp.min_fields('A85INTERNAL replaced'));
  v_img := (v_r->'resp'->>'id')::uuid;
  select storage_key into v_key from public.images where id = v_img;
  v_up2 := pg_temp.upload('t6b');
  v_r := pg_temp.upd(v_img, '{}'::jsonb, v_up2);
  select storage_key into v_key2 from public.images where id = v_img;
  v_checks := v_checks || pg_temp.mk('T6.01', 'fixture: the file was replaced (two upload rows, two keys)',
    (v_r->>'ok')::boolean and v_key <> v_key2
    and (select count(*) from private.image_uploads where image_id = v_img) = 2, pg_temp.err(v_r));
  v_n := pg_temp.queue_n();
  v_r := pg_temp.del1(v_img);
  v_checks := v_checks || pg_temp.mk('T6.02', 'deleted; both keys queued, both upload rows gone',
    pg_temp.res1(v_r) = 'deleted' and pg_temp.queue_n() = v_n + 2
    and exists (select 1 from private.file_cleanup_queue where storage_key = v_key)
    and exists (select 1 from private.file_cleanup_queue where storage_key = v_key2)
    and not exists (select 1 from private.image_uploads where image_id = v_img),
    pg_temp.res1(v_r));
  v_checks := v_checks || pg_temp.mk('T6.03', 'audit counts both files',
    exists (select 1 from private.admin_audit where action = 'image.draft_delete' and target_id = v_img::text
            and detail = '{"files": 2}'::jsonb));

  -- =========================================================================
  -- T7. The cleanup queue RPCs
  -- =========================================================================
  v_r := pg_temp.call_as('ADM2', 'select public.admin_list_file_removals()');
  v_checks := v_checks || pg_temp.mk_shape('T7.01', 'list shape', v_r->'resp', array['keys', 'keys[]']);
  v_checks := v_checks || pg_temp.mk('T7.02', 'list returns the queued keys (oldest first), nothing else',
    (select array_agg(x order by x) from jsonb_array_elements_text(v_r->'resp'->'keys') x)
      = (select array_agg(storage_key order by storage_key) from private.file_cleanup_queue)
    and jsonb_array_length(v_r->'resp'->'keys') = pg_temp.queue_n());
  -- 205 fake keys: the list is capped at 200
  insert into private.file_cleanup_queue (storage_key)
  select md5('a85-cap-' || g) || '.webp' from generate_series(1, 205) g;
  v_r := pg_temp.call_as('ADM2', 'select public.admin_list_file_removals()');
  v_checks := v_checks || pg_temp.mk('T7.03', 'list is capped at 200 keys', jsonb_array_length(v_r->'resp'->'keys') = 200);

  v_checks := v_checks || pg_temp.mk('T7.04', 'finish: null / empty / bad format / null element / 201 keys: invalid_keys',
    pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(null)')) = '22023:invalid_keys'
    and pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(''{}''::text[])')) = '22023:invalid_keys'
    and pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(array[''../etc''])')) = '22023:invalid_keys'
    and pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(array[''full/'' || repeat(''a'', 32) || ''.webp''])')) = '22023:invalid_keys'
    and pg_temp.err(pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(array[null, repeat(''a'', 32) || ''.webp''])')) = '22023:invalid_keys'
    and pg_temp.err(pg_temp.call_as('ADM2',
        'select public.admin_finish_file_removals(array(select md5(g::text) || ''.webp'' from generate_series(1, 201) g))')) = '22023:invalid_keys');

  v_n := pg_temp.queue_n();
  v_audit := pg_temp.audit_count();
  v_r := pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(array[' || (
    select string_agg(quote_literal(storage_key), ',') from (
      select storage_key from private.file_cleanup_queue order by storage_key limit 3) q) || '])');
  v_checks := v_checks || pg_temp.mk_shape('T7.05', 'finish shape', v_r->'resp', array['removed', 'pending']);
  v_checks := v_checks || pg_temp.mk('T7.06', 'finish removes exactly the given keys and reports the rest',
    (v_r->'resp'->>'removed')::int = 3 and (v_r->'resp'->>'pending')::bigint = v_n - 3
    and pg_temp.queue_n() = v_n - 3, v_r::text);
  v_checks := v_checks || pg_temp.mk('T7.07', 'finish writes one audit row with the count only',
    pg_temp.audit_count() = v_audit + 1
    and exists (select 1 from private.admin_audit where action = 'image.files_cleaned' and target_id is null
                and detail = '{"count": 3}'::jsonb));
  v_audit := pg_temp.audit_count();
  v_r := pg_temp.call_as('ADM2', 'select public.admin_finish_file_removals(array[repeat(''b'', 32) || ''.webp''])');
  v_checks := v_checks || pg_temp.mk('T7.08', 'finish with an unknown key removes nothing and writes no audit row',
    (v_r->'resp'->>'removed')::int = 0 and pg_temp.audit_count() = v_audit, v_r::text);

  -- =========================================================================
  -- T8. Privileges and static rules
  -- =========================================================================
  v_checks := v_checks || pg_temp.mk('T8.01', 'authenticated can execute exactly 28 public functions',
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
       and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 28,
    (select count(*)::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
       and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')));
  v_checks := v_checks || pg_temp.mk('T8.02', 'anon / service_role cannot execute the three RPCs or the helper',
    not exists (select 1 from unnest(v_fn_names || array['private.admin_delete_one_draft(uuid)']) f
                cross join (values ('anon'), ('service_role'), ('authenticated')) r(rolname)
                where has_function_privilege(r.rolname, f::regprocedure, 'EXECUTE')
                  and not (f like 'public.%' and r.rolname = 'authenticated')));
  v_r := pg_temp.call_as('authenticated', 'select count(*) from private.file_cleanup_queue');
  v_checks := v_checks || pg_temp.mk('T8.03', 'a signed-in client cannot read the cleanup queue (no schema access)',
    pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
  v_checks := v_checks || pg_temp.mk('T8.04', 'queue: RLS on, no policy, no client grant',
    (select relrowsecurity from pg_class where oid = 'private.file_cleanup_queue'::regclass)
    and not exists (select 1 from pg_policies where tablename = 'file_cleanup_queue')
    and not has_table_privilege('authenticated', 'private.file_cleanup_queue', 'SELECT')
    and not has_table_privilege('service_role', 'private.file_cleanup_queue', 'SELECT'));
  v_checks := v_checks || pg_temp.mk('T8.05', 'the delete step locks the image before it reads history',
    position('for update' in lower((select prosrc from pg_proc where oid = 'private.admin_delete_one_draft(uuid)'::regprocedure))) > 0
    and position('for update' in lower((select prosrc from pg_proc where oid = 'private.admin_delete_one_draft(uuid)'::regprocedure)))
      < position('admin_audit' in (select prosrc from pg_proc where oid = 'private.admin_delete_one_draft(uuid)'::regprocedure)));
  v_checks := v_checks || pg_temp.mk('T8.06', 'publishing and editing lock the same row first (admin_lock_image FOR UPDATE)',
    (select prosrc from pg_proc where oid = 'private.admin_lock_image(uuid, integer)'::regprocedure) ~* 'for update'
    and (select prosrc from pg_proc where oid = 'public.admin_set_image_status(uuid, integer, text)'::regprocedure) ~* 'admin_lock_image'
    and (select prosrc from pg_proc where oid = 'public.admin_update_image(uuid, integer, jsonb, uuid)'::regprocedure) ~* 'admin_lock_image');

  -- =========================================================================
  -- Report
  -- =========================================================================
  for c in select e as chk from jsonb_array_elements(v_checks) e
  loop
    if (c.chk->>'ok')::boolean then
      v_passed := v_passed + 1;
    else
      v_failed := v_failed + 1;
      v_report := v_report || format(E'\nFAIL %s: %s [%s]', c.chk->>'id', c.chk->>'label', c.chk->>'info');
    end if;
  end loop;

  raise exception using errcode = 'P0001', message = format(
    'A8.5 draft delete tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)%s',
    v_passed, v_failed, v_report);
end;
$do$;

rollback;
