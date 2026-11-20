-- A8.2 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table:
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: public.get_admin_status(), public.admin_list_images(integer, integer,
-- text, text, text), public.admin_pool_stats(), the private admin helpers,
-- private.admin_audit, the "no client write path" rule of public.user_roles
-- and the surface they must not change. The old two-argument
-- admin_list_images must be gone. Earlier schema checks know fewer RPCs and
-- list the new ones under "other functions" / "rpc count" as ok = false
-- (expected). The migration's own assertion
-- (20261122100100_a8_2_security_assert.sql) enforces the same rules.

with
fns(sig, oid) as (
  values ('public.get_admin_status()', to_regprocedure('public.get_admin_status()')::oid),
         ('public.admin_list_images(integer, integer, text, text, text)', to_regprocedure('public.admin_list_images(integer, integer, text, text, text)')::oid),
         ('public.admin_pool_stats()', to_regprocedure('public.admin_pool_stats()')::oid)
),
helpers(sig, oid) as (
  values ('private.session_aal()', to_regprocedure('private.session_aal()')::oid),
         ('private.is_admin(uuid)', to_regprocedure('private.is_admin(uuid)')::oid),
         ('private.mfa_enrolled(uuid)', to_regprocedure('private.mfa_enrolled(uuid)')::oid),
         ('private.require_admin()', to_regprocedure('private.require_admin()')::oid),
         ('private.write_admin_audit(text, text, jsonb)', to_regprocedure('private.write_admin_audit(text, text, jsonb)')::oid)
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
  select '03 body', 'admin_list_images: require_admin first, validates limit / offset / filter / query, escapes the pattern, never audits',
         coalesce((select p.prosrc ~* '^\s*declare\s+(\w+\s+[^;]+;\s*)*begin\s+perform\s+private\.require_admin\(\)'
                          and p.prosrc ~* 'invalid_limit' and p.prosrc ~* 'invalid_offset'
                          and p.prosrc ~* 'invalid_filter' and p.prosrc ~* 'invalid_query'
                          and p.prosrc ~* 'enum_range' and p.prosrc ~* 'replace\(replace\(replace\('
                          and p.prosrc !~* 'admin_audit'
                   from pg_proc p where p.oid = to_regprocedure('public.admin_list_images(integer, integer, text, text, text)')), false), ''
  union all
  select '03 body', 'admin_list_images: the old two-argument signature is gone, exactly one overload',
         to_regprocedure('public.admin_list_images(integer, integer)') is null
         and (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname = 'admin_list_images') = 1, ''
  union all
  select '03 body', 'admin_pool_stats: require_admin first, Istanbul date from daily_challenges, never audits, counters only',
         coalesce((select p.prosrc ~* '^\s*begin\s+perform\s+private\.require_admin\(\)'
                          and p.prosrc ~* 'daily_date_at' and p.prosrc ~* 'daily_challenges'
                          and p.prosrc !~* 'admin_audit'
                          and p.prosrc !~* '(image_answers|image_hints|storage_key|internal_title|ai_prompt|location_label)'
                   from pg_proc p where p.oid = to_regprocedure('public.admin_pool_stats()')), false), ''
  union all
  select '01 function', f.sig || ': STABLE',
         coalesce((select p.provolatile = 's' from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '03 body', 'get_admin_status: uses is_admin, touches no image / answer data',
         coalesce((select p.prosrc ~* 'is_admin'
                          and p.prosrc !~* '(images|image_answers|image_hints|storage_key|internal_title|ai_prompt)'
                   from pg_proc p where p.oid = to_regprocedure('public.get_admin_status()')), false), ''
  union all
  select '03 body', 'require_admin: admin role + aal2, raises admin_required / mfa_required',
         coalesce((select p.prosrc ~* 'is_admin' and p.prosrc ~* 'aal2'
                          and p.prosrc ~* 'admin_required' and p.prosrc ~* 'mfa_required'
                   from pg_proc p where p.oid = to_regprocedure('private.require_admin()')), false), ''
  union all
  select '03 body', 'is_admin: user_roles + is_anonymous from auth.users',
         coalesce((select p.prosrc ~* 'user_roles' and p.prosrc ~* 'is_anonymous' and p.prosrc ~* 'auth\.users'
                   from pg_proc p where p.oid = to_regprocedure('private.is_admin(uuid)')), false), ''
  union all
  select '03 body', 'write_admin_audit refuses a missing user (not_authenticated)',
         coalesce((select p.prosrc ~* 'not_authenticated'
                   from pg_proc p where p.oid = to_regprocedure('private.write_admin_audit(text, text, jsonb)')), false), ''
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
  select '05 admin_audit', 'private.admin_audit exists with RLS on and no policy',
         coalesce((select c.relrowsecurity from pg_class c where c.oid = to_regclass('private.admin_audit')), false)
         and not exists (select 1 from pg_policies where schemaname = 'private' and tablename = 'admin_audit'), ''
  union all
  select '05 admin_audit', 'no role other than the owner has any privilege on private.admin_audit',
         to_regclass('private.admin_audit') is not null
         and not exists (
           select 1 from pg_class c
           cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
           where c.oid = to_regclass('private.admin_audit') and x.grantee <> c.relowner),
         coalesce((select string_agg(coalesce(g.rolname::text, 'PUBLIC') || ':' || x.privilege_type, ', ')
                   from pg_class c
                   cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
                   left join pg_roles g on g.oid = x.grantee
                   where c.oid = to_regclass('private.admin_audit') and x.grantee <> c.relowner), '')
  union all
  select '05 admin_audit', 'actor_user_id is nullable and references auth.users ON DELETE SET NULL',
         exists (select 1 from pg_constraint con
                 where con.conrelid = to_regclass('private.admin_audit') and con.contype = 'f'
                   and con.confrelid = 'auth.users'::regclass and con.confdeltype = 'n')
         and not coalesce((select a.attnotnull from pg_attribute a
                           where a.attrelid = to_regclass('private.admin_audit') and a.attname = 'actor_user_id'), true), ''
  union all
  select '06 user_roles', r.rolname || ' has no ' || p.priv || ' on public.user_roles',
         not has_table_privilege(r.rolname, 'public.user_roles', p.priv), ''
  from (values ('anon'), ('authenticated')) r(rolname)
  cross join (values ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE')) p(priv)
  union all
  select '06 user_roles', 'the only user_roles policy is user_roles_select_own (SELECT)',
         coalesce((select array_agg(policyname || ':' || cmd) from pg_policies
                   where schemaname = 'public' and tablename = 'user_roles') = array['user_roles_select_own:SELECT'], false), ''
  union all
  select '06 user_roles', 'no function in public / private writes user_roles',
         not exists (
           select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname in ('public', 'private')
             and p.prosrc ~* '(insert\s+into|update|delete\s+from|truncate(\s+table)?)\s+(only\s+)?(public\.)?user_roles\M'), ''
  union all
  select '07 client access', 'authenticated has no SELECT on ' || t.name,
         not has_table_privilege('authenticated', 'public.' || t.name, 'SELECT'), ''
  from (values ('images'), ('image_answers'), ('image_hints'),
               ('daily_challenges'), ('daily_challenge_images')) t(name)
  union all
  select '07 client access', r.rolname || ' cannot use schema private',
         not has_schema_privilege(r.rolname, 'private', 'USAGE'), ''
  from (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  union all
  select '08 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '09 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '10 rpc count', 'exactly 16 public functions executable by authenticated (the 16 RPCs)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 16,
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
