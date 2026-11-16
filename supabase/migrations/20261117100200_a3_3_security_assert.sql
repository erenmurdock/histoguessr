-- A3.3 security assertion. Fails the migration (and therefore the push) if the
-- Daily Challenge RPCs, the daily helpers or the client-facing surface are not
-- exactly as intended. Read-only checks.
--
-- Expected state after A3.3:
--   * the 7 public RPCs (5 from A3.2 + start_daily_game, get_daily_status) exist
--     with exactly these signatures, return jsonb, are SECURITY DEFINER with
--     search_path = '', owned by postgres, not STRICT
--   * EXECUTE on them: owner + authenticated only (no PUBLIC, anon,
--     service_role), also effectively
--   * every other non-extension function in public stays closed to
--     PUBLIC/anon/authenticated
--   * private: every function SECURITY DEFINER, search_path = '', EXECUTE only
--     for the owner; schema closed to PUBLIC/anon/authenticated/service_role
--   * scoring functions and regions.scoring_scale_km as after A3.2
--   * daily date: Europe/Istanbul boundaries (20:59:59Z / 21:00:00Z), next-day
--     start, 120 s round limit
--   * function bodies: lock paths (FOR UPDATE / FOR NO KEY UPDATE / advisory
--     lock), daily branch in pick_image, today's daily exclusion in
--     free_filter_images, hints_disabled in reveal_hint, try_ensure_daily_challenge
--     in count/create/pick, Istanbul date in the unpublish rule
--   * games_one_daily_per_user_idx exists
--   * table privileges and policies for clients unchanged since A2.2
--
-- NOTE: runs only once. Later parts add their own assertion migration; do not
-- edit this file.

do $$
declare
  problems text[] := '{}';
  r record;
  v_fn regprocedure;
  v_sig text;
  c_rpcs constant text[] := array[
    'public.count_free_game_images(text[], text, text)',
    'public.create_free_game(text[], text, text, integer)',
    'public.start_round(uuid)',
    'public.reveal_hint(uuid)',
    'public.submit_guess(uuid, integer, double precision, double precision)',
    'public.start_daily_game()',
    'public.get_daily_status()'
  ];
  v_rpc_oids oid[];
