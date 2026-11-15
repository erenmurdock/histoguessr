-- A2.1 Daily Challenge: one row per date, five ordered images.
-- RLS on, no policies, no client grants (policies: A2.2).

create table public.daily_challenges (
  challenge_date date primary key,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.daily_challenges is
  'One Daily Challenge per calendar date; the same five images for every player.';

create trigger daily_challenges_set_updated_at
  before update on public.daily_challenges
  for each row execute function public.set_updated_at();

alter table public.daily_challenges enable row level security;
revoke all on table public.daily_challenges from public, anon, authenticated;
grant select, insert, update, delete on table public.daily_challenges to service_role;

create table public.daily_challenge_images (
  challenge_date date not null
    references public.daily_challenges (challenge_date) on delete cascade,
  position smallint not null,
  image_id uuid not null references public.images (id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint daily_challenge_images_pkey primary key (challenge_date, position),
  -- The same image cannot appear twice on the same day.
  constraint daily_challenge_images_date_image_key unique (challenge_date, image_id),
  constraint daily_challenge_images_position_range check (position between 1 and 5)
);

comment on table public.daily_challenge_images is
  'Images 1-5 of a Daily Challenge, in order. Exactly-five / published checks: A2.2/A3.';

create index daily_challenge_images_image_id_idx on public.daily_challenge_images (image_id);

create trigger daily_challenge_images_set_updated_at
  before update on public.daily_challenge_images
  for each row execute function public.set_updated_at();

alter table public.daily_challenge_images enable row level security;
revoke all on table public.daily_challenge_images from public, anon, authenticated;
grant select, insert, update, delete on table public.daily_challenge_images to service_role;
