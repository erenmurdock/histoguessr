-- A8.5 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the A8.5 additions (3 admin RPCs, private.admin_delete_one_draft,
-- private.file_cleanup_queue, the audit index) plus the surface they must not
-- change (client table grants, policies, RLS). Older schema checks still count
-- 25 or fewer public RPCs: their "rpc count" rows are ok = false from now on
-- unless they were updated (a10_6, a11_0a, a11_1 were; a8_x and older are
-- expected to stay red, see README).

with
rpcs(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array[
    'public.admin_delete_draft_images(uuid[])',
    'public.admin_list_file_removals()',
    'public.admin_finish_file_removals(text[])'
  ]) s
),
checks(section, item, ok, info) as (
  select '01 rpc', sig || ' exists', oid is not null, '' from rpcs
  union all
  select '02 rpc', p.oid::regprocedure::text || ' security definer, search_path empty, owner postgres, jsonb, not strict',
         p.prosecdef and coalesce('search_path=""' = any (p.proconfig), false)
           and pg_get_userbyid(p.proowner) = 'postgres' and p.prorettype = 'jsonb'::regtype and not p.proisstrict,
         coalesce(p.proconfig::text, '')
  from rpcs join pg_proc p on p.oid = rpcs.oid
  union all
  select '03 rpc', sig || ' executable by authenticated only',
         has_function_privilege('authenticated', oid, 'EXECUTE')
           and not has_function_privilege('anon', oid, 'EXECUTE')
           and not has_function_privilege('service_role', oid, 'EXECUTE')
           and not exists (
             select 1 from pg_proc p
             cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
             where p.oid = rpcs.oid and x.privilege_type = 'EXECUTE' and x.grantee = 0),
         ''
  from rpcs where oid is not null
  union all
  select '04 helper', 'private.admin_delete_one_draft(uuid) exists, secdef, closed to every client role',
         to_regprocedure('private.admin_delete_one_draft(uuid)') is not null
           and (select p.prosecdef and coalesce('search_path=""' = any (p.proconfig), false)
                from pg_proc p where p.oid = to_regprocedure('private.admin_delete_one_draft(uuid)'))
           and not has_function_privilege('anon', to_regprocedure('private.admin_delete_one_draft(uuid)'), 'EXECUTE')
           and not has_function_privilege('authenticated', to_regprocedure('private.admin_delete_one_draft(uuid)'), 'EXECUTE')
           and not has_function_privilege('service_role', to_regprocedure('private.admin_delete_one_draft(uuid)'), 'EXECUTE'),
         ''
  union all
  select '05 queue', 'private.file_cleanup_queue: RLS on, no policy, no client privilege',
         to_regclass('private.file_cleanup_queue') is not null
           and (select relrowsecurity from pg_class where oid = to_regclass('private.file_cleanup_queue'))
           and not exists (select 1 from pg_policies where schemaname = 'private' and tablename = 'file_cleanup_queue')
           and not has_table_privilege('anon', 'private.file_cleanup_queue', 'SELECT')
           and not has_table_privilege('authenticated', 'private.file_cleanup_queue', 'SELECT')
           and not has_table_privilege('service_role', 'private.file_cleanup_queue', 'SELECT'),
         ''
  union all
  select '05 queue', 'key format check exists',
         exists (select 1 from pg_constraint where conname = 'file_cleanup_queue_key_format'), ''
  union all
  select '06 audit', 'audit index on (target_id, action)',
         exists (select 1 from pg_indexes where schemaname = 'private' and tablename = 'admin_audit'
                 and indexname = 'admin_audit_target_idx'), ''
  union all
  select '07 fk', 'rounds / daily_challenge_images -> images RESTRICT, image_answers CASCADE, image_uploads SET NULL',
         (select count(*) from pg_constraint con join pg_class cl on cl.oid = con.conrelid
          where con.contype = 'f' and con.confrelid = 'public.images'::regclass
            and ((cl.relname in ('rounds', 'daily_challenge_images') and con.confdeltype = 'r')
              or (cl.relname = 'image_answers' and con.confdeltype = 'c')
              or (cl.relname = 'image_uploads' and con.confdeltype = 'n'))) = 4
         and (select count(*) from pg_constraint con
              where con.contype = 'f' and con.confrelid = 'public.images'::regclass) = 4,
         ''
  union all
  select '08 tables', 'anon has no privilege on ' || c.relname,
         not has_table_privilege('anon', c.oid, 'SELECT') and not has_table_privilege('anon', c.oid, 'INSERT'),
         ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '09 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '10 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '11 rpc count', 'exactly 28 public functions executable by authenticated (A8.5: + 3 draft delete / cleanup RPCs)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 28,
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