begin
  -- Compare by oid: regprocedure::text depends on search_path and spacing.
  select coalesce(array_agg(to_regprocedure(s)::oid) filter (where to_regprocedure(s) is not null), '{}')
  into v_rpc_oids
  from unnest(c_rpcs) s;

  -- 1. RPCs: properties and exact EXECUTE set
  foreach v_sig in array c_rpcs
  loop
    v_fn := to_regprocedure(v_sig);
    if v_fn is null then
      problems := problems || format('missing RPC %s', v_sig);
      continue;
    end if;

    for r in
      select p.prosecdef, p.proconfig, p.proisstrict, p.prorettype::regtype::text as rettype,
             pg_get_userbyid(p.proowner)::text as owner
      from pg_proc p
      where p.oid = v_fn
    loop
      if not r.prosecdef then
        problems := problems || format('%s must be SECURITY DEFINER', v_sig);
      end if;
      if not coalesce('search_path=""' = any (r.proconfig), false) then
        problems := problems || format('%s must have search_path = '''' (config=%s)', v_sig, r.proconfig);
      end if;
      if r.proisstrict then
        problems := problems || format('%s must not be STRICT', v_sig);
      end if;
      if r.rettype <> 'jsonb' then
        problems := problems || format('%s must return jsonb (returns %s)', v_sig, r.rettype);
      end if;
      if r.owner <> 'postgres' then
        problems := problems || format('%s must be owned by postgres (owner %s)', v_sig, r.owner);
      end if;
    end loop;

    -- Explicit ACL: grantees other than the owner must be exactly {authenticated}.
    for r in
      select coalesce(g.rolname::text, 'PUBLIC') as grantee
      from pg_proc p
      cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
      left join pg_roles g on g.oid = x.grantee
      where p.oid = v_fn
        and x.privilege_type = 'EXECUTE'
        and x.grantee <> p.proowner
        and coalesce(g.rolname::text, 'PUBLIC') <> 'authenticated'
    loop
      problems := problems || format('%s can execute %s', r.grantee, v_sig);
    end loop;

    if not has_function_privilege('authenticated', v_fn, 'EXECUTE') then
      problems := problems || format('authenticated cannot execute %s', v_sig);
    end if;
    for r in
      select rolname from (values ('anon'), ('service_role')) v(rolname)
      where has_function_privilege(rolname, v_fn, 'EXECUTE')
    loop
      problems := problems || format('%s effectively has EXECUTE on %s', r.rolname, v_sig);
    end loop;
  end loop;

  -- 2. Other functions in public: not executable by PUBLIC/anon/authenticated
  for r in
    select p.oid::regprocedure::text as fn, coalesce(g.rolname, 'PUBLIC') as grantee
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
    left join pg_roles g on g.oid = x.grantee
    where n.nspname = 'public'
      and x.privilege_type = 'EXECUTE'
      and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
      and p.oid <> all (v_rpc_oids)
      and not exists (
        select 1 from pg_depend d
        where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'
      )
  loop
    problems := problems || format('%s can execute %s', r.grantee, r.fn);
  end loop;

  -- 3. private schema and its functions
  if to_regnamespace('private') is null then
    problems := problems || 'schema private is missing'::text;
  else
    for r in
      select rolname from (values ('anon'), ('authenticated'), ('service_role')) v(rolname)
      where has_schema_privilege(rolname, 'private', 'USAGE')
         or has_schema_privilege(rolname, 'private', 'CREATE')
    loop
      problems := problems || format('%s can use schema private', r.rolname);
    end loop;

    for r in
      select x.privilege_type
      from pg_namespace n
      cross join lateral aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) x
      where n.nspname = 'private' and x.grantee = 0
    loop
      problems := problems || format('PUBLIC has %s on schema private', r.privilege_type);
    end loop;

    for r in
      select p.oid::regprocedure::text as fn, coalesce(g.rolname, 'PUBLIC') as grantee
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
      left join pg_roles g on g.oid = x.grantee
      where n.nspname = 'private'
        and x.privilege_type = 'EXECUTE'
        and x.grantee <> p.proowner
    loop
      problems := problems || format('%s can execute %s', r.grantee, r.fn);
    end loop;

    for r in
      select p.oid::regprocedure::text as fn, p.prosecdef, p.proconfig
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'private'
        and (not p.prosecdef or not coalesce('search_path=""' = any (p.proconfig), false))
    loop
      problems := problems || format('%s must be SECURITY DEFINER with search_path = '''' (secdef=%s, config=%s)',
                                     r.fn, r.prosecdef, r.proconfig);
    end loop;

    for r in
      select p.oid::regprocedure::text as fn, v.rolname
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      cross join (values ('anon'), ('authenticated'), ('service_role')) v(rolname)
      where n.nspname = 'private'
        and has_function_privilege(v.rolname, p.oid, 'EXECUTE')
    loop
      problems := problems || format('%s effectively has EXECUTE on %s', r.rolname, r.fn);
    end loop;
  end if;

  -- 4. Scoring functions
  foreach v_sig in array array[
    'private.score_round(integer, integer, double precision, double precision, double precision, '
      || 'integer, double precision, double precision, integer)',
    'private.score_round_with_scale(integer, integer, double precision, double precision, double precision, '
      || 'integer, double precision, double precision, integer, double precision)',
    'private.world_scoring_scale_km()'
  ]
  loop
    v_fn := to_regprocedure(v_sig);
    if v_fn is null then
      problems := problems || format('missing function %s', v_sig);
      continue;
    end if;
    for r in select p.provolatile, p.proisstrict from pg_proc p where p.oid = v_fn
    loop
      if r.provolatile <> 'i' then
        problems := problems || format('%s must be IMMUTABLE (provolatile=%s)', v_sig, r.provolatile);
      end if;
      if r.proisstrict then
        problems := problems || format('%s must not be STRICT', v_sig);
      end if;
    end loop;
  end loop;

  if (select private.world_scoring_scale_km()) is distinct from 1500::double precision then
    problems := problems || 'private.world_scoring_scale_km() must return 1500'::text;
  end if;

  -- 5. Lock paths use FOR UPDATE
  foreach v_sig in array array['private.lock_owned_round(uuid, uuid)', 'public.start_round(uuid)']
  loop
    v_fn := to_regprocedure(v_sig);
    if v_fn is not null
       and not exists (select 1 from pg_proc p where p.oid = v_fn and p.prosrc ~* 'for\s+update')
    then
      problems := problems || format('%s must lock with FOR UPDATE', v_sig);
    end if;
  end loop;
  if to_regprocedure('private.lock_owned_round(uuid, uuid)') is null then
    problems := problems || 'missing function private.lock_owned_round(uuid, uuid)'::text;
  end if;

  -- 6. regions.scoring_scale_km
  if not exists (
    select 1 from pg_attribute a
    where a.attrelid = 'public.regions'::regclass and a.attname = 'scoring_scale_km'
      and a.attnotnull and not a.attisdropped
      and a.atttypid = 'double precision'::regtype
  ) then
    problems := problems || 'public.regions.scoring_scale_km missing, nullable or not double precision'::text;
  end if;
  if not exists (
    select 1 from pg_constraint c
    where c.conrelid = 'public.regions'::regclass and c.conname = 'regions_scoring_scale_km_range'
      and c.contype = 'c' and c.convalidated
  ) then
    problems := problems || 'constraint regions_scoring_scale_km_range missing'::text;
  end if;

  -- 7. Client table privileges: exactly the A2.2 set (A3.2 adds none)
  for r in
    with expected(relname, grantee, privilege_type) as (
      values
        ('profiles', 'authenticated', 'SELECT'),
        ('user_roles', 'authenticated', 'SELECT'),
        ('eras', 'authenticated', 'SELECT'),
        ('regions', 'authenticated', 'SELECT'),
        ('games', 'authenticated', 'SELECT'),
        ('game_era_filters', 'authenticated', 'SELECT'),
        ('rounds', 'authenticated', 'SELECT'),
        ('guesses', 'authenticated', 'SELECT')
    ),
    actual as (
      select c.relname::text as relname, coalesce(g.rolname::text, 'PUBLIC') as grantee,
             x.privilege_type::text as privilege_type
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      cross join lateral aclexplode(
        coalesce(c.relacl, acldefault(case when c.relkind = 'S' then 's' else 'r' end::"char", c.relowner))
      ) x
      left join pg_roles g on g.oid = x.grantee
      where n.nspname = 'public'
        and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
        and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
    )
    select coalesce(e.relname, a.relname) as relname,
           coalesce(e.grantee, a.grantee) as grantee,
           coalesce(e.privilege_type, a.privilege_type) as privilege_type,
           a.relname is not null as is_present
    from expected e
    full join actual a
      on a.relname = e.relname and a.grantee = e.grantee and a.privilege_type = e.privilege_type
    where e.relname is null or a.relname is null
  loop
    if r.is_present then
      problems := problems || format('%s has unexpected %s on %s', r.grantee, r.privilege_type, r.relname);
    else
      problems := problems || format('%s lacks %s on %s', r.grantee, r.privilege_type, r.relname);
    end if;
  end loop;

  -- Column privileges: still only profiles.display_name / profiles.locale UPDATE
  for r in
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
      and not (c.relname = 'profiles' and a.attname in ('display_name', 'locale')
               and g.rolname = 'authenticated' and x.privilege_type = 'UPDATE')
  loop
    problems := problems || format('%s has unexpected %s on column %s.%s',
                                   r.grantee, r.privilege_type, r.relname, r.attname);
  end loop;

  -- 8. Policies: still exactly the 9 A2.2 policies
  for r in
    with expected(tablename, policyname) as (
      values
        ('profiles', 'profiles_select_own'),
        ('profiles', 'profiles_update_own'),
        ('user_roles', 'user_roles_select_own'),
        ('eras', 'eras_select_all'),
        ('regions', 'regions_select_all'),
        ('games', 'games_select_own'),
        ('game_era_filters', 'game_era_filters_select_own'),
        ('rounds', 'rounds_select_own'),
        ('guesses', 'guesses_select_own')
    ),
    actual as (
      select p.tablename::text as tablename, p.policyname::text as policyname
      from pg_policies p
      where p.schemaname = 'public'
    )
    select coalesce(e.tablename, a.tablename) as tablename,
           coalesce(e.policyname, a.policyname) as policyname,
           a.policyname is not null as is_present
    from expected e
    full join actual a on a.tablename = e.tablename and a.policyname = e.policyname
    where e.policyname is null or a.policyname is null
  loop
    if r.is_present then
      problems := problems || format('unexpected policy %s on %s', r.policyname, r.tablename);
    else
      problems := problems || format('missing policy %s on %s', r.policyname, r.tablename);
    end if;
  end loop;

  -- 9. RLS still enabled everywhere
  for r in
    select c.relname
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity
  loop
    problems := problems || format('RLS disabled on %s', r.relname);
  end loop;

  -- 10. Daily date and constants
  if to_regprocedure('private.daily_date_at(timestamptz)') is null
     or to_regprocedure('private.daily_next_start(date)') is null
     or to_regprocedure('private.daily_round_time_limit_seconds()') is null
     or to_regprocedure('private.build_daily_challenge(date)') is null
     or to_regprocedure('private.ensure_daily_challenge(date)') is null
     or to_regprocedure('private.try_ensure_daily_challenge(date)') is null
  then
    problems := problems || 'a private daily function is missing'::text;
  else
    if private.daily_date_at(timestamptz '2026-11-16 20:59:59+00') is distinct from date '2026-11-16'
       or private.daily_date_at(timestamptz '2026-11-16 21:00:00+00') is distinct from date '2026-11-17'
       or private.daily_date_at(timestamptz '2026-07-01 20:59:59+00') is distinct from date '2026-07-01'
       or private.daily_date_at(timestamptz '2026-07-01 21:00:00+00') is distinct from date '2026-07-02'
    then
      problems := problems || 'private.daily_date_at does not follow Europe/Istanbul'::text;
    end if;
    if private.daily_next_start(date '2026-11-16') is distinct from timestamptz '2026-11-16 21:00:00+00' then
      problems := problems || 'private.daily_next_start must be the next Istanbul midnight'::text;
    end if;
    if private.daily_round_time_limit_seconds() is distinct from 120 then
      problems := problems || 'private.daily_round_time_limit_seconds() must return 120'::text;
    end if;
  end if;

  -- 11. Function bodies (lock paths and rules)
  for r in
    select * from (values
      ('public.start_daily_game()', 'for\s+no\s+key\s+update', 'must lock the profile row'),
      ('public.start_daily_game()', 'ensure_daily_challenge', 'must ensure the day''s set'),
      ('private.build_daily_challenge(date)', 'pg_advisory_xact_lock', 'must take the per-date advisory lock'),
      ('private.pick_image(uuid, uuid)', 'daily_challenge_images', 'must have the daily branch'),
      ('private.pick_image(uuid, uuid)', 'try_ensure_daily_challenge', 'must fix the day''s set before a Free Play pick'),
      ('private.free_filter_images(text[], text, public.image_kind)', 'daily_challenge_images', 'must exclude today''s daily images'),
      ('private.free_filter_images(text[], text, public.image_kind)', 'daily_date_at', 'must use the Istanbul date'),
      ('public.count_free_game_images(text[], text, text)', 'try_ensure_daily_challenge', 'must fix the day''s set'),
      ('public.create_free_game(text[], text, text, integer)', 'try_ensure_daily_challenge', 'must fix the day''s set'),
      ('public.reveal_hint(uuid)', 'hints_disabled', 'must reject daily rounds'),
      ('private.round_view(uuid, boolean)', 'mode\s*=\s*''daily''', 'must report hints_available 0 for daily rounds'),
      ('private.images_check_daily_unpublish()', 'daily_date_at', 'must use the Istanbul date')
    ) v(sig, pattern, what)
  loop
    v_fn := to_regprocedure(r.sig);
    if v_fn is null then
      problems := problems || format('missing function %s', r.sig);
    elsif not exists (select 1 from pg_proc p where p.oid = v_fn and p.prosrc ~* r.pattern) then
      problems := problems || format('%s %s', r.sig, r.what);
    end if;
  end loop;

  -- 12. One daily game per user per day
  if not exists (
    select 1 from pg_indexes i
    where i.schemaname = 'public' and i.tablename = 'games'
      and i.indexname = 'games_one_daily_per_user_idx'
      and i.indexdef ilike '%unique%'
  ) then
    problems := problems || 'unique index games_one_daily_per_user_idx missing'::text;
  end if;

  if cardinality(problems) > 0 then
    raise exception 'A3.3 security assertion failed: %', array_to_string(problems, '; ');
  end if;

  raise notice 'A3.3 security assertion passed.';
end;
$$;
