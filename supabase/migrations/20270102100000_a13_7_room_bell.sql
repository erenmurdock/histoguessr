-- A13.7: the live bell of the rooms (Supabase Realtime, broadcast from the
-- database).
--
-- The bell only says "something changed": the message is {"v": <version>} and
-- nothing else. The state still comes only from public.get_room_state, and a
-- room works without any bell (it is asked every 2 seconds, as before).
--
--   * Who rings: only the database, at COMMIT, once per room and transaction
--     (deferred trigger on private.rooms). Clients have no right to send.
--   * Where: the private channel 'room:<channel_key>'. Only a player who is in
--     the room now may listen (policy on realtime.messages).
--   * Supabase checks that right when somebody JOINS a channel and keeps the
--     answer for the connection. So the key changes whenever a player goes.
--     The bell of that transaction still rings on the old key: the others hear
--     it, read the state and get the new name.
--   * Switch: private.room_bell_config.enabled, OFF after this migration.
--         update private.room_bell_config set enabled = true;   -- or false
--   * A bell that fails never undoes what happened in the room.
--
-- Nothing changes for existing clients: get_room_state(uuid, integer) and every
-- other RPC keep their signature and their answer.
-- NOTE: after db push this file must not be edited; changes go into new files.

-- ---------------------------------------------------------------------------
-- 0. Needed before anything is changed
-- ---------------------------------------------------------------------------
do $$
declare
  v_send regprocedure := to_regprocedure('realtime.send(jsonb, text, text, boolean)');
  v_messages regclass := to_regclass('realtime.messages');
begin
  if to_regprocedure('private.cleanup_rooms(integer, uuid[])') is null
     or to_regprocedure('private.room_remove_player(uuid, text, timestamp with time zone)') is null then
    raise exception 'A13.7 needs the A13.3 migrations first';
  end if;
  if current_user <> 'postgres' then
    raise exception 'A13.7 must be applied as postgres (is %): the bell is sent with the rights of this role', current_user;
  end if;
  if v_send is null or v_messages is null or to_regprocedure('realtime.topic()') is null then
    raise exception 'A13.7 needs Supabase Realtime with realtime.send(jsonb, text, text, boolean), realtime.topic() and realtime.messages';
  end if;
  if not has_schema_privilege('realtime', 'USAGE') or not has_function_privilege(v_send, 'EXECUTE')
     or not has_table_privilege(v_messages, 'INSERT') then
    raise exception 'A13.7: postgres can not send: schema realtime usage %, realtime.send execute %, realtime.messages insert %',
      has_schema_privilege('realtime', 'USAGE'), has_function_privilege(v_send, 'EXECUTE'), has_table_privilege(v_messages, 'INSERT');
  end if;
  if not (select r.rolbypassrls or r.rolsuper from pg_roles r where r.rolname = current_user) then
    raise exception 'A13.7: postgres does not bypass RLS, so realtime.messages would refuse the bell';
  end if;
  if not (select c.relrowsecurity from pg_class c where c.oid = v_messages) then
    raise exception 'A13.7: RLS is off on realtime.messages, so anybody could listen; nothing was changed';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 1. Switch and mark
-- ---------------------------------------------------------------------------
create table private.room_bell_config (
  only_row boolean primary key default true,
  enabled boolean not null default false,
  constraint room_bell_config_only_row check (only_row)
);
alter table private.room_bell_config enable row level security;
revoke all on table private.room_bell_config from public, anon, authenticated, service_role;
insert into private.room_bell_config (enabled) values (false);

comment on table private.room_bell_config is
  'A13.7: one row. enabled = false: nobody gets a channel name, nobody may listen, nothing is sent; rooms go on with the 2 second question.';

alter table private.rooms add column bell_version integer not null default 0;
comment on column private.rooms.bell_version is
  'A13.7: the last version a bell was rung for. Written only by private.room_ring; in no answer.';

