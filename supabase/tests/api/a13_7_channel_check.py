#!/usr/bin/env python3
"""A13.7 - the live bell of the rooms on the real Supabase Realtime (DEV only).

Opens one room with three guests, listens with real WebSocket connections and
tries what a stranger or a kicked player would try. Takes about 30 seconds.

    python supabase\\tests\\api\\a13_7_channel_check.py

Before: the A13.7 migrations are on dev, the bell is switched on
(update private.room_bell_config set enabled = true;), "Allow public access" is
off in the Realtime settings, CAPTCHA is off and anonymous sign-ins are on.

The address and the publishable key are read from app/config/dev.local.json.
The script refuses to run when that is the project of app/config/prod.local.json
(or when that file is missing, because then it can not know), and it refuses
secret keys. No key, token or channel name is printed. Standard library only.

Output: one PASS/FAIL line per check, then "N passed, M failed" (exit code 1 on
any failure, 2 on a setup problem). It leaves 4 guest accounts (the guest
clean-up deletes them after 30 days) and one closed room (deleted after 12 h).
"""
import base64
import json
import os
import pathlib
import re
import secrets
import socket
import ssl
import struct
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:  # pragma: no cover - odd stdout
    pass

CONFIG = pathlib.Path(__file__).resolve().parents[3] / "app" / "config"
QUIET = 2.5      # seconds to wait before "nobody heard anything" is believed
SOON = 8.0       # a bell or an answer must be here by then
MARK = "a13-7-forged"

BASE = ""
KEY = ""
passed = 0
failed = 0


class Setup(Exception):
    """Something outside the checks is missing; the text is for the reader."""


def check(name, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1
        print("PASS  " + name)
    else:
        failed += 1
        print("FAIL  " + name + ("  [%s]" % clean(detail) if detail != "" else ""))
    return ok


def clean(value):
    """Nothing that opens a door may reach the screen."""
    text = value if isinstance(value, str) else json.dumps(value, ensure_ascii=False, default=str)
    if KEY:
        text = text.replace(KEY, "<key>")
    text = re.sub(r"eyJ[\w-]+\.[\w-]+\.[\w-]*", "<token>", text)
    text = re.sub(r"sb_[a-z]+_[\w-]+", "<key>", text)
    return re.sub(r"[0-9a-f]{32}", "<channel>", text)[:300]


# ---------------------------------------------------------------------------
# Which project
# ---------------------------------------------------------------------------
def project_of(path):
    try:
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        url, key = data.get("SUPABASE_URL") or "", data.get("SUPABASE_PUBLISHABLE_KEY") or ""
    except (OSError, ValueError, AttributeError):
        raise Setup("app/config/%s is missing or not valid JSON." % path.name) from None
    m = re.fullmatch(r"https://([a-z0-9]{20})\.supabase\.co/?", str(url).strip().lower())
    if not m:
        raise Setup("SUPABASE_URL in app/config/%s is not https://<ref>.supabase.co." % path.name)
    return m.group(1), str(key).strip()


def check_key(key):
    if not key:
        raise Setup("SUPABASE_PUBLISHABLE_KEY is empty.")
    if key.startswith("sb_publishable_"):
        return
    role = None
    if key.count(".") == 2:
        part = key.split(".")[1]
        try:
            role = json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4))).get("role")
        except (ValueError, AttributeError):
            pass
    if role != "anon":
        raise Setup("REFUSED: the key is not a publishable (or anon) key.")


def load():
    global BASE, KEY
    ref, key = project_of(CONFIG / "dev.local.json")
    if ref == project_of(CONFIG / "prod.local.json")[0]:
        raise Setup("REFUSED: dev.local.json points to the live project.")
    check_key(key)
    BASE, KEY = "https://%s.supabase.co" % ref, key


# ---------------------------------------------------------------------------
# HTTP
# ---------------------------------------------------------------------------
def http(path, body, token=None, headers=None):
    h = {"Content-Type": "application/json", "apikey": KEY, **(headers or {})}
    if token:
        h["Authorization"] = "Bearer " + token
    req = urllib.request.Request(BASE + path, data=json.dumps(body).encode(), method="POST", headers=h)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            status, raw = r.status, r.read()
    except urllib.error.HTTPError as e:
        status, raw = e.code, e.read()
    except OSError as e:
        raise Setup("No connection to the project (%s)." % type(e).__name__) from None
    try:
        return status, json.loads(raw or b"null")
    except ValueError:
        return status, None


