-- A13.7 schema check (READ-ONLY: only SELECT statements, changes nothing; the
-- clean-up is NOT called).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: everything a13_3_schema_check.sql looks at (with the numbers of now),
-- plus the bell (row 13). Rows 12 and 14 are information only; 14 says whether
-- the bell is on. Needs pg_cron (cron.job); without it the script fails with "relation
-- cron.job does not exist": the A13.3 cron migration was not applied.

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
    'public.get_room_state(uuid, integer)',
    'public.get_room_state(uuid, integer, boolean)',
    'public.start_room(uuid)',
    'public.submit_room_guess(uuid, integer, integer, double precision, double precision)',
    'public.skip_room_result(uuid, integer)',
    'public.reopen_room(uuid)'
  ]) s
),
tabs(name) as (
  select unnest(array['rooms', 'room_players', 'room_games', 'room_rounds', 'room_guesses', 'room_reactions', 'room_attempts',
                      'room_game_players', 'room_bell_config'])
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
  select '01 rpc', 'exactly 41 public functions executable by authenticated',
         (select count(*) from authfns) = 41, (select count(*)::text from authfns)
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
  select '03 private', 'every private function: security definer, search_path empty, EXECUTE only for the owner (room_can_listen: + authenticated)',
         not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'private'
                       and (not p.prosecdef or not coalesce('search_path=""' = any (p.proconfig), false)
                            or exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
                                       where x.grantee <> p.proowner
                                         and not (p.oid = to_regprocedure('private.room_can_listen(text)') and x.grantee = 'authenticated'::regrole)))), ''
  union all
  select '03 private', '55 room helpers', count(*) = 55, count(*)::text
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
    ('one guess per round and player', 'room_guesses_pkey', '(round_id, player_id)'),
    ('one place per seat and game', 'room_game_players_pkey', '(game_id, seat)'),
    ('one place per player and game', 'room_game_players_player_key', '(game_id, player_id)')
  ) v(item, name, tail)
  union all
  select '06 chain', f.conrelid::regclass::text || ' -> ' || f.confrelid::regclass::text,
         f.confdeltype = (case when f.confrelid in ('public.images'::regclass, 'public.regions'::regclass)
                               then 'r'
                               when f.conrelid = to_regclass('private.room_game_players')
                                    and f.confrelid = to_regclass('private.room_players') then 'n'
                               else 'c' end)::"char", 'confdeltype=' || f.confdeltype::text
  from fks f
  union all
  select '06 chain', '13 foreign keys', (select count(*) from fks) = 13, (select count(*)::text from fks)
  union all
  select '07 numbers', v.fn || ' contains ' || v.txt,
         exists (select 1 from pg_proc p where p.proname = v.fn and p.pronamespace = to_regnamespace('private')
                 and position(v.txt in p.prosrc) > 0), ''
  from (values
    ('room_connected_window', '25 seconds'), ('room_seen_interval', '5 seconds'), ('room_lobby_idle', '30 minutes'),
    ('room_max_age', '6 hours'), ('room_owner_grace', '5 minutes'), ('room_owner_grace', '60 seconds'),
    ('room_attempt_window', '10 minutes'), ('room_attempt_window', '1 hour'), ('room_attempt_limit', 'select 10'),
    ('room_countdown', '''3 seconds'''), ('room_load_time', '''3 seconds'''), ('room_guess_grace', '''2 seconds'''),
    ('room_result_time', '10 seconds'), ('room_skip_after', '''5 seconds'''), ('room_finished_time', '15 minutes')
  ) v(fn, txt)
  union all
  select '07 numbers', 'longest game: 228 / 378 / 678 s for 30 / 60 / 120 s rounds',
         private.room_longest_game(30) = interval '228 seconds' and private.room_longest_game(60) = interval '378 seconds'
           and private.room_longest_game(120) = interval '678 seconds', ''
  union all
  select '09 game', v.item, exists (select 1 from pg_proc p where p.oid = to_regprocedure(v.sig) and p.prosrc ~ v.rx), v.sig
  from (values
    ('photo only from a started round', 'private.room_round_image(uuid)', 'rr\.started_at is not null'),
    ('answer and scores only from a closed round', 'private.room_round_result(uuid, boolean)', 'rr\.closed_at is not null'),
    ('ranking only from closed rounds', 'private.room_standings(uuid, integer)', 'rr\.closed_at is not null'),
    ('story only from a finished game', 'private.room_round_story(uuid)', 'g\.finished_at is not null'),
    ('scores by the shared formula', 'private.room_close_round(uuid, uuid, timestamp with time zone)', 'private\.score_round_with_scale\('),
    ('a guess answers only accepted', 'public.submit_room_guess(uuid, integer, integer, double precision, double precision)',
     'return jsonb_build_object\(''accepted'', true\);')
  ) v(item, sig, rx)
  union all
  select '09 game', 'no answer is read outside the 3 closed-round functions', count(*) = 0, coalesce(string_agg(p.proname, ', '), '')
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private') and p.proname ~ 'room' and p.prosrc ~* '(image_answers|answer_view)'
    and p.proname not in ('room_close_round', 'room_round_result', 'room_round_story')
  union all
  select '09 game', 'no open round has a score (stored rows)', not exists (
    select 1 from private.room_guesses gu join private.room_rounds rr on rr.id = gu.round_id
    where rr.closed_at is null and (gu.round_score is not null or gu.distance_km is not null)), ''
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
  union all
  select '10 links', v.item, exists (select 1 from pg_attribute a where a.attrelid = v.tab::regclass and a.attname = v.col and not a.attisdropped
                                     and a.attnotnull = v.nn and format_type(a.atttypid, a.atttypmod) = v.typ), v.tab || '.' || v.col
  from (values
    ('games.is_room, not null', 'public.games', 'is_room', true, 'boolean'),
    ('settings of a game: eras', 'private.room_games', 'filter_era_ids', false, 'text[]'),
    ('settings of a game: region', 'private.room_games', 'filter_region_id', false, 'text'),
    ('settings of a game: kind', 'private.room_games', 'filter_kind', false, 'image_kind'),
    ('settings of a game: time', 'private.room_games', 'round_time_limit_seconds', false, 'smallint'),
    ('who has a copy', 'private.room_game_players', 'copied_at', false, 'timestamp with time zone')
  ) v(item, tab, col, nn, typ)
  union all
  select '10 links', 'is_room only on a finished Free Play game (CHECK)',
         exists (select 1 from pg_constraint c where c.conrelid = 'public.games'::regclass and c.conname = 'games_is_room_finished_free' and c.convalidated), ''
  union all
  select '10 links', v.item, exists (select 1 from pg_proc p where p.oid = to_regprocedure(v.sig) and p.prosrc ~ v.rx), v.sig
  from (values
    ('copy when the game finishes', 'private.room_step(uuid, timestamp with time zone)', 'private\.room_copy_results\('),
    ('copy when everybody left on the last result', 'private.room_close(uuid, timestamp with time zone)', 'private\.room_copy_results\('),
    ('no copy for who left before the end', 'private.room_copies_due(uuid)', 'gp\.left_at > last\.closed_at'),
    ('no copy without a real guess', 'private.room_copies_due(uuid)', 'not gu\.timed_out'),
    ('no second copy', 'private.room_copies_due(uuid)', 'gp\.copied_at is null'),
    ('a game keeps its settings', 'private.room_start_game(uuid, timestamp with time zone)', 'filter_era_ids'),
    ('profile: is_room', 'public.get_profile_overview()', '''is_room'''),
    ('export: is_room', 'public.export_my_data()', '''is_room'''),
    ('a deleted account leaves the room first', 'private.delete_account_cascade(uuid, boolean)', 'private\.room_remove_player\('),
    ('a guest in a room is active', 'private.guest_last_activity(uuid)', 'private\.room_players'),
    ('activity is looked at again before deleting', 'private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamp with time zone)',
     'private\.guest_last_activity\(r\.uid\) >= v_cutoff'),
    ('a photo of an open room is in use', 'private.image_in_use(uuid)', 'private\.room_rounds')
  ) v(item, sig, rx)
  union all
  select '10 links', 'every copy is complete (stored rows): 5 rounds, 5 guesses, the total is their sum', count(*) = 0, count(*)::text
  from public.games g
  where g.is_room
    and not (select count(*) = 5 and count(gs.round_id) = 5 and sum(gs.round_score) = g.total_score
             from public.rounds ro left join public.guesses gs on gs.round_id = ro.id where ro.game_id = g.id)
  union all
  select '11 clean-up', 'closed rooms are kept for 12 hours', private.room_closed_retention() = interval '12 hours', private.room_closed_retention()::text
  union all
  select '11 clean-up', 'private.cleanup_rooms: lock_timeout 2 s, only skip locked',
         coalesce((select 'lock_timeout=2s' = any (p.proconfig) and p.prosrc !~* 'for update(?! skip locked)'
                   from pg_proc p where p.oid = to_regprocedure('private.cleanup_rooms(integer, uuid[])')), false), ''
  union all
  select '11 clean-up', 'one job histoguessr-room-cleanup: every 5 minutes, active, postgres, this database',
         count(*) = 1 and bool_and(j.schedule = '*/5 * * * *' and j.command = 'select private.cleanup_rooms(100)' and j.active
                                   and j.username = 'postgres' and j.database = current_database()),
         coalesce(string_agg(concat_ws(' | ', j.schedule, j.command, j.active, j.username, j.database), '; '), 'no job')
  from cron.job j where j.jobname = 'histoguessr-room-cleanup'
  union all
  select '11 clean-up', 'the guest clean-up job is still there, no other histoguessr job',
         array_agg(j.jobname::text order by j.jobname) = array['histoguessr-guest-cleanup', 'histoguessr-room-cleanup'],
         coalesce(string_agg(j.jobname, ', ' order by j.jobname), '')
  from cron.job j where j.jobname like 'histoguessr-%'
  union all
  select '13 bell', v.item, v.ok, v.info
  from (
    select 'one policy on realtime.messages: listening to broadcast, authenticated, through room_can_listen; none to send' as item,
           count(*) = 1 and bool_and(p.policyname = 'room_bell_listen' and p.cmd = 'SELECT' and p.roles = array['authenticated']::name[]
             and p.qual ~ 'broadcast' and p.qual ~ 'room_can_listen') as ok,
           coalesce(string_agg(p.policyname || ' ' || p.cmd, ', '), 'none') as info
    from pg_policies p where p.schemaname = 'realtime' and p.tablename = 'messages'
    union all
    select 'RLS on realtime.messages', (select c.relrowsecurity from pg_class c where c.oid = to_regclass('realtime.messages')), ''
    union all
    select 'postgres may send (realtime.send, insert, past RLS)',
           has_schema_privilege('postgres', 'realtime', 'USAGE')
             and has_function_privilege('postgres', to_regprocedure('realtime.send(jsonb, text, text, boolean)'), 'EXECUTE')
             and has_table_privilege('postgres', to_regclass('realtime.messages'), 'INSERT')
             and (select r.rolbypassrls or r.rolsuper from pg_roles r where r.rolname = 'postgres'), ''
    union all
    select 'authenticated may run the check of the policy, anon not',
           has_function_privilege('authenticated', to_regprocedure('private.room_can_listen(text)'), 'EXECUTE')
             and not has_function_privilege('anon', to_regprocedure('private.room_can_listen(text)'), 'EXECUTE'), ''
    union all
    select 'trigger rooms_ring: enabled, at commit',
           exists (select 1 from pg_trigger t where t.tgrelid = to_regclass('private.rooms') and t.tgname = 'rooms_ring'
                   and t.tgenabled = 'O' and t.tgdeferrable and t.tginitdeferred and t.tgfoid = to_regprocedure('private.room_ring()')), ''
    union all
    select 'the message is only the version, on the key from before',
           exists (select 1 from pg_proc p where p.oid = to_regprocedure('private.room_ring()')
                   and position('realtime.send(jsonb_build_object(''v'', v_version), ''room'', ''room:'' || old.channel_key, true)' in p.prosrc) > 0), ''
    union all
    select 'whoever goes: a new key',
           exists (select 1 from pg_proc p where p.oid = to_regprocedure('private.room_remove_player(uuid, text, timestamp with time zone)')
                   and p.prosrc ~ 'channel_key = encode\('), ''
    union all
    select 'the key is read in 4 functions only', count(*) = 4 and bool_and(p.proname in ('room_bell_topic', 'room_can_listen', 'room_ring', 'room_remove_player')),
           coalesce(string_agg(p.proname, ', ' order by p.proname), '')
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and p.prosrc ~ 'channel_key'
    union all
    select 'exactly one switch row', (select count(*) = 1 from private.room_bell_config), ''
  ) v
  union all
  select '14 info', 'the bell is ' || coalesce((select case when c.enabled then 'ON' else 'OFF' end from private.room_bell_config c), 'missing'), true, ''
  union all
  select '12 info', 'rooms: open / closed / closed for more than 24 h (0 when the job runs)', true,
         count(*) filter (where r.closed_at is null) || ' / ' || count(*) filter (where r.closed_at is not null) || ' / '
           || count(*) filter (where r.closed_at < now() - interval '24 hours')
  from private.rooms r
  union all
  select '12 info', 'problems written down by the clean-up in the last 7 days', true, count(*)::text
  from private.admin_audit a where a.action = 'room_cleanup.problem' and a.created_at > now() - interval '7 days'
)
select '00 SUMMARY' as section,
       count(*) filter (where ok is not true) || ' problem(s) in ' || count(*) || ' checks' as item,
       count(*) filter (where ok is not true) = 0 as ok,
       '' as info
from checks
union all
select section, item, ok, info from checks
order by 1, 2;