-- ---------------------------------------------------------------------------
-- 2. Who may know the channel, who may listen
-- ---------------------------------------------------------------------------
create function private.room_bell_topic(p_room_id uuid, p_uid uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select 'room:' || r.channel_key
  from private.rooms r
  where r.id = p_room_id and r.closed_at is null
    and (select c.enabled from private.room_bell_config c)
    and exists (select 1 from private.room_players p where p.room_id = r.id and p.user_id = p_uid and p.left_at is null)
$$;

comment on function private.room_bell_topic(uuid, uuid) is
  'A13.7: the channel of a room, for somebody who is in it now; else null (also when the bell is off or the room is closed).';

-- Unknown, foreign, old and malformed names all give the same false.
create function private.room_can_listen(p_topic text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from private.rooms r
    join private.room_players p on p.room_id = r.id and p.left_at is null
    where p_topic ~ '^room:[0-9a-f]{32}$'
      and r.channel_key = substr(p_topic, 6) and r.closed_at is null
      and p.user_id = (select auth.uid())
      and (select c.enabled from private.room_bell_config c)
  )
$$;

comment on function private.room_can_listen(text) is
  'A13.7: used only by the policy room_bell_listen on realtime.messages. authenticated has EXECUTE (the policy runs with the rights of the listener) but no USAGE on schema private, so nobody can call it by name.';

create policy room_bell_listen on realtime.messages
for select to authenticated
using (extension = 'broadcast' and (select private.room_can_listen((select realtime.topic()))));
-- No INSERT policy and nothing for anon: clients can not send.

-- ---------------------------------------------------------------------------
-- 3. The bell
-- ---------------------------------------------------------------------------
-- Runs at COMMIT, once for every change of the version. Only the FIRST event
-- of a transaction rings:
--   * it reads the room as it is now, which at commit is the last version;
--   * it marks that version, so the other events of the transaction are silent;
--   * its OLD row is the one from before the transaction (the key never changes
--     without the version), so OLD.channel_key is the channel the players are
--     on, however often the key changed since.
-- The mark is written first and outside the block of the sending: a bell that
-- fails must not make a later event ring on the new channel, where nobody is.
create function private.room_ring()
returns trigger
language plpgsql
security definer
set search_path = ''
set lock_timeout = '500ms'
as $$
declare
  v_version integer;
begin
  begin
    if (select c.enabled from private.room_bell_config c) is not true then
      return null;
    end if;
    update private.rooms r set bell_version = r.version
    where r.id = new.id and r.bell_version <> r.version
    returning r.version into v_version;
    if not found then
      return null;
    end if;
  exception when others then
    return null;
  end;

  begin
    perform realtime.send(jsonb_build_object('v', v_version), 'room', 'room:' || old.channel_key, true);
  exception when others then
    null;
  end;
  return null;
end;
$$;

comment on function private.room_ring() is
  'A13.7: one bell per room and transaction, {"v": last version}, on the channel from before the transaction. Never raises.';

create constraint trigger rooms_ring
after update on private.rooms
deferrable initially deferred
for each row
when (old.version is distinct from new.version or old.channel_key is distinct from new.channel_key)
execute function private.room_ring();

-- ---------------------------------------------------------------------------
-- 4. Whoever goes takes the old key along
-- ---------------------------------------------------------------------------
-- As in A13.2; the only new line is channel_key.
create or replace function private.room_remove_player(p_player_id uuid, p_reason text, p_now timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_player private.room_players%rowtype;
  v_room private.rooms%rowtype;
  v_game_id uuid;
begin
  update private.room_players p
  set left_at = p_now, left_reason = p_reason, ready = false
  where p.id = p_player_id and p.left_at is null
  returning p.* into v_player;
  if not found then
    return;
  end if;

  select * into v_room from private.rooms r where r.id = v_player.room_id;
  select g.id into v_game_id from private.room_games g where g.room_id = v_room.id and g.game_no = v_room.game_no;
  if v_room.phase = 'countdown' then
    delete from private.room_game_players gp where gp.game_id = v_game_id and gp.player_id = v_player.id;
  elsif v_room.phase in ('playing', 'result') then
    update private.room_game_players gp set left_at = p_now
    where gp.game_id = v_game_id and gp.player_id = v_player.id;
  end if;

  if not exists (select 1 from private.room_players p where p.room_id = v_player.room_id and p.left_at is null) then
    perform private.room_close(v_player.room_id, p_now);
    return;
  end if;

  update private.rooms r
  set version = r.version + 1,
      last_activity_at = p_now,
      channel_key = encode(extensions.gen_random_bytes(16), 'hex'),
      owner_seat = case when r.owner_seat = v_player.seat
                        then private.room_heir(r.id, v_player.id, null, p_now) else r.owner_seat end
  where r.id = v_player.room_id;

  if v_room.phase = 'playing' then
    perform private.room_advance(v_player.room_id, null, p_now);
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. How a client learns the channel
-- ---------------------------------------------------------------------------
-- p_bell has NO default on purpose: a call with two arguments keeps reaching
-- the A13.1 function. The name is read after the state, so it is never older
-- than the version next to it.
create function public.get_room_state(p_room_id uuid, p_known_version integer, p_bell boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_state jsonb := public.get_room_state(p_room_id, p_known_version);
begin
  if p_bell and v_state->>'status' = 'ok' then
    v_state := v_state || jsonb_build_object('bell', private.room_bell_topic(p_room_id, auth.uid()));
  end if;
  return v_state;
end;
$$;

comment on function public.get_room_state(uuid, integer, boolean) is
  'A13.7 RPC: get_room_state(uuid, integer) plus "bell": the private channel to listen on, or null = no bell, keep asking every 2 seconds. Also in the small "unchanged" answer.';

-- ---------------------------------------------------------------------------
-- 6. Rights
-- ---------------------------------------------------------------------------
revoke all on function private.room_bell_topic(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_can_listen(text) from public, anon, authenticated, service_role;
revoke all on function private.room_ring() from public, anon, authenticated, service_role;
revoke all on function private.room_remove_player(uuid, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.get_room_state(uuid, integer, boolean) from public, anon, authenticated, service_role;

grant execute on function private.room_can_listen(text) to authenticated;
grant execute on function public.get_room_state(uuid, integer, boolean) to authenticated;
