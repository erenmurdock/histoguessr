-- A2.1 games, game_era_filters, rounds, guesses.
-- All writes happen in Edge Functions (service_role); the score is computed
-- only on the server. RLS on, no policies, no client grants.

-- ---------------------------------------------------------------------------
-- games
-- ---------------------------------------------------------------------------
create table public.games (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (user_id) on delete cascade,
  mode public.game_mode not null,
  daily_date date references public.daily_challenges (challenge_date) on delete restrict,
  -- Free Play single-value filters; null = all. Era filter (multi): game_era_filters.
  filter_region_id text references public.regions (id) on delete restrict,
  filter_kind public.image_kind,
  -- Per-round time limit fixed at game start; null = untimed.
  round_time_limit_seconds smallint,
  status public.game_status not null default 'in_progress',
  total_score integer not null default 0,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint games_daily_date_matches_mode check ((mode = 'daily') = (daily_date is not null)),
  constraint games_filters_only_free
    check (mode = 'free' or (filter_region_id is null and filter_kind is null)),
  constraint games_time_limit_range
    check (round_time_limit_seconds is null or round_time_limit_seconds between 10 and 600),
  constraint games_total_score_range check (total_score between 0 and 50000),
  constraint games_finished_matches_status
    check ((status = 'in_progress') = (finished_at is null)),
  constraint games_finished_after_start check (finished_at is null or finished_at >= started_at)
);

comment on table public.games is
  'A 5-round game of one player: Daily Challenge (one per user per day) or Free Play.';

-- One Daily Challenge game per user per day.
create unique index games_one_daily_per_user_idx
  on public.games (user_id, daily_date)
  where mode = 'daily';
create index games_user_started_idx on public.games (user_id, started_at desc);

create trigger games_set_updated_at
  before update on public.games
  for each row execute function public.set_updated_at();

alter table public.games enable row level security;
revoke all on table public.games from public, anon, authenticated;
grant select, insert, update, delete on table public.games to service_role;

-- ---------------------------------------------------------------------------
-- game_era_filters: Free Play era filter (multi-select). No rows = all eras.
-- Rule "only free-mode games have rows" is cross-table: enforced in A2.2/A3.
-- ---------------------------------------------------------------------------
create table public.game_era_filters (
  game_id uuid not null references public.games (id) on delete cascade,
  era_id text not null references public.eras (id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint game_era_filters_pkey primary key (game_id, era_id)
);

comment on table public.game_era_filters is
  'Eras selected for a Free Play game; no rows means all eras.';

alter table public.game_era_filters enable row level security;
revoke all on table public.game_era_filters from public, anon, authenticated;
grant select, insert, update, delete on table public.game_era_filters to service_role;

-- ---------------------------------------------------------------------------
-- rounds
-- ---------------------------------------------------------------------------
create table public.rounds (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.games (id) on delete cascade,
  round_number smallint not null,
  -- Played images cannot be deleted (unpublish them instead).
  image_id uuid not null references public.images (id) on delete restrict,
  -- Hints handed out by the server in this round; copied to guesses.hints_used.
  -- The client's own claim is never trusted.
  hints_revealed smallint not null default 0,
  started_at timestamptz not null default now(),
  -- Last moment a guess is accepted; null = untimed.
  deadline_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint rounds_game_round_key unique (game_id, round_number),
  constraint rounds_game_image_key unique (game_id, image_id),
  constraint rounds_round_number_range check (round_number between 1 and 5),
  constraint rounds_hints_revealed_range check (hints_revealed between 0 and 3),
  constraint rounds_deadline_after_start check (deadline_at is null or deadline_at > started_at)
);

comment on table public.rounds is 'Rounds 1-5 of a game; each shows one image.';

create index rounds_image_id_idx on public.rounds (image_id);

create trigger rounds_set_updated_at
  before update on public.rounds
  for each row execute function public.set_updated_at();

alter table public.rounds enable row level security;
revoke all on table public.rounds from public, anon, authenticated;
grant select, insert, update, delete on table public.rounds to service_role;

-- ---------------------------------------------------------------------------
-- guesses: at most one per round (round_id is the primary key). Append-only.
-- ---------------------------------------------------------------------------
create table public.guesses (
  round_id uuid primary key references public.rounds (id) on delete cascade,
  guessed_year integer,
  guessed_lat double precision,
  guessed_lng double precision,
  hints_used smallint not null,
  year_score integer not null,
  location_score integer not null,
  -- 500 points per hint, never below 0 (CLAUDE.md scoring rules).
  round_score integer generated always as
    (greatest(0, year_score + location_score - 500 * hints_used)) stored,
  distance_km double precision,
  timed_out boolean not null default false,
  submitted_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint guesses_year_bounds
    check (guessed_year is null or guessed_year between -9999 and 2100),
  constraint guesses_lat_range check (guessed_lat is null or guessed_lat between -90 and 90),
  constraint guesses_lng_range check (guessed_lng is null or guessed_lng between -180 and 180),
  constraint guesses_coordinates_together check ((guessed_lat is null) = (guessed_lng is null)),
  constraint guesses_hints_used_range check (hints_used between 0 and 3),
  constraint guesses_year_score_range check (year_score between 0 and 5000),
  constraint guesses_location_score_range check (location_score between 0 and 5000),
  -- Half of Earth's circumference is ~20,038 km; this also rejects NaN.
  constraint guesses_distance_range
    check (distance_km is null or (distance_km >= 0 and distance_km <= 20040)),
  constraint guesses_distance_matches_coordinates
    check ((distance_km is null) = (guessed_lat is null)),
  -- A guess that did not time out must be complete.
  constraint guesses_complete_unless_timed_out
    check (timed_out or (guessed_year is not null and guessed_lat is not null)),
  -- No points for a missing part.
  constraint guesses_no_year_no_year_score check (guessed_year is not null or year_score = 0),
  constraint guesses_no_location_no_location_score
    check (guessed_lat is not null or location_score = 0)
);

comment on table public.guesses is
  'The single guess of a round with its server-computed scores.';

alter table public.guesses enable row level security;
revoke all on table public.guesses from public, anon, authenticated;
grant select, insert, update, delete on table public.guesses to service_role;
