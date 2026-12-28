"""A13.4 real answers of the 12 room RPCs, saved as fixtures (LOCAL ONLY).

The Dart models are tested against what the server really says, never against
hand-written JSON. This script plays a 2 and a 10 player room on a LOCAL
PostgreSQL that has all migrations, saves the raw answers to
app/test/fixtures/room/ and removes its own rows. Same rules and sessions as
a13_2_room_race.py: only this computer, an otherwise empty test database.

    python supabase/tests/a13_4_room_samples.py --port 55432 --db a13
    python supabase/tests/a13_4_room_samples.py --port 55432 --db a13 --check

--check writes nothing: it makes the answers again and compares field names
and types with the saved files (ids, codes and times differ every time).
Exit code 0 only when everything was made (or matched).
"""

import argparse
import json
import pathlib
import re
import sys

from a13_1_room_race import ID, LOCAL_HOSTS, Session
from a13_2_room_race import IMG, LEAVE, SKIP, START, STATE, USERS, GameRace

OUT = pathlib.Path(__file__).resolve().parents[2] / "app" / "test" / "fixtures" / "room"
GUESS = "select public.submit_room_guess('%s', %d, %s, %s, %s);"
CREATE = "select public.create_room(array['a139_e'], null, null, 60);"
JOIN = "select public.join_room('%s');"
NOBODY = "00000000-0000-4000-8000-000000000000"
# Cannot be provoked: 20 random room codes in a row would have to be taken.
NOT_PROVOKED = {"room_unavailable"}


def shape(value):
    """Field names and types only."""
    if isinstance(value, dict):
        return {k: shape(v) for k, v in sorted(value.items())}
    if isinstance(value, list):
        return sorted({json.dumps(shape(v), sort_keys=True) for v in value})
    if isinstance(value, bool):
        return "bool"
    if isinstance(value, (int, float)):
        return "number"
    return "null" if value is None else "string"


