-- A11.0a nickname + avatar (before launch).
--
--   * profiles.display_name stays the ONE name column. New columns:
--       avatar_id        1-12, random by default (also for existing rows)
--       nickname_key     uniqueness key, written only by set_profile; null for
--                        names nobody has chosen yet (guest auto names, old
--                        names); unique where not null
--       nickname_set_at  first time the account chose / confirmed its name;
--                        null => the client shows the one-time setup screen
--   * Rules live in private functions (single source):
--       nickname_clean   trim spaces, collapse runs of spaces
--       nickname_problem 3-20 chars, only A-Z a-z 0-9, Turkish letters,
--                        a-/i-/u-circumflex, space _ . -, at least one letter
--       nickname_key     case + Turkish folding (I/İ/ı -> i, ç->c, ğ->g, ...)
--       nickname_filter_key  key + leet (0 1 3 4 5 @ -> o i e a s a), no
--                        separators; compared with private.nickname_blocklist
--         contains: anywhere in the filter key of the whole name
--         exact:    the whole name, each separator-split part (digit-only
--                   parts skipped), and each of those without trailing digits
--       reserved and offensive terms both answer nickname_reserved.
--   * Writes: the client may no longer UPDATE display_name (column privilege
--     revoked); public.set_profile is the only writer. A guest cannot call it.
--     Name changes: at most 3 counted changes in 30 days; the first choice and
--     a change of letter case / Turkish spelling only (same key) do not count.
--     The profile row lock (FOR NO KEY UPDATE) serialises one user's calls;
--     the unique index closes races between users (nickname_taken).
--   * public.check_nickname answers availability + reason code only, for
--     permanent accounts, at most 60 calls per 10 minutes.
--   * New accounts (guest or not) get an automatic 'Kâşif' + 4 digits name;
--     existing null names are back-filled WITHOUT touching updated_at (the
--     A10.6 guest clean-up reads it); the back-fill checks itself and writes one
--     system audit row (counts and checksums only).
--   * profiles_update_own no longer looks at display_name (guests now have a
--     name, and display_name is not client-writable any more).
--   * Public RPCs: 23 + set_profile + check_nickname = 25.

do $$
begin
  if to_regprocedure('private.write_system_audit(text, jsonb)') is null then
    raise exception 'A11.0a needs the A10.6 migrations first (private.write_system_audit is missing)';
  end if;
  if to_regprocedure('private.require_permanent_uid()') is null
     or to_regprocedure('private.raise_error(text, text)') is null then
    raise exception 'A11.0a needs the A3.2 / A7.3 helpers (raise_error, require_permanent_uid)';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 1. Pure name functions
