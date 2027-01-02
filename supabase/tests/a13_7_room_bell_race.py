"""A13.7 room bell with real commits and separate connections (LOCAL ONLY).

The SQL test plays a commit; here every call is its own transaction: two
players who leave at the same moment, a guess against a leave, a busy room, a
sender that hangs, a reader that only sees what was committed. Same rules as
a13_3_room_race.py (whose sessions, rooms and photos it uses): only against a
PostgreSQL on this computer that has all migrations and a stand-in for the
schema realtime (README, A13.7); writes its own rows and removes them at the
end. Not at the same time as the other race scripts.

    python supabase/tests/a13_7_room_bell_race.py --port 55432 --db a13

Needs: Python 3 (standard library) and psql on PATH. No password is read.
Exit code 0 only when every check passed.
"""

import argparse
import sys
import time

from a13_1_room_race import ID, LOCAL_HOSTS, Session, answer
from a13_2_room_race import ACCEPTED, GUESS, LEAVE, START, STATE
from a13_3_room_race import CLEAN, LinkRace, failed

READY = "select public.set_room_ready('%s', %s);"
BELL = "select public.get_room_state('%s', null, true);"
ENTER = "select public.join_room('%s', true);"


class BellRace(LinkRace):
    # -- helpers ------------------------------------------------------------
    def listen(self):
        """Forgets everything that was sent so far."""
        self.db.run("truncate pg_temp.t_old; insert into pg_temp.t_old select id from realtime.messages;")

    def bells(self):
        """[(key, version), ...] sent and committed since listen()."""
        rows = self.db.run("select substr(m.topic, 6) || ' ' || (m.payload->>'v') from realtime.messages m "
                           "where m.event = 'room' and not exists (select 1 from pg_temp.t_old o where o.id = m.id) "
                           "order by (m.payload->>'v')::integer, 1;")
        return [(r.split()[0], int(r.split()[1])) for r in rows if r]

    def key(self, room):
        return self.one("select channel_key from private.rooms where id = '%s';" % room)

    def version(self, room):
        return int(self.one("select version from private.rooms where id = '%s';" % room))

    # -- the races ----------------------------------------------------------
    def plain(self):
        self.fresh()
        self.listen()
        room, _ = self.room(1, [2, 3])
        got = self.bells()
        self.check("B1.1 a room and two people: one bell per transaction", [v for _, v in got] == sorted({v for _, v in got})
                   and len(got) == 3 and got[-1] == (self.key(room), self.version(room)), str(got))
        self.listen()
        self.s(2).run("begin;")
        self.s(2).run(READY % (room, "true"))
        self.check("B1.2 nothing is sent before the commit", self.bells() == [])
        self.s(2).run("rollback;")
        self.check("B1.3 ... and nothing after a rollback", self.bells() == [])
        self.s(2).run(READY % (room, "true"))
        self.check("B1.4 one bell with the committed version", self.bells() == [(self.key(room), self.version(room))], str(self.bells()))
        self.listen()
        name = answer(self.s(2).run(BELL % room)).get("bell")
        self.check("B1.5 a player reads the channel, reading rings nothing", name == "room:" + self.key(room) and self.bells() == [], str(name))

    def two_leave(self):
        """Two transactions: the second bell goes to the key the first one left."""
        for i in range(8):
            self.fresh()
            room, _ = self.room(1, [2, 3, 4])
            self.listen()
            old, before = self.key(room), self.version(room)
            a, b = (self.s(2), LEAVE % room), (self.s(3), LEAVE % room)
            if i == 0:
                x, y = self.one_after_the_other("B2.1 two leave", a, b, True)
            else:
                x, y = self.both(a, b)
            got = self.bells()
            self.check("B2.2 two leave at the same time %d: two bells, each on the key its people were on" % i,
                       answer(x)["status"] == answer(y)["status"] == "left" and len(got) == 2
                       and got[0] == (old, before + 1) and got[1][1] == before + 2 == self.version(room)
                       and len({old, got[1][0], self.key(room)}) == 3, "%s %s %s %s" % (x, y, got, self.key(room)))

    def leave_and_guess(self):
        for i in range(8):
            room = self.game(1, [2, 3])
            self.s(1).run(GUESS % (room, 1))
            self.listen()
            old = self.key(room)
            a, b = self.both((self.s(2), GUESS % (room, 1)), (self.s(3), LEAVE % room))
            got = self.bells()
            self.check("B3.1 guess and leave end the round together %d: two bells, rising, the last one is the state" % i,
                       answer(a) == ACCEPTED and not failed(b) and self.phase(room) == "result 1" and len(got) == 2
                       and got[0][0] == old and got[0][1] < got[1][1] == self.version(room), "%s %s" % (got, self.version(room)))

    def move(self):
        """Two people change places between two rooms again and again."""
        self.fresh()
        room_a, code_a = self.room(1, [3])
        room_b, code_b = self.room(2, [4])
        self.listen()
        bad = []
        before = self.version(room_a) + self.version(room_b)
        for i in range(20):
            to_a, to_b = (code_b, code_a) if i % 2 == 0 else (code_a, code_b)
            x, y = self.both((self.s(3), ENTER % to_a), (self.s(4), ENTER % to_b))
            if (answer(x)["status"], answer(y)["status"]) != ("ok", "ok"):
                bad.append((x, y))
        got = self.bells()
        self.check("B4.1 changing rooms against each other, 20 times: no deadlock with the bell on", not bad, str(bad[:2])[:300])
        self.check("B4.2 two rooms and two transactions each time: 80 bells, none twice", len(got) == len(set(got)) == 80
                   and self.version(room_a) + self.version(room_b) - before == 80, "%d" % len(got))

    def one_step(self):
        """Ten pages ask in the moment a phase ends: one of them moves the room."""
        for i in range(4):
            self.fresh()
            room, _ = self.room(1, range(2, 11))
            self.s(1).run(START % room)
            self.shift(room, 3.05)
            self.listen()
            for u in range(1, 11):
                self.s(u).send(BELL % room)
            answers = [answer(self.s(u).wait()) for u in range(1, 11)]
            self.check("B5.1 ten ask at the end of the countdown %d: one bell" % i,
                       self.bells() == [(self.key(room), self.version(room))] and all(r["room"]["phase"] == "playing" for r in answers),
                       str(self.bells()))

    def cron(self):
        self.fresh()
        room, _ = self.room(1, [2])
        self.s(1).run(START % room)
        self.shift(room, 75)
        self.listen()
        self.db.run(CLEAN)
        self.check("B6.1 the clean-up job moves a room nobody asks for: one bell", self.bells() == [(self.key(room), self.version(room))]
                   and self.phase(room) != "countdown 0", "%s %s" % (self.bells(), self.phase(room)))

    def sender_hangs(self):
        """Something holds realtime.messages: the action goes on after 0.5 s, without a bell."""
        self.fresh()
        room, _ = self.room(1, [2])
        self.listen()
        holder = Session(self.args)
        holder.run("begin; lock table realtime.messages in access exclusive mode;")
        t = time.monotonic()
        r = answer(self.s(2).run(READY % (room, "true")))
        took = time.monotonic() - t
        holder.run("commit;")
        self.check("B7.1 realtime.messages is locked: the action succeeds, waits at most ~0.5 s",
                   r["status"] == "ok" and 0.3 < took < 2, "%.2f s %s" % (took, str(r)[:200]))
        self.check("B7.2 ... its bell is lost, the next one rings", self.bells() == [])
        self.s(2).run(READY % (room, "false"))
        self.check("B7.3 ... with the version of now", self.bells() == [(self.key(room), self.version(room))], str(self.bells()))
        # The switch is being changed at the same time.
        self.listen()
        holder.run("begin; update private.room_bell_config set enabled = false;")
        r = answer(self.s(2).run(READY % (room, "true")))
        holder.run("commit;")
        self.check("B7.4 switching off never makes a player wait", r["status"] == "ok" and len(self.bells()) == 1, str(r)[:200])
        r = answer(self.s(2).run(READY % (room, "false")))
        name = answer(self.s(2).run(BELL % room))
        self.check("B7.5 switched off: silent, and the page is told", r["status"] == "ok" and len(self.bells()) == 1
                   and "bell" in name and name["bell"] is None)
        holder.run("update private.room_bell_config set enabled = true;")
        holder.close()

    def run(self):
        self.cleanup()
        if self.one("select (select count(*) from public.daily_challenges) + (select count(*) from private.rooms);") != "0":
            print("Refused: this database has rooms or daily sets of its own; use an empty test database.")
            self.db.close()
            return 2
        began = time.monotonic()
        was = self.one("select enabled from private.room_bell_config;")
        try:
            self.db.run("create temp table t_old (id uuid); update private.room_bell_config set enabled = true;")
            self.fixtures()
            for race in (self.plain, self.two_leave, self.leave_and_guess, self.move, self.one_step, self.cron, self.sender_hangs):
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
            self.db.run("update private.room_bell_config set enabled = '%s';" % was)
            left = self.one("select (select count(*) from auth.users where id::text like '13190000-%') + (select count(*) from private.rooms) "
                            "+ (select count(*) from public.games) + (select count(*) from public.daily_challenges);")
            self.check("B9 own rows removed", left == "0", left)
            self.db.close()
        print("A13.7 room bell races: %d passed, %d failed (%.0f s)" % (self.passed, self.failed, time.monotonic() - began))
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
    return BellRace(args).run()


if __name__ == "__main__":
    sys.exit(main())