class Samples(GameRace):
    def __init__(self, args):
        super().__init__(args)
        self.made, self.errors = {}, []
        quiet = self.db.run

        def run(sql):  # a broken fixture must not pass silently
            out = quiet(sql)
            if any("ERROR:" in line or "HATA:" in line for line in out):
                raise RuntimeError(" ".join(out)[:400])
            return out
        self.db.run = run

    # -- fixtures -----------------------------------------------------------
    def fixtures(self):
        """Photo n is always round n: with a full story / AI / Turkish story / no story / no English label."""
        super().fixtures()
        self.add_user(12)
        self.db.run("""set session_replication_role = replica;
update public.image_answers set year_min = 1950 + right(image_id::text, 2)::int, year_max = 1950 + right(image_id::text, 2)::int,
  lat = 41.01, lng = 28.97, acceptance_radius_km = 5, location_label_tr = 'Örnek şehir', location_label_en = 'Sample city',
  result_title_tr = 'Örnek başlık', result_title_en = 'Sample title', source_url = 'https://example.org/photo',
  author = 'Sample author', license = 'CC BY 4.0'
where image_id::text like '{i}%';
update public.image_answers set story_tr = 'Örnek hikâye.', story_en = 'Sample story.', story_source_url = 'https://example.org/story'
where image_id = '{i}000000000001';
update public.images set kind = 'ai', ai_check_clothing = true, ai_check_architecture = true, ai_check_objects_text = true where id = '{i}000000000002';
update public.image_answers set kind = 'ai', year_max = 1960, source_url = null, author = null, license = null,
  ai_model = 'sample-model', ai_prompt = 'never sent', ai_generated_on = '2026-01-02' where image_id = '{i}000000000002';
update public.image_answers set story_tr = 'Yalnız Türkçe.' where image_id = '{i}000000000003';
update public.images set status = 'draft' where id::text like '{i}%' and right(id::text, 2)::int > 10;
insert into public.daily_challenges (challenge_date) values (private.daily_date_at(now())) on conflict do nothing;
insert into public.daily_challenge_images (challenge_date, position, image_id)
  select private.daily_date_at(now()), n - 5, ('{i}' || lpad(n::text, 12, '0'))::uuid from generate_series(6, 10) n on conflict do nothing;
update auth.users set is_anonymous = false where id = '{member}';
update public.profiles set display_name = 'Pusula', avatar_id = 7 where user_id = '{member}';
set session_replication_role = origin;""".format(i=IMG, member=ID % 2))

    # -- helpers ------------------------------------------------------------
    def ask(self, user, sql):
        lines = self.s(user).run(sql)
        for line in lines:
            if line.startswith("{"):
                return json.loads(line)
        raise RuntimeError("%s -> %s" % (sql, " ".join(lines)[:300]))

    def save(self, name, value):
        assert name not in self.made, name
        self.made[name] = value
        return value

    def state(self, name, user, room, phase):
        r = self.save(name, self.ask(user, STATE % room))
        assert r["room"]["phase"] == phase, (name, r["room"]["phase"])
        return r

    def fail(self, session, rpc, sql, code):
        """Keeps the SQLSTATE and message of a refused call."""
        out = " ".join(session.run("\\set VERBOSITY verbose\n" + sql + "\n\\set VERBOSITY terse"))
        m = re.search(r"\b([0-9A-Z]{5}): +([a-z_]+)", out)
        assert m and m.group(2) == code, (rpc, code, out[:300])
        self.errors.append({"rpc": rpc, "code": m.group(1), "message": m.group(2)})

    def start(self, owner, room):
        """Starts the game and gives round n photo n (same shapes every run)."""
        r = self.ask(owner, START % room)
        self.db.run("""set session_replication_role = replica; begin;
update private.room_rounds rr set image_id = ('{i}' || lpad((rr.round_number + 20)::text, 12, '0'))::uuid
  from private.room_games g where g.id = rr.game_id and g.room_id = '{r}' and g.finished_at is null;
update private.room_rounds rr set image_id = ('{i}' || lpad(rr.round_number::text, 12, '0'))::uuid
  from private.room_games g where g.id = rr.game_id and g.room_id = '{r}' and g.finished_at is null;
commit; set session_replication_role = origin;""".format(i=IMG, r=room))
        return r

    def everybody(self, room, users):
        """Keeps people connected although the script moves the clock."""
        for u in users:
            self.ask(u, STATE % room)

    def guess(self, user, room, number, year=1955, lat=41.5, lng=29.25):
        return self.ask(user, GUESS % (room, number, year, lat, lng))

    def next_round(self, room, users):
        self.ends_in(room, -0.05)
        self.everybody(room, users)

    # -- the rooms ----------------------------------------------------------
    def two(self):
        self.fresh()
        made = self.save("create_ok", self.ask(1, CREATE))
        room, code = made["room"]["room_id"], made["room"]["code"]
        self.save("create_in_other_room", self.ask(1, CREATE))
        self.save("join_ok", self.ask(2, JOIN % code))
        self.ask(2, "select public.set_room_ready('%s', true);" % room)
        lobby = self.state("lobby_2", 1, room, "lobby")
        self.save("unchanged", self.ask(1, "select public.get_room_state('%s', %d);" % (room, lobby["version"])))

        self.save("countdown_2", self.start(1, room))
        self.save("join_in_progress", self.ask(3, JOIN % code))
        self.next_round(room, (1, 2))
        self.state("playing_2_open", 1, room, "playing")
        self.save("accepted", self.guess(1, room, 1))
        self.state("playing_2_sent", 1, room, "playing")
        self.state("playing_2_other_sent", 2, room, "playing")
        self.save("join_again_playing", self.ask(1, JOIN % code))
        self.guess(2, room, 1, 1990, -33.86, 151.2)
        self.state("result_2", 1, room, "result")

        self.next_round(room, (1, 2))
        self.state("playing_2_round2", 2, room, "playing")
        self.ends_in(room, -0.05)
        self.state("result_2_nobody", 1, room, "result")

        self.next_round(room, (1, 2))
        self.ends_in(room, 1.5)  # after the deadline, inside the tolerance
        self.everybody(room, (1, 2))  # both are here: no early close
        self.ask(1, GUESS % (room, 3, "null", "null", "null"))
        self.state("playing_2_blank", 1, room, "playing")
        self.guess(2, room, 3)

        # The answer row was removed by hand (SQL Editor): the room goes on.
        self.ask(1, STATE % room)
        gone = "image_id = '%s000000000003'" % IMG
        self.db.run("set session_replication_role = replica; create temp table t_answer as select * from public.image_answers where %s;"
                    "delete from public.image_answers where %s;" % (gone, gone))
        self.state("result_2_no_answer", 1, room, "result")
        self.db.run("insert into public.image_answers select * from t_answer; drop table t_answer; set session_replication_role = origin;")

        for number in (4, 5):
            self.next_round(room, (1, 2))
            self.guess(1, room, number)
            self.guess(2, room, number)
        self.next_round(room, (1, 2))
        self.state("finished_2", 1, room, "finished")
        self.save("reopen_ok", self.ask(1, "select public.reopen_room('%s');" % room))
        self.save("left", self.ask(2, LEAVE % room))

    def ten(self):
        self.fresh()
        made = self.ask(1, CREATE)
        room, code = made["room"]["room_id"], made["room"]["code"]
        people = range(1, 11)
        for u in people[1:]:
            self.ask(u, JOIN % code)
        self.save("join_full", self.ask(11, JOIN % code))
        self.state("lobby_10", 10, room, "lobby")
        self.save("countdown_10", self.start(1, room))
        self.next_round(room, people)
        for u in range(1, 7):
            self.guess(u, room, 1, 1940 + u, 40 + u / 4, 28.5)
        self.state("playing_10", 3, room, "playing")
        for u in range(7, 11):
            self.guess(u, room, 1, 1900 + u, 10.5, 20.25)
        self.state("result_10", 3, room, "result")
        self.next_round(room, people)
        self.ask(10, LEAVE % room)
        self.state("playing_10_left", 1, room, "playing")
        for number in range(2, 6):
            for u in range(1, 10):
                self.guess(u, room, number, 1950 + u, 41 + u / 10, 29.5)
            if number == 2:
                self.state("result_10_left", 1, room, "result")
            self.next_round(room, range(1, 10))
        self.state("finished_10", 1, room, "finished")

    def refusals(self):
        self.fresh()
        a = self.ask(1, CREATE)["room"]
        b = self.ask(2, CREATE)["room"]
        self.save("join_in_other_room", self.ask(1, JOIN % b["code"]))
        joined = self.ask(3, JOIN % a["code"])
        seat = joined["me"]["seat"]
        join_no = [p["join_no"] for p in joined["players"] if p["seat"] == seat][0]
        self.save("kick_ok", self.ask(1, "select public.kick_room_player('%s', %d, %d);" % (a["room_id"], seat, join_no)))
        self.save("state_kicked", self.ask(3, STATE % a["room_id"]))
        self.save("join_kicked", self.ask(3, JOIN % a["code"]))
        self.save("join_not_found", self.ask(4, JOIN % "222222"))
        for _ in range(9):
            self.ask(4, JOIN % "222222")
        self.save("join_too_many_attempts", self.ask(4, JOIN % a["code"]))
        self.shift(b["room_id"], 7 * 3600)
        self.save("state_closed", self.ask(2, STATE % b["room_id"]))

    def error_codes(self):
        self.fresh()
        one, two, guest = self.s(1), self.s(2), self.s(3)
        nobody = Session(self.args)
        nobody.run("set role authenticated;")
        self.fail(nobody, "create_room", CREATE, "not_authenticated")
        nobody.close()
        for args, code in (("array['no_era']", "invalid_era"), ("null, 'no_region'", "invalid_region"),
                           ("null, null, 'no_kind'", "invalid_kind"), ("null, null, null, 45", "invalid_time_limit")):
            self.fail(one, "create_room", "select public.create_room(%s);" % args, code)
        made = self.ask(1, CREATE)["room"]
        room, code = made["room_id"], made["code"]
        self.fail(one, "start_room", START % room, "not_enough_players")
        self.fail(one, "get_room_state", STATE % NOBODY, "room_not_found")
        self.ask(2, JOIN % code)
        self.ask(3, JOIN % code)
        self.fail(two, "start_room", START % room, "not_room_owner")
        self.fail(one, "kick_room_player", "select public.kick_room_player('%s', 1, 1);" % room, "cannot_kick_self")
        self.fail(one, "kick_room_player", "select public.kick_room_player('%s', 9, 1);" % room, "player_not_found")
        self.fail(two, "set_room_identity", "select public.set_room_identity('%s', 'Başka');" % room, "not_guest")
        self.fail(guest, "set_room_identity", "select public.set_room_identity('%s', 'PUSULA');" % room, "nickname_taken")
        self.fail(guest, "set_room_identity", "select public.set_room_identity('%s', 'x');" % room, "nickname_invalid")
        self.fail(guest, "set_room_identity", "select public.set_room_identity('%s', 'admin');" % room, "nickname_reserved")
        self.fail(guest, "set_room_identity", "select public.set_room_identity('%s', null, 13);" % room, "avatar_invalid")
        self.fail(guest, "set_room_ready", "select public.set_room_ready('%s', null);" % room, "invalid_ready")
        self.ask(1, "select public.update_room_settings('%s', array['a139_e'], null, 'ai', 30);" % room)
        self.fail(one, "start_room", START % room, "not_enough_images")
        self.ask(1, "select public.update_room_settings('%s', array['a139_e'], null, null, 60);" % room)
        self.db.run("update private.rooms set created_at = clock_timestamp() - interval '5 hours 58 minutes' where id = '%s';" % room)
        self.fail(one, "start_room", START % room, "room_expiring")
        self.db.run("update private.rooms set created_at = clock_timestamp() where id = '%s';" % room)

        self.start(1, room)
        self.fail(guest, "set_room_ready", "select public.set_room_ready('%s', true);" % room, "room_not_in_lobby")
        self.fail(guest, "submit_room_guess", GUESS % (room, 1, 1900, 1, 1), "round_closed")
        self.fail(one, "reopen_room", "select public.reopen_room('%s');" % room, "game_not_finished")
        self.next_round(room, (1, 2, 3))
        for args, code in ((("null", "null", "null"), "guess_incomplete"), ((9999, 1, 1), "invalid_year"),
                           ((1900, 91, 1), "invalid_latitude"), ((1900, 1, 181), "invalid_longitude")):
            self.fail(guest, "submit_room_guess", GUESS % ((room, 1) + args), code)
        self.guess(3, room, 1)
        self.fail(guest, "submit_room_guess", GUESS % (room, 1, 1900, 1, 1), "round_already_guessed")
        self.guess(1, room, 1)
        self.guess(2, room, 1)
        self.fail(one, "skip_room_result", SKIP % (room, 1), "too_early")
        self.shift(room, 7 * 3600)
        self.fail(one, "set_room_ready", "select public.set_room_ready('%s', true);" % room, "room_closed")
        self.fresh()
        for _ in range(10):
            self.ask(12, "select public.create_room(p_leave_current => true);")
        self.fail(self.s(12), "create_room", "select public.create_room(p_leave_current => true);", "room_create_limited")

    # -- output -------------------------------------------------------------
    def write(self):
        OUT.mkdir(parents=True, exist_ok=True)
        for old in OUT.glob("*.json"):
            old.unlink()
        for name, value in self.made.items():
            text = json.dumps(value, ensure_ascii=False, indent=1) + "\n"
            (OUT / (name + ".json")).write_text(text, encoding="utf-8", newline="\n")
        print("A13.4 room samples: %d files written" % len(self.made))
        return 0

    def compare(self):
        bad = 0
        saved = {p.stem: json.loads(p.read_text(encoding="utf-8")) for p in OUT.glob("*.json")}
        for name in sorted(set(saved) | set(self.made)):
            if name not in saved or name not in self.made:
                print("FAIL %s: only in %s" % (name, "the server" if name in self.made else "the files"))
                bad += 1
            elif name == "errors":
                if saved[name] != self.made[name]:
                    print("FAIL errors: codes differ")
                    bad += 1
            elif shape(saved[name]) != shape(self.made[name]):
                print("FAIL %s: fields or types differ" % name)
                bad += 1
        print("A13.4 room samples: %d compared, %d differ" % (len(self.made), bad))
        return 1 if bad else 0

    def run(self):
        self.cleanup()
        try:
            self.fixtures()
            for part in (self.two, self.ten, self.refusals, self.error_codes):
                part()
            self.save("errors", self.errors)
        finally:
            for session in self.users.values():
                session.close()
            self.cleanup()
            self.db.close()
        return self.compare() if self.args.check else self.write()


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=5432)
    ap.add_argument("--db", required=True)
    ap.add_argument("--user", default="postgres")
    ap.add_argument("--check", action="store_true", help="compare with the saved files, write nothing")
    args = ap.parse_args()
    if args.host not in LOCAL_HOSTS:
        print("Refused: this script writes real rows and runs only against this computer (%s)." % ", ".join(LOCAL_HOSTS))
        return 2
    if "=" in args.db or "://" in args.db:
        print("Refused: --db is a database name, not a connection string.")
        return 2
    return Samples(args).run()


if __name__ == "__main__":
    sys.exit(main())
