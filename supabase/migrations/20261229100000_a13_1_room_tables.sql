-- A13.1 part 1: tables of the room mode ("Arkadaşlarına karşı").
-- Plan: docs/design/a13_plan.md (binding).
--
--   * Everything lives in the private schema: RLS on, no policy, no privilege
--     for any client role (service_role included). Clients only see what the
--     room RPCs return.
--   * room_games, room_rounds, room_guesses and room_reactions stay empty until
--     A13.2 / A13.10; they are created now so the model is complete.
--   * Ready for duels: rooms.kind, max_players per row, code and owner nullable.
--   * The owner is a SEAT, not a user id: deleting an account then never has to
--     lock or update the room row (no lock-order inversion with the RPCs).
--   * A seat, a name and "one active room per person" are unique only while
--     the player is in the room (left_at is null).

do $$
begin
  if to_regprocedure('private.nickname_rule_problem(text)') is null
     or to_regprocedure('private.validate_free_filters(text[], text, text)') is null
     or to_regprocedure('private.guest_nickname()') is null then
    raise exception 'A13.1 needs the A3.2 and A11.0a migrations first';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- rooms
-- ---------------------------------------------------------------------------
create table private.rooms (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'party',
  code text,
  max_players smallint not null default 10,
  owner_seat smallint,
  -- Same meaning as in Free Play: null = all.
  filter_era_ids text[],
  filter_region_id text references public.regions (id) on delete restrict,
  filter_kind public.image_kind,
  round_time_limit_seconds smallint not null,
  phase text not null default 'lobby',
  phase_ends_at timestamptz,
  game_no smallint not null default 0,
  version integer not null default 1,
  join_counter integer not null default 0,
  channel_key text not null unique default encode(extensions.gen_random_bytes(16), 'hex'),
  created_at timestamptz not null default clock_timestamp(),
  last_activity_at timestamptz not null default clock_timestamp(),
  closed_at timestamptz,
  constraint rooms_kind_check check (kind in ('party', 'duel')),
  constraint rooms_code_format check (code is null or code ~ '^[ABCDEFGHJKMNPQRSTVWXYZ23456789]{6}$'),
  constraint rooms_party_has_code check (kind <> 'party' or code is not null),
  constraint rooms_max_players_range check (max_players between 2 and 10),
  constraint rooms_duel_two_players check (kind <> 'duel' or max_players = 2),
  constraint rooms_owner_seat_range check (owner_seat is null or owner_seat between 1 and 10),
  constraint rooms_era_ids_not_empty check (filter_era_ids is null or cardinality(filter_era_ids) > 0),
  constraint rooms_time_limit_check check (round_time_limit_seconds in (30, 60, 120)),
  constraint rooms_phase_check check (phase in ('lobby', 'countdown', 'playing', 'result', 'finished', 'closed')),
  constraint rooms_closed_matches_phase check ((phase = 'closed') = (closed_at is not null)),
  constraint rooms_counters_check check (game_no >= 0 and version >= 1 and join_counter >= 0),
  constraint rooms_channel_key_format check (channel_key ~ '^[0-9a-f]{32}$')
);

-- A closed room frees its code.
create unique index rooms_open_code_uidx on private.rooms (code) where closed_at is null;
create index rooms_closed_at_idx on private.rooms (closed_at);

comment on table private.rooms is
  'A13.1: a room of 2-10 players (kind party; duel later). version grows with every visible change; owner_seat points to room_players.seat (null = no owner). channel_key is secret until A13.7.';

-- ---------------------------------------------------------------------------
-- room_players
-- ---------------------------------------------------------------------------
create table private.room_players (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references private.rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (user_id) on delete cascade,
  seat smallint not null,
  join_no integer not null,
  display_name text not null,
  name_key text not null,
  avatar_id smallint not null,
  is_guest boolean not null,
  ready boolean not null default false,
  joined_at timestamptz not null,
  last_seen_at timestamptz not null,
  left_at timestamptz,
  left_reason text,
  constraint room_players_room_user_key unique (room_id, user_id),
  constraint room_players_seat_range check (seat between 1 and 10),
  constraint room_players_join_no_check check (join_no >= 1),
  constraint room_players_name_length check (char_length(display_name) between 1 and 30),
  constraint room_players_avatar_check check (avatar_id between 1 and 12),
  constraint room_players_left_reason_check check (left_reason in ('left', 'kicked', 'moved', 'closed')),
  constraint room_players_left_together check ((left_at is null) = (left_reason is null))
);

create unique index room_players_one_active_room_uidx on private.room_players (user_id) where left_at is null;
create unique index room_players_active_seat_uidx on private.room_players (room_id, seat) where left_at is null;
create unique index room_players_active_name_uidx on private.room_players (room_id, name_key) where left_at is null;
create index room_players_user_idx on private.room_players (user_id);

comment on table private.room_players is
  'A13.1: one row per person and room. left_at null = in the room. Name / avatar are the copy shown in this room. user_id never leaves the server: players are addressed by seat (+ join_no).';

-- ---------------------------------------------------------------------------
-- room_games, room_rounds, room_guesses (written from A13.2 on)
-- ---------------------------------------------------------------------------
create table private.room_games (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references private.rooms (id) on delete cascade,
  game_no smallint not null,
  started_at timestamptz not null,
  finished_at timestamptz,
  constraint room_games_room_no_key unique (room_id, game_no),
  constraint room_games_no_check check (game_no >= 1),
  constraint room_games_finished_after_start check (finished_at is null or finished_at >= started_at)
);

