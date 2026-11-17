-- A5.5 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the A5.5 addition only (public.get_game_summary) plus the surface it
-- must not change (client table grants, policies, RLS). Together with
-- a3_3_schema_check.sql, which still knows only 7 RPCs and therefore lists
-- get_game_summary under "other functions" as ok = false (expected; that
-- script is not changed). The migration's own assertion
-- (20261118100100_a5_5_security_assert.sql) already enforces the same rules.

with
fn as (
  select to_regprocedure('public.get_game_summary(uuid)')::oid as oid
),
checks(section, item, ok, info) as (
  select '01 function', 'public.get_game_summary(uuid) exists', fn.oid is not null, ''
  from fn
  union all
  select '01 function', 'SECURITY DEFINER, search_path empty, jsonb, not STRICT, STABLE, owner postgres',
         coalesce((select p.prosecdef and not p.proisstrict and p.prorettype = 'jsonb'::regtype
                          and p.provolatile = 's' and 'search_path=""' = any (p.proconfig)
                          and pg_get_userbyid(p.proowner) = 'postgres'
                   from pg_proc p where p.oid = fn.oid), false),
         ''
  from fn
  union all
  select '02 execute', 'authenticated can execute',
         coalesce(has_function_privilege('authenticated', fn.oid, 'EXECUTE'), false), ''
  from fn
  union all
  select '02 execute', r.rolname || ' cannot execute',
         not coalesce(has_function_privilege(r.rolname, fn.oid, 'EXECUTE'), false), ''
  from fn
  cross join (values ('anon'), ('service_role')) r(rolname)
  union all
  select '02 execute', 'PUBLIC has no EXECUTE',
         not exists (
           select 1 from pg_proc p
           cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
           where p.oid = fn.oid and x.grantee = 0 and x.privilege_type = 'EXECUTE'),
         ''
  from fn
  union all
  select '03 body', 'checks ownership, refuses unfinished games, no secrets',
         coalesce((select p.prosrc ~* 'user_id\s*=\s*v_uid'
                          and p.prosrc ~* 'game_not_found' and p.prosrc ~* 'game_not_finished'
                          and p.prosrc ~* 'status\s*<>\s*''completed'''
                          and p.prosrc !~* '(ai_prompt|internal_title)'
                   from pg_proc p where p.oid = fn.oid), false),
         ''
  from fn
  union all
  select '04 client access', 'authenticated has no SELECT on ' || t.name,
         not has_table_privilege('authenticated', 'public.' || t.name, 'SELECT'), ''
  from (values ('images'), ('image_answers'), ('image_hints'),
               ('daily_challenges'), ('daily_challenge_images')) t(name)
  union all
  select '04 client access', 'anon has no privileges on ' || c.relname,
         not exists (
           select 1 from aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
           left join pg_roles g on g.oid = x.grantee
           where x.grantee = 0 or g.rolname = 'anon'),
         ''
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '05 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '06 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '07 rpc count', 'exactly 8 public functions executable by authenticated (the 8 RPCs)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 8,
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
