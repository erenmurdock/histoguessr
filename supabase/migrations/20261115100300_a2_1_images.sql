-- A2.1 images, image_answers (secret), image_hints (secret).
-- The client never reads these tables directly; Edge Functions (service_role)
-- hand out the image URL when a round starts and reveal answers only after
-- the guess. RLS on, no policies, no client grants.

-- ---------------------------------------------------------------------------
-- images: what is shown to the player + editorial data. No answer data here.
-- ---------------------------------------------------------------------------
create table public.images (
  id uuid primary key default gen_random_uuid(),
  kind public.image_kind not null,
  status public.image_status not null default 'draft',
  era_id text not null references public.eras (id) on delete restrict,
  region_id text not null references public.regions (id) on delete restrict,
  country_code char(2) not null,
  storage_key text not null,
  width integer not null,
  height integer not null,
  internal_title text not null,
  -- Historical accuracy review of AI images (clothing, architecture, objects/writing).
  ai_check_clothing boolean not null default false,
  ai_check_architecture boolean not null default false,
  ai_check_objects_text boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Target of the composite FK from image_answers (copies kind for CHECKs).
  constraint images_id_kind_key unique (id, kind),
  constraint images_storage_key_key unique (storage_key),
  -- Anonymous object key: 32 random hex chars + extension. A readable name
  -- (date, place) cannot be stored.
  constraint images_storage_key_format
    check (storage_key ~ '^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$'),
  -- ISO 3166-1 alpha-2, upper case.
  constraint images_country_code_format check (country_code ~ '^[A-Z]{2}$'),
  constraint images_dimensions_positive check (width > 0 and height > 0),
  constraint images_internal_title_length
    check (char_length(btrim(internal_title)) between 1 and 200),
  -- AI review flags only make sense on AI images.
  constraint images_ai_checks_only_for_ai check (
    kind = 'ai'
    or not (ai_check_clothing or ai_check_architecture or ai_check_objects_text)
  ),
  -- An AI image cannot be published before all three checks are ticked.
  constraint images_ai_published_requires_checks check (
    status <> 'published'
    or kind = 'real'
    or (ai_check_clothing and ai_check_architecture and ai_check_objects_text)
  )
);

comment on table public.images is
  'Game images (archive photos and AI reconstructions). Answers are in image_answers. Never client-readable.';
comment on column public.images.internal_title is 'Admin-only working title. May reveal the answer.';

create index images_published_filter_idx
  on public.images (era_id, region_id, kind)
  where status = 'published';
create index images_status_idx on public.images (status);

create trigger images_set_updated_at
  before update on public.images
  for each row execute function public.set_updated_at();

alter table public.images enable row level security;
revoke all on table public.images from public, anon, authenticated;
grant select, insert, update, delete on table public.images to service_role;

-- ---------------------------------------------------------------------------
-- image_answers: the correct answer and everything that could reveal it.
-- ---------------------------------------------------------------------------
create table public.image_answers (
  image_id uuid primary key,
  -- Copied from images through the composite FK (kept in sync by ON UPDATE
  -- CASCADE) so the kind-dependent rules below are plain CHECK constraints.
  kind public.image_kind not null,
  -- Astronomical year numbering: 1 BC = 0, 500 BC = -499.
  year_min integer not null,
  year_max integer not null,
  lat double precision not null,
  lng double precision not null,
  acceptance_radius_km double precision not null,
  location_label_tr text not null,
  location_label_en text not null,
  result_title_tr text not null,
  result_title_en text not null,
  -- Attribution (required for real photos).
  source_url text,
  author text,
  license text,
  -- AI generation metadata (required for AI images; prompts usually reveal the answer).
  ai_model text,
  ai_prompt text,
  ai_generated_on date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint image_answers_image_fkey foreign key (image_id, kind)
    references public.images (id, kind) on update cascade on delete cascade,
  constraint image_answers_year_order check (year_min <= year_max),
  constraint image_answers_year_bounds check (year_min >= -9999 and year_max <= 2100),
  constraint image_answers_lat_range check (lat between -90 and 90),
  constraint image_answers_lng_range check (lng between -180 and 180),
  constraint image_answers_radius_range
    check (acceptance_radius_km > 0 and acceptance_radius_km <= 5000),
  constraint image_answers_location_label_tr_length
    check (char_length(btrim(location_label_tr)) between 1 and 200),
  constraint image_answers_location_label_en_length
    check (char_length(btrim(location_label_en)) between 1 and 200),
  constraint image_answers_result_title_tr_length
    check (char_length(btrim(result_title_tr)) between 1 and 200),
  constraint image_answers_result_title_en_length
    check (char_length(btrim(result_title_en)) between 1 and 200),
  constraint image_answers_source_url_format
    check (source_url is null or source_url ~ '^https?://\S+$'),
  constraint image_answers_author_length
    check (author is null or char_length(btrim(author)) between 1 and 300),
  constraint image_answers_license_length
    check (license is null or char_length(btrim(license)) between 1 and 100),
  constraint image_answers_ai_model_length
    check (ai_model is null or char_length(btrim(ai_model)) between 1 and 100),
  constraint image_answers_ai_prompt_length
    check (ai_prompt is null or char_length(btrim(ai_prompt)) between 1 and 4000),
  -- Real photos must carry source, author and license.
  constraint image_answers_real_requires_attribution check (
    kind <> 'real'
    or (source_url is not null and author is not null and license is not null)
  ),
  -- AI images must carry model, prompt and generation date.
  constraint image_answers_ai_requires_metadata check (
    kind <> 'ai'
    or (ai_model is not null and ai_prompt is not null and ai_generated_on is not null)
  ),
  -- Real photos have no AI metadata.
  constraint image_answers_real_has_no_ai_metadata check (
    kind <> 'real'
    or (ai_model is null and ai_prompt is null and ai_generated_on is null)
  )
);

comment on table public.image_answers is
  'SECRET. Correct year range, location and attribution of an image. Only service_role may read it.';

create trigger image_answers_set_updated_at
  before update on public.image_answers
  for each row execute function public.set_updated_at();

alter table public.image_answers enable row level security;
revoke all on table public.image_answers from public, anon, authenticated;
grant select, insert, update, delete on table public.image_answers to service_role;

-- ---------------------------------------------------------------------------
-- image_hints: up to three hint cards per image, revealed one by one.
-- ---------------------------------------------------------------------------
create table public.image_hints (
  image_id uuid not null references public.image_answers (image_id) on delete cascade,
  position smallint not null,
  title_tr text not null,
  title_en text not null,
  body_tr text not null,
  body_en text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint image_hints_pkey primary key (image_id, position),
  constraint image_hints_position_range check (position between 1 and 3),
  constraint image_hints_title_tr_length check (char_length(btrim(title_tr)) between 1 and 80),
  constraint image_hints_title_en_length check (char_length(btrim(title_en)) between 1 and 80),
  constraint image_hints_body_tr_length check (char_length(btrim(body_tr)) between 1 and 500),
  constraint image_hints_body_en_length check (char_length(btrim(body_en)) between 1 and 500)
);

comment on table public.image_hints is
  'SECRET. Hint cards 1-3 of an image; each costs 500 points when revealed.';

create trigger image_hints_set_updated_at
  before update on public.image_hints
  for each row execute function public.set_updated_at();

alter table public.image_hints enable row level security;
revoke all on table public.image_hints from public, anon, authenticated;
grant select, insert, update, delete on table public.image_hints to service_role;