comment on table private.room_games is 'A13.1: the games played in a room, numbered from 1 (used from A13.2 on).';

create table private.room_rounds (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references private.room_games (id) on delete cascade,
  round_number smallint not null,
  image_id uuid not null references public.images (id) on delete restrict,
  -- All three null: chosen, not shown yet.
  started_at timestamptz,
  deadline_at timestamptz,
  closed_at timestamptz,
  constraint room_rounds_game_round_key unique (game_id, round_number),
  constraint room_rounds_game_image_key unique (game_id, image_id),
  constraint room_rounds_number_range check (round_number between 1 and 5),
  constraint room_rounds_started_has_deadline check ((started_at is null) = (deadline_at is null)),
  constraint room_rounds_deadline_after_start check (deadline_at is null or deadline_at > started_at),
  constraint room_rounds_closed_after_start
    check (closed_at is null or (started_at is not null and closed_at >= started_at))
);

create index room_rounds_image_id_idx on private.room_rounds (image_id);

comment on table private.room_rounds is
  'A13.1: the 5 rounds of a room game. SECRET: images of rounds not started yet must never be returned (used from A13.2 on).';

create table private.room_guesses (
  round_id uuid not null references private.room_rounds (id) on delete cascade,
  player_id uuid not null references private.room_players (id) on delete cascade,
  guessed_year integer,
  guessed_lat double precision,
  guessed_lng double precision,
  submitted_at timestamptz not null,
  timed_out boolean not null default false,
  -- Null until the round is closed: before that no score exists anywhere.
  year_score integer,
  location_score integer,
  round_score integer,
  distance_km double precision,
  constraint room_guesses_pkey primary key (round_id, player_id),
  constraint room_guesses_year_bounds check (guessed_year is null or guessed_year between -9999 and 2100),
  constraint room_guesses_lat_range check (guessed_lat is null or guessed_lat between -90 and 90),
  constraint room_guesses_lng_range check (guessed_lng is null or guessed_lng between -180 and 180),
  constraint room_guesses_complete_or_empty check (
    (guessed_year is null) = (guessed_lat is null) and (guessed_lat is null) = (guessed_lng is null)),
  constraint room_guesses_empty_is_timed_out check (timed_out = (guessed_year is null)),
  constraint room_guesses_scores_together check (
    (year_score is null) = (location_score is null) and (location_score is null) = (round_score is null)),
  constraint room_guesses_score_range check (
    year_score is null or (year_score between 0 and 5000 and location_score between 0 and 5000
                           and round_score = year_score + location_score)),
  constraint room_guesses_empty_no_score check (not timed_out or coalesce(round_score, 0) = 0),
  constraint room_guesses_distance_range
    check (distance_km is null or (distance_km >= 0 and distance_km <= 20040)),
  constraint room_guesses_distance_with_score check (
    (distance_km is not null) = (round_score is not null and guessed_lat is not null))
);

create index room_guesses_player_idx on private.room_guesses (player_id);

comment on table private.room_guesses is
  'A13.1: one guess per player and round. Scores stay null until the round is closed (used from A13.2 on).';

-- ---------------------------------------------------------------------------
-- room_reactions (written from A13.10 on)
-- ---------------------------------------------------------------------------
create table private.room_reactions (
  id bigint generated always as identity primary key,
  room_id uuid not null references private.rooms (id) on delete cascade,
  player_id uuid not null references private.room_players (id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default clock_timestamp(),
  constraint room_reactions_emoji_format check (emoji ~ '^[a-z][a-z0-9_]{1,23}$')
);

create index room_reactions_player_idx on private.room_reactions (player_id, created_at);
create index room_reactions_room_idx on private.room_reactions (room_id);

comment on table private.room_reactions is
  'A13.1: recent reactions (emoji CODE, not the character), for the rate limit (used from A13.10 on).';

-- ---------------------------------------------------------------------------
-- room_attempts: fixed-window counters per user
-- ---------------------------------------------------------------------------
create table private.room_attempts (
  user_id uuid not null references public.profiles (user_id) on delete cascade,
  kind text not null,
  window_start timestamptz not null,
  attempts integer not null,
  constraint room_attempts_pkey primary key (user_id, kind),
  constraint room_attempts_kind_check check (kind in ('code', 'create')),
  constraint room_attempts_count_check check (attempts >= 1)
);

comment on table private.room_attempts is
  'A13.1: wrong room codes (code) and created rooms (create) per user in the current fixed window.';

-- ---------------------------------------------------------------------------
-- RLS and privileges
-- ---------------------------------------------------------------------------
alter table private.rooms enable row level security;
alter table private.room_players enable row level security;
alter table private.room_games enable row level security;
alter table private.room_rounds enable row level security;
alter table private.room_guesses enable row level security;
alter table private.room_reactions enable row level security;
alter table private.room_attempts enable row level security;

revoke all on table private.rooms from public, anon, authenticated, service_role;
revoke all on table private.room_players from public, anon, authenticated, service_role;
revoke all on table private.room_games from public, anon, authenticated, service_role;
revoke all on table private.room_rounds from public, anon, authenticated, service_role;
revoke all on table private.room_guesses from public, anon, authenticated, service_role;
revoke all on table private.room_reactions from public, anon, authenticated, service_role;
revoke all on table private.room_attempts from public, anon, authenticated, service_role;
revoke all on sequence private.room_reactions_id_seq from public, anon, authenticated, service_role;
