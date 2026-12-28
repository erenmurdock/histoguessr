"""A13.3 races with real, separate database connections (LOCAL ONLY).

Round end against account deletion, finished game against guest transfer,
clean-up against running requests. Same rules as a13_2_room_race.py (whose
sessions, rooms and photos it uses): it runs only against a PostgreSQL on this
computer that has all migrations, writes its own rows and removes them at the
end. Needs an otherwise empty test database, and not at the same time as the
other two race scripts.

    python supabase/tests/a13_3_room_race.py --port 55432 --db a13

Needs: Python 3 (standard library) and psql on PATH. No password is read.
Exit code 0 only when every check passed.
"""

import argparse
import json
import sys
import time

from a13_1_room_race import ID, LOCAL_HOSTS, Session, answer
from a13_2_room_race import ACCEPTED, GUESS, LEAVE, STATE, GameRace

DELETE = "select public.delete_my_account('DELETE');"
CLEAN = "select private.cleanup_rooms(100);"
AGO = "clock_timestamp() - interval '%s'"


def failed(lines):
    text = " ".join(lines)
    return any(w in text for w in ("ERROR", "HATA", "deadlock"))


class LinkRace(GameRace):
    # -- helpers ------------------------------------------------------------
    def member(self, i):
        """User i as a permanent account that signed in just now."""
        self.add_user(i)
        self.db.run("update auth.users set is_anonymous = false, last_sign_in_at = now() where id = '%s';" % (ID % i))

    def fresh(self):
        super().fresh()
        self.db.run("delete from public.games where user_id::text like '13190000-%';")

    def copies(self, *users):
        """How many copies each of them has: '1 0 1'."""
        return " ".join(self.one("select count(*) from public.games where is_room and user_id = '%s';" % (ID % u)) for u in users)

    def alive(self, i):
        return self.one("select count(*) from auth.users where id = '%s';" % (ID % i)) == "1"

    def last_result(self, owner, others):
        """A room on its last result screen; everybody guessed every round."""
        room = self.game(owner, others)
        for n in range(1, 6):
            for u in [owner, *others]:
                assert answer(self.s(u).run(GUESS % (room, n))) == ACCEPTED
            if n < 5:
                self.shift(room, 10.05)
                assert answer(self.s(owner).run(STATE % room))["room"]["phase"] == "playing"
        assert self.phase(room) == "result 5", self.phase(room)
        return room

    def closed_long_ago(self, users):
        """A finished room with copies, closed 13 hours ago."""
        room = self.last_result(users[0], users[1:])
        for u in users:
            self.s(u).run(LEAVE % room)
        self.db.run("update private.rooms set closed_at = %s where id = '%s';" % (AGO % "13 hours", room))
        return room

    def exists(self, room):
        return self.one("select count(*) from private.rooms where id = '%s';" % room) == "1"

    def both(self, first, second):
        """Runs two (session, sql) at the same time."""
        first[0].send(first[1])
        second[0].send(second[1])
        return first[0].wait(), second[0].wait()

    def one_after_the_other(self, name, first, second, waits):
        """second starts while the transaction of first is still open."""
        first[0].run("begin;")
        a = first[0].run(first[1])
        second[0].send(second[1])
        self.check("%s: the later one %s" % (name, "waits" if waits else "does not wait"), self.waiting(second[0]) == waits)
        if waits:
            first[0].run("commit;")
            return a, second[0].wait()
        b = second[0].wait(5)
        first[0].run("commit;")
        return a, b

    # -- the races ----------------------------------------------------------
    def round_end_and_deletion(self):
        for i in range(8):
            self.member(3)
            room = self.game(1, [2, 3])
            self.s(1).run(GUESS % (room, 1))
            self.s(3).run(GUESS % (room, 1))
            guess, delete = (self.s(2), GUESS % (room, 1)), (self.s(3), DELETE)
            if i == 0:
                a, b = self.one_after_the_other("H1.1 the last guess closes the round, then the account is deleted", guess, delete, True)
            elif i == 1:
                b, a = self.one_after_the_other("H1.2 the account is deleted, then the last guess", delete, guess, True)
            else:
                a, b = self.both(guess, delete)
            self.check("H1.3 round end and deletion %d: both succeed" % i, answer(a) == ACCEPTED and not failed(b) and not self.alive(3),
                       "%s %s" % (a, b))
            state = answer(self.s(1).run(STATE % room))
            self.check("H1.4 ... closed once, scored, the game goes on with two (%d)" % i,
                       self.phase(room) == "result 1" and self.round1(room, "gu.round_score > 0") == "2" and self.round1(room) == "2"
                       and len(state["game"]["players"]) == 2 and len(state["players"]) == 2, "%s %s" % (self.phase(room), state))
        # The one who has not guessed yet: going away is what closes the round.
        for i in range(4):
            self.member(3)
            room = self.game(1, [2, 3])
            self.s(1).run(GUESS % (room, 1))
            a, b = self.both((self.s(2), GUESS % (room, 1)), (self.s(3), DELETE))
            self.check("H1.5 the missing player deletes the account %d: the round closes, nobody waits for them" % i,
                       answer(a) == ACCEPTED and not failed(b) and self.phase(room) == "result 1" and self.round1(room) == "2",
                       "%s %s %s" % (a, b, self.phase(room)))

    def late_leaver_and_deletion(self):
        """Left on the last result (so a copy is due) and deletes the account while the game finishes."""
        for i in range(6):
            self.member(3)
            room = self.last_result(1, [2, 3])
            self.s(3).run(LEAVE % room)
            self.shift(room, 10.05)
            finish, delete = (self.s(1), STATE % room), (self.s(3), DELETE)
            if i == 0:
                a, b = self.one_after_the_other("H2.1 finish first", finish, delete, True)
            elif i == 1:
                b, a = self.one_after_the_other("H2.2 deletion first", delete, finish, True)
            else:
                a, b = self.both(finish, delete)
            self.check("H2.3 finish and deletion of a player who just left %d: both succeed, the others have their copy" % i,
                       answer(a).get("room", {}).get("phase") == "finished" and not failed(b) and not self.alive(3) and self.copies(1, 2, 3) == "1 1 0",
                       "%s %s %s" % (str(a)[:200], b, self.copies(1, 2, 3)))

    def finish_and_claim(self):
        self.member(5)
        total = "select sum(gu.round_score) from private.room_guesses gu join private.room_players p on p.id = gu.player_id where p.user_id = '%s';" % (ID % 4)
        for i in range(8):
            room = self.last_result(1, [4])
            ticket = [x for x in self.s(4).run("select public.create_merge_ticket();") if len(x) == 64][0]
            self.shift(room, 10.05)
            finish, claim = (self.s(1), STATE % room), (self.s(5), "select public.claim_merge_ticket('%s');" % ticket)
            if i == 0:
                a, b = self.one_after_the_other("H3.1 the game finishes, not committed yet, then the transfer", finish, claim, False)
            elif i == 1:
                b, a = self.one_after_the_other("H3.2 the transfer, not committed yet, then the game finishes", claim, finish, False)
            elif i == 2:
                a, b = finish[0].run(finish[1]), claim[0].run(claim[1])
            else:
                a, b = self.both(finish, claim)
            got = self.copies(4, 5)
            self.check("H3.3 finish and transfer %d: no error, exactly one copy, with the guest or moved" % i,
                       answer(a).get("room", {}).get("phase") == "finished" and "moved_games" in answer(b)
                       and got == ("0 1" if answer(b)["moved_games"] == 1 else "1 0"), "%s %s %s" % (str(a)[:150], b, got))
            if i < 3:
                self.check("H3.4 ... %s" % ("moved: it was there before" if i == 2 else "it stays with the guest: written while the transfer ran"),
                           got == ("0 1" if i == 2 else "1 0"), got)
            self.check("H3.5 ... with the points of the room (%d)" % i, self.one(total) == self.one(
                "select total_score from public.games where is_room and user_id in ('%s', '%s');" % (ID % 4, ID % 5)))
            self.db.run("delete from private.merge_tickets where source_user_id = '%s';" % (ID % 4))

    def double_finish(self):
        for i in range(8):
            room = self.last_result(1, [2])
            self.shift(room, 10.05)
            self.both((self.s(1), STATE % room), (self.s(2), STATE % room))
            self.check("H4 both pages ask when the game ends %d: one copy each" % i,
                       self.phase(room) == "finished 5" and self.copies(1, 2) == "1 1", self.copies(1, 2))

    def cleanup_and_requests(self):
        cleaner = Session(self.args)
        # A request holds the room: the clean-up goes on without it.
        room = self.last_result(1, [2])
        self.shift(room, 90)
        a, b = self.one_after_the_other("H5.1 a request holds the overdue room, then the clean-up", (self.s(1), STATE % room), (cleaner, CLEAN), False)
        self.check("H5.2 ... it counts the room as busy and touches nothing", answer(b)["busy"] == 1 and answer(b)["advanced"] == 0, str(b))
        self.check("H5.3 ... the request finished the game", self.phase(room) == "finished 5" and self.copies(1, 2) == "1 1", self.phase(room))
        # The other way round: the request waits for a moment and sees the result.
        room = self.last_result(1, [2])
        self.shift(room, 90)
        a, b = self.one_after_the_other("H5.4 the clean-up holds the overdue room, then a request", (cleaner, CLEAN), (self.s(1), STATE % room), True)
        self.check("H5.5 ... both see one finished game", answer(a)["advanced"] == 1 and answer(b)["room"]["phase"] == "finished"
                   and self.copies(1, 2) == "1 1", "%s %s" % (a, str(b)[:200]))
        for i in range(8):
            room = self.last_result(1, [2])
            self.shift(room, 90)
            a, b = self.both((cleaner, CLEAN), (self.s(1), STATE % room))
            self.check("H5.6 at the same time %d: finished once, one copy each" % i, answer(a)["error"] == 0
                       and answer(b)["room"]["phase"] == "finished" and self.copies(1, 2) == "1 1", "%s %s" % (a, str(b)[:200]))
        cleaner.close()

    def cleanup_and_deletion(self):
        cleaner = Session(self.args)
        for i in range(6):
            self.member(3)
            room = self.closed_long_ago([3, 1])
            clean, delete = (cleaner, CLEAN), (self.s(3), DELETE)
            if i == 0:
                b, a = self.one_after_the_other("H6.1 an account is being deleted, then the clean-up of its old room", delete, clean, False)
                self.check("H6.2 ... busy, the room stays for the next run", answer(a)["busy"] == 1 and self.exists(room), str(a))
            elif i == 1:
                a, b = self.one_after_the_other("H6.3 the old room is being deleted, then the account", clean, delete, True)
            else:
                a, b = self.both(clean, delete)
            self.check("H6.4 clean-up and deletion %d: no error, the account is gone" % i, answer(a)["error"] == 0 and not failed(b) and not self.alive(3),
                       "%s %s" % (a, b))
            last = answer(cleaner.run(CLEAN))
            self.check("H6.5 ... after the next run the room is gone, the copy of the other one is there (%d)" % i,
                       not self.exists(room) and last["error"] == 0 and self.copies(1) == "1", str(last))
        cleaner.close()

    def two_cleanups(self):
        x, y = Session(self.args), Session(self.args)
        for i in range(5):
            room = self.closed_long_ago([1, 2])
            self.db.run("update private.room_game_players set copied_at = null; delete from public.games where is_room;")
            if i == 0:
                a, b = self.one_after_the_other("H7.1 two clean-ups", (x, CLEAN), (y, CLEAN), False)
            else:
                a, b = self.both((x, CLEAN), (y, CLEAN))
            a, b = answer(a), answer(b)
            self.check("H7.2 two clean-ups %d: every copy once, the room deleted once" % i,
                       a["copied"] + b["copied"] == 2 and a["deleted"] + b["deleted"] == 1 and a["error"] + b["error"] + a["copies_lost"] + b["copies_lost"] == 0
                       and self.copies(1, 2) == "1 1" and not self.exists(room), "%s %s" % (a, b))
        x.close()
        y.close()

    def guest_comes_back(self):
        """The guest clean-up made its list; before their turn a guest enters a room."""
        cleaner, holder = Session(self.args), Session(self.args)
        cleaner.run("set statement_timeout = '30s';")
        self.fresh()
        two = "'%s', '%s'" % (ID % 6, ID % 7)
        for i in (6, 7):
            self.add_user(i)
        self.db.run("begin; alter table public.profiles disable trigger profiles_set_updated_at;"
                    "update public.profiles set updated_at = now() - make_interval(days => 40 + (user_id = '%s')::int) where user_id in (%s);"
                    "alter table public.profiles enable trigger profiles_set_updated_at;"
                    "update auth.users set created_at = now() - interval '50 days', last_sign_in_at = now() - interval '50 days' where id in (%s); commit;"
                    % (ID % 6, two, two))
        room, code = self.room(1)
        holder.run("begin; select 1 from public.profiles where user_id = '%s' for no key update;" % (ID % 6))
        cleaner.send("select private.cleanup_guest_accounts_run(false, 10, array[%s]::uuid[], null);" % two)
        self.check("H8.1 the clean-up waits at the first of two guests", self.waiting(cleaner))
        joined = answer(self.s(7).run("select public.join_room('%s');" % code))
        holder.run("rollback;")
        r = answer(cleaner.wait())
        self.check("H8.2 the second one is back in a room meanwhile and is kept", joined["status"] == "ok" and r["eligible"] == 2 and r["deleted"] == 1
                   and r["skipped"]["changed"] == 1 and not self.alive(6) and self.alive(7) and self.active(room) == "2", json.dumps(r))
        cleaner.close()
        holder.close()

    def run(self):
        self.cleanup()
        if self.one("select (select count(*) from public.daily_challenges) + (select count(*) from private.rooms);") != "0":
            print("Refused: this database has rooms or daily sets of its own; use an empty test database.")
            self.db.close()
            return 2
        began = time.monotonic()
        try:
            self.fixtures()
            for race in (self.round_end_and_deletion, self.late_leaver_and_deletion, self.finish_and_claim, self.double_finish,
                         self.cleanup_and_requests, self.cleanup_and_deletion, self.two_cleanups, self.guest_comes_back):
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
            left = self.one("select (select count(*) from auth.users where id::text like '13190000-%') + (select count(*) from private.rooms) "
                            "+ (select count(*) from public.games) + (select count(*) from public.daily_challenges);")
            self.check("H9 own rows removed", left == "0", left)
            self.db.close()
        print("A13.3 room link races: %d passed, %d failed (%.0f s)" % (self.passed, self.failed, time.monotonic() - began))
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
    return LinkRace(args).run()


if __name__ == "__main__":
    sys.exit(main())