class Guest:
    def __init__(self, name):
        self.name = name
        status, data = http("/auth/v1/signup", {"data": {}})
        if status != 200 or not isinstance(data, dict) or "access_token" not in data:
            code = data.get("error_code") or data.get("msg") if isinstance(data, dict) else None
            raise Setup("Guest sign-in failed (%s, %s): is CAPTCHA off, are anonymous sign-ins on, was the hourly limit reached?" % (status, code))
        self.token, self.id = data["access_token"], data["user"]["id"]

    def rpc(self, name, **args):
        status, data = http("/rest/v1/rpc/" + name, args, self.token)
        return data if status == 200 else {"status": "ERROR", "http": status, "body": data}

    def room(self, room_id, bell=True):
        return self.rpc("get_room_state", p_room_id=room_id, p_known_version=None, p_bell=bell)


# ---------------------------------------------------------------------------
# A small WebSocket client (RFC 6455) that speaks the Realtime protocol 1.0.0
# ---------------------------------------------------------------------------
class Socket:
    def __init__(self):
        u = urllib.parse.urlsplit(BASE)
        secure = u.scheme == "https"
        self.lock, self.ref = threading.Lock(), 0
        self.got, self.news, self.dead = [], threading.Condition(), None
        try:
            s = socket.create_connection((u.hostname, u.port or (443 if secure else 80)), timeout=15)
            if secure:
                s = ssl.create_default_context().wrap_socket(s, server_hostname=u.hostname)
            nonce = base64.b64encode(os.urandom(16)).decode()
            s.sendall(("GET /realtime/v1/websocket?apikey=%s&vsn=1.0.0 HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\n"
                       "Connection: Upgrade\r\nSec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n\r\n"
                       % (urllib.parse.quote(KEY), u.netloc, nonce)).encode())
            head = b""
            while b"\r\n\r\n" not in head:
                part = s.recv(4096)
                if not part:
                    break
                head += part
        except OSError as e:
            raise Setup("WebSocket: no connection (%s)." % type(e).__name__) from None
        status = head.split(b"\r\n", 1)[0].decode("ascii", "replace")
        if " 101" not in status:
            raise Setup("WebSocket refused: '%s'. Is the Realtime service enabled?" % status[:80])
        s.settimeout(None)
        self.s, self.buf = s, head.split(b"\r\n\r\n", 1)[1]
        threading.Thread(target=self._read, daemon=True).start()

    def _take(self, n):
        while len(self.buf) < n:
            part = self.s.recv(65536)
            if not part:
                raise OSError("closed")
            self.buf += part
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def _read(self):
        text = b""
        try:
            while True:
                a, b = self._take(2)
                size = b & 127
                if size == 126:
                    size = struct.unpack(">H", self._take(2))[0]
                elif size == 127:
                    size = struct.unpack(">Q", self._take(8))[0]
                data, op = self._take(size), a & 15
                if op == 8:
                    raise OSError("closed by the server")
                if op == 9:
                    self._frame(10, data)
                if op in (0, 1, 2):
                    text += data
                    if a & 128:
                        message, text = json.loads(text), b""
                        with self.news:
                            self.got.append((time.monotonic(), message))
                            self.news.notify_all()
        except (OSError, ValueError) as e:
            with self.news:
                self.dead = type(e).__name__
                self.news.notify_all()

    def _frame(self, op, data):
        mask = os.urandom(4)
        n = len(data)
        head = bytes([128 | op]) + (bytes([128 | n]) if n < 126 else bytes([254]) + struct.pack(">H", n))
        with self.lock:
            self.s.sendall(head + mask + bytes(c ^ mask[i % 4] for i, c in enumerate(data)))

    def send(self, topic, event, payload):
        """Sends and returns the answer to exactly this message, or None."""
        self.ref += 1
        ref = str(self.ref)
        if event == "phx_join":
            self.join_ref = ref
        try:
            self._frame(1, json.dumps({"topic": topic, "event": event, "payload": payload, "ref": ref,
                                       "join_ref": getattr(self, "join_ref", ref)}).encode())
        except OSError:
            return None
        found = self.wait(lambda m: m.get("event") == "phx_reply" and m.get("ref") == ref)
        return found[1]["payload"] if found else None

    def wait(self, test, seconds=SOON, start=0):
        end = time.monotonic() + seconds
        with self.news:
            while True:
                for item in self.got[start:]:
                    if test(item[1]):
                        return item
                left = end - time.monotonic()
                if left <= 0 or self.dead:
                    return None
                self.news.wait(left)

    def join(self, channel, token=None, private=True):
        body = {"config": {"broadcast": {"ack": True, "self": False}, "presence": {"enabled": False},
                           "postgres_changes": [], "private": private}}
        if token:
            body["access_token"] = token
        return self.send("realtime:" + channel, "phx_join", body)

    def mark(self):
        return len(self.got)

    def bells(self, start):
        """All broadcasts since mark(): [(seconds, channel, payload), ...]."""
        return [(t, m["topic"], m["payload"]) for t, m in list(self.got[start:]) if m.get("event") == "broadcast"]

    def close(self):
        try:
            self.s.close()
        except OSError:
            pass


