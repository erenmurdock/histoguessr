-- A3.3 schema check (READ-ONLY: only SELECT statements, changes nothing).
-- Replaces a3_2_schema_check.sql after A3.3 is pushed: that script knows only
-- the 5 A3.2 RPCs and therefore reports start_daily_game and get_daily_status
-- as ok = false (expected, the script is not changed). Copy of a3_2_schema_check
-- plus the 2 Daily RPCs and section 20.
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table, because the SQL Editor shows only the last result.
--   ok = true  -> as expected (or informational row)
--   ok = false -> problem; the first row (section 00 SUMMARY) counts them.
-- Sections: 01 tables, 02 RLS, 03 policies, 04 client grants (exact),
-- 05 effective client access, 06 column grants (exact), 07 service_role access,
-- 08 functions (public + private; the A3.2/A3.3 RPCs: authenticated only),
-- 09 private schema, 10 default privileges, 11 key constraints,
-- 12 expected triggers, 13 profiles, 14 all constraints, 15 indexes,
-- 16 all triggers, 17 enums, 18 lookup values, 19 A3.2/A3.3 RPCs and scoring, 20 A3.3 daily helpers.

with
-- A3.2/A3.3 RPCs: EXECUTE for authenticated only (plus the owner).
expected_rpcs(signature) as (
  values
    ('public.count_free_game_images(text[], text, text)'),
    ('public.create_free_game(text[], text, text, integer)'),
    ('public.start_round(uuid)'),
    ('public.reveal_hint(uuid)'),
    ('public.submit_guess(uuid, integer, double precision, double precision)'),
    ('public.start_daily_game()'),
    ('public.get_daily_status()')
),
rpc as (
  select e.signature, to_regprocedure(e.signature)::oid as oid
  from expected_rpcs e
),
expected_tables(name) as (
  values
    ('profiles'), ('user_roles'), ('eras'), ('regions'), ('images'),
    ('image_answers'), ('image_hints'), ('daily_challenges'),
    ('daily_challenge_images'), ('games'), ('game_era_filters'),
    ('rounds'), ('guesses')
),
-- Tables authenticated may SELECT (A2.2 access matrix). All others: nothing.
client_select_tables(name) as (
  values
    ('profiles'), ('user_roles'), ('eras'), ('regions'),
    ('games'), ('game_era_filters'), ('rounds'), ('guesses')
),
expected_policies(tablename, policyname, cmd) as (
  values
    ('profiles', 'profiles_select_own', 'SELECT'),
    ('profiles', 'profiles_update_own', 'UPDATE'),
    ('user_roles', 'user_roles_select_own', 'SELECT'),
    ('eras', 'eras_select_all', 'SELECT'),
    ('regions', 'regions_select_all', 'SELECT'),
    ('games', 'games_select_own', 'SELECT'),
    ('game_era_filters', 'game_era_filters_select_own', 'SELECT'),
    ('rounds', 'rounds_select_own', 'SELECT'),
    ('guesses', 'guesses_select_own', 'SELECT')
),
expected_column_grants(relname, attname, grantee, privilege_type) as (
  values
    ('profiles', 'display_name', 'authenticated', 'UPDATE'),
    ('profiles', 'locale', 'authenticated', 'UPDATE')
),
expected_triggers(tbl, tgname, fn, deferred) as (
  values
    ('auth.users', 'on_auth_user_created', 'private.handle_new_user()', false),
    ('public.images', 'images_publish_complete', 'private.images_check_publishable()', true),
    ('public.image_answers', 'image_answers_keep_published_complete',
     'private.image_children_check_publishable()', true),
    ('public.image_hints', 'image_hints_keep_published_complete',
     'private.image_children_check_publishable()', true),
    ('public.daily_challenge_images', 'daily_challenge_images_published_only',
     'private.daily_challenge_images_check_published()', true),
    ('public.daily_challenges', 'daily_challenges_has_five_images',
     'private.daily_challenges_check_five()', true),
    ('public.daily_challenge_images', 'daily_challenge_images_keep_five',
     'private.daily_challenge_images_check_five()', true),
    ('public.images', 'images_daily_keeps_published', 'private.images_check_daily_unpublish()', true),
    ('public.game_era_filters', 'game_era_filters_free_only',
     'private.game_era_filters_check_free()', true),
    ('public.games', 'games_mode_keeps_era_filters_valid', 'private.games_check_era_filters()', true)
),
expected_constraints(name) as (
  values
    ('images_ai_published_requires_checks'),
    ('images_ai_checks_only_for_ai'),
    ('images_storage_key_format'),
    ('images_id_kind_key'),
    ('image_answers_image_fkey'),
    ('image_answers_year_order'),
    ('image_answers_real_requires_attribution'),
    ('image_answers_ai_requires_metadata'),
    ('image_answers_real_has_no_ai_metadata'),
    ('image_hints_position_range'),
    ('daily_challenge_images_date_image_key'),
    ('daily_challenge_images_position_range'),
    ('games_daily_date_matches_mode'),
    ('games_filters_only_free'),
    ('rounds_game_image_key'),
    ('rounds_game_round_key'),
    ('rounds_hints_revealed_range'),
    ('guesses_pkey'),
    ('guesses_year_score_range'),
    ('guesses_location_score_range'),
    ('user_roles_pkey'),
    ('regions_scoring_scale_km_range')
),
client_roles(rolname) as (values ('anon'), ('authenticated')),
privs(priv) as (
  values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')
),
rel as (
  select c.oid, c.relname, c.relkind, c.relrowsecurity, c.relforcerowsecurity,
         c.relacl, c.relowner
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
),
tbl as (select * from rel where relkind in ('r', 'p')),
actual_policies as (
  select p.tablename::text as tablename, p.policyname::text as policyname, p.cmd::text as cmd,
         p.roles, p.permissive::text as permissive, p.qual, p.with_check
  from pg_policies p
  where p.schemaname = 'public'
),
expected_rel_grants as (
  select name::text as relname, 'authenticated'::text as grantee, 'SELECT'::text as privilege_type
  from client_select_tables
),
actual_rel_grants as (
  select r.relname::text as relname, coalesce(g.rolname::text, 'PUBLIC') as grantee,
         x.privilege_type::text as privilege_type
  from rel r
  cross join lateral aclexplode(
    coalesce(r.relacl, acldefault(case when r.relkind = 'S' then 's'::"char" else 'r'::"char" end, r.relowner))
  ) x
  left join pg_roles g on g.oid = x.grantee
  where x.grantee = 0 or g.rolname in ('anon', 'authenticated')
),
actual_column_grants as (
  select c.relname::text as relname, a.attname::text as attname,
         coalesce(g.rolname::text, 'PUBLIC') as grantee, x.privilege_type::text as privilege_type
  from pg_attribute a
  join pg_class c on c.oid = a.attrelid
  join pg_namespace n on n.oid = c.relnamespace
  cross join lateral aclexplode(a.attacl) x
  left join pg_roles g on g.oid = x.grantee
  where n.nspname = 'public'
    and a.attacl is not null
    and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
),
fn as (
  select p.oid, n.nspname::text as nspname, p.oid::regprocedure::text as signature,
         p.prosecdef, p.proconfig, p.proowner, p.proacl
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private')
    and not exists (
      select 1 from pg_depend d
      where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'
    )
),
checks(section, item, detail, ok) as (
  -- 01. tables exist / no unexpected relations
  select '01 tables', e.name::text,
         case when t.oid is null then 'MISSING' else 'present' end,
         t.oid is not null
  from expected_tables e
  left join tbl t on t.relname = e.name
  union all
  select '01 tables', r.relname::text, 'unexpected relation in public (relkind ' || r.relkind::text || ')', false
  from rel r
  where r.relname not in (select name from expected_tables)

  -- 02. RLS
  union all
  select '02 rls', t.relname::text,
         case when t.relrowsecurity then 'enabled' else 'DISABLED' end
           || case when t.relforcerowsecurity then ' (forced)' else '' end,
         t.relrowsecurity
  from tbl t

  -- 03. policies: exactly the expected 9
  union all
  select '03 policies',
         coalesce(e.tablename, a.tablename) || '.' || coalesce(e.policyname, a.policyname),
         case
           when a.policyname is null then 'MISSING'
           when e.policyname is null then 'UNEXPECTED ' || a.cmd || ' to ' || a.roles::text
           else a.permissive || ' ' || a.cmd || ' to ' || a.roles::text
                || coalesce(' using ' || a.qual, '') || coalesce(' check ' || a.with_check, '')
         end,
         e.policyname is not null and a.policyname is not null
           and a.cmd = e.cmd
           and a.roles = array['authenticated']::name[]
           and a.permissive = 'PERMISSIVE'
  from expected_policies e
  full join actual_policies a on a.tablename = e.tablename and a.policyname = e.policyname
  union all
  select '03 policies', t.relname::text || ' (secret)', count(p.policyname)::text || ' policies',
         count(p.policyname) = 0
  from tbl t
  left join actual_policies p on p.tablename = t.relname
  where t.relname::text not in (select tablename from expected_policies)
  group by t.relname

  -- 04. relation grants to PUBLIC/anon/authenticated: exactly the expected set
  union all
  select '04 client_grants',
         coalesce(e.relname, a.relname),
         coalesce(e.grantee, a.grantee) || ' ' || coalesce(e.privilege_type, a.privilege_type)
           || case
                when a.relname is null then ' MISSING'
                when e.relname is null then ' UNEXPECTED'
                else ''
              end,
         e.relname is not null and a.relname is not null
  from expected_rel_grants e
  full join actual_rel_grants a
    on a.relname = e.relname and a.grantee = e.grantee and a.privilege_type = e.privilege_type

  -- 05. effective access (includes inherited role memberships)
  union all
  select '05 effective_client_access', t.relname::text,
         coalesce(
           string_agg(cr.rolname || ':' || pv.priv, ', ')
             filter (where has_table_privilege(cr.rolname, t.oid, pv.priv)),
           'none'
         ),
         bool_and(
           has_table_privilege(cr.rolname, t.oid, pv.priv)
           = (cr.rolname = 'authenticated' and pv.priv = 'SELECT'
              and t.relname::text in (select name from client_select_tables))
         )
  from tbl t
  cross join client_roles cr
  cross join privs pv
  group by t.relname

  -- 06. column grants to client roles: exactly the expected set
  union all
  select '06 column_grants',
         coalesce(e.relname, a.relname) || '.' || coalesce(e.attname, a.attname),
         coalesce(e.grantee, a.grantee) || ' ' || coalesce(e.privilege_type, a.privilege_type)
           || case
                when a.relname is null then ' MISSING'
                when e.relname is null then ' UNEXPECTED'
                else ''
              end,
         e.relname is not null and a.relname is not null
  from expected_column_grants e
  full join actual_column_grants a
    on a.relname = e.relname and a.attname = e.attname
   and a.grantee = e.grantee and a.privilege_type = e.privilege_type

  -- 07. service_role DML (expected on every table)
  union all
  select '07 service_role', t.relname::text,
         case when ok_all then 'select/insert/update/delete' else 'MISSING DML privileges' end,
         ok_all
  from (
    select t.relname,
           has_table_privilege('service_role', t.oid, 'SELECT')
           and has_table_privilege('service_role', t.oid, 'INSERT')
           and has_table_privilege('service_role', t.oid, 'UPDATE')
           and has_table_privilege('service_role', t.oid, 'DELETE') as ok_all
    from tbl t
  ) t

  -- 08. functions: public -> not executable by PUBLIC/anon/authenticated, except
  --     the A3.2 RPCs: exactly authenticated (+ owner), SECURITY DEFINER, search_path '';
  --     private -> executable by nobody but the owner, SECURITY DEFINER, search_path ''
  union all
  select '08 functions', f.signature,
         'executable by: ' || coalesce(
           (select string_agg(coalesce(g.rolname::text, 'PUBLIC'), ', '
                              order by coalesce(g.rolname::text, 'PUBLIC'))
            from aclexplode(coalesce(f.proacl, acldefault('f'::"char", f.proowner))) x
            left join pg_roles g on g.oid = x.grantee
            where x.privilege_type = 'EXECUTE'),
           'nobody')
           || case when f.prosecdef then '; security definer' else '; security invoker' end
           || '; config ' || coalesce(f.proconfig::text, '{}')
           || case when f.oid in (select oid from rpc) then '; RPC (A3.2/A3.3)' else '' end,
         case
           when f.oid in (select oid from rpc) then
             f.prosecdef
             and coalesce('search_path=""' = any (f.proconfig), false)
             and has_function_privilege('authenticated', f.oid, 'EXECUTE')
             and not has_function_privilege('anon', f.oid, 'EXECUTE')
             and not has_function_privilege('service_role', f.oid, 'EXECUTE')
             and not exists (
               select 1
               from aclexplode(coalesce(f.proacl, acldefault('f'::"char", f.proowner))) x
               left join pg_roles g on g.oid = x.grantee
               where x.privilege_type = 'EXECUTE'
                 and x.grantee <> f.proowner
                 and coalesce(g.rolname::text, 'PUBLIC') <> 'authenticated'
             )
           when f.nspname = 'public' then not exists (
             select 1
             from aclexplode(coalesce(f.proacl, acldefault('f'::"char", f.proowner))) x
             left join pg_roles g on g.oid = x.grantee
             where x.privilege_type = 'EXECUTE'
               and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
           )
           else f.prosecdef
             and coalesce('search_path=""' = any (f.proconfig), false)
             and not exists (
               select 1
               from aclexplode(coalesce(f.proacl, acldefault('f'::"char", f.proowner))) x
               where x.privilege_type = 'EXECUTE' and x.grantee <> f.proowner
             )
         end
  from fn f

  -- 09. private schema: exists, no USAGE/CREATE for PUBLIC, anon, authenticated, service_role
  union all
  select '09 private_schema', 'private',
         case when to_regnamespace('private') is null then 'MISSING' else 'present' end,
         to_regnamespace('private') is not null
  union all
  select '09 private_schema', 'private: ' || r.rolname,
         case when has_schema_privilege(r.rolname, 'private', 'USAGE')
                or has_schema_privilege(r.rolname, 'private', 'CREATE')
              then 'HAS ACCESS' else 'no access' end,
         not (has_schema_privilege(r.rolname, 'private', 'USAGE')
              or has_schema_privilege(r.rolname, 'private', 'CREATE'))
  from (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  where to_regnamespace('private') is not null
  union all
  select '09 private_schema', 'private: PUBLIC', 'PUBLIC has ' || x.privilege_type::text, false
  from pg_namespace n
  cross join lateral aclexplode(coalesce(n.nspacl, acldefault('n'::"char", n.nspowner))) x
  where n.nspname = 'private' and x.grantee = 0

  -- 10. default privileges in public (postgres role): none for client roles
  union all
  select '10 default_privileges',
         pg_get_userbyid(d.defaclrole)::text || ' / objtype ' || d.defaclobjtype::text,
         coalesce(g.rolname::text, 'PUBLIC') || ' gets ' || x.privilege_type::text,
         coalesce(g.rolname::text, 'PUBLIC') not in ('anon', 'authenticated')
           or d.defaclrole <> 'postgres'::regrole
  from pg_default_acl d
  join pg_namespace n on n.oid = d.defaclnamespace
  cross join lateral aclexplode(d.defaclacl) x
  left join pg_roles g on g.oid = x.grantee
  where n.nspname = 'public'

  -- 11. key constraints present (A2.1)
  union all
  select '11 key_constraints', e.name::text,
         coalesce(pg_get_constraintdef(c.oid)::text, 'MISSING'),
         c.oid is not null
  from expected_constraints e
  left join pg_constraint c
    on c.conname = e.name and c.connamespace = 'public'::regnamespace
  union all
  select '11 key_constraints', 'games_one_daily_per_user_idx',
         coalesce((select indexdef from pg_indexes
                   where schemaname = 'public' and indexname = 'games_one_daily_per_user_idx'),
                  'MISSING'),
         exists (select 1 from pg_indexes
                 where schemaname = 'public' and indexname = 'games_one_daily_per_user_idx')

  -- 12. expected triggers (A2.2): present, enabled, right function, deferred where required
  union all
  select '12 expected_triggers', e.tbl || '.' || e.tgname,
         case
           when t.oid is null then 'MISSING'
           else 'executes ' || t.tgfoid::regprocedure::text
                || case when t.tgdeferrable then ' deferrable' else '' end
                || case when t.tginitdeferred then ' initially deferred' else '' end
                || case when t.tgenabled = 'D' then ' DISABLED' else '' end
         end,
         t.oid is not null
           and t.tgfoid::regprocedure::text = e.fn
           and t.tgenabled <> 'D'
           and (not e.deferred or (t.tgdeferrable and t.tginitdeferred))
  from expected_triggers e
  left join pg_trigger t
    on t.tgrelid = to_regclass(e.tbl) and t.tgname = e.tgname and not t.tgisinternal

  -- 13. every auth user has a profile (trigger + backfill)
  union all
  select '13 profiles', 'auth users without profile',
         (select count(*) from auth.users u
          where not exists (select 1 from public.profiles p where p.user_id = u.id))::text,
         not exists (select 1 from auth.users u
                     where not exists (select 1 from public.profiles p where p.user_id = u.id))

  -- 14. all constraints (informational)
  union all
  select '14 constraints', c.conrelid::regclass::text || '.' || c.conname::text,
         pg_get_constraintdef(c.oid), true
  from pg_constraint c
  where c.connamespace = 'public'::regnamespace
    and c.contype in ('p', 'f', 'u', 'c')

  -- 15. indexes (informational)
  union all
  select '15 indexes', i.tablename::text || '.' || i.indexname::text, i.indexdef::text, true
  from pg_indexes i
  where i.schemaname = 'public'

  -- 16. all triggers on public tables (informational)
  union all
  select '16 triggers', tg.tgrelid::regclass::text || '.' || tg.tgname::text,
         'executes ' || tg.tgfoid::regprocedure::text, true
  from pg_trigger tg
  join pg_class c on c.oid = tg.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and not tg.tgisinternal

  -- 17. enums (informational)
  union all
  select '17 enums', t.typname::text,
         string_agg(e.enumlabel::text, ', ' order by e.enumsortorder), true
  from pg_type t
  join pg_enum e on e.enumtypid = t.oid
  where t.typnamespace = 'public'::regnamespace
  group by t.typname

  -- 18. lookup values (informational)
  union all
  select '18 lookups', 'eras',
         (select string_agg(id::text || case when is_active then '' else ' (inactive)' end, ', ' order by sort_order)
          from public.eras),
         true
  union all
  select '18 lookups', 'regions (scoring_scale_km)',
         (select string_agg(id::text || ' ' || scoring_scale_km::text
                            || case when is_active then '' else ' (inactive)' end, ', ' order by sort_order)
          from public.regions),
         true

  -- 19. A3.2: RPCs present; scoring scale column and functions
  union all
  select '19 a3_2', 'rpc ' || r.signature,
         case when r.oid is null then 'MISSING' else 'present, returns '
              || (select p.prorettype::regtype::text from pg_proc p where p.oid = r.oid) end,
         r.oid is not null
         and (select p.prorettype = 'jsonb'::regtype and not p.proisstrict from pg_proc p where p.oid = r.oid)
  from rpc r
  union all
  select '19 a3_2', 'regions.scoring_scale_km',
         coalesce((select format('not null %s, rows without value %s', a.attnotnull,
                                 (select count(*) from public.regions where scoring_scale_km is null))
                   from pg_attribute a
                   where a.attrelid = 'public.regions'::regclass and a.attname = 'scoring_scale_km'
                     and not a.attisdropped), 'MISSING'),
         exists (select 1 from pg_attribute a
                 where a.attrelid = 'public.regions'::regclass and a.attname = 'scoring_scale_km'
                   and a.attnotnull and not a.attisdropped)
  union all
  select '19 a3_2', s.sig,
         case when to_regprocedure(s.sig) is null then 'MISSING'
              else 'volatility ' || (select p.provolatile::text from pg_proc p
                                     where p.oid = to_regprocedure(s.sig)) end,
         coalesce((select p.provolatile = 'i' from pg_proc p where p.oid = to_regprocedure(s.sig)), false)
  from (values
    ('private.score_round(integer, integer, double precision, double precision, double precision, '
     || 'integer, double precision, double precision, integer)'),
    ('private.score_round_with_scale(integer, integer, double precision, double precision, double precision, '
     || 'integer, double precision, double precision, integer, double precision)'),
    ('private.world_scoring_scale_km()')
  ) s(sig)
  union all
  -- 20. A3.3: Daily date, constants, helpers, one-daily-per-user index
  select '20 a3_3', 'private.daily_date_at Istanbul boundaries',
         format('20:59:59Z -> %s, 21:00:00Z -> %s',
                private.daily_date_at(timestamptz '2026-11-16 20:59:59+00'),
                private.daily_date_at(timestamptz '2026-11-16 21:00:00+00')),
         private.daily_date_at(timestamptz '2026-11-16 20:59:59+00') = date '2026-11-16'
         and private.daily_date_at(timestamptz '2026-11-16 21:00:00+00') = date '2026-11-17'
  union all
  select '20 a3_3', 'private.daily_next_start(2026-11-16)',
         private.daily_next_start(date '2026-11-16')::text,
         private.daily_next_start(date '2026-11-16') = timestamptz '2026-11-16 21:00:00+00'
  union all
  select '20 a3_3', 'private.daily_round_time_limit_seconds()',
         private.daily_round_time_limit_seconds()::text,
         private.daily_round_time_limit_seconds() = 120
  union all
  select '20 a3_3', h.sig,
         case when to_regprocedure(h.sig) is null then 'MISSING' else 'present' end,
         to_regprocedure(h.sig) is not null
  from (values
    ('private.build_daily_challenge(date)'),
    ('private.ensure_daily_challenge(date)'),
    ('private.try_ensure_daily_challenge(date)')
  ) h(sig)
  union all
  select '20 a3_3', 'games_one_daily_per_user_idx',
         coalesce((select i.indexdef from pg_indexes i
                   where i.schemaname = 'public' and i.indexname = 'games_one_daily_per_user_idx'), 'MISSING'),
         exists (select 1 from pg_indexes i
                 where i.schemaname = 'public' and i.indexname = 'games_one_daily_per_user_idx'
                   and i.indexdef ilike '%unique%')
)
select section, item, detail, ok
from (
  select '00 SUMMARY' as section,
         'A3.3' as item,
         case when count(*) filter (where not ok) = 0
              then 'OK - all checks passed'
              else 'PROBLEM: ' || (count(*) filter (where not ok))::text || ' failing row(s), see ok = false'
         end as detail,
         count(*) filter (where not ok) = 0 as ok
  from checks
  union all
  select section, item, detail, ok from checks
) s
order by section, ok, item;
