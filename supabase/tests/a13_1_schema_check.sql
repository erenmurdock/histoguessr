-- A13.1 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the 8 room RPCs, the 7 private room tables, the unique rules, the
-- deletion chain and the surface A13.1 must not change (36 public RPCs in all,
-- 9 policies, RLS). Older checks that expect 28 RPCs show the red rows listed
-- in README, "A13.1 kuru deneme ve test sırası".

with
rpcs(sig, is_room) as (
  select s, s ~ '^public\.[a-z_]*room'
  from unnest(array[
    'public.count_free_game_images(text[], text, text)',
    'public.create_free_game(text[], text, text, integer)',
    'public.start_round(uuid)',
    'public.reveal_hint(uuid)',
    'public.submit_guess(uuid, integer, double precision, double precision)',
    'public.start_daily_game()',
    'public.get_daily_status()',
    'public.get_game_summary(uuid)',
    'public.create_merge_ticket()',
    'public.claim_merge_ticket(text)',
    'public.get_profile_overview()',
    'public.export_my_data()',
    'public.delete_my_account(text)',
    'public.get_admin_status()',
    'public.admin_list_images(integer, integer, text, text, text)',
    'public.admin_pool_stats()',
    'public.admin_get_image(uuid)',
    'public.admin_reserve_upload()',
    'public.admin_complete_upload(uuid, integer, integer, integer, integer, text)',
    'public.admin_create_image(uuid, jsonb)',
    'public.admin_update_image(uuid, integer, jsonb, uuid)',
    'public.admin_set_image_status(uuid, integer, text)',
    'public.resume_game(uuid)',
    'public.set_profile(text, integer)',
    'public.check_nickname(text)',
    'public.admin_delete_draft_images(uuid[])',
    'public.admin_list_file_removals()',
    'public.admin_finish_file_removals(text[])',
    'public.create_room(text[], text, text, integer, boolean)',
    'public.update_room_settings(uuid, text[], text, text, integer)',
    'public.join_room(text, boolean)',
    'public.set_room_identity(uuid, text, integer)',
    'public.set_room_ready(uuid, boolean)',
    'public.kick_room_player(uuid, integer, integer)',
    'public.leave_room(uuid)',
    'public.get_room_state(uuid, integer)'
  ]) s
),
tabs(name) as (
  select unnest(array['rooms', 'room_players', 'room_games', 'room_rounds', 'room_guesses', 'room_reactions', 'room_attempts'])
),
authfns as (
  select p.oid
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d
                    where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
),
roles(rolname) as (values ('anon'), ('authenticated'), ('service_role')),
fks as (
  select con.conrelid, con.confrelid, con.confdeltype
  from pg_constraint con
  where con.contype = 'f' and con.conrelid in (select to_regclass('private.' || name) from tabs)
),
checks(section, item, ok, info) as (
  select '01 rpc', sig || ' exists, open to authenticated only',
         to_regprocedure(sig) is not null
           and to_regprocedure(sig)::oid in (select oid from authfns)
           and not has_function_privilege('anon', to_regprocedure(sig), 'EXECUTE')
           and not has_function_privilege('service_role', to_regprocedure(sig), 'EXECUTE'), ''
  from rpcs
  union all
  select '01 rpc', 'exactly 36 public functions executable by authenticated',
         (select count(*) from authfns) = 36, (select count(*)::text from authfns)
  union all
  select '02 room rpc', r.sig || ': security definer, search_path empty, owner postgres, jsonb, not strict, volatile',
         coalesce((select p.prosecdef and coalesce('search_path=""' = any (p.proconfig), false)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.prorettype = 'jsonb'::regtype
                     and not p.proisstrict and p.provolatile = 'v'
                   from pg_proc p where p.oid = to_regprocedure(r.sig)), false), ''
  from rpcs r where r.is_room
  union all
  select '03 private', 'schema private closed to client roles',
         not exists (select 1 from roles where has_schema_privilege(rolname, 'private', 'USAGE')), ''
  union all
  select '03 private', 'every private function: security definer, search_path empty, EXECUTE only for the owner',
         not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'private'
                       and (not p.prosecdef or not coalesce('search_path=""' = any (p.proconfig), false)
                            or exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
                                       where x.grantee <> p.proowner))), ''
  union all
  select '03 private', '27 room helpers', count(*) = 27, count(*)::text
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'private' and p.proname like 'room\_%'
  union all
  select '04 table', 'private.' || t.name || ': RLS on, no policy',
         coalesce((select c.relrowsecurity from pg_class c where c.oid = to_regclass('private.' || t.name)), false)
           and not exists (select 1 from pg_policies where schemaname = 'private' and tablename = t.name), ''
  from tabs t
  union all
  select '04 table', 'private.' || t.name || ': no privilege for ' || r.rolname,
         to_regclass('private.' || t.name) is not null
           and not has_table_privilege(r.rolname, to_regclass('private.' || t.name),
                                       'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'), ''
  from tabs t cross join roles r
  union all
  select '05 unique', v.item,
         exists (select 1 from pg_indexes i where i.schemaname = 'private' and i.indexname = v.name
                 and i.indexdef like 'CREATE UNIQUE INDEX%' || v.tail), ''
  from (values
    ('one active room per person', 'room_players_one_active_room_uidx', '(user_id) WHERE (left_at IS NULL)'),
    ('one person per seat', 'room_players_active_seat_uidx', '(room_id, seat) WHERE (left_at IS NULL)'),
    ('one person per name', 'room_players_active_name_uidx', '(room_id, name_key) WHERE (left_at IS NULL)'),
    ('one open room per code', 'rooms_open_code_uidx', '(code) WHERE (closed_at IS NULL)'),
    ('one guess per round and player', 'room_guesses_pkey', '(round_id, player_id)')
  ) v(item, name, tail)
  union all
  select '06 chain', f.conrelid::regclass::text || ' -> ' || f.confrelid::regclass::text,
         f.confdeltype = (case when f.confrelid in ('public.images'::regclass, 'public.regions'::regclass)
                               then 'r' else 'c' end)::"char", 'confdeltype=' || f.confdeltype::text
  from fks f
  union all
  select '06 chain', '11 foreign keys', (select count(*) from fks) = 11, (select count(*)::text from fks)
  union all
  select '07 numbers', v.fn || ' contains ' || v.txt,
         exists (select 1 from pg_proc p where p.proname = v.fn and p.pronamespace = to_regnamespace('private')
                 and position(v.txt in p.prosrc) > 0), ''
  from (values
    ('room_connected_window', '25 seconds'), ('room_seen_interval', '5 seconds'), ('room_lobby_idle', '30 minutes'),
    ('room_max_age', '6 hours'), ('room_owner_grace', '5 minutes'), ('room_owner_grace', '60 seconds'),
    ('room_attempt_window', '10 minutes'), ('room_attempt_window', '1 hour'), ('room_attempt_limit', 'select 10')
  ) v(fn, txt)
  union all
  select '08 unchanged', 'exactly 9 policies in public, none in private',
         (select count(*) from pg_policies where schemaname = 'public') = 9
           and not exists (select 1 from pg_policies where schemaname = 'private'), ''
  union all
  select '08 unchanged', 'RLS on every public table',
         not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                     where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity), ''
  union all
  select '08 unchanged', 'anon has no privilege on any public table',
         not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
                     where n.nspname = 'public' and c.relkind in ('r', 'p')
                       and has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')), ''
)
select '00 SUMMARY' as section,
       count(*) filter (where ok is not true) || ' problem(s) in ' || count(*) || ' checks' as item,
       count(*) filter (where ok is not true) = 0 as ok,
       '' as info
from checks
union all
select section, item, ok, info from checks
order by 1, 2;