def joined(reply):
    return bool(reply) and reply.get("status") == "ok"


def reason(reply, channel):
    """Why a join was refused, without the name that was asked for."""
    r = (reply or {}).get("response")
    return "no answer" if reply is None else re.sub(re.escape(channel), "<name>", json.dumps(r, sort_keys=True))


def version_of(bell):
    try:
        return bell[2]["payload"]["v"]
    except (KeyError, TypeError):
        return None


# ---------------------------------------------------------------------------
# The checks
# ---------------------------------------------------------------------------
def run(sockets):
    def open_socket():
        sockets.append(Socket())
        return sockets[-1]

    print("Four guests, one room ...")
    a, b, c, x = (Guest(n) for n in ("owner", "player", "kicked", "stranger"))
    r = a.rpc("create_room")
    if r.get("status") != "ok":
        raise Setup("create_room failed: " + clean(r))
    room, code = r["room"]["room_id"], r["room"]["code"]
    try:
        for g in (b, c):
            r = g.rpc("join_room", p_code=code)
            if r.get("status") != "ok":
                raise Setup("join_room failed: " + clean(r))
        play(a, b, c, x, room, open_socket)
    finally:
        for g in (c, b, a):
            try:
                g.rpc("leave_room", p_room_id=room)
            except Setup:
                pass
        print("\nGuests left behind (the clean-up deletes them after 30 days): " + ", ".join(g.id for g in (a, b, c, x)))


