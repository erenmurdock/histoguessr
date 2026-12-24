-- A11.0a tests: nickname + avatar (set_profile, check_nickname, name rules,
-- block list, change limit, automatic guest names, back-fill, merge / clean-up
-- compatibility, privileges).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A11.0a profile identity tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                         -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A11.0a kuru deneme ve test sırası".
--
-- Actors (JWT claims; the auth.users TABLE holds the truth):
--   A, B, C permanent; G guest; G2 guest that becomes permanent inside T9.
--   GL = G with a JWT claim is_anonymous=false, AL = A with a claim true.
--   NOSUB, anon, service_role.
--
-- Each scenario block ends with an intentional error (its own changes are
-- rolled back), so every block starts from the fixture again.

begin;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'A' then 'a1a00000-0000-4000-8000-00000000000a'
    when 'AL' then 'a1a00000-0000-4000-8000-00000000000a'
    when 'B' then 'a1a00000-0000-4000-8000-00000000000b'
    when 'C' then 'a1a00000-0000-4000-8000-00000000000c'
    when 'G' then 'a1a00000-0000-4000-8000-000000000001'
    when 'GL' then 'a1a00000-0000-4000-8000-000000000001'
    when 'G2' then 'a1a00000-0000-4000-8000-000000000002'
  end::uuid
$f$;

create function pg_temp.call_as(p_actor text, p_sql text)
returns jsonb
language plpgsql
as $f$
declare
  v_claims text;
  v_role text;
  v_res jsonb;
  v_detail text;
  v_hint text;
begin
  v_role := case when p_actor in ('anon', 'service_role') then p_actor else 'authenticated' end;
  v_claims := case
    when p_actor in ('A', 'B', 'C', 'GL') then
      json_build_object('sub', pg_temp.uid(p_actor), 'role', 'authenticated', 'is_anonymous', false)::text
    when p_actor in ('G', 'G2', 'AL') then
      json_build_object('sub', pg_temp.uid(p_actor), 'role', 'authenticated', 'is_anonymous', true)::text
    when p_actor = 'NOSUB' then '{"role":"authenticated"}'
    else json_build_object('role', p_actor)::text
  end;
  perform set_config('request.jwt.claims', v_claims, true);
  begin
    execute format('set local role %I', v_role);
    execute p_sql into v_res;
    set local role none;
    return jsonb_build_object('ok', true, 'resp', v_res);
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
    set local role none;
    return jsonb_build_object('ok', false, 'state', sqlstate, 'msg', sqlerrm,
                              'detail', coalesce(v_detail, ''), 'hint', coalesce(v_hint, ''));
  end;
end;
$f$;

-- 'ok', or 'SQLSTATE:message' (+ marker when detail/hint are not empty).
create function pg_temp.err(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then 'ok'
         else (p_r->>'state') || ':' || (p_r->>'msg')
              || case when p_r->>'detail' <> '' or p_r->>'hint' <> '' then ' [detail/hint present]' else '' end
         end
$f$;

create function pg_temp.mk(p_id text, p_label text, p_ok boolean, p_info text default '')
returns jsonb
language sql
as $f$
  select jsonb_build_array(jsonb_build_object(
    'id', p_id, 'label', p_label, 'ok', coalesce(p_ok, false), 'info', coalesce(p_info, '')))
$f$;

create function pg_temp.paths(p_j jsonb)
returns text[]
language sql
as $f$
  with recursive kp(path, val) as (
    select e.k, e.v from jsonb_each(p_j) e(k, v)
    union all
    select kp.path || s.suffix, s.v
    from kp
    cross join lateral (
      select '.' || o.k as suffix, o.v
      from jsonb_each(case when jsonb_typeof(kp.val) = 'object' then kp.val else '{}'::jsonb end) o(k, v)
      union all
      select '[]', a.v
      from jsonb_array_elements(case when jsonb_typeof(kp.val) = 'array' then kp.val else '[]'::jsonb end) a(v)
    ) s
  )
  select coalesce(array_agg(distinct kp.path order by kp.path), '{}') from kp
$f$;

create function pg_temp.mk_shape(p_id text, p_label text, p_resp jsonb, p_expected text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, p_label,
    pg_temp.paths(p_resp) = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(p_expected) x),
    format('extra %s, missing %s',
           (select array_agg(x) from unnest(pg_temp.paths(p_resp)) x where x <> all (p_expected)),
           (select array_agg(x) from unnest(p_expected) x where x <> all (pg_temp.paths(p_resp)))))
$f$;

create function pg_temp.mk_leak(p_id text, p_label text, p_resp jsonb, p_forbidden text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, p_label,
    not exists (select 1 from unnest(p_forbidden) m where position(m in p_resp::text) > 0),
    format('found %s', (select array_agg(m) from unnest(p_forbidden) m where position(m in p_resp::text) > 0)))
$f$;

-- set_profile / check_nickname as an actor.
create function pg_temp.sp(p_actor text, p_name text, p_avatar integer default null)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.set_profile(%L, %s)',
                                         p_name, coalesce(p_avatar::text, 'null')))
$f$;

create function pg_temp.ck(p_actor text, p_name text)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.check_nickname(%L)', p_name))
$f$;

-- The rule answer of the private functions (no RPC, no rate limit).
create function pg_temp.rule(p_name text)
returns text
language sql
as $f$
  select coalesce(private.nickname_rule_problem(private.nickname_clean(p_name)), 'ok')
$f$;

create function pg_temp.name_of(p_who text)
returns text
language sql
as $f$
  select p.display_name from public.profiles p where p.user_id = pg_temp.uid(p_who)
$f$;

do $do$
declare
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_passed integer := 0;
  v_failed integer := 0;
  v_report text := '';
  v_r jsonb;
  v_x jsonb;
  v_t timestamptz;
  v_t2 timestamptz;
  v_s text;
  v_n integer;
  v_token text;
  c record;
  v_innocent text[];
