-- A2.2 private schema and automatic profile creation.
--
-- The private schema holds trigger and helper functions that must never be
-- reachable through the Data API: it is not in the exposed schemas and no
-- client role (nor service_role) has USAGE on it. Every function in it is
-- SECURITY DEFINER (owner postgres), has an empty search_path, uses only
-- schema-qualified names and has EXECUTE revoked from everyone. Triggers still
-- fire: PostgreSQL checks EXECUTE on a trigger function only when the trigger
-- is created, not when it runs.

-- ---------------------------------------------------------------------------
-- private schema
-- ---------------------------------------------------------------------------
create schema private;

comment on schema private is
  'Internal trigger/helper functions. Not exposed through the Data API; no USAGE for client roles.';

revoke all on schema private from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Profile row for every new auth user (anonymous guests included).
-- display_name stays NULL, locale takes the column default ('tr').
-- Converting an anonymous user to a permanent one keeps the same auth.users id,
-- so no second row is needed.
-- ---------------------------------------------------------------------------
create function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

comment on function private.handle_new_user() is
  'AFTER INSERT trigger on auth.users: creates the public.profiles row. Not callable by anyone.';

revoke all on function private.handle_new_user() from public, anon, authenticated, service_role;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- Backfill: auth users created before this migration (dev project) get a profile too.
insert into public.profiles (user_id)
select u.id
from auth.users u
on conflict (user_id) do nothing;
