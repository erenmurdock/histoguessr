"""A13.1 room races with real, separate database connections (LOCAL ONLY).

The SQL test runs in one session and cannot show waiting or racing calls. This
script opens several psql sessions against a LOCAL PostgreSQL that has all
migrations, and removes its own rows at the end. It refuses every host except
this computer; for dev use the two-tab trial in supabase/tests/README.md.

    python supabase/tests/a13_1_room_race.py --port 55432 --db a13

Needs: Python 3 (standard library) and psql on PATH. No password is read.
Exit code 0 only when every check passed.
"""

import argparse
import json
import os
import queue
import subprocess
import sys
import threading
import time

LOCAL_HOSTS = ("localhost", "127.0.0.1", "::1")
ID = "13190000-0000-4000-8000-0000000000%02d"


class Session:
    """One psql process = one database connection."""

    def __init__(self, args, user=None):
        # PGHOST, PGHOSTADDR, PGSERVICE ... could point somewhere else.
        env = {k: v for k, v in os.environ.items() if not k.upper().startswith("PG")}
        env["PGCLIENTENCODING"] = "UTF8"
        env["PGAPPNAME"] = "a13_1_race"
        self.p = subprocess.Popen(
            ["psql", "-X", "-q", "-At", "-w", "-v", "VERBOSITY=terse",
             "-h", args.host, "-p", str(args.port), "-U", args.user, "-d", args.db],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            env=env, encoding="utf-8", errors="replace")
        self.q = queue.Queue()
        self.n = 0
        threading.Thread(target=self._read, daemon=True).start()
        self.pid = int(self.run("select pg_backend_pid();")[0])
        self.run("set lock_timeout = '20s'; set statement_timeout = '30s';")
        if user is not None:
            claims = json.dumps({"sub": ID % user, "role": "authenticated", "is_anonymous": True})
            self.run("select set_config('request.jwt.claims', '%s', false); set role authenticated;" % claims)

    def _read(self):
        for line in self.p.stdout:
            self.q.put(line.rstrip("\r\n"))
        self.q.put(None)

    def send(self, sql):
        self.n += 1
        self.p.stdin.write(sql + "\n\\echo __done_%d\n" % self.n)
        self.p.stdin.flush()

    def wait(self, timeout=40):
        end, out = time.monotonic() + timeout, []
        while True:
            line = self.q.get(timeout=max(0.01, end - time.monotonic()))
            if line is None:
                raise RuntimeError("psql ended: " + " ".join(out))
            if line == "__done_%d" % self.n:
                return out
            out.append(line)

    def run(self, sql):
        self.send(sql)
        return self.wait()

    def idle(self):
        """True when the last call has not answered yet."""
        return self.q.empty()

    def close(self):
        try:
            self.p.stdin.close()
            self.p.wait(5)
        except Exception:
            self.p.kill()


def answer(lines):
    for line in lines:
        if line.startswith("{"):
            return json.loads(line)
    return {"status": "ERROR " + " ".join(lines)}


