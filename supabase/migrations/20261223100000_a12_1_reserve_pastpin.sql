-- A12.1: the product is now called PastPin. Reserve the new name as a
-- nickname, like 'histoguessr' was reserved in A11.0a (the old terms stay).
--
--   * 'pastpin' (filter-key form), kind 'reserved', match 'contains': refused
--     anywhere in a name, with any letter case, separators or leet digits
--     ("PastPin", "Past Pin", "past_pin", "P4stP1n", "PastPin123").
--   * Only names chosen from now on are affected; existing names stay. Count
--     them before / after with the read-only query in supabase/tests/README.md
--     ("A12.1 kuru deneme ve test sırası").
--   * No new function, table or privilege; the public RPC count stays 28.
--
-- Needs A11.0a (private.nickname_blocklist, private.nickname_filter_key).
-- Re-running is safe (on conflict do nothing).

do $pre$
begin
  if to_regclass('private.nickname_blocklist') is null
     or to_regprocedure('private.nickname_filter_key(text)') is null
     or to_regprocedure('private.nickname_rule_problem(text)') is null then
    raise exception 'A12.1 needs the A11.0a migrations first (private.nickname_blocklist).';
  end if;
end
$pre$;

insert into private.nickname_blocklist (term, kind, match)
values (private.nickname_filter_key('pastpin'), 'reserved', 'contains')
on conflict (term) do nothing;

-- Assertion: the term is there in the expected form and the rule refuses the
-- new name in its usual spellings, while an ordinary name still passes.
do $assert$
declare
  v_problems text[] := '{}';
  v_name text;
begin
  if not exists (
    select 1 from private.nickname_blocklist
    where term = 'pastpin' and kind = 'reserved' and match = 'contains'
  ) then
    v_problems := v_problems || 'term pastpin (reserved, contains) missing'::text;
  end if;

  foreach v_name in array array['pastpin', 'PastPin', 'Past Pin', 'past_pin', 'P4stP1n', 'PastPin123', 'TheRealPastPin']
  loop
    if private.nickname_rule_problem(private.nickname_clean(v_name)) is distinct from 'nickname_reserved' then
      v_problems := v_problems || ('not refused: ' || v_name);
    end if;
  end loop;

  if private.nickname_rule_problem(private.nickname_clean('Pasta Pinar')) is not null then
    v_problems := v_problems || 'ordinary name refused: Pasta Pinar'::text;
  end if;

  -- The list is a private table: still no client privilege.
  if has_table_privilege('authenticated', 'private.nickname_blocklist', 'select')
     or has_table_privilege('anon', 'private.nickname_blocklist', 'select')
     or has_table_privilege('service_role', 'private.nickname_blocklist', 'select') then
    v_problems := v_problems || 'a client role can read private.nickname_blocklist'::text;
  end if;

  if cardinality(v_problems) > 0 then
    raise exception 'A12.1 assertion failed: %', array_to_string(v_problems, '; ');
  end if;
  raise notice 'A12.1 assertion passed.';
end
$assert$;
