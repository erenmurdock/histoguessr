"""A13.2 room game races with real, separate database connections (LOCAL ONLY).

Same idea and same rules as a13_1_room_race.py (whose sessions and users it
uses): it runs only against a PostgreSQL on this computer that has all
migrations, writes its own rows and removes them at the end. Meant for an
otherwise empty test database.

    python supabase/tests/a13_2_room_race.py --port 55432 --db a13

Needs: Python 3 (standard library) and psql on PATH. No password is read.
Exit code 0 only when every check passed.
"""

import argparse
import queue
import sys
import time

from a13_1_room_race import ID, LOCAL_HOSTS, Race, Session, answer

IMG = "a1390000-0000-4000-8000-"
USERS = 11
START = "select public.start_room('%s');"
STATE = "select public.get_room_state('%s');"
GUESS = "select public.submit_room_guess('%s', %d, -7000, 13, 99);"
SKIP = "select public.skip_room_result('%s', %d);"
LEAVE = "select public.leave_room('%s');"
ACCEPTED = {"accepted": True}


class GameRace(Race):
    # -- fixtures -----------------------------------------------------------
    def add_user(self, i):
        self.db.run("insert into auth.users (id, aud, role, is_anonymous, last_sign_in_at) values "
                    "('%s', 'authenticated', 'authenticated', true, now()) on conflict do nothing;" % (ID % i))

    def drop_daily(self):
        """Removes daily sets made of our photos (and the games on them)."""
        self.db.run("create temp table if not exists t_day (d date); truncate t_day; insert into t_day "
                    "select distinct challenge_date from public.daily_challenge_images where image_id::text like '%s%%';"
                    "delete from public.games where daily_date in (select d from t_day);"
                    "delete from public.daily_challenges where challenge_date in (select d from t_day);" % IMG)

    def cleanup(self):
        super().cleanup()
        self.drop_daily()
        self.db.run("delete from public.images where id::text like '%s%%'; delete from public.eras where id = 'a139_e';"
                    "delete from public.regions where id = 'a139_r';" % IMG)

    def fixtures(self):
        for i in range(1, USERS + 1):
            self.add_user(i)
        self.db.run("""begin;
insert into public.eras (id, sort_order, is_active) values ('a139_e', 9139, true);
insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a139_r', 9139, true, 200);
insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
select ('%s' || lpad(n::text, 12, '0'))::uuid, 'real', 'published', 'a139_e', 'a139_r', 'MM', md5('a139-' || n) || '.webp', 1600, 1000, 'x'
from generate_series(1, 30) n;
insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km, location_label_tr,
  location_label_en, result_title_tr, result_title_en, source_url, author, license)
select i.id, 'real', -7391, -7387, 12, 98, 7, 'a', 'a', 'a', 'a', 'https://example.org/a', 'a', 'CC0'
from public.images i where i.era_id = 'a139_e';
insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
select i.id, p, 'a', 'a', 'a', 'a' from public.images i cross join generate_series(1, 3) p where i.era_id = 'a139_e';
commit;""" % IMG)

    # -- helpers ------------------------------------------------------------
    def shift(self, room, seconds):
        """Everything in the room happened that much earlier."""
        v = {"r": room, "s": "interval '%f seconds'" % seconds}
        self.db.run(("begin;"
                     "update private.rooms set created_at = created_at - {s}, phase_ends_at = phase_ends_at - {s} where id = '{r}';"
                     "update private.room_games set started_at = started_at - {s}, finished_at = finished_at - {s} where room_id = '{r}';"
                     "update private.room_players set last_seen_at = last_seen_at - {s} where room_id = '{r}';"
                     "update private.room_guesses set submitted_at = submitted_at - {s} where round_id in "
                     "(select rr.id from private.room_rounds rr join private.room_games g on g.id = rr.game_id where g.room_id = '{r}');"
                     "update private.room_rounds rr set started_at = rr.started_at - {s}, deadline_at = rr.deadline_at - {s}, "
                     "closed_at = rr.closed_at - {s} from private.room_games g where g.id = rr.game_id and g.room_id = '{r}';"
                     "commit;").format(**v))

    def ends_in(self, room, seconds):
        """Moves the room so that its current phase ends that many seconds from now."""
        left = float(self.one("select extract(epoch from phase_ends_at - clock_timestamp()) from private.rooms where id = '%s';" % room))
        self.shift(room, left - seconds)

    def game(self, owner, others):
        """A room in its first open round."""
        self.fresh()
        room, _ = self.room(owner, others)
        r = answer(self.s(owner).run(START % room))
        assert r["status"] == "ok", r
        self.shift(room, 3.05)
        assert answer(self.s(owner).run(STATE % room))["room"]["phase"] == "playing"
        return room

    def row(self, sql):
        return self.one(sql).split("|")

    def phase(self, room):
        return self.one("select phase || ' ' || (select count(*) from private.room_rounds rr join private.room_games g on g.id = rr.game_id "
                        "where g.room_id = r.id and rr.started_at is not null) from private.rooms r where id = '%s';" % room)

    def round1(self, room, where="true"):
        return self.one("select count(*) from private.room_guesses gu join private.room_rounds rr on rr.id = gu.round_id "
                        "join private.room_games g on g.id = rr.game_id where g.room_id = '%s' and rr.round_number = 1 and %s;" % (room, where))

    def free(self, session, sql, name):
        """The call must answer although somebody holds the room."""
        session.send(sql)
        t = time.monotonic()
        try:
            r = answer(session.wait(3))
            self.check(name, r.get("status") == "ok", "%.2f s %s" % (time.monotonic() - t, str(r)[:200]))
            return True
        except queue.Empty:
            self.check(name, False, "it waited")
            return False

    # -- the races ----------------------------------------------------------
    def last_two_guesses(self):
        room = self.game(1, [2])
        a, b = self.s(1), self.s(2)
        a.run("begin;")
        first = answer(a.run(GUESS % (room, 1)))
        b.send(GUESS % (room, 1))
        self.check("G1.1 the second guess waits for the first", self.waiting(b))
        a.run("commit;")
        second = answer(b.wait())
        self.check("G1.2 both are accepted, nothing else is said", (first, second) == (ACCEPTED, ACCEPTED), str((first, second)))
        for i in range(8):
            room = self.game(1, [2])
            a.send(GUESS % (room, 1))
            b.send(GUESS % (room, 1))
            got = (answer(a.wait()), answer(b.wait()))
            self.check("G1.3 the last two at the same time %d: closed once, both scored, at the later guess" % i,
                       got == (ACCEPTED, ACCEPTED) and self.phase(room) == "result 1"
                       and self.round1(room, "not gu.timed_out and gu.round_score > 0") == "2"
                       and self.round1(room, "rr.closed_at = (select max(x.submitted_at) from private.room_guesses x where x.round_id = rr.id)") == "2",
                       str(got) + self.phase(room))

    def double_start(self):
        a, b = self.s(1, 0), self.s(1, 1)
        for i in range(6):
            self.fresh()
            room, _ = self.room(1, [2])
            if i == 0:
                a.run("begin;")
                first = answer(a.run(START % room))["status"]
                b.send(START % room)
                self.check("G2.1 the second click waits", self.waiting(b))
                a.run("commit;")
                got = [first, answer(b.wait())["status"]]
            else:
                a.send(START % room)
                b.send(START % room)
                got = [answer(a.wait())["status"], answer(b.wait())["status"]]
            n = self.row("select (select count(*) from private.room_games where room_id = r.id), (select count(*) from private.room_rounds rr "
                         "join private.room_games g on g.id = rr.game_id where g.room_id = r.id), game_no from private.rooms r where id = '%s';" % room)
            self.check("G2.2 double start %d: one game, 5 photos" % i, "ok" in got and sum("room_not_in_lobby" in x for x in got) == 1
                       and n == ["1", "5", "1"], "%s %s" % (got, n))

    def double_skip(self):
        a, b = self.s(1, 0), self.s(1, 1)
        for i in range(6):
            room = self.game(1, [2])
            for u in (1, 2):
                self.s(u).run(GUESS % (room, 1))
            self.shift(room, 6)
            if i == 0:
                a.run("begin;")
                a.run(SKIP % (room, 1))
                b.send(SKIP % (room, 1))
                self.check("G3.1 the second click waits", self.waiting(b))
                a.run("commit;")
                got = ["ok", answer(b.wait())["status"]]
            else:
                a.send(SKIP % (room, 1))
                b.send(SKIP % (room, 1))
                got = [answer(a.wait())["status"], answer(b.wait())["status"]]
            self.check("G3.2 double skip %d: one step only" % i, got == ["ok", "ok"] and self.phase(room) == "playing 2",
                       "%s %s" % (got, self.phase(room)))

    def guess_or_timeout(self):
        # The guess arrives in time but gets the room after the end.
        room = self.game(1, [2])
        g, holder = self.s(2), Session(self.args)
        self.ends_in(room, 1.5)
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        g.send(GUESS % (room, 1))
        self.waiting(g)
        time.sleep(1.8)
        holder.run("commit;")
        out = " ".join(g.wait())
        self.check("G4.1 the time ran out while the guess waited for the room: refused", "round_closed" in out, out[:200])
        self.s(1).run(STATE % room)
        self.check("G4.2 ... closed at the written time, both empty", self.phase(room) == "result 1"
                   and self.round1(room, "gu.timed_out and rr.closed_at = rr.deadline_at + interval '2 seconds'") == "2", self.phase(room))
        holder.close()
        # Both around the last moment: any order, never something in between.
        seen = set()
        for i in range(10):
            room = self.game(1, [2])
            self.ends_in(room, 0.30)
            time.sleep(max(0.0, 0.10 + 0.02 * i))
            self.s(1).send(STATE % room)
            g.send(GUESS % (room, 1))
            self.s(1).wait()
            r = answer(g.wait())
            time.sleep(0.35)
            self.s(1).run(STATE % room)
            accepted = r == ACCEPTED
            seen.add(accepted)
            self.check("G4.3 guess at the last moment %d: scored, or refused and empty" % i,
                       self.phase(room) == "result 1" and self.round1(room) == "2" and self.round1(room, "gu.round_score is not null") == "2"
                       and self.round1(room, "not gu.timed_out") == ("1" if accepted else "0")
                       and self.round1(room, "rr.closed_at = rr.deadline_at + interval '2 seconds'") == "2"
                       and (accepted or "round_closed" in r["status"]), "%s %s" % (r, self.phase(room)))

    def leave_and_guess(self):
        a, b = self.s(2), self.s(3)
        for i in range(10):
            room = self.game(1, [2, 3])
            self.s(1).run(GUESS % (room, 1))
            if i < 2:  # both orders, one after the other
                x, y = ((a, GUESS % (room, 1)), (b, LEAVE % room))[::1 if i == 0 else -1]
                x[0].run("begin;")
                x[0].run(x[1])
                y[0].send(y[1])
                self.check("G5.1 the later one waits (%d)" % i, self.waiting(y[0]))
                x[0].run("commit;")
                y[0].wait()
            else:
                a.send(GUESS % (room, 1))
                b.send(LEAVE % room)
                got = (answer(a.wait()), answer(b.wait()))
                self.check("G5.2 leaving and the last guess %d: both succeed" % i, got == (ACCEPTED, {"status": "left"}), str(got))
            self.check("G5.3 ... the round is closed once, two scored guesses (%d)" % i,
                       self.phase(room) == "result 1" and self.round1(room, "gu.round_score > 0") == "2" and self.round1(room) == "2",
                       self.phase(room))

    def reading(self):
        room = self.game(1, [2])
        g, holder = self.s(2), Session(self.args)
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        free = self.free(g, STATE % room, "G6.1 O15: open round, room locked, nothing due: the state is read without waiting")
        holder.run("commit;")
        if not free:
            g.wait()
        self.ends_in(room, -1)
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        g.send(STATE % room)
        self.check("G6.2 a step is due: the read waits for the lock", self.waiting(g))
        holder.run("commit;")
        r = answer(g.wait())
        self.check("G6.3 ... and answers with the result", r.get("room", {}).get("phase") == "result", str(r)[:200])
        # Ten pages ask at the moment a round ends: one step, not ten.
        room = self.game(1, range(2, 11))
        self.ends_in(room, -1)
        # All pages are open: a silent owner would lose the room as a second step.
        self.db.run("update private.room_players set last_seen_at = clock_timestamp() where room_id = '%s';" % room)
        v = int(self.one("select version from private.rooms where id = '%s';" % room))
        for u in range(1, 11):
            self.s(u).send(STATE % room)
        got = {answer(self.s(u).wait()).get("room", {}).get("phase") for u in range(1, 11)}
        self.check("G6.4 ten pages ask when a round ends: one step", got == {"result"} and self.round1(room) == "10" and
                   int(self.one("select version from private.rooms where id = '%s';" % room)) == v + 1, str(got))

    def deleted_account(self):
        killer = Session(self.args)
        for i in range(8):
            self.add_user(3)
            room = self.game(1, [2, 3])
            self.s(1).run(GUESS % (room, 1))
            self.s(3).run(GUESS % (room, 1))
            delete = "delete from auth.users where id = '%s';" % (ID % 3)
            if i == 0:
                killer.run("begin; " + delete)
                self.s(2).send(GUESS % (room, 1))
                self.check("G7.1 closing the round waits for the deletion", self.waiting(self.s(2)))
                killer.run("commit;")
                r = answer(self.s(2).wait())
            else:
                killer.send(delete)
                self.s(2).send(GUESS % (room, 1))
                out, r = " ".join(killer.wait()), answer(self.s(2).wait())
                self.check("G7.2 an account is deleted while its round closes %d: no deadlock" % i, "ERROR" not in out and "HATA" not in out, out[:200])
            state = answer(self.s(1).run(STATE % room))
            self.check("G7.3 ... the round closes and the game goes on without it (%d)" % i,
                       r == ACCEPTED and self.phase(room) == "result 1" and len(state["game"]["results"]) == 2
                       and len(state["game"]["players"]) == 2, "%s %s" % (r, self.phase(room)))
        self.add_user(3)
        killer.close()

    def daily_set(self):
        for first in ("room", "daily"):
            self.fresh()
            self.drop_daily()
            room, _ = self.room(1, [2])
            a, d = self.s(1), self.s(11)
            daily = "select public.start_daily_game();"
            x, y = ((a, START % room), (d, daily))[::1 if first == "room" else -1]
            x[0].run("begin;")
            x[0].run(x[1])
            y[0].send(y[1])
            self.check("G8.1 (%s first) the other one waits for today's set" % first, self.waiting(y[0]))
            if first == "daily":
                free = self.free(self.s(2), STATE % room, "G8.2 ... the players of the room read on meanwhile")
            x[0].run("commit;")
            y[0].wait()
            if first == "daily" and not free:
                self.s(2).wait()
            n = self.row("select (select count(*) from public.daily_challenges), (select count(*) from public.daily_challenge_images), "
                         "(select count(*) from private.room_rounds rr join private.room_games g on g.id = rr.game_id where g.room_id = '%s'), "
                         "(select count(*) from private.room_rounds rr join public.daily_challenge_images x on x.image_id = rr.image_id);" % room)
            self.check("G8.3 (%s first) one set of 5, 5 other photos in the room" % first, n == ["1", "5", "5", "0"], str(n))

    def run(self):
        self.cleanup()
        if self.one("select count(*) from public.daily_challenges;") != "0":
            print("Refused: this database has daily sets of its own; use an empty test database.")
            self.db.close()
            return 2
        try:
            self.fixtures()
            for race in (self.last_two_guesses, self.double_start, self.double_skip, self.guess_or_timeout, self.leave_and_guess,
                         self.reading, self.deleted_account, self.daily_set):
                try:
                    race()
                except Exception as e:  # a broken race must not hide the others
                    self.check(race.__name__, False, repr(e)[:300])
                    for session in self.users.values():
                        session.close()
                    self.users = {}
        finally:
            for session in self.users.values():
                session.close()
            self.cleanup()
            left = self.one("select (select count(*) from auth.users where id::text like '13190000-%%') + (select count(*) from private.rooms) "
                            "+ (select count(*) from public.images where id::text like '%s%%') + (select count(*) from public.daily_challenges);" % IMG)
            self.check("G9 own rows removed", left == "0", left)
            self.db.close()
        print("A13.2 room game races: %d passed, %d failed" % (self.passed, self.failed))
        return 0 if self.failed == 0 else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=5432)
    ap.add_argument("--db", required=True)
    ap.add_argument("--user", default="postgres")
    args = ap.parse_args()
    if args.host not in LOCAL_HOSTS:
        print("Refused: this script writes real rows and runs only against this computer (%s)." % ", ".join(LOCAL_HOSTS))
        return 2
    if "=" in args.db or "://" in args.db:
        print("Refused: --db is a database name, not a connection string.")
        return 2
    return GameRace(args).run()


if __name__ == "__main__":
    sys.exit(main())