class Race:
    def __init__(self, args):
        self.args, self.passed, self.failed = args, 0, 0
        self.db = Session(args)
        self.users = {}

    def check(self, name, ok, info=""):
        if ok:
            self.passed += 1
        else:
            self.failed += 1
            print("FAIL %s [%s]" % (name, info))

    def one(self, sql):
        return self.db.run(sql)[0]

    def s(self, user, tab=0):
        if (user, tab) not in self.users:
            self.users[(user, tab)] = Session(self.args, user)
        return self.users[(user, tab)]

    def waiting(self, session):
        """Waits up to 3 s for the session to hang on a lock."""
        for _ in range(60):
            if self.one("select count(*) from pg_stat_activity where pid = %d and wait_event_type = 'Lock';" % session.pid) == "1":
                return True
            if not session.idle():
                return False
            time.sleep(0.05)
        return False

    def cleanup(self):
        self.db.run("reset role; delete from private.rooms r where exists (select 1 from private.room_players p "
                    "where p.room_id = r.id and p.user_id::text like '13190000-%');"
                    "delete from auth.users where id::text like '13190000-%';")

    def fresh(self):
        self.db.run("delete from private.rooms r where exists (select 1 from private.room_players p "
                    "where p.room_id = r.id and p.user_id::text like '13190000-%');"
                    "delete from private.room_attempts where user_id::text like '13190000-%';")

    def room(self, owner, others=()):
        r = answer(self.s(owner).run("select public.create_room();"))["room"]
        for o in others:
            assert answer(self.s(o).run("select public.join_room('%s');" % r["code"]))["status"] == "ok"
        return r["room_id"], r["code"]

    def active(self, room):
        return self.one("select count(*) from private.room_players where room_id = '%s' and left_at is null;" % room)

    # -- the races ----------------------------------------------------------
    def last_seat(self):
        self.fresh()
        room, code = self.room(1, range(2, 10))
        a, b = self.s(10), self.s(11)
        a.run("begin;")
        first = answer(a.run("select public.join_room('%s');" % code))
        b.send("select public.join_room('%s');" % code)
        self.check("R1.1 the second person waits for the room", self.waiting(b))
        a.run("commit;")
        second = answer(b.wait())
        self.check("R1.2 one gets in, one is told full", (first["status"], second["status"]) == ("ok", "full"), str(second)[:200])
        self.check("R1.3 exactly 10 people", self.active(room) == "10", self.active(room))
        for i in range(8):
            for u in (10, 11):
                self.s(u).run("select public.leave_room('%s');" % room)
            a.send("select public.join_room('%s');" % code)
            b.send("select public.join_room('%s');" % code)
            got = sorted([answer(a.wait())["status"], answer(b.wait())["status"]])
            self.check("R1.4 free race %d" % i, got == ["full", "ok"] and self.active(room) == "10", str(got))

    def two_tabs(self):
        for leave, want in (("false", "in_other_room"), ("true", "ok")):
            self.fresh()
            a, b = self.s(1, 0), self.s(1, 1)
            a.run("begin;")
            first = answer(a.run("select public.create_room();"))
            b.send("select public.create_room(p_leave_current => %s);" % leave)
            self.check("R2.1 the second tab waits", self.waiting(b))
            a.run("commit;")
            second = answer(b.wait())
            n = self.one("select count(*) from private.room_players where user_id = '%s' and left_at is null;" % (ID % 1))
            self.check("R2.2 two tabs open a room (leave %s): one active room" % leave,
                       first["status"] == "ok" and second["status"] == want and n == "1", "%s, %s active" % (second["status"], n))

    def swap(self):
        self.fresh()
        room_a, code_a = self.room(1, [3])
        room_b, code_b = self.room(2, [4])
        a, b = self.s(3), self.s(4)
        bad = []
        for i in range(25):
            to_a, to_b = (code_b, code_a) if i % 2 == 0 else (code_a, code_b)
            a.send("select public.join_room('%s', true);" % to_a)
            b.send("select public.join_room('%s', true);" % to_b)
            got = (answer(a.wait())["status"], answer(b.wait())["status"])
            if got != ("ok", "ok"):
                bad.append(got)
        self.check("R3.1 A->B and B->A at the same time, 25 times: no deadlock", not bad, str(bad[:2])[:300])
        self.check("R3.2 nobody was lost or doubled", (self.active(room_a), self.active(room_b)) == ("2", "2"))

    def reading(self):
        self.fresh()
        room, _ = self.room(1, [2])
        g = self.s(2)
        holder = Session(self.args)
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        g.send("select public.get_room_state('%s');" % room)
        t = time.monotonic()
        try:
            r = answer(g.wait(3))
            self.check("R4.1 room locked, nothing due: the state is read without waiting", r["status"] == "ok",
                       "%.2f s %s" % (time.monotonic() - t, r["status"]))
            free = True
        except queue.Empty:
            self.check("R4.1 room locked, nothing due: the state is read without waiting", False, "it waited")
            free = False
        holder.run("commit;")
        if not free:
            g.wait()

        self.db.run("update private.room_players set last_seen_at = clock_timestamp() - interval '6 minutes' "
                    "where room_id = '%s' and user_id = '%s';" % (room, ID % 1))
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        g.send("select public.get_room_state('%s');" % room)
        self.check("R4.2 something is due (silent owner): the read waits for the lock", self.waiting(g))
        holder.run("commit;")
        r = answer(g.wait())
        self.check("R4.3 ... and answers with the new owner", r.get("room", {}).get("owner_seat") == 2, str(r)[:200])

        self.db.run("update private.room_players set last_seen_at = clock_timestamp() - interval '10 seconds' "
                    "where room_id = '%s' and user_id = '%s';" % (room, ID % 2))
        holder.run("begin; select 1 from private.room_players where room_id = '%s' for update;" % room)
        g.send("select public.get_room_state('%s');" % room)
        try:
            r = answer(g.wait(3))
            self.check("R4.4 the own row is busy: the seen stamp is skipped, not waited for", r["status"] == "ok", str(r)[:200])
            free = True
        except queue.Empty:
            self.check("R4.4 the own row is busy: the seen stamp is skipped, not waited for", False, "it waited")
            free = False
        holder.run("commit;")
        if not free:
            g.wait()
        holder.close()

    def clock(self):
        self.fresh()
        room, _ = self.room(1, [2])
        g, holder = self.s(2), Session(self.args)
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        g.send("select public.set_room_ready('%s', true);" % room)
        self.check("R5.1 an action waits for the room", self.waiting(g))
        time.sleep(1.2)
        released = holder.run("select clock_timestamp(); commit;")[0]
        r = answer(g.wait())
        self.check("R5.2 its clock is read after the wait", r["status"] == "ok" and self.one(
            "select '%s'::timestamptz >= '%s'::timestamptz;" % (r.get("server_now"), released)) == "t",
            "%s / %s" % (r.get("server_now"), released))
        # The room expires while a call is waiting.
        self.db.run("update private.rooms set created_at = clock_timestamp() - interval '6 hours' + interval '1 second' "
                    "where id = '%s';" % room)
        holder.run("begin; select 1 from private.rooms where id = '%s' for update;" % room)
        g.send("select public.set_room_ready('%s', false);" % room)
        self.waiting(g)
        time.sleep(1.5)
        holder.run("commit;")
        out = " ".join(g.wait())
        self.check("R5.3 a room that expired during the wait is closed", "room_closed" in out, out[:200])
        holder.close()

    def same_name(self):
        self.fresh()
        room, _ = self.room(1, [2, 3])
        a, b = self.s(2), self.s(3)
        a.run("begin;")
        first = answer(a.run("select public.set_room_identity('%s', 'Pusula');" % room))
        b.send("select public.set_room_identity('%s', 'PUSULA');" % room)
        self.check("R6.1 the second guest waits", self.waiting(b))
        a.run("commit;")
        out = " ".join(b.wait())
        self.check("R6.2 the same name at the same time: one winner", first["status"] == "ok" and "nickname_taken" in out, out[:200])

    def run(self):
        self.cleanup()
        self.db.run("insert into auth.users (id, aud, role, is_anonymous, last_sign_in_at) "
                    "select ('13190000-0000-4000-8000-0000000000' || lpad(i::text, 2, '0'))::uuid, 'authenticated', "
                    "'authenticated', true, now() from generate_series(1, 11) i;")
        try:
            for race in (self.last_seat, self.two_tabs, self.swap, self.reading, self.clock, self.same_name):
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
            left = self.one("select (select count(*) from auth.users where id::text like '13190000-%') + "
                            "(select count(*) from private.room_players where user_id::text like '13190000-%');")
            self.check("R9 own rows removed", left == "0", left)
            self.db.close()
        print("A13.1 room races: %d passed, %d failed" % (self.passed, self.failed))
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
    return Race(args).run()


if __name__ == "__main__":
    sys.exit(main())
