-- A2.1 lookup tables: eras and regions (+ reference values).
-- Display names live in the Flutter l10n files (era_<id>, region_<id>), not here.
-- RLS on, no policies, no client grants (policies: A2.2).

-- ---------------------------------------------------------------------------
-- eras
-- ---------------------------------------------------------------------------
create table public.eras (
  id text primary key,
  sort_order smallint not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint eras_id_format check (id ~ '^[a-z][a-z0-9_]{1,31}$'),
  constraint eras_sort_order_key unique (sort_order)
);

comment on table public.eras is
  'Historical eras used to classify images and filter Free Play. Year spans: '
  'ancient 3000 BC-500, medieval 500-1500, early_modern 1500-1800, '
  'nineteenth_century 1800-1900, early_twentieth 1900-1950, modern 1950-today.';

create trigger eras_set_updated_at
  before update on public.eras
  for each row execute function public.set_updated_at();

alter table public.eras enable row level security;
revoke all on table public.eras from public, anon, authenticated;
grant select, insert, update, delete on table public.eras to service_role;

insert into public.eras (id, sort_order) values
  ('ancient', 1),
  ('medieval', 2),
  ('early_modern', 3),
  ('nineteenth_century', 4),
  ('early_twentieth', 5),
  ('modern', 6);

-- ---------------------------------------------------------------------------
-- regions
-- ---------------------------------------------------------------------------
create table public.regions (
  id text primary key,
  sort_order smallint not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint regions_id_format check (id ~ '^[a-z][a-z0-9_]{1,31}$'),
  constraint regions_sort_order_key unique (sort_order)
);

comment on table public.regions is
  'World regions used to classify images and filter Free Play. '
  'Images located in Turkey are always assigned to turkey, never to europe or middle_east.';

create trigger regions_set_updated_at
  before update on public.regions
  for each row execute function public.set_updated_at();

alter table public.regions enable row level security;
revoke all on table public.regions from public, anon, authenticated;
grant select, insert, update, delete on table public.regions to service_role;

insert into public.regions (id, sort_order) values
  ('turkey', 1),
  ('europe', 2),
  ('middle_east', 3),
  ('asia', 4),
  ('africa', 5),
  ('americas', 6),
  ('oceania', 7);
