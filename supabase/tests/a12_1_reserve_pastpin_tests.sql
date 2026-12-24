-- A12.1 tests: the new product name "PastPin" is a reserved nickname.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back everything.
-- The error message IS the report:
--   "A12.1 reserve pastpin tests: N passed, 0 failed ..." -> all good
--   any line starting with FAIL                           -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor after the A12.1 migration (or in the
-- dry run, see supabase/tests/README.md, "A12.1 kuru deneme ve test sırası").

begin;

do $t$
declare
  v_lines text[] := '{}';
  v_pass int := 0;
  v_fail int := 0;
  v_n int;
  v_name text;
  v_got text;

begin
  -- T1: the term exists once, in filter-key form, reserved + contains
  select count(*) into v_n from private.nickname_blocklist
  where term = 'pastpin' and kind = 'reserved' and match = 'contains';
  if v_n = 1 then v_pass := v_pass + 1;
  else v_fail := v_fail + 1; v_lines := v_lines || ('FAIL T1.01 pastpin term: ' || v_n); end if;

  -- T1.02: the A11.0a seed is untouched (77 terms) plus the new one
  select count(*) into v_n from private.nickname_blocklist;
  if v_n >= 78 then v_pass := v_pass + 1;
  else v_fail := v_fail + 1; v_lines := v_lines || ('FAIL T1.02 term count: ' || v_n); end if;

  -- T1.03: the old names stay reserved
  if exists (select 1 from private.nickname_blocklist where term = 'histoguessr') then v_pass := v_pass + 1;
  else v_fail := v_fail + 1; v_lines := v_lines || 'FAIL T1.03 histoguessr term missing'::text; end if;

  -- T2: the new name in its usual spellings answers nickname_reserved
  foreach v_name in array array['pastpin', 'PastPin', 'PASTPIN', 'Past Pin', 'past_pin',
                                'past.pin', 'Past-Pin', 'P4stP1n', 'PastPin123', 'TheRealPastPin']
  loop
    v_got := coalesce(private.nickname_rule_problem(private.nickname_clean(v_name)), 'ok');
    if v_got = 'nickname_reserved' then v_pass := v_pass + 1;
    else v_fail := v_fail + 1; v_lines := v_lines || ('FAIL T2 ' || v_name || ' -> ' || v_got); end if;
  end loop;

  -- T3: ordinary names that only look alike still pass
  foreach v_name in array array['Pasta Pinar', 'Pastel', 'Pin Usta']
  loop
    v_got := coalesce(private.nickname_rule_problem(private.nickname_clean(v_name)), 'ok');
    if v_got = 'ok' then v_pass := v_pass + 1;
    else v_fail := v_fail + 1; v_lines := v_lines || ('FAIL T3 ' || v_name || ' -> ' || v_got); end if;
  end loop;

  -- T4: no client role can read the list
  if not has_table_privilege('authenticated', 'private.nickname_blocklist', 'select')
     and not has_table_privilege('anon', 'private.nickname_blocklist', 'select')
     and not has_table_privilege('service_role', 'private.nickname_blocklist', 'select') then
    v_pass := v_pass + 1;
  else v_fail := v_fail + 1; v_lines := v_lines || 'FAIL T4 client can read the block list'::text; end if;

  raise exception 'A12.1 reserve pastpin tests: % passed, % failed. (Intentional error: everything is rolled back.)%',
    v_pass, v_fail,
    case when cardinality(v_lines) > 0 then E'\n' || array_to_string(v_lines, E'\n') else '' end;
end
$t$;

rollback;
