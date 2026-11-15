-- A2.1 foundation: enum types, updated_at trigger helper, default privileges.
--
-- Security model for A2.1: every table has RLS enabled and NO policies, and
-- the client roles (anon, authenticated) have NO privileges on anything.
-- Only service_role (Edge Functions, A3) can read and write. Policies come in A2.2.

-- ---------------------------------------------------------------------------
-- Default privileges
-- ---------------------------------------------------------------------------
-- Objects that the postgres role creates in the public schema must never be
-- exposed to client roles automatically. The dashboard setting for this is
-- already off; these statements make that guarantee part of the migrations.
-- Every new table/function still gets explicit grants in its migration
-- (service_role included), see CLAUDE.md.
alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated;

-- Supabase's "Enable automatic RLS" option creates public.rls_auto_enable()
-- (an event trigger function, owner postgres) with the default PUBLIC EXECUTE.
-- Remove that exposure without dropping or changing the function, so the
-- automatic RLS keeps working. Does nothing if the function does not exist.
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Enum types
-- ---------------------------------------------------------------------------
create type public.image_kind as enum ('real', 'ai');
comment on type public.image_kind is 'real = archive photograph, ai = AI reconstruction.';

create type public.image_status as enum ('draft', 'review', 'published');
comment on type public.image_status is 'Editorial workflow of an image.';

create type public.game_mode as enum ('daily', 'free');
comment on type public.game_mode is 'daily = Daily Challenge, free = Free Play.';

create type public.game_status as enum ('in_progress', 'completed', 'abandoned');

create type public.app_role as enum ('admin');

create type public.app_locale as enum ('tr', 'en');

-- ---------------------------------------------------------------------------
-- updated_at trigger helper
-- ---------------------------------------------------------------------------
create function public.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

comment on function public.set_updated_at() is
  'BEFORE UPDATE trigger: sets updated_at to now(). Not callable by clients.';

revoke all on function public.set_updated_at() from public, anon, authenticated;
grant execute on function public.set_updated_at() to service_role;