begin
  -- -------------------------------------------------------------------------
  -- Fixtures
  -- -------------------------------------------------------------------------
  begin
    insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at) values
      (pg_temp.uid('A'), 'authenticated', 'authenticated', 'a11-0a-user-a@example.invalid', false, now()),
      (pg_temp.uid('B'), 'authenticated', 'authenticated', 'a11-0a-user-b@example.invalid', false, now()),
      (pg_temp.uid('C'), 'authenticated', 'authenticated', 'a11-0a-user-c@example.invalid', false, now()),
      (pg_temp.uid('G'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('G2'), 'authenticated', 'authenticated', null, true, now());
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 normalisation vectors
  -- =========================================================================
  begin
    v_step := 'T1';
    for c in select * from (values
      ('T1.01', 'clean trims and collapses spaces', private.nickname_clean('  Eren   Makraç  '), 'Eren Makraç'),
      ('T1.02', 'clean keeps inner single spaces', private.nickname_clean('Ada Bir'), 'Ada Bir'),
      ('T1.03', 'key: İ', private.nickname_key('İLKER'), 'ilker'),
      ('T1.04', 'key: ı', private.nickname_key('ılker'), 'ilker'),
      ('T1.05', 'key: dotless capital I', private.nickname_key('Ilker'), 'ilker'),
      ('T1.06', 'key: Turkish letters folded', private.nickname_key('ÇĞÖŞÜçğöşü'), 'cgosucgosu'),
      ('T1.07', 'key: circumflex folded', private.nickname_key('ÂÎÛâîû'), 'aiuaiu'),
      ('T1.08', 'key: Kâşif4821', private.nickname_key('Kâşif4821'), 'kasif4821'),
      ('T1.09', 'key keeps separators', private.nickname_key('Eren_Makraç.x-y z'), 'eren_makrac.x-y z'),
      ('T1.10', 'filter key: leet', private.nickname_filter_key('4dm1n'), 'admin'),
      ('T1.11', 'filter key: separators removed', private.nickname_filter_key('A.D.M.I.N'), 'admin'),
      ('T1.12', 'filter key: H1st0_Gu3ssr', private.nickname_filter_key('H1st0_Gu3ssr'), 'histoguessr'),
      ('T1.13', 'filter key: @ and 5', private.nickname_filter_key('@5'), 'as'),
      ('T1.14', 'filter key: no squeezing of repeats', private.nickname_filter_key('aaadmin'), 'aaadmin'),
      ('T1.15', 'exact candidates: amk123', private.nickname_exact_candidates('amk123')::text, '{amk,amki2e}'),
      ('T1.16', 'exact candidates: parts', private.nickname_exact_candidates('salak_ali')::text, '{ali,salak,salakali}'),
      ('T1.17', 'exact candidates: digit-only part skipped', private.nickname_exact_candidates('Sik_31')::text, '{sik,sikei}'),
      ('T1.18', 'exact candidates: Malik 1990', private.nickname_exact_candidates('Malik 1990')::text, '{malik,maliki99o}')
    ) v(id, label, got, want)
    loop
      v_checks := v_checks || pg_temp.mk(c.id, c.label, c.got = c.want, coalesce(c.got, 'null') || ' <> ' || c.want);
    end loop;
    v_checks := v_checks || pg_temp.mk('T1.19', 'clean of null is null; key functions are IMMUTABLE',
      private.nickname_clean(null) is null
      and not exists (select 1 from pg_proc p
                      where p.oid in (to_regprocedure('private.nickname_clean(text)'),
                                      to_regprocedure('private.nickname_key(text)'),
                                      to_regprocedure('private.nickname_filter_key(text)'),
                                      to_regprocedure('private.nickname_exact_candidates(text)'))
                        and p.provolatile <> 'i'));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 format rules
  -- =========================================================================
  begin
    v_step := 'T2';
    for c in select * from (values
      ('T2.01', '3 characters pass', 'Ada', 'ok'),
      ('T2.02', '20 characters pass', repeat('a', 19) || 'b', 'ok'),
      ('T2.03', 'Turkish letters pass', 'Çağrı Ünal İş', 'ok'),
      ('T2.04', 'digits, _ . - pass', 'Ada_1.b-2', 'ok'),
      ('T2.05', 'circumflex passes', 'Kâşif Âlî', 'ok'),
      ('T2.06', '2 characters', 'Ab', 'nickname_invalid'),
      ('T2.07', '21 characters', repeat('a', 21), 'nickname_invalid'),
      ('T2.08', 'digits only', '1234', 'nickname_invalid'),
      ('T2.09', 'punctuation only', '_._', 'nickname_invalid'),
      ('T2.10', 'e-acute (other Latin)', 'René', 'nickname_invalid'),
      ('T2.11', 'n-tilde (other Latin)', 'Peña', 'nickname_invalid'),
      ('T2.12', 'Cyrillic a', 'Аdа', 'nickname_invalid'),
      ('T2.13', 'emoji', 'Ada 🙂', 'nickname_invalid'),
      ('T2.14', 'tab', E'Ada\tBir', 'nickname_invalid'),
      ('T2.15', 'newline', E'Ada\nBir', 'nickname_invalid'),
      ('T2.16', 'at sign', 'ada@bir', 'nickname_invalid'),
      ('T2.17', 'only spaces', '     ', 'nickname_invalid'),
      ('T2.18', '2 letters after trimming', '  Ab  ', 'nickname_invalid'),
      ('T2.19', 'multiple spaces collapse to a valid name', 'Ada     Bir', 'ok')
    ) v(id, label, name, want)
    loop
      v_s := pg_temp.rule(c.name);
      v_checks := v_checks || pg_temp.mk(c.id, c.label || ' -> ' || c.want, v_s = c.want, v_s);
    end loop;

    v_r := pg_temp.sp('A', '1234');
    v_checks := v_checks || pg_temp.mk('T2.20', 'set_profile: invalid name -> 22023 nickname_invalid, no detail',
      pg_temp.err(v_r) = '22023:nickname_invalid', pg_temp.err(v_r));
    v_r := pg_temp.sp('A', null);
    v_checks := v_checks || pg_temp.mk('T2.21', 'set_profile(null, null) changes nothing and answers',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'display_name' = pg_temp.name_of('A')
      and v_r->'resp'->'nickname_set_at' = 'null'::jsonb, v_r::text);
    v_r := pg_temp.sp('A', '   Ada     Lovelace  ');
    v_checks := v_checks || pg_temp.mk('T2.22', 'the stored name is the cleaned form',
      pg_temp.err(v_r) = 'ok' and pg_temp.name_of('A') = 'Ada Lovelace', pg_temp.name_of('A'));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 uniqueness (case-insensitive, Turkish folding)
  -- =========================================================================
  begin
    v_step := 'T3';
    v_r := pg_temp.sp('A', 'İlker');
    v_checks := v_checks || pg_temp.mk('T3.01', 'A takes İlker', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    for c in select * from (values ('T3.02', 'ILKER'), ('T3.03', 'ılker'), ('T3.04', 'ilker'), ('T3.05', 'Ilker')) v(id, name)
    loop
      v_r := pg_temp.sp('B', c.name);
      v_checks := v_checks || pg_temp.mk(c.id, c.name || ' is the same name -> 55000 nickname_taken',
        pg_temp.err(v_r) = '55000:nickname_taken', pg_temp.err(v_r));
    end loop;
    v_checks := v_checks || pg_temp.mk('T3.06', 'B keeps its automatic name after the refusals',
      pg_temp.name_of('B') ~ '^Kâşif[0-9]{4}$'
      and (select nickname_set_at is null from public.profiles where user_id = pg_temp.uid('B')));
    v_r := pg_temp.ck('B', 'ILKER');
    v_checks := v_checks || pg_temp.mk('T3.07', 'check_nickname says taken',
      v_r->'resp'->>'code' = 'nickname_taken' and v_r->'resp'->'available' = 'false'::jsonb, v_r::text);

    v_r := pg_temp.sp('B', 'Kâşif Ali');
    v_checks := v_checks || pg_temp.mk('T3.08', 'B takes Kâşif Ali', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    for c in select * from (values ('T3.09', 'Kaşif Ali'), ('T3.10', 'KASIF ALI'), ('T3.11', 'kasif ali')) v(id, name)
    loop
      v_r := pg_temp.sp('C', c.name);
      v_checks := v_checks || pg_temp.mk(c.id, c.name || ' folds to the same key -> nickname_taken',
        pg_temp.err(v_r) = '55000:nickname_taken', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.sp('C', 'Kasif_Ali');
    v_checks := v_checks || pg_temp.mk('T3.12', 'separators make a different name (Kasif_Ali is free)',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_r := pg_temp.sp('A', 'İlker');
    v_checks := v_checks || pg_temp.mk('T3.13', 'saving the own name again is fine',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'nickname'->>'changes_left')::int = 3, v_r::text);
    v_r := pg_temp.ck('A', 'ilker');
    v_checks := v_checks || pg_temp.mk('T3.14', 'check_nickname: own name (other spelling) is available',
      v_r->'resp'->'available' = 'true'::jsonb, v_r::text);
    v_checks := v_checks || pg_temp.mk('T3.15', 'the unique index guards nickname_key',
      exists (select 1 from pg_indexes where indexname = 'profiles_nickname_key_uidx'
              and indexdef ~* 'unique' and indexdef ~* 'where \(nickname_key is not null\)'));
    -- the index itself (not only the RPC) refuses a duplicate key
    begin
      update public.profiles set display_name = 'ILKER', nickname_key = 'ilker', nickname_set_at = now()
      where user_id = pg_temp.uid('C');
      v_checks := v_checks || pg_temp.mk('T3.16', 'a duplicate key written directly is refused (23505)', false);
    exception when unique_violation then
      v_checks := v_checks || pg_temp.mk('T3.16', 'a duplicate key written directly is refused (23505)', true);
    end;
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 block list
  -- =========================================================================
  begin
    v_step := 'T4';
    -- every seed term as a whole name
    select count(*) into v_n from private.nickname_blocklist;
    v_checks := v_checks || pg_temp.mk('T4.01', 'the 77 seed terms are present (>= 77: later migrations add terms, e.g. A12.1)', v_n >= 77, v_n::text);
    select string_agg(b.term, ', ') into v_s from private.nickname_blocklist b
    where pg_temp.rule(b.term) <> 'nickname_reserved';
    v_checks := v_checks || pg_temp.mk('T4.02', 'every term on its own is refused', v_s is null, coalesce(v_s, ''));
    -- every contains term inside other letters
    select string_agg(b.term, ', ') into v_s from private.nickname_blocklist b
    where b.match = 'contains' and pg_temp.rule('Ab' || b.term || '9') <> 'nickname_reserved';
    v_checks := v_checks || pg_temp.mk('T4.03', 'every CONTAINS term is refused inside other letters', v_s is null, coalesce(v_s, ''));
    -- every exact term with a prefix glued on is NOT refused (exact really is exact)
    select string_agg(b.term, ', ') into v_s from private.nickname_blocklist b
    where b.match = 'exact' and pg_temp.rule('Qq' || b.term || 'q') <> 'ok';
    v_checks := v_checks || pg_temp.mk('T4.04', 'EXACT terms inside a longer word pass', v_s is null, coalesce(v_s, ''));

    for c in select * from (values
      ('T4.05', '4dm1n'), ('T4.06', 'A.D.M.I.N'), ('T4.07', 'H1st0_Gu3ssr'),
      ('T4.08', 'amk123'), ('T4.09', 'Ali Sik'), ('T4.10', 'salak_ali'), ('T4.11', 'mod.42'),
      ('T4.12', 'admin 1'), ('T4.13', 'Nazi88'), ('T4.14', 'Big Whore'), ('T4.15', 'whore123'),
      ('T4.16', 'fuckyou'), ('T4.17', 'SonOfABitch'), ('T4.18', 'hitler1945'), ('T4.19', 'Sik_31'),
      ('T4.20', 'MODERATÖR'), ('T4.21', 'Yönetici Ali'), ('T4.22', 'HistoGuessr Fan')
    ) v(id, name)
    loop
      v_s := pg_temp.rule(c.name);
      v_checks := v_checks || pg_temp.mk(c.id, c.name || ' is refused', v_s = 'nickname_reserved', v_s);
    end loop;

    -- false positives: must pass
    v_innocent := array[
      'Badminton', 'Moda', 'Ankara Kedisi', 'Samsun', 'Kasif', 'Kâşif',
      'Moda 42', 'Badminton7', 'Malik 1990', 'Kahve_Ali', 'Sıkı Dostlar', 'Who Really',
      -- reserved table
      'History Guesser', 'Histo Gues', 'Moderato', 'Ad Ministry', 'Yönetmen', 'Admiral',
      'Yönetimli Kaşif', 'Yetkin', 'Destekçi Ali', 'Supporter Can', 'Systema', 'Sistemli',
      'Staffan', 'Officially Ece', 'Resmiye', 'Roots', 'Nullah', 'Anonim Kaşif', 'Misafirperver',
      'Guesthouse',
      -- Turkish table
      'Oruç Pusulası', 'Oruç Pusu', 'Sıkıntı', 'Şekerim', 'Şeker Eylem', 'Amca Kızı', 'Pezo Venedik',
      'Götürenler', 'Dal Yaprak', 'Yavaş Akın', 'Sürtünme', 'Şerefli', 'Geri Zeka', 'Kanca Kız',
      'Dangal', 'Amca', 'Sika', 'Sıkı', 'Yarar', 'Yaraka', 'Pica', 'Gavur Dağı', 'Kahve', 'Gotik',
      'İbni Sina', 'İpnot', 'Puset', 'Salaka', 'Apta', 'Malik', 'Ananas', 'Godot', 'Keva',
      -- English table
      'Fuchs', 'Bitcoin', 'Nigar', 'Hitchcock', 'Fuchsia', 'Fuji King', 'Bull Shirt', 'Ashley',
      'Niger Nehri', 'Fagot', 'Wankel Motor', 'Shiitake', 'Scunthorpe', 'Dickens', 'Peacock',
      'Puss', 'Slutsky', 'Retardant', 'Therapist', 'Nazim', 'Porto', 'Porsuk'];
    select string_agg(n || '=' || pg_temp.rule(n), ', ') into v_s
    from unnest(v_innocent) n where pg_temp.rule(n) <> 'ok';
    v_checks := v_checks || pg_temp.mk('T4.23', format('%s innocent names pass (false-positive guard)', cardinality(v_innocent)),
      v_s is null, coalesce(v_s, ''));

    -- accepted limits (documented in the anti-cheat checklist)
    v_checks := v_checks || pg_temp.mk('T4.24', 'known limit: "Ali Sık" and "Şık Eylem" are refused (part sik)',
      pg_temp.rule('Ali Sık') = 'nickname_reserved' and pg_temp.rule('Şık Eylem') = 'nickname_reserved');
    v_checks := v_checks || pg_temp.mk('T4.25', 'known limit: "Whit Lerner" is refused (contains hitler)',
      pg_temp.rule('Whit Lerner') = 'nickname_reserved');
    v_checks := v_checks || pg_temp.mk('T4.26', 'known limit: stretched letters pass ("aaadmin")',
      pg_temp.rule('aaadmin') = 'ok');

    -- reserved and offensive answer the same code through the RPC
    v_r := pg_temp.sp('A', 'Ali Sik');
    v_x := pg_temp.sp('A', 'Moderator Ali');
    v_checks := v_checks || pg_temp.mk('T4.27', 'set_profile: offensive and reserved both -> 22023 nickname_reserved',
      pg_temp.err(v_r) = '22023:nickname_reserved' and pg_temp.err(v_x) = '22023:nickname_reserved',
      pg_temp.err(v_r) || ' / ' || pg_temp.err(v_x));
    v_r := pg_temp.ck('A', 'fuckyou');
    v_checks := v_checks || pg_temp.mk('T4.28', 'check_nickname: refused term -> code nickname_reserved, no term echoed',
      v_r->'resp'->>'code' = 'nickname_reserved' and v_r::text !~* 'fuck"' and v_r->'resp' ? 'normalized'
      and not (v_r->'resp' ? 'term'), v_r::text);

    -- a new term works at once
    insert into private.nickname_blocklist (term, kind, match) values (private.nickname_filter_key('Zzqx'), 'offensive', 'exact');
    v_checks := v_checks || pg_temp.mk('T4.29', 'a newly added term is effective immediately',
      pg_temp.rule('Zzqx 7') = 'nickname_reserved');
    begin
      insert into private.nickname_blocklist (term, kind, match) values ('Not Normalised', 'offensive', 'exact');
      v_checks := v_checks || pg_temp.mk('T4.30', 'a term not in filter-key form is refused', false);
    exception when check_violation then
      v_checks := v_checks || pg_temp.mk('T4.30', 'a term not in filter-key form is refused', true);
    end;
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 change limit: 3 counted changes per 30 days
  -- =========================================================================
  begin
    v_step := 'T5';
    v_r := pg_temp.sp('A', 'Ada Bir');
    v_checks := v_checks || pg_temp.mk('T5.01', 'first choice is free (3 changes left)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'nickname'->>'changes_left')::int = 3
      and v_r->'resp'->>'nickname_set_at' is not null, v_r::text);
    v_r := pg_temp.sp('A', 'ADA BİR');
    v_checks := v_checks || pg_temp.mk('T5.02', 'spelling-only change (same key) is free',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'nickname'->>'changes_left')::int = 3
      and pg_temp.name_of('A') = 'ADA BİR', v_r::text);
    -- four consecutive real changes: only three pass (same serialised path
    -- as concurrent calls: the row lock is taken before counting, see T5.10)
    v_r := pg_temp.sp('A', 'Ada İki');
    v_x := pg_temp.sp('A', 'Ada Üç');
    v_checks := v_checks || pg_temp.mk('T5.03', 'changes 1 and 2 pass',
      pg_temp.err(v_r) = 'ok' and (v_x->'resp'->'nickname'->>'changes_left')::int = 1, v_x::text);
    v_r := pg_temp.sp('A', 'Ada Dört');
    v_checks := v_checks || pg_temp.mk('T5.04', 'change 3 passes, 0 left, next change time given',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'nickname'->>'changes_left')::int = 0
      and v_r->'resp'->'nickname'->>'next_change_at' is not null, v_r::text);
    v_r := pg_temp.sp('A', 'Ada Beş');
    v_checks := v_checks || pg_temp.mk('T5.05', 'change 4 -> 55000 nickname_rate_limited, name kept',
      pg_temp.err(v_r) = '55000:nickname_rate_limited' and pg_temp.name_of('A') = 'Ada Dört', pg_temp.err(v_r));
    v_r := pg_temp.sp('A', 'ada dort');
    v_checks := v_checks || pg_temp.mk('T5.06', 'a spelling change is still possible at the limit',
      pg_temp.err(v_r) = 'ok' and pg_temp.name_of('A') = 'ada dort', pg_temp.err(v_r));
    v_n := 0;
    for i in 1..5 loop
      v_r := pg_temp.sp('A', null, i);
      if pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'avatar_id')::int = i then v_n := v_n + 1; end if;
    end loop;
    v_checks := v_checks || pg_temp.mk('T5.07', 'avatar changes are unlimited (5 in a row at the name limit)', v_n = 5, v_n::text);
    v_r := pg_temp.ck('A', 'Ada Beş');
    v_x := pg_temp.ck('A', 'Ada Dört');
    v_checks := v_checks || pg_temp.mk('T5.08', 'check_nickname: new name -> nickname_rate_limited, own name available',
      v_r->'resp'->>'code' = 'nickname_rate_limited' and v_x->'resp'->'available' = 'true'::jsonb,
      v_r::text || ' / ' || v_x::text);

    update private.nickname_changes set changed_at = changed_at - interval '31 days'
    where user_id = pg_temp.uid('A');
    v_r := pg_temp.sp('A', 'Ada Beş');
    v_checks := v_checks || pg_temp.mk('T5.09', 'changes older than 30 days no longer count',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'nickname'->>'changes_left')::int = 2, v_r::text);

    v_s := lower((select p.prosrc from pg_proc p where p.oid = to_regprocedure('public.set_profile(text, integer)')));
    v_checks := v_checks || pg_temp.mk('T5.10', 'concurrency: set_profile locks the profile row before counting changes',
      position('for no key update' in v_s) > 0
      and position('for no key update' in v_s) < position('from private.nickname_changes' in v_s));
    v_checks := v_checks || pg_temp.mk('T5.11', 'the change log stores no name (columns id, user_id, changed_at, counted)',
      (select array_agg(column_name::text order by column_name::text) from information_schema.columns
       where table_schema = 'private' and table_name = 'nickname_changes')
      = array['changed_at', 'counted', 'id', 'user_id']);
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 automatic names for new accounts
  -- =========================================================================
  begin
    v_step := 'T6';
    v_checks := v_checks || pg_temp.mk('T6.01', 'a new guest gets Kâşif + 4 digits, avatar 1-12, no key, no set time',
      exists (select 1 from public.profiles p where p.user_id = pg_temp.uid('G')
              and p.display_name ~ '^Kâşif[0-9]{4}$' and p.avatar_id between 1 and 12
              and p.nickname_key is null and p.nickname_set_at is null),
      (select row_to_json(p)::text from public.profiles p where p.user_id = pg_temp.uid('G')));
    v_checks := v_checks || pg_temp.mk('T6.02', 'a new permanent account gets the same automatic name and the setup marker null',
      exists (select 1 from public.profiles p where p.user_id = pg_temp.uid('A')
              and p.display_name ~ '^Kâşif[0-9]{4}$' and p.nickname_set_at is null));
    select count(*) into v_n from generate_series(1, 200) i where private.guest_nickname() !~ '^Kâşif[0-9]{4}$';
    v_checks := v_checks || pg_temp.mk('T6.03', 'guest_nickname always has the pattern (200 draws)', v_n = 0, v_n::text);
    select count(*) into v_n from generate_series(1, 200) i where pg_temp.rule(private.guest_nickname()) <> 'ok';
    v_checks := v_checks || pg_temp.mk('T6.04', 'automatic names pass the rules', v_n = 0, v_n::text);
    -- every automatic name of the other 9999 numbers taken by chosen names:
    -- the generator still answers (it only prefers free names)
    insert into auth.users (id, aud, role, email, is_anonymous)
    values ('a1a00000-0000-4000-8000-0000000000f1', 'authenticated', 'authenticated', null, true);
    v_checks := v_checks || pg_temp.mk('T6.05', 'a guest created later also gets a name',
      exists (select 1 from public.profiles where user_id = 'a1a00000-0000-4000-8000-0000000000f1'
              and display_name is not null));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T7 privileges
  -- =========================================================================
  begin
    v_step := 'T7';
    v_r := pg_temp.sp('G', 'Misafir Ali');
    v_x := pg_temp.ck('G', 'Misafir Ali');
    v_checks := v_checks || pg_temp.mk('T7.01', 'a guest cannot set or check (55000 not_permanent)',
      pg_temp.err(v_r) = '55000:not_permanent' and pg_temp.err(v_x) = '55000:not_permanent',
      pg_temp.err(v_r) || ' / ' || pg_temp.err(v_x));
    v_r := pg_temp.sp('GL', 'Sahte Kalici');
    v_checks := v_checks || pg_temp.mk('T7.02', 'a guest with a forged is_anonymous=false claim is still refused',
      pg_temp.err(v_r) = '55000:not_permanent', pg_temp.err(v_r));
    v_r := pg_temp.sp('AL', 'Gercek Kalici');
    v_checks := v_checks || pg_temp.mk('T7.03', 'a permanent account with a stale is_anonymous=true claim works (table decides)',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    for c in select * from (values ('anon'), ('service_role')) v(actor)
    loop
      v_r := pg_temp.sp(c.actor, 'Ada Bir');
      v_x := pg_temp.ck(c.actor, 'Ada Bir');
      v_checks := v_checks || pg_temp.mk('T7.04.' || c.actor, c.actor || ' cannot execute either RPC (42501)',
        v_r->>'state' = '42501' and v_x->>'state' = '42501', pg_temp.err(v_r) || ' / ' || pg_temp.err(v_x));
    end loop;
    v_r := pg_temp.sp('NOSUB', 'Ada Bir');
    v_checks := v_checks || pg_temp.mk('T7.05', 'no user in the token -> 42501 not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));

    for c in select * from (values
      ('T7.06', 'own display_name', format('update public.profiles set display_name = ''Direkt'' where user_id = %L', pg_temp.uid('A'))),
      ('T7.07', 'another user''s display_name', format('update public.profiles set display_name = ''Hijack'' where user_id = %L', pg_temp.uid('B'))),
      ('T7.08', 'own avatar_id', format('update public.profiles set avatar_id = 3 where user_id = %L', pg_temp.uid('A'))),
      ('T7.09', 'own nickname_key', format('update public.profiles set nickname_key = ''x'' where user_id = %L', pg_temp.uid('A'))),
      ('T7.10', 'own nickname_set_at', format('update public.profiles set nickname_set_at = now() where user_id = %L', pg_temp.uid('A')))
    ) v(id, label, stmt)
    loop
      v_r := pg_temp.call_as('A', c.stmt || ' returning to_jsonb(user_id)');
      v_checks := v_checks || pg_temp.mk(c.id, 'direct write of ' || c.label || ' -> 42501', v_r->>'state' = '42501', pg_temp.err(v_r));
    end loop;
    v_checks := v_checks || pg_temp.mk('T7.11', 'B''s name is untouched by A''s attempts',
      pg_temp.name_of('B') ~ '^Kâşif[0-9]{4}$');
    v_r := pg_temp.call_as('A', format('with u as (update public.profiles set locale = ''en'' where user_id = %L returning 1) select to_jsonb(count(*)) from u', pg_temp.uid('A')));
    v_x := pg_temp.call_as('G', format('with u as (update public.profiles set locale = ''en'' where user_id = %L returning 1) select to_jsonb(count(*)) from u', pg_temp.uid('G')));
    v_checks := v_checks || pg_temp.mk('T7.12', 'locale stays writable for A and for a named guest (1 row each)',
      v_r->'resp' = '1'::jsonb and v_x->'resp' = '1'::jsonb, v_r::text || ' / ' || v_x::text);
    v_r := pg_temp.call_as('A', format('with u as (update public.profiles set locale = ''en'' where user_id = %L returning 1) select to_jsonb(count(*)) from u', pg_temp.uid('B')));
    v_checks := v_checks || pg_temp.mk('T7.13', 'A cannot change B''s locale (0 rows)', v_r->'resp' = '0'::jsonb, v_r::text);
    v_checks := v_checks || pg_temp.mk('T7.14', 'set_profile takes no user id argument',
      pg_get_function_arguments(to_regprocedure('public.set_profile(text, integer)'))
        = 'p_display_name text DEFAULT NULL::text, p_avatar_id integer DEFAULT NULL::integer');
    v_r := pg_temp.call_as('A', 'select to_jsonb(count(*)) from private.nickname_blocklist');
    v_checks := v_checks || pg_temp.mk('T7.15', 'a client cannot read the block list (42501)', v_r->>'state' = '42501', pg_temp.err(v_r));
    v_r := pg_temp.call_as('A', 'select to_jsonb(private.nickname_rule_problem(''x''))');
    v_checks := v_checks || pg_temp.mk('T7.16', 'a client cannot call the private rule functions (42501)', v_r->>'state' = '42501', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T7', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T8 check_nickname: shape, no leak, rate limit
  -- =========================================================================
  begin
    v_step := 'T8';
    perform pg_temp.sp('B', 'Bora Deniz');
    v_r := pg_temp.ck('A', '  Bora   Deniz ');
    v_checks := v_checks || pg_temp.mk_shape('T8.01', 'answer has exactly available, code, normalized', v_r->'resp',
      array['available', 'code', 'normalized']);
    v_checks := v_checks || pg_temp.mk('T8.02', 'taken name: available false, code taken, normalized cleaned',
      v_r->'resp'->'available' = 'false'::jsonb and v_r->'resp'->>'code' = 'nickname_taken'
      and v_r->'resp'->>'normalized' = 'Bora Deniz', v_r::text);
    v_checks := v_checks || pg_temp.mk_leak('T8.03', 'nothing about the owner leaks', v_r,
      array[pg_temp.uid('B')::text, 'a11-0a-user-b', 'example.invalid', 'user_id', 'avatar']);
    v_r := pg_temp.ck('A', 'Serbest Ad');
    v_checks := v_checks || pg_temp.mk('T8.04', 'free name: available true, code null',
      v_r->'resp'->'available' = 'true'::jsonb and v_r->'resp'->'code' = 'null'::jsonb, v_r::text);
    v_checks := v_checks || pg_temp.mk('T8.05', 'checking writes no name and changes no profile',
      pg_temp.name_of('A') ~ '^Kâşif[0-9]{4}$'
      and not exists (select 1 from private.nickname_changes where user_id = pg_temp.uid('A')));

    v_n := 0;
    for i in 3..60 loop
      v_r := pg_temp.ck('A', 'Ad ' || i);
      if pg_temp.err(v_r) = 'ok' then v_n := v_n + 1; end if;
    end loop;
    v_r := pg_temp.ck('A', 'Ad 61');
    v_checks := v_checks || pg_temp.mk('T8.06', '60 checks per 10 minutes pass, the 61st -> 55000 nickname_check_limited',
      v_n = 58 and pg_temp.err(v_r) = '55000:nickname_check_limited', v_n::text || ' ' || pg_temp.err(v_r));
    v_r := pg_temp.ck('B', 'Ad 61');
    v_checks := v_checks || pg_temp.mk('T8.07', 'the limit is per user', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    update private.nickname_check_counters set window_start = window_start - interval '11 minutes'
    where user_id = pg_temp.uid('A');
    v_r := pg_temp.ck('A', 'Ad 62');
    v_checks := v_checks || pg_temp.mk('T8.08', 'a new window starts after 10 minutes',
      pg_temp.err(v_r) = 'ok'
      and (select checks from private.nickname_check_counters where user_id = pg_temp.uid('A')) = 1, pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T8', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T9 guest -> permanent (link) and merge tickets
  -- =========================================================================
  begin
    v_step := 'T9';
    v_s := pg_temp.name_of('G2');
    v_n := (select avatar_id from public.profiles where user_id = pg_temp.uid('G2'));
    -- link: same user id, the auth row turns permanent
    update auth.users set is_anonymous = false, email = 'a11-0a-g2@example.invalid' where id = pg_temp.uid('G2');
    v_checks := v_checks || pg_temp.mk('T9.01', 'after linking the automatic name and avatar are kept, setup still pending',
      pg_temp.name_of('G2') = v_s
      and (select avatar_id = v_n and nickname_set_at is null from public.profiles where user_id = pg_temp.uid('G2')));
    v_r := pg_temp.call_as('G2', format('select public.set_profile(%L, %s)', v_s, v_n));
    -- G2's JWT still says anonymous: the table decides
    v_checks := v_checks || pg_temp.mk('T9.02', 'one-click confirm keeps the name and avatar and sets the marker (free)',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'display_name' = v_s
      and (v_r->'resp'->>'avatar_id')::int = v_n and v_r->'resp'->>'nickname_set_at' is not null
      and (v_r->'resp'->'nickname'->>'changes_left')::int = 3, v_r::text);

    -- the same automatic name already chosen by somebody else
    update public.profiles set display_name = 'Kâşif1234' where user_id = pg_temp.uid('G');
    v_r := pg_temp.sp('B', 'Kâşif1234');
    update auth.users set is_anonymous = false, email = 'a11-0a-g@example.invalid' where id = pg_temp.uid('G');
    v_x := pg_temp.sp('GL', 'Kâşif1234');
    v_checks := v_checks || pg_temp.mk('T9.03', 'a linked guest whose automatic name was chosen by another -> nickname_taken',
      pg_temp.err(v_r) = 'ok' and pg_temp.err(v_x) = '55000:nickname_taken', pg_temp.err(v_r) || ' / ' || pg_temp.err(v_x));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T9', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  begin
    v_step := 'T9b';
    perform pg_temp.sp('A', 'Ana Hesap', 4);
    v_s := pg_temp.name_of('G');
    v_r := pg_temp.call_as('G', 'select to_jsonb(public.create_merge_ticket())');
    v_token := v_r->>'resp';
    v_r := pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_token));
    v_checks := v_checks || pg_temp.mk('T9.04', 'claiming a guest ticket keeps both profiles as they were',
      pg_temp.err(v_r) = 'ok' and pg_temp.name_of('A') = 'Ana Hesap'
      and (select avatar_id from public.profiles where user_id = pg_temp.uid('A')) = 4
      and pg_temp.name_of('G') = v_s, v_r::text);
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T9b', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T10 back-fill keeps updated_at; deletion frees the name
  -- =========================================================================
  begin
    v_step := 'T10';
    -- An old guest row: no name and updated_at 40 days ago (inside this test
    -- transaction now() is constant, so an old value is needed to see a change).
    alter table public.profiles disable trigger profiles_set_updated_at;
    update public.profiles set display_name = null, updated_at = now() - interval '40 days'
    where user_id = pg_temp.uid('G');
    alter table public.profiles enable trigger profiles_set_updated_at;
    v_t := (select updated_at from public.profiles where user_id = pg_temp.uid('G'));
    v_t2 := private.guest_last_activity(pg_temp.uid('G'));
    v_x := private.backfill_guest_nicknames();
    v_checks := v_checks || pg_temp.mk('T10.01', 'back-fill names the guest and keeps updated_at exactly',
      pg_temp.name_of('G') ~ '^Kâşif[0-9]{4}$'
      and (select updated_at from public.profiles where user_id = pg_temp.uid('G')) = v_t, v_x::text);
    v_checks := v_checks || pg_temp.mk('T10.02', 'back-fill reports equal checksums and one row',
      v_x->>'updated_at_md5_before' = v_x->>'updated_at_md5_after' and (v_x->>'rows')::int = 1, v_x::text);
    v_checks := v_checks || pg_temp.mk('T10.03', 'the guest''s last activity (A10.6) is unchanged by the back-fill',
      private.guest_last_activity(pg_temp.uid('G')) = v_t2);
    v_checks := v_checks || pg_temp.mk('T10.04', 'the profile trigger is enabled again after the back-fill',
      exists (select 1 from pg_trigger where tgname = 'profiles_set_updated_at'
              and tgrelid = 'public.profiles'::regclass and tgenabled = 'O'));
    v_checks := v_checks || pg_temp.mk('T10.05', 'the migration''s back-fill audit row has equal checksums',
      exists (select 1 from private.admin_audit a where a.action = 'profile.backfill'
              and a.actor_user_id is null and a.target_id is null
              and a.detail ->> 'updated_at_md5_before' = a.detail ->> 'updated_at_md5_after'));

    perform pg_temp.sp('A', 'Silinecek Ad');
    perform pg_temp.ck('A', 'Herhangi Ad');
    perform private.delete_account_cascade(pg_temp.uid('A'), false);
    v_r := pg_temp.sp('B', 'Silinecek Ad');
    v_checks := v_checks || pg_temp.mk('T10.06', 'a deleted account frees its name; change log and counter go with it',
      pg_temp.err(v_r) = 'ok'
      and not exists (select 1 from private.nickname_changes where user_id = pg_temp.uid('A'))
      and not exists (select 1 from private.nickname_check_counters where user_id = pg_temp.uid('A')), pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T10', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T11 answers: set_profile, overview, export; avatar range
  -- =========================================================================
  begin
    v_step := 'T11';
    v_r := pg_temp.sp('A', 'Ada Bir', 7);
    v_checks := v_checks || pg_temp.mk_shape('T11.01', 'set_profile answer has exactly the allowed fields', v_r->'resp',
      array['display_name', 'avatar_id', 'nickname_set_at', 'nickname', 'nickname.changes_left', 'nickname.next_change_at']);
    v_checks := v_checks || pg_temp.mk_leak('T11.02', 'set_profile answer has no id, e-mail or key', v_r,
      array[pg_temp.uid('A')::text, 'example.invalid', 'nickname_key', '"ada bir"']);
    for c in select * from (values ('T11.03', 0), ('T11.04', 13), ('T11.05', -1)) v(id, av)
    loop
      v_r := pg_temp.sp('A', null, c.av);
      v_checks := v_checks || pg_temp.mk(c.id, 'avatar ' || c.av || ' -> 22023 avatar_invalid',
        pg_temp.err(v_r) = '22023:avatar_invalid', pg_temp.err(v_r));
    end loop;
    v_r := pg_temp.sp('A', 'Ada İki', 99);
    v_checks := v_checks || pg_temp.mk('T11.06', 'an invalid avatar stops the whole call (name unchanged)',
      pg_temp.err(v_r) = '22023:avatar_invalid' and pg_temp.name_of('A') = 'Ada Bir', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T11.07', 'avatar 7 is stored',
      (select avatar_id from public.profiles where user_id = pg_temp.uid('A')) = 7);

    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_x := v_r->'resp';
    v_checks := v_checks || pg_temp.mk_shape('T11.08', 'overview has exactly the allowed fields', v_x - 'eras', array[
      'profile', 'profile.display_name', 'profile.created_at', 'profile.avatar_id', 'profile.nickname_set_at',
      'profile.nickname', 'profile.nickname.changes_left', 'profile.nickname.next_change_at',
      'stats', 'stats.games_played', 'stats.average_score', 'stats.best_score', 'stats.daily_streak',
      'recent']);
    v_checks := v_checks || pg_temp.mk('T11.09', 'overview: name, avatar, set time, 3 changes left',
      v_x->'profile'->>'display_name' = 'Ada Bir' and (v_x->'profile'->>'avatar_id')::int = 7
      and v_x->'profile'->>'nickname_set_at' is not null
      and (v_x->'profile'->'nickname'->>'changes_left')::int = 3, v_x::text);
    v_r := pg_temp.call_as('A', 'select public.export_my_data()');
    v_checks := v_checks || pg_temp.mk_shape('T11.10', 'export profile block: name, locale, avatar, created_at',
      v_r->'resp'->'profile', array['display_name', 'locale', 'avatar_id', 'created_at']);
    v_checks := v_checks || pg_temp.mk_leak('T11.11', 'export carries no nickname key or change log', v_r,
      array['nickname_key', 'nickname_changes', 'counted']);
    raise exception using errcode = 'P0001', message = '__a110a_done__';
  exception when others then
    if sqlerrm <> '__a110a_done__' then
      v_checks := v_checks || pg_temp.mk('T11', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- Report
  -- -------------------------------------------------------------------------
  for c in
    select e.x, e.n from jsonb_array_elements(v_checks) with ordinality e(x, n) order by e.n
  loop
    if (c.x->>'ok')::boolean then
      v_passed := v_passed + 1;
      v_report := v_report || format(E'PASS %s %s\n', c.x->>'id', c.x->>'label');
    else
      v_failed := v_failed + 1;
      v_report := v_report || format(E'FAIL %s %s -- %s\n', c.x->>'id', c.x->>'label', c.x->>'info');
    end if;
  end loop;
  raise notice '%', v_report;
  raise exception using errcode = 'P0001', message = format(
    E'A11.0a profile identity tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
    v_passed, v_failed, v_report);
end;
$do$;

rollback;