def play(a, b, c, x, room, open_socket):
    print("\n== a) who is told the channel")
    states = [g.room(room) for g in (a, b, c)]
    if any(s.get("http") == 404 for s in states):
        raise Setup("get_room_state with p_bell does not exist: are the A13.7 migrations applied?")
    if any("bell" in s and s["bell"] is None for s in states):
        raise Setup("The bell is off. SQL Editor: update private.room_bell_config set enabled = true;")
    name = states[0].get("bell")
    check("the three players get the same channel", isinstance(name, str) and re.fullmatch(r"room:[0-9a-f]{32}", name) is not None
          and all(s.get("bell") == name for s in states), states[0])
    if not isinstance(name, str):
        return
    check("the old call (two arguments) has no bell", "bell" not in a.rpc("get_room_state", p_room_id=room, p_known_version=None))
    r = x.room(room)
    check("a stranger gets room_not_found", "room_not_found" in json.dumps(r), r)
    check("... and no channel", "room:" not in json.dumps(r), r)

    print("\n== b) who may listen")
    sa, sb, sc, sx, sn = (open_socket() for _ in range(5))
    for g, s in ((a, sa), (b, sb), (c, sc)):
        reply = s.join(name, g.token)
        check("the %s may join" % g.name, joined(reply), reply)
    other = "room:" + secrets.token_hex(16)
    known, unknown = sx.join(name, x.token), sx.join(other, x.token)
    check("the stranger may not, although they know the name", known is not None and not joined(known), known)
    check("... with the same answer as for a channel that does not exist", unknown is not None and not joined(unknown)
          and reason(known, name) == reason(unknown, other), [reason(known, name), reason(unknown, other)])
    reply = sn.join(name)
    check("without an account (anon) nobody may", reply is not None and not joined(reply), reply)
    reply = sn.join(name, private=False)
    check("a public channel of the same name is refused (Realtime settings: Allow public access = off)",
          reply is not None and not joined(reply), reply)

    print("\n== c) the bell")
    # The first connection of a day makes Supabase create today's partition; a
    # bell before that is lost. Hence up to three tries for the first one only.
    for attempt in range(3):
        time.sleep(1)
        marks = [(s, s.mark()) for s in (sa, sb, sc, sx, sn)]
        began = time.monotonic()
        state = b.rpc("set_room_ready", p_room_id=room, p_ready=attempt % 2 == 0)
        if sa.wait(lambda m: m.get("event") == "broadcast", SOON if attempt == 2 else 4, marks[0][1]):
            break
    time.sleep(QUIET)
    heard = [s.bells(m) for s, m in marks]
    check("one change: each of the three hears exactly one bell", [len(h) for h in heard[:3]] == [1, 1, 1], [len(h) for h in heard])
    check("the stranger and anon hear nothing", not heard[3] and not heard[4], heard[3:])
    if heard[0]:
        when, topic, body = heard[0][0]
        inner = body.get("payload") if isinstance(body, dict) else None
        check("the message is {v}, plus at most the random id of Supabase", isinstance(inner, dict) and set(inner) <= {"v", "id"}, body)
        check("... event 'room', and around it only technical fields", body.get("event") == "room"
              and set(body) <= {"event", "payload", "type", "meta"}, body)
        check("v is the version of the room now", version_of(heard[0][0]) == state.get("version"), [version_of(heard[0][0]), state.get("version")])
        check("nothing of the room is in it (room, user, code, names)", not any(
            str(w) in json.dumps(body) for w in (room, a.id, b.id, c.id, state["room"]["code"], *(p["display_name"] for p in state["players"]))), body)
        print("      heard %.0f ms after the request was sent" % ((when - began) * 1000))

    print("\n== d) nobody can send")
    marks = [(s, s.mark()) for s in (sa, sb, sc)]
    forged = {"type": "broadcast", "event": "room", "payload": {"v": 999999, "mark": MARK}}
    reply = sb.send("realtime:" + name, "broadcast", forged)
    check("a player sends over the WebSocket: not accepted", not joined(reply), reply)
    for who, token in (("player", b.token), ("stranger", x.token), ("anon", None)):
        for private in (True, False):
            http("/realtime/v1/api/broadcast", {"messages": [{"topic": name, "event": "room", "payload": forged["payload"], "private": private}]}, token)
    status, data = http("/rest/v1/rpc/send", {"payload": forged["payload"], "event": "room", "topic": name}, b.token,
                        {"Content-Profile": "realtime"})
    check("realtime.send can not be called through the API", status >= 400, [status, data])
    status, data = http("/rest/v1/messages", {"topic": name, "event": "room", "extension": "broadcast", "payload": forged["payload"]}, b.token,
                        {"Content-Profile": "realtime"})
    check("no row can be written to realtime.messages through the API", status >= 400, [status, data])
    time.sleep(QUIET)
    check("nothing of all that reached anybody (WebSocket, REST private and public)", not any(s.bells(m) for s, m in marks),
          [s.bells(m) for s, m in marks])

    print("\n== e) a player is kicked while listening")
    seat = next(p for p in a.room(room)["players"] if p["seat"] == c.room(room)["me"]["seat"])
    marks = [(s, s.mark()) for s in (sa, sb, sc)]
    state = a.rpc("kick_room_player", p_room_id=room, p_seat=seat["seat"], p_join_no=seat["join_no"])
    time.sleep(QUIET)
    heard = [s.bells(m) for s, m in marks]
    check("everybody on the old channel hears this one bell, with the last version", all(
        len(h) == 1 and h[0][1] == "realtime:" + name and version_of(h[0]) == state.get("version") for h in heard), heard)
    fresh, same = a.room(room).get("bell"), b.room(room).get("bell")
    check("the others get a new channel", isinstance(fresh, str) and fresh == same != name)
    gone = c.room(room)
    check("the kicked one is told so and gets none", gone.get("status") == "kicked" and "room:" not in json.dumps(gone), gone)
    check("the others join the new channel on the same connection", joined(sa.join(fresh, a.token)) and joined(sb.join(fresh, b.token)))
    sk = open_socket()
    reply = sk.join(fresh, c.token)
    check("the kicked one may not join it, even knowing the name", reply is not None and not joined(reply), reply)
    reply = sk.join(name, c.token)
    check("... nor the old one again", reply is not None and not joined(reply), reply)
    marks = [(s, s.mark()) for s in (sa, sb, sc, sk)]
    for ready in (False, True):
        b.rpc("set_room_ready", p_room_id=room, p_ready=ready)
    time.sleep(QUIET)
    heard = [s.bells(m) for s, m in marks]
    check("two more changes: the others hear both on the new channel", all(
        [h[1] for h in hs] == ["realtime:" + fresh] * 2 for hs in heard[:2]), heard[:2])
    check("the open connection of the kicked one stays silent", not heard[2] and not heard[3] and not sc.dead,
          heard[2:] if not sc.dead else "it was closed (%s), so this proves nothing" % sc.dead)

    print("\n== f) the room closes")
    for g in (b, a):
        g.rpc("leave_room", p_room_id=room)
    reply = sk.join(fresh, a.token)
    check("nobody may listen to a closed room", reply is not None and not joined(reply), reply)


def main():
    sockets = []
    try:
        load()
        run(sockets)
    except Setup as e:
        print("\nSTOPPED: %s" % e)
        print("%d passed, %d failed (not finished)" % (passed, failed))
        return 2
    finally:
        for s in sockets:
            s.close()
    print("\n%d passed, %d failed" % (passed, failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
