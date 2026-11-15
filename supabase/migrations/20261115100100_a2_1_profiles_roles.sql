-- A2.1 profiles and user roles.
-- RLS on, no policies, no client grants (policies: A2.2).

-- ---------------------------------------------------------------------------
-- profiles: one row per auth user; no personal data beyond display name.
-- ---------------------------------------------------------------------------
create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  locale public.app_locale not null default 'tr',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_display_name_check check (
    display_name is null
    or (display_name = btrim(display_name) and char_length(display_name) between 2 and 30)
  )
);

comment on table public.profiles is
  'Public player profile, one per auth user (deleted with the user). Guests have a null display name.';

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;
revoke all on table public.profiles from public, anon, authenticated;
grant select, insert, update, delete on table public.profiles to service_role;

-- ---------------------------------------------------------------------------
-- user_roles: privileged roles kept outside profiles so that a user can never
-- grant themselves admin by editing their own profile. Insert/delete only.
-- ---------------------------------------------------------------------------
create table public.user_roles (
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.app_role not null,
  granted_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  constraint user_roles_pkey primary key (user_id, role)
);

comment on table public.user_roles is
  'Privileged roles (admin). Separate from profiles; clients will never get write access.';

alter table public.user_roles enable row level security;
revoke all on table public.user_roles from public, anon, authenticated;
grant select, insert, update, delete on table public.user_roles to service_role;