-- ---------------------------------------------------------------------------
create function private.nickname_clean(p_name text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select regexp_replace(btrim(p_name, ' '), ' {2,}', ' ', 'g')
$$;

comment on function private.nickname_clean(text) is
  'A11.0a: display form of a nickname (spaces trimmed, runs of spaces collapsed).';

create function private.nickname_problem(p_clean text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select case
    when p_clean is null then 'nickname_invalid'
    when char_length(p_clean) < 3 or char_length(p_clean) > 20 then 'nickname_invalid'
    when p_clean !~ '^[A-Za-z0-9ÇĞİÖŞÜçğıöşüÂÎÛâîû _.-]+$' then 'nickname_invalid'
    when p_clean !~ '[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû]' then 'nickname_invalid'
    else null
  end
$$;

comment on function private.nickname_problem(text) is
  'A11.0a: nickname_invalid when a cleaned name breaks the format rules, else null.';

create function private.nickname_key(p_name text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select translate(
    p_name,
    'ABCDEFGHIJKLMNOPQRSTUVWXYZÇĞİÖŞÜÂÎÛçğıöşüâîû',
    'abcdefghijklmnopqrstuvwxyzcgiosuaiucgiosuaiu')
$$;

comment on function private.nickname_key(text) is
  'A11.0a: uniqueness key of a nickname (lower case, I/İ/ı -> i, Turkish letters folded; separators kept). Collation independent.';

create function private.nickname_filter_key(p_name text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select regexp_replace(translate(private.nickname_key(p_name), '01345@', 'oieasa'), '[ _.-]', '', 'g')
$$;

comment on function private.nickname_filter_key(text) is
  'A11.0a: block-list comparison form (nickname_key + leet 0 1 3 4 5 @ -> o i e a s a, separators removed).';

create function private.nickname_exact_candidates(p_clean text)
returns text[]
language plpgsql
immutable
security definer
set search_path = ''
as $$
declare
  v_key text := private.nickname_key(p_clean);
  v_bases text[];
  v_part text;
  v_cut text;
  v_out text[] := '{}';
begin
  if v_key is null then
    return v_out;
  end if;
  v_bases := array[v_key];
  foreach v_part in array regexp_split_to_array(v_key, '[ _.-]+')
  loop
    if v_part <> '' and v_part !~ '^[0-9]+$' then
      v_bases := v_bases || v_part;
    end if;
  end loop;

  foreach v_part in array v_bases
  loop
    v_out := v_out || private.nickname_filter_key(v_part);
    -- trailing digits removed BEFORE the leet step ("amk123" -> "amk")
    v_cut := regexp_replace(v_part, '[0-9]+$', '');
    if v_cut <> v_part and v_cut ~ '[^0-9 _.-]' then
      v_out := v_out || private.nickname_filter_key(v_cut);
    end if;
  end loop;

  return array(select distinct c from unnest(v_out) c where c <> '' order by c);
end;
$$;

comment on function private.nickname_exact_candidates(text) is
  'A11.0a: filter keys an EXACT block-list term is compared with: whole name, each separator-split part (digit-only parts skipped), each without trailing digits.';

-- ---------------------------------------------------------------------------
-- 2. Block list (private, admin extends it with SQL)
-- ---------------------------------------------------------------------------
create table private.nickname_blocklist (
  term text primary key,
  kind text not null,
  match text not null,
  created_at timestamptz not null default now(),
  constraint nickname_blocklist_kind_check check (kind in ('reserved', 'offensive')),
  constraint nickname_blocklist_match_check check (match in ('exact', 'contains')),
  constraint nickname_blocklist_term_check check (
    char_length(term) between 2 and 40 and term = private.nickname_filter_key(term))
);

comment on table private.nickname_blocklist is
  'A11.0a: reserved / offensive nickname terms in filter-key form. Add with: insert into private.nickname_blocklist (term, kind, match) values (private.nickname_filter_key(''word''), ''offensive'', ''exact''). Never sent to a client.';

alter table private.nickname_blocklist enable row level security;
revoke all on table private.nickname_blocklist from public, anon, authenticated, service_role;

insert into private.nickname_blocklist (term, kind, match)
select private.nickname_filter_key(v.term), v.kind, v.match
from (values
  -- reserved
  ('histoguessr', 'reserved', 'contains'),
  ('histoguesser', 'reserved', 'contains'),
  ('moderator', 'reserved', 'contains'),
  ('administrator', 'reserved', 'contains'),
  ('yonetici', 'reserved', 'contains'),
  ('admin', 'reserved', 'exact'),
  ('mod', 'reserved', 'exact'),
  ('yonetim', 'reserved', 'exact'),
  ('yetkili', 'reserved', 'exact'),
  ('destek', 'reserved', 'exact'),
  ('support', 'reserved', 'exact'),
  ('system', 'reserved', 'exact'),
  ('sistem', 'reserved', 'exact'),
  ('staff', 'reserved', 'exact'),
  ('official', 'reserved', 'exact'),
  ('resmi', 'reserved', 'exact'),
  ('root', 'reserved', 'exact'),
  ('null', 'reserved', 'exact'),
  ('anonymous', 'reserved', 'exact'),
  ('misafir', 'reserved', 'exact'),
  ('guest', 'reserved', 'exact'),
  -- offensive, Turkish
  ('orospu', 'offensive', 'contains'),
  ('oruspu', 'offensive', 'contains'),
  ('siktir', 'offensive', 'contains'),
  ('sikerim', 'offensive', 'contains'),
  ('sikeyim', 'offensive', 'contains'),
  ('amcik', 'offensive', 'contains'),
  ('pezevenk', 'offensive', 'contains'),
  ('gotveren', 'offensive', 'contains'),
  ('dalyarak', 'offensive', 'contains'),
  ('yavsak', 'offensive', 'contains'),
  ('surtuk', 'offensive', 'contains'),
  ('serefsiz', 'offensive', 'contains'),
  ('gerizekali', 'offensive', 'contains'),
  ('kancik', 'offensive', 'contains'),
  ('dangalak', 'offensive', 'contains'),
  ('amk', 'offensive', 'exact'),
  ('sik', 'offensive', 'exact'),
  ('sikik', 'offensive', 'exact'),
  ('yarrak', 'offensive', 'exact'),
  ('yarak', 'offensive', 'exact'),
  ('pic', 'offensive', 'exact'),
  ('gavat', 'offensive', 'exact'),
  ('kahpe', 'offensive', 'exact'),
  ('got', 'offensive', 'exact'),
  ('ibne', 'offensive', 'exact'),
  ('ipne', 'offensive', 'exact'),
  ('pust', 'offensive', 'exact'),
  ('salak', 'offensive', 'exact'),
  ('aptal', 'offensive', 'exact'),
  ('mal', 'offensive', 'exact'),
  ('anani', 'offensive', 'exact'),
  ('godos', 'offensive', 'exact'),
  ('kevase', 'offensive', 'exact'),
  -- offensive, English
  ('fuck', 'offensive', 'contains'),
  ('bitch', 'offensive', 'contains'),
  ('nigga', 'offensive', 'contains'),
  ('hitler', 'offensive', 'contains'),
  ('fucker', 'offensive', 'contains'),
  ('fucking', 'offensive', 'contains'),
  ('bullshit', 'offensive', 'contains'),
  ('asshole', 'offensive', 'contains'),
  ('nigger', 'offensive', 'contains'),
  ('faggot', 'offensive', 'contains'),
  ('wanker', 'offensive', 'contains'),
  ('shit', 'offensive', 'exact'),
  ('cunt', 'offensive', 'exact'),
  ('dick', 'offensive', 'exact'),
  ('cock', 'offensive', 'exact'),
  ('pussy', 'offensive', 'exact'),
  ('whore', 'offensive', 'exact'),
  ('slut', 'offensive', 'exact'),
  ('retard', 'offensive', 'exact'),
  ('rapist', 'offensive', 'exact'),
  ('nazi', 'offensive', 'exact'),
  ('porn', 'offensive', 'exact'),
  ('porno', 'offensive', 'exact')
) as v(term, kind, match);

create function private.nickname_block_kind(p_clean text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select b.kind
  from private.nickname_blocklist b
  where (b.match = 'contains' and position(b.term in private.nickname_filter_key(p_clean)) > 0)
     or (b.match = 'exact' and b.term = any (private.nickname_exact_candidates(p_clean)))
  order by b.kind = 'offensive' desc, b.term
  limit 1
$$;

comment on function private.nickname_block_kind(text) is
  'A11.0a: reserved / offensive when a cleaned name hits the block list, else null.';

-- The rule check used by set_profile and check_nickname: format first, then
-- the block list. Both block kinds answer the same code.
create function private.nickname_rule_problem(p_clean text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    private.nickname_problem(p_clean),
    case when private.nickname_block_kind(p_clean) is not null then 'nickname_reserved' end)
$$;

comment on function private.nickname_rule_problem(text) is
  'A11.0a: nickname_invalid / nickname_reserved / null for a cleaned name (no uniqueness, no rate limit).';

-- ---------------------------------------------------------------------------
-- 3. profiles: avatar, uniqueness key, setup marker
-- ---------------------------------------------------------------------------
-- ALTER fires no trigger: updated_at is not touched. The volatile default
-- gives every existing row its own random avatar.
alter table public.profiles
  add column avatar_id smallint not null default (1 + floor(random() * 12))::smallint,
  add column nickname_key text,
  add column nickname_set_at timestamptz,
  add constraint profiles_avatar_id_check check (avatar_id between 1 and 12),
  -- (No CHECK calls a private function: a CHECK runs with the CALLER's
  -- privileges and would break the client's own locale update.)
  add constraint profiles_nickname_set_check check (
    nickname_key is null or nickname_set_at is not null);

create unique index profiles_nickname_key_uidx
  on public.profiles (nickname_key)
  where nickname_key is not null;

comment on column public.profiles.avatar_id is 'A11.0a: chosen avatar 1-12 (images live in the client).';
comment on column public.profiles.nickname_key is
  'A11.0a: uniqueness key of a CHOSEN nickname (private.nickname_key); null for automatic / old names. Written only by set_profile.';
comment on column public.profiles.nickname_set_at is
  'A11.0a: when the account first chose / confirmed its nickname; null => one-time setup screen.';

-- Change log for the rate limit (no names stored).
create table private.nickname_changes (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  changed_at timestamptz not null default now(),
  counted boolean not null
);

create index nickname_changes_user_idx on private.nickname_changes (user_id, changed_at);

comment on table private.nickname_changes is
  'A11.0a: one row per nickname write; counted = it uses one of the 3 changes per 30 days. No names.';

alter table private.nickname_changes enable row level security;
revoke all on table private.nickname_changes from public, anon, authenticated, service_role;

-- check_nickname fixed-window counter.
create table private.nickname_check_counters (
  user_id uuid primary key references auth.users (id) on delete cascade,
  window_start timestamptz not null,
  checks integer not null
);

comment on table private.nickname_check_counters is
  'A11.0a: check_nickname calls per user in the current 10 minute window.';

alter table private.nickname_check_counters enable row level security;
revoke all on table private.nickname_check_counters from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 4. Automatic guest name and the back-fill
-- ---------------------------------------------------------------------------
create function private.guest_nickname()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  -- Guests are not unique among themselves; avoid only names somebody chose.
  for i in 1..5 loop
    v_name := 'Kâşif' || lpad(floor(random() * 10000)::integer::text, 4, '0');
    exit when not exists (
      select 1 from public.profiles p where p.nickname_key = private.nickname_key(v_name));
  end loop;
  return v_name;
end;
$$;

comment on function private.guest_nickname() is
  'A11.0a: automatic name ''Kâşif'' + 4 digits for a new account (tries to avoid chosen names).';

-- Gives every profile without a name an automatic one, WITHOUT changing
-- updated_at (A10.6 last activity). Fails if any updated_at changed.
create function private.backfill_guest_nicknames()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_before text;
  v_after text;
  v_rows integer;
begin
  select md5(coalesce(string_agg(p.user_id::text || '|' || p.updated_at::text, ',' order by p.user_id), ''))
  into v_before
  from public.profiles p;

  alter table public.profiles disable trigger profiles_set_updated_at;
  update public.profiles p
  set display_name = private.guest_nickname()
  where p.display_name is null;
  get diagnostics v_rows = row_count;
  alter table public.profiles enable trigger profiles_set_updated_at;

  select md5(coalesce(string_agg(p.user_id::text || '|' || p.updated_at::text, ',' order by p.user_id), ''))
  into v_after
  from public.profiles p;

  if v_before is distinct from v_after then
    raise exception 'A11.0a back-fill changed profiles.updated_at; aborting';
  end if;

  return jsonb_build_object('rows', v_rows, 'updated_at_md5_before', v_before, 'updated_at_md5_after', v_after);
end;
$$;

comment on function private.backfill_guest_nicknames() is
  'A11.0a: fills null display names with automatic names, keeping updated_at (self-checking).';

-- New accounts get the automatic name right away (avatar from the default).
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (user_id, display_name)
  values (new.id, private.guest_nickname())
  on conflict (user_id) do nothing;
  return new;
end;
$$;

do $$
begin
  perform private.write_system_audit('profile.backfill', private.backfill_guest_nicknames());
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Client privileges and the update policy
-- ---------------------------------------------------------------------------
revoke update (display_name) on table public.profiles from authenticated;

drop policy profiles_update_own on public.profiles;
create policy profiles_update_own
  on public.profiles
  as permissive
  for update
  to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

comment on policy profiles_update_own on public.profiles is
  'A user updates only their own profile row; the writable columns are limited by the column grant (locale only since A11.0a).';

-- ---------------------------------------------------------------------------
-- 6. Name change state
-- ---------------------------------------------------------------------------
create function private.nickname_change_state(p_uid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'changes_left', greatest(0, 3 - count(*))::integer,
    'next_change_at', case when count(*) >= 3 then min(c.changed_at) + interval '30 days' end)
  from private.nickname_changes c
  where c.user_id = p_uid and c.counted and c.changed_at > now() - interval '30 days'
$$;

comment on function private.nickname_change_state(uuid) is
  'A11.0a: {changes_left, next_change_at} of the 3-changes-per-30-days rule.';

create function private.profile_identity_view(p_uid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'display_name', p.display_name,
    'avatar_id', p.avatar_id,
    'nickname_set_at', p.nickname_set_at,
    'nickname', private.nickname_change_state(p.user_id))
  from public.profiles p
  where p.user_id = p_uid
$$;

comment on function private.profile_identity_view(uuid) is
  'A11.0a: the caller''s own name / avatar / change state (set_profile answer).';

-- ---------------------------------------------------------------------------
-- 7. public.set_profile(p_display_name, p_avatar_id)
-- ---------------------------------------------------------------------------
create function public.set_profile(p_display_name text default null, p_avatar_id integer default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_row public.profiles%rowtype;
  v_clean text;
  v_code text;
  v_key text;
  v_counted boolean;
  v_used integer;
begin
  -- One user's calls are serialised here; the change count is read after it.
  select * into v_row from public.profiles p where p.user_id = v_uid for no key update;
  if not found then
    perform private.raise_error('55000', 'not_permanent');
  end if;

  if p_avatar_id is not null and (p_avatar_id < 1 or p_avatar_id > 12) then
    perform private.raise_error('22023', 'avatar_invalid');
  end if;

  if p_display_name is not null then
    v_clean := private.nickname_clean(p_display_name);
    v_code := private.nickname_rule_problem(v_clean);
    if v_code is not null then
      perform private.raise_error('22023', v_code);
    end if;
    v_key := private.nickname_key(v_clean);

    if not (v_row.nickname_set_at is not null and v_clean = v_row.display_name) then
      -- The first choice and a spelling-only change (same key) are free.
      v_counted := v_row.nickname_set_at is not null and v_key is distinct from v_row.nickname_key;
      if v_counted then
        select count(*)::integer into v_used
        from private.nickname_changes c
        where c.user_id = v_uid and c.counted and c.changed_at > now() - interval '30 days';
        if v_used >= 3 then
          perform private.raise_error('55000', 'nickname_rate_limited');
        end if;
      end if;

      begin
        update public.profiles p
        set display_name = v_clean,
            nickname_key = v_key,
            nickname_set_at = coalesce(p.nickname_set_at, now())
        where p.user_id = v_uid;
      exception when unique_violation then
        perform private.raise_error('55000', 'nickname_taken');
      end;

      insert into private.nickname_changes (user_id, counted) values (v_uid, v_counted);
    end if;
  end if;

  if p_avatar_id is not null and p_avatar_id <> v_row.avatar_id then
    update public.profiles p set avatar_id = p_avatar_id::smallint where p.user_id = v_uid;
  end if;

  return private.profile_identity_view(v_uid);
end;
$$;

comment on function public.set_profile(text, integer) is
  'A11.0a RPC: sets the calling permanent account''s nickname and / or avatar (rules, uniqueness, 3 changes per 30 days in the database).';

-- ---------------------------------------------------------------------------
-- 8. public.check_nickname(p_name)
-- ---------------------------------------------------------------------------
create function public.check_nickname(p_name text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_checks integer;
  v_row public.profiles%rowtype;
  v_clean text;
  v_key text;
  v_code text;
  v_used integer;
begin
  insert into private.nickname_check_counters as c (user_id, window_start, checks)
  values (v_uid, now(), 1)
  on conflict (user_id) do update
    set window_start = case when c.window_start <= now() - interval '10 minutes' then now() else c.window_start end,
        checks = case when c.window_start <= now() - interval '10 minutes' then 1 else c.checks + 1 end
  returning c.checks into v_checks;
  if v_checks > 60 then
    perform private.raise_error('55000', 'nickname_check_limited');
  end if;

  select * into v_row from public.profiles p where p.user_id = v_uid;
  v_clean := private.nickname_clean(p_name);
  v_code := private.nickname_rule_problem(v_clean);

  if v_code is null then
    v_key := private.nickname_key(v_clean);
    if exists (select 1 from public.profiles p
               where p.nickname_key = v_key and p.user_id <> v_uid) then
      v_code := 'nickname_taken';
    elsif v_row.nickname_set_at is not null and v_key is distinct from v_row.nickname_key then
      select count(*)::integer into v_used
      from private.nickname_changes c
      where c.user_id = v_uid and c.counted and c.changed_at > now() - interval '30 days';
      if v_used >= 3 then
        v_code := 'nickname_rate_limited';
      end if;
    end if;
  end if;

  return jsonb_build_object('available', v_code is null, 'code', v_code, 'normalized', v_clean);
end;
$$;

comment on function public.check_nickname(text) is
  'A11.0a RPC: is this nickname usable by the calling permanent account? Only {available, code, normalized}; 60 calls per 10 minutes.';

-- ---------------------------------------------------------------------------
-- 9. get_profile_overview / export_my_data: + avatar (A7.3 bodies otherwise unchanged)
-- ---------------------------------------------------------------------------
create or replace function public.get_profile_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_today date := private.daily_date_at(now());
  v_profile jsonb;
  v_played integer;
  v_avg integer;
  v_best integer;
  v_streak integer;
  v_eras jsonb;
  v_recent jsonb;
begin
  select jsonb_build_object(
           'display_name', p.display_name,
           'created_at', p.created_at,
           'avatar_id', p.avatar_id,
           'nickname_set_at', p.nickname_set_at,
           'nickname', private.nickname_change_state(p.user_id))
  into v_profile
  from public.profiles p
  where p.user_id = v_uid;

  select count(*)::integer, round(avg(g.total_score))::integer, max(g.total_score)
  into v_played, v_avg, v_best
  from public.games g
  where g.user_id = v_uid and g.status = 'completed';

  -- Daily streak: consecutive completed daily dates ending today or yesterday
  -- (dates are Europe/Istanbul days: games.daily_date).
  with days as (
    select distinct g.daily_date as d
    from public.games g
    where g.user_id = v_uid and g.mode = 'daily' and g.status = 'completed'
  ),
  grp as (
    select d, d - (row_number() over (order by d))::integer as k from days
  ),
  isl as (
    select max(d) as last_d, count(*)::integer as n from grp group by k
  )
  select i.n into v_streak
  from isl i
  where i.last_d >= v_today - 1
  order by i.last_d desc
  limit 1;

  select coalesce(jsonb_agg(
           jsonb_build_object('era_id', e.id, 'average_round_score', x.avg_score, 'rounds', x.n)
           order by e.sort_order, e.id), '[]'::jsonb)
  into v_eras
  from public.eras e
  cross join lateral (
    select round(avg(gs.round_score))::integer as avg_score, count(*)::integer as n
    from public.games g
    join public.rounds r on r.game_id = g.id
    join public.images i on i.id = r.image_id
    join public.guesses gs on gs.round_id = r.id
    where g.user_id = v_uid and g.status = 'completed' and i.era_id = e.id
  ) x
  where e.is_active;

  select coalesce(jsonb_agg(t.j order by t.finished_at desc, t.id), '[]'::jsonb)
  into v_recent
  from (
    select g.id, g.finished_at,
           jsonb_build_object(
             'game_id', g.id,
             'mode', g.mode,
             'daily_date', g.daily_date,
             'finished_at', g.finished_at,
             'total_score', g.total_score,
             'filters', jsonb_build_object(
               'era_ids', coalesce((select jsonb_agg(f.era_id order by f.era_id)
                                    from public.game_era_filters f where f.game_id = g.id), '[]'::jsonb),
               'region_id', g.filter_region_id,
               'kind', g.filter_kind)) as j
    from public.games g
    where g.user_id = v_uid and g.status = 'completed'
    order by g.finished_at desc, g.id
    limit 10
  ) t;

  return jsonb_build_object(
    'profile', v_profile,
    'stats', jsonb_build_object(
      'games_played', v_played,
      'average_score', v_avg,
      'best_score', v_best,
      'daily_streak', coalesce(v_streak, 0)),
    'eras', v_eras,
    'recent', v_recent
  );
end;
$$;

create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_account jsonb;
  v_profile jsonb;
  v_roles jsonb;
  v_games jsonb;
begin
  select jsonb_build_object('email', u.email, 'created_at', u.created_at)
  into v_account
  from auth.users u
  where u.id = v_uid;

  select jsonb_build_object('display_name', p.display_name, 'locale', p.locale,
                            'avatar_id', p.avatar_id, 'created_at', p.created_at)
  into v_profile
  from public.profiles p
  where p.user_id = v_uid;

  select coalesce(jsonb_agg(jsonb_build_object('role', ur.role, 'created_at', ur.created_at)
                            order by ur.created_at, ur.role), '[]'::jsonb)
  into v_roles
  from public.user_roles ur
  where ur.user_id = v_uid;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', g.id,
      'mode', g.mode,
      'daily_date', g.daily_date,
      'status', g.status,
      'filters', jsonb_build_object(
        'era_ids', coalesce((select jsonb_agg(f.era_id order by f.era_id)
                             from public.game_era_filters f where f.game_id = g.id), '[]'::jsonb),
        'region_id', g.filter_region_id,
        'kind', g.filter_kind),
      'round_time_limit_seconds', g.round_time_limit_seconds,
      'total_score', g.total_score,
      'started_at', g.started_at,
      'finished_at', g.finished_at,
      'rounds', coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'round_number', r.round_number,
            'started_at', r.started_at,
            'deadline_at', r.deadline_at,
            'hints_revealed', r.hints_revealed,
            'guess', (
              select jsonb_build_object(
                       'year', gs.guessed_year, 'lat', gs.guessed_lat, 'lng', gs.guessed_lng,
                       'hints_used', gs.hints_used, 'year_score', gs.year_score,
                       'location_score', gs.location_score, 'round_score', gs.round_score,
                       'distance_km', gs.distance_km, 'timed_out', gs.timed_out,
                       'submitted_at', gs.submitted_at)
              from public.guesses gs where gs.round_id = r.id),
            -- Answers only once the game is over.
            'answer', case when g.status = 'completed' then (
              select jsonb_build_object(
                       'year_min', a.year_min, 'year_max', a.year_max, 'lat', a.lat, 'lng', a.lng,
                       'result_title_tr', a.result_title_tr, 'result_title_en', a.result_title_en,
                       'location_label_tr', a.location_label_tr, 'location_label_en', a.location_label_en)
              from public.image_answers a where a.image_id = r.image_id) end)
          order by r.round_number)
        from public.rounds r where r.game_id = g.id), '[]'::jsonb))
    order by g.started_at, g.id), '[]'::jsonb)
  into v_games
  from public.games g
  where g.user_id = v_uid;

  return jsonb_build_object(
    'version', 1,
    'generated_at', now(),
    'account', v_account,
    'profile', v_profile,
    'roles', v_roles,
    'games', v_games
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 10. Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function private.nickname_clean(text) from public, anon, authenticated, service_role;
revoke all on function private.nickname_problem(text) from public, anon, authenticated, service_role;
revoke all on function private.nickname_key(text) from public, anon, authenticated, service_role;
revoke all on function private.nickname_filter_key(text) from public, anon, authenticated, service_role;
revoke all on function private.nickname_exact_candidates(text) from public, anon, authenticated, service_role;
revoke all on function private.nickname_block_kind(text) from public, anon, authenticated, service_role;
revoke all on function private.nickname_rule_problem(text) from public, anon, authenticated, service_role;
revoke all on function private.guest_nickname() from public, anon, authenticated, service_role;
revoke all on function private.backfill_guest_nicknames() from public, anon, authenticated, service_role;
revoke all on function private.handle_new_user() from public, anon, authenticated, service_role;
revoke all on function private.nickname_change_state(uuid) from public, anon, authenticated, service_role;
revoke all on function private.profile_identity_view(uuid) from public, anon, authenticated, service_role;

revoke all on function public.set_profile(text, integer) from public, anon, authenticated, service_role;
revoke all on function public.check_nickname(text) from public, anon, authenticated, service_role;
revoke all on function public.get_profile_overview() from public, anon, authenticated, service_role;
revoke all on function public.export_my_data() from public, anon, authenticated, service_role;
grant execute on function public.set_profile(text, integer) to authenticated;
grant execute on function public.check_nickname(text) to authenticated;
grant execute on function public.get_profile_overview() to authenticated;
grant execute on function public.export_my_data() to authenticated;
