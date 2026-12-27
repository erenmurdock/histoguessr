-- A8.3 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table:
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the six A8.3 admin authoring RPCs, the A8.2 list / stats that learnt
-- 'archived', the private helpers behind them, private.image_uploads, the new
-- table columns and constraints, the player paths that must not read the new
-- secret fields, and the surface that must not change (no client table
-- access, 9 policies, 22 RPCs). Earlier schema checks know fewer RPCs and list
-- the new ones under "other functions" / "rpc count" as ok = false (expected).
-- The migration's own assertion (20261124100100_a8_3_security_assert.sql)
-- enforces the same rules.

with
fns(sig, oid, writer) as (
  values ('public.admin_get_image(uuid)', to_regprocedure('public.admin_get_image(uuid)')::oid, false),
         ('public.admin_reserve_upload()', to_regprocedure('public.admin_reserve_upload()')::oid, true),
         ('public.admin_complete_upload(uuid, integer, integer, integer, integer, text)',
          to_regprocedure('public.admin_complete_upload(uuid, integer, integer, integer, integer, text)')::oid, true),
         ('public.admin_create_image(uuid, jsonb)', to_regprocedure('public.admin_create_image(uuid, jsonb)')::oid, true),
         ('public.admin_update_image(uuid, integer, jsonb, uuid)', to_regprocedure('public.admin_update_image(uuid, integer, jsonb, uuid)')::oid, true),
         ('public.admin_set_image_status(uuid, integer, text)', to_regprocedure('public.admin_set_image_status(uuid, integer, text)')::oid, true),
         ('public.admin_list_images(integer, integer, text, text, text)',
          to_regprocedure('public.admin_list_images(integer, integer, text, text, text)')::oid, false),
         ('public.admin_pool_stats()', to_regprocedure('public.admin_pool_stats()')::oid, false)
),
helpers(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array[
    'private.license_allowed(text)',
    'private.admin_text_ok(text, integer, integer)',
    'private.admin_val_text(jsonb, integer, integer, text, boolean)',
    'private.admin_val_url(jsonb)',
    'private.admin_val_number(jsonb, double precision, double precision, boolean, text)',
    'private.admin_val_year(jsonb)',
    'private.admin_val_bool(jsonb, text)',
    'private.admin_val_date(jsonb)',
    'private.admin_val_kind(jsonb)',
    'private.admin_val_era(jsonb)',
    'private.admin_val_region(jsonb)',
    'private.admin_val_country(jsonb)',
    'private.admin_val_tags(jsonb)',
    'private.admin_val_hints(jsonb)',
    'private.image_in_use(uuid)',
    'private.image_daily_locked(uuid)',
    'private.admin_publish_problems(uuid)',
    'private.admin_image_detail(uuid)',
    'private.admin_lock_image(uuid, integer)',
    'private.admin_take_upload(uuid, uuid)',
    'private.admin_apply_image_fields(uuid, jsonb, text, integer, integer)',
    'private.require_admin()',
    'private.write_admin_audit(text, text, jsonb)'
  ]) s
),
player(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array[
    'public.count_free_game_images(text[], text, text)',
    'public.create_free_game(text[], text, text, integer)',
    'public.start_round(uuid)',
    'public.reveal_hint(uuid)',
    'public.submit_guess(uuid, integer, double precision, double precision)',
    'public.start_daily_game()',
    'public.get_daily_status()',
    'public.get_game_summary(uuid)',
    'public.get_profile_overview()',
    'public.export_my_data()',
    'private.answer_view(uuid)',
    'private.round_view(uuid, boolean)',
    'private.hint_view(uuid, integer)',
    'private.free_filter_images(text[], text, public.image_kind)',
    'private.pick_image(uuid, uuid)',
    'private.build_daily_challenge(date)'
  ]) s
),
checks(section, item, ok, info) as (
  select '01 function', f.sig || ' exists', f.oid is not null, '' from fns f
  union all
  select '01 function', f.sig || ': SECURITY DEFINER, search_path empty, not STRICT, owner postgres, returns jsonb',
         coalesce((select p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
                          and pg_get_userbyid(p.proowner) = 'postgres'
                          and p.prorettype = 'jsonb'::regtype
                   from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '01 function', f.sig || ': ' || case when f.writer then 'VOLATILE (writes)' else 'STABLE (read)' end,
         coalesce((select p.provolatile = case when f.writer then 'v' else 's' end
                   from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '02 execute', f.sig || ': authenticated can execute',
         coalesce(has_function_privilege('authenticated', f.oid, 'EXECUTE'), false), ''
  from fns f
  union all
  select '02 execute', f.sig || ': ' || r.rolname || ' cannot execute',
         not coalesce(has_function_privilege(r.rolname, f.oid, 'EXECUTE'), false), ''
  from fns f cross join (values ('anon'), ('service_role')) r(rolname)
  union all
  select '02 execute', f.sig || ': PUBLIC has no EXECUTE',
         not exists (
           select 1 from pg_proc p
           cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
           where p.oid = f.oid and x.grantee = 0 and x.privilege_type = 'EXECUTE'), ''
  from fns f
  union all
  select '03 body', f.sig || ': require_admin is the first statement, nothing runs before it',
         coalesce((select p.prosrc ~* '^\s*(declare\s+(\w+\s+[^;:=]+;\s*)*)?begin\s+(perform\s+private\.require_admin\(\)|v_uid\s*:=\s*private\.require_admin\(\))\s*;'
                   from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '03 body', f.sig || ': ' || case when f.writer then 'writes the audit log' else 'never writes the audit log' end,
         coalesce((select (p.prosrc ~* 'write_admin_audit\(') = f.writer and (f.writer or p.prosrc !~* 'admin_audit')
                   from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '03 body', 'admin_get_image: no insert / update / delete',
         coalesce((select p.prosrc !~* '(insert\s+into|update\s+public|delete\s+from)'
                   from pg_proc p where p.oid = to_regprocedure('public.admin_get_image(uuid)')), false), ''
  union all
  select '03 body', 'admin_reserve_upload: key from extensions.gen_random_bytes(16), rate limit (A8.6: 1000 per hour, 200 open), per-admin lock',
         coalesce((select p.prosrc ~* 'extensions\.gen_random_bytes\(16\)' and p.prosrc ~* 'too_many_uploads'
                          and p.prosrc ~* 'v_recent >= 1000 or v_open >= 200 then'
                          and p.prosrc ~* 'pg_advisory_xact_lock'
                   from pg_proc p where p.oid = to_regprocedure('public.admin_reserve_upload()')), false), ''
  union all
  select '03 body', 'extensions.gen_random_bytes(integer) exists',
         to_regprocedure('extensions.gen_random_bytes(integer)') is not null, ''
  union all
  select '03 body', 'admin_set_image_status: publish rules, daily lock, status validation',
         coalesce((select p.prosrc ~* 'admin_publish_problems' and p.prosrc ~* 'image_daily_locked'
                          and p.prosrc ~* 'image_in_daily' and p.prosrc ~* 'invalid_status'
                          and p.prosrc ~* 'admin_lock_image'
                   from pg_proc p where p.oid = to_regprocedure('public.admin_set_image_status(uuid, integer, text)')), false), ''
  union all
  select '03 body', 'apply_image_fields: unknown keys, core lock, use in rounds, no new publish problem, license whitelist',
         coalesce((select p.prosrc ~* 'invalid_field' and p.prosrc ~* 'image_locked' and p.prosrc ~* 'image_in_use'
                          and p.prosrc ~* 'not_publishable' and p.prosrc ~* 'license_allowed'
                   from pg_proc p where p.oid = to_regprocedure('private.admin_apply_image_fields(uuid, jsonb, text, integer, integer)')), false), ''
  union all
  select '03 body', 'publish_problems: license, 1600 px, story, hints, AI checks, archive',
         coalesce((select p.prosrc ~* 'license_allowed' and p.prosrc ~* '1600' and p.prosrc ~* 'story_tr'
                          and p.prosrc ~* 'image_hints' and p.prosrc ~* 'ai_check_objects_text' and p.prosrc ~* 'archived_at'
                   from pg_proc p where p.oid = to_regprocedure('private.admin_publish_problems(uuid)')), false), ''
  union all
  select '03 body', 'admin_list_images / admin_pool_stats know archived_at',
         coalesce((select bool_and(p.prosrc ~* 'archived_at') from pg_proc p
                   where p.oid in (to_regprocedure('public.admin_list_images(integer, integer, text, text, text)'),
                                   to_regprocedure('public.admin_pool_stats()'))), false), ''
  union all
  select '03 body', 'license whitelist: Public Domain / CC0 / CC BY / CC BY-SA yes; NC, ND, other no',
         coalesce((select bool_and(private.license_allowed(l) = e) from (values
           ('Public Domain', true), ('CC0', true), ('cc0 1.0', true), ('CC BY 4.0', true), ('CC BY-SA 3.0', true),
           ('cc_by_2.0', true), ('CC BY-NC 4.0', false), ('CC BY-ND 4.0', false), ('CC BY-NC-SA 4.0', false),
           ('CC BY 4', false), ('GPL', false), ('', false)) v(l, e)), false), ''
  union all
  select '04 private', h.sig || ' exists, SECURITY DEFINER, search_path empty',
         coalesce((select p.prosecdef and 'search_path=""' = any (p.proconfig)
                   from pg_proc p where p.oid = h.oid), false), ''
  from helpers h
  union all
  select '04 private', h.sig || ': ' || r.rolname || ' cannot execute',
         not coalesce(has_function_privilege(r.rolname, h.oid, 'EXECUTE'), true), ''
  from helpers h cross join (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  union all
  select '05 uploads', 'private.image_uploads exists with RLS on and no policy',
         coalesce((select c.relrowsecurity from pg_class c where c.oid = to_regclass('private.image_uploads')), false)
         and not exists (select 1 from pg_policies where schemaname = 'private'), ''
  union all
  select '05 uploads', 'no role other than the owner has any privilege on private.image_uploads',
         to_regclass('private.image_uploads') is not null
         and not exists (
           select 1 from pg_class c
           cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
           where c.oid = to_regclass('private.image_uploads') and x.grantee <> c.relowner),
         coalesce((select string_agg(coalesce(g.rolname::text, 'PUBLIC') || ':' || x.privilege_type, ', ')
                   from pg_class c
                   cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
                   left join pg_roles g on g.oid = x.grantee
                   where c.oid = to_regclass('private.image_uploads') and x.grantee <> c.relowner), '')
  union all
  select '05 uploads', 'created_by references auth.users ON DELETE SET NULL',
         exists (select 1 from pg_constraint con
                 where con.conrelid = to_regclass('private.image_uploads') and con.contype = 'f'
                   and con.confrelid = 'auth.users'::regclass and con.confdeltype = 'n'), ''
  union all
  select '06 columns', 'images.' || c || ' exists',
         exists (select 1 from pg_attribute a where a.attrelid = 'public.images'::regclass and a.attname = c and not a.attisdropped), ''
  from unnest(array['revision', 'archived_at']) c
  union all
  select '06 columns', 'image_answers.' || c || ' exists',
         exists (select 1 from pg_attribute a where a.attrelid = 'public.image_answers'::regclass and a.attname = c and not a.attisdropped), ''
  from unnest(array['story_tr', 'story_en', 'story_source_url', 'source_name', 'theme_tags']) c
  union all
  select '06 columns', 'constraint ' || v.con || ' exists',
         exists (select 1 from pg_constraint c where c.conrelid = to_regclass(v.tbl) and c.conname = v.con), ''
  from (values
    ('public.images', 'images_archived_not_published'),
    ('public.images', 'images_revision_nonnegative'),
    ('public.image_answers', 'image_answers_story_tr_length'),
    ('public.image_answers', 'image_answers_story_en_length'),
    ('public.image_answers', 'image_answers_story_en_needs_tr'),
    ('public.image_answers', 'image_answers_story_source_url_format'),
    ('public.image_answers', 'image_answers_source_name_length'),
    ('public.image_answers', 'image_answers_theme_tags_format'),
    ('private.image_uploads', 'image_uploads_storage_key_format'),
    ('private.image_uploads', 'image_uploads_lifetime'),
    ('private.image_uploads', 'image_uploads_completed_consistent'),
    ('private.image_uploads', 'image_uploads_dimensions')) v(tbl, con)
  union all
  select '06 columns', 'no image is published and archived at once',
         not exists (select 1 from public.images where status = 'published' and archived_at is not null), ''
  union all
  select '07 player paths', pl.sig || ' does not read story / tags / source name / uploads',
         pl.oid is not null and coalesce((select p.prosrc !~* '(story_|theme_tags|source_name|image_uploads|admin_image_detail|admin_publish_problems)'
                                          from pg_proc p where p.oid = pl.oid), false), ''
  from player pl
  union all
  select '08 client access', 'authenticated has no SELECT on ' || t.name,
         not has_table_privilege('authenticated', 'public.' || t.name, 'SELECT'), ''
  from (values ('images'), ('image_answers'), ('image_hints'),
               ('daily_challenges'), ('daily_challenge_images')) t(name)
  union all
  select '08 client access', r.rolname || ' cannot use schema private',
         not has_schema_privilege(r.rolname, 'private', 'USAGE'), ''
  from (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  union all
  select '08 client access', 'no function in public / private writes user_roles',
         not exists (
           select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname in ('public', 'private')
             and p.prosrc ~* '(insert\s+into|update|delete\s+from|truncate(\s+table)?)\s+(only\s+)?(public\.)?user_roles\M'), ''
  union all
  select '08 client access', 'private.admin_audit: no role other than the owner has any privilege',
         to_regclass('private.admin_audit') is not null
         and not exists (
           select 1 from pg_class c
           cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
           where c.oid = to_regclass('private.admin_audit') and x.grantee <> c.relowner), ''
  union all
  select '09 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '09 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '10 rpc count', 'exactly 22 public functions executable by authenticated (the 22 RPCs)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 22,
         (select count(*)::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'))
)
select '00 SUMMARY' as section,
       count(*) filter (where not ok) || ' problem(s) in ' || count(*) || ' checks' as item,
       count(*) filter (where not ok) = 0 as ok,
       '' as info
from checks
union all
select section, item, ok, info from checks
order by 1, 2;
