-- A11.1 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the A11.1 / A11.2 additions (public.resume_game, the gated helpers
-- private.closed_round_extras / private.round_result_view, the new hints /
-- story keys of submit_guess and get_game_summary) plus the surface they must
-- not change (client table grants, policies, RLS). Older schema checks still
-- count 22 public RPCs (a8_3_schema_check.sql "rpc count" row is ok = false
-- from now on; expected, those scripts are not changed).

with
rpcs(sig, oid, volatility) as (
  select s.sig, to_regprocedure(s.sig)::oid, s.vol
  from (values
    ('public.resume_game(uuid)', 'v'),
    ('public.submit_guess(uuid, integer, double precision, double precision)', 'v'),
    ('public.get_game_summary(uuid)', 's')
  ) s(sig, vol)
),
helpers(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array[
    'private.closed_round_extras(uuid, uuid)',
    'private.round_result_view(uuid, uuid)'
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
    'public.resume_game(uuid)',
    'private.answer_view(uuid)',
    'private.round_view(uuid, boolean)',
    'private.hint_view(uuid, integer)',
    'private.game_view(uuid)',
    'private.free_filter_images(text[], text, public.image_kind)',
    'private.pick_image(uuid, uuid)',
    'private.build_daily_challenge(date)'
  ]) s
),
checks(section, item, ok, info) as (
  select '01 function', f.sig || ' exists', f.oid is not null, '' from rpcs f
  union all
  select '01 function', f.sig || ': SECURITY DEFINER, search_path empty, jsonb, not STRICT, owner postgres, '
         || case f.volatility when 'v' then 'VOLATILE' else 'STABLE' end,
         coalesce((select p.prosecdef and not p.proisstrict and p.prorettype = 'jsonb'::regtype
                          and p.provolatile = f.volatility and 'search_path=""' = any (p.proconfig)
                          and pg_get_userbyid(p.proowner) = 'postgres'
                   from pg_proc p where p.oid = f.oid), false), ''
  from rpcs f
  union all
  select '02 execute', f.sig || ': authenticated can execute',
         coalesce(has_function_privilege('authenticated', f.oid, 'EXECUTE'), false), ''
  from rpcs f
  union all
  select '02 execute', f.sig || ': ' || r.rolname || ' cannot execute',
         not coalesce(has_function_privilege(r.rolname, f.oid, 'EXECUTE'), false), ''
  from rpcs f cross join (values ('anon'), ('service_role')) r(rolname)
  union all
  select '02 execute', f.sig || ': PUBLIC has no EXECUTE',
         not exists (
           select 1 from pg_proc p
           cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
           where p.oid = f.oid and x.grantee = 0 and x.privilege_type = 'EXECUTE'), ''
  from rpcs f
  union all
  select '03 helpers', h.sig || ' exists, SECURITY DEFINER, search_path empty, STABLE',
         coalesce((select p.prosecdef and 'search_path=""' = any (p.proconfig) and p.provolatile = 's'
                   from pg_proc p where p.oid = h.oid), false), ''
  from helpers h
  union all
  select '03 helpers', h.sig || ': ' || r.rolname || ' cannot execute',
         not coalesce(has_function_privilege(r.rolname, h.oid, 'EXECUTE'), true), ''
  from helpers h cross join (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  union all
  select '03 helpers', h.sig || ': gate = own game (user_id = p_uid, p_uid not null) + guess row',
         coalesce((select p.prosrc ~* 'user_id\s*=\s*p_uid' and p.prosrc ~* 'p_uid\s+is\s+not\s+null'
                          and p.prosrc ~* 'public\.guesses'
                   from pg_proc p where p.oid = h.oid), false), ''
  from helpers h
  union all
  select '03 helpers', h.sig || ': no internal / secret fields',
         coalesce((select p.prosrc !~* '(ai_prompt|internal_title|theme_tags|source_name|image_uploads)'
                   from pg_proc p where p.oid = h.oid), false), ''
  from helpers h
  union all
  select '04 body', 'resume_game: ownership + status before any round data, no direct answer / hint / story read',
         coalesce((select p.prosrc ~* 'user_id\s*=\s*v_uid' and p.prosrc ~* 'game_not_found'
                          and position('game_not_found' in p.prosrc) < position('round_view' in p.prosrc)
                          and position('''abandoned''' in p.prosrc) < position('round_view' in p.prosrc)
                          and position('''completed''' in p.prosrc) < position('round_view' in p.prosrc)
                          and p.prosrc !~* '(image_answers|image_hints|story_|answer_view|closed_round_extras)'
                   from pg_proc p where p.oid = to_regprocedure('public.resume_game(uuid)')), false), ''
  union all
  select '04 body', 'submit_guess: hints / story only after the guess row is written',
         coalesce((select position('lock_owned_round' in p.prosrc) between 1 and position('closed_round_extras' in p.prosrc)
                          and position('insert into public.guesses' in p.prosrc) < position('closed_round_extras' in p.prosrc)
                          and position('close_round_timed_out' in p.prosrc) < position('closed_round_extras' in p.prosrc)
                   from pg_proc p
                   where p.oid = to_regprocedure('public.submit_guess(uuid, integer, double precision, double precision)')), false), ''
  union all
  select '04 body', 'get_game_summary: completed check before answers / stories, no secrets',
         coalesce((select p.prosrc ~* 'user_id\s*=\s*v_uid' and p.prosrc ~* 'status\s*<>\s*''completed'''
                          and position('game_not_finished' in p.prosrc) < position('image_answers' in p.prosrc)
                          and position('game_not_finished' in p.prosrc) < position('closed_round_extras' in p.prosrc)
                          and p.prosrc !~* '(ai_prompt|internal_title)'
                   from pg_proc p where p.oid = to_regprocedure('public.get_game_summary(uuid)')), false), ''
  union all
  select '05 player paths', pl.sig || ' does not read story / tags / source name / uploads itself',
         pl.oid is not null and coalesce((select p.prosrc !~* '(story_|theme_tags|source_name|image_uploads|admin_image_detail|admin_publish_problems)'
                                          from pg_proc p where p.oid = pl.oid), false), ''
  from player pl
  union all
  select '05 player paths', pl.sig || ' does not read image_hints (only hint_view / closed_round_extras)',
         pl.oid is not null and (pl.sig = 'private.hint_view(uuid, integer)'
           or coalesce((select p.prosrc !~* 'image_hints' from pg_proc p where p.oid = pl.oid), false)), ''
  from player pl
  union all
  select '06 client access', 'authenticated has no SELECT on ' || t.name,
         not has_table_privilege('authenticated', 'public.' || t.name, 'SELECT'), ''
  from (values ('images'), ('image_answers'), ('image_hints'),
               ('daily_challenges'), ('daily_challenge_images')) t(name)
  union all
  select '06 client access', 'anon has no privileges on ' || c.relname,
         not exists (
           select 1 from aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
           left join pg_roles g on g.oid = x.grantee
           where x.grantee = 0 or g.rolname = 'anon'),
         ''
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '07 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '08 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '09 rpc count', 'exactly 28 public functions executable by authenticated (A11.0a: + set_profile, check_nickname; A8.5: + 3)',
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
