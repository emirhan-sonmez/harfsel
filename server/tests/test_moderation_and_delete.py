import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
import uuid
from http.server import ThreadingHTTPServer
from pathlib import Path

from harfsel_server import admin
from harfsel_server import mp_routes
from harfsel_server import nickname as nick
from harfsel_server.app import Context, make_handler
from harfsel_server.store import Store

LISTS = "abc123abc123"


class Clock:
    def __init__(self):
        self.now = 1_800_000_000_000

    def __call__(self):
        return self.now


def fake_replay(log):
    return {"finished": True, "finalScore": int(log.get("score", 0)), "kasa": int(log.get("kasa", 0))}


def fake_bot(seed, skill, mode, bot_seed):
    score = int(1000 + skill * 1000)
    timeline = [{"t": 1000 * i, "stage": 1 + i // 4, "phase": "stage", "kasa": 100 * i, "wordsSolved": i} for i in range(10)]
    return {"score": score, "finishT": 9000, "events": [], "timeline": timeline}


def make_solo_log(score, seed=None):
    events = [{"t": 0, "e": "start"}, {"t": 1000, "e": "guess", "s": "kale"}, {"t": 2000, "e": "guess", "s": "masa"}]
    return {"v": 1, "lists": LISTS, "seed": seed or str(uuid.uuid4().int % 10**18), "events": events, "score": score}


def make_match_log(seed, score, last_t=8000):
    events = [{"t": 0, "e": "start"}, {"t": 4000, "e": "guess", "s": "kale"}, {"t": last_t, "e": "guess", "s": "masa"}]
    return {"v": 1, "lists": LISTS, "seed": str(seed), "m": "match", "events": events, "score": score}


class ModerationAndDeleteTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.db_path = self.tmp.name + "/harfsel.db"
        self.clock = Clock()
        deny = nick.load_deny(Path(__file__).resolve().parent.parent / "harfsel_server" / "nickname-deny.txt")
        self.store = Store(self.db_path)
        self.ctx = Context(self.store, deny, fake_replay, LISTS, fake_bot, lambda t: 0.5, self.clock)
        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.ctx))
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()
        self.base = "http://127.0.0.1:%d" % self.httpd.server_address[1]

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.tmp.cleanup()

    def call(self, path, body=None):
        data = None if body is None else json.dumps(body).encode()
        req = urllib.request.Request(self.base + path, data=data, headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                raw = r.read()
                return r.status, json.loads(raw) if raw and r.headers.get("Content-Type", "").startswith("application/json") else None
        except urllib.error.HTTPError as e:
            raw = e.read()
            return e.code, json.loads(raw) if raw else None

    def submit_solo(self, device, name, score):
        return self.call("/v1/runs", {"deviceId": device, "nickname": name, "log": make_solo_log(score)})

    def test_player_id_opacity_key_perms_and_bot_stability(self):
        key_path = Path(self.tmp.name) / "handle.key"
        self.assertTrue(key_path.exists())
        self.assertEqual(stat.S_IMODE(key_path.stat().st_mode), 0o600)

        a, b = str(uuid.uuid4()), str(uuid.uuid4())
        self.assertEqual(self.submit_solo(a, "Ayşe", 900)[0], 200)
        self.assertEqual(self.submit_solo(b, "Mehmet", 700)[0], 200)

        status, board = self.call("/v1/leaderboard?period=all&deviceId=" + b)
        self.assertEqual(status, 200)
        raw_board = json.dumps(board)
        self.assertNotIn(a, raw_board)
        self.assertNotIn(b, raw_board)
        self.assertEqual(len(board["entries"]), 2)
        for entry in board["entries"]:
            self.assertRegex(entry["playerId"], r"^[0-9a-f]{24}$")
        self.assertEqual(board["selfPlayerId"], board["entries"][1]["playerId"])

        status, join_a = self.call("/v1/mp/join", {"deviceId": a, "nickname": "Ayşe"})
        self.assertEqual(status, 200)
        self.assertEqual(join_a["playerId"], board["entries"][0]["playerId"])
        status, join_b = self.call("/v1/mp/join", {"deviceId": b, "nickname": "Mehmet"})
        self.assertEqual(status, 200)

        status, waiting = self.call("/v1/mp/lobby?ticket=" + join_a["ticket"])
        self.assertEqual(status, 200)
        self.assertNotIn(a, json.dumps(waiting))
        self.assertNotIn(b, json.dumps(waiting))
        self.assertEqual(waiting["you"], 0)
        self.assertEqual([s["playerId"] for s in waiting["seats"]], [join_a["playerId"], join_b["playerId"]])

        self.clock.now += 15000
        status, matched = self.call("/v1/mp/lobby?ticket=" + join_a["ticket"])
        self.assertEqual(status, 200)
        self.assertNotIn(a, json.dumps(matched))
        self.assertNotIn(b, json.dumps(matched))
        match = matched["match"]
        bot_player = next(p for p in match["players"] if p["bot"])
        self.assertEqual(bot_player["playerId"], self.store.bot_player_id(bot_player["nickname"]))
        self.assertRegex(bot_player["playerId"], r"^[0-9a-f]{24}$")

        self.clock.now = match["startAt"] + 4000
        status, prog = self.call("/v1/mp/progress", {
            "matchId": match["matchId"], "deviceId": a,
            "stage": 1, "phase": "stage", "kasa": 200, "wordsSolved": 2,
        })
        self.assertEqual(status, 200)
        self.assertNotIn(a, json.dumps(prog))
        self.assertNotIn(b, json.dumps(prog))
        self.assertTrue(all(p.get("playerId") for p in prog["players"]))

        self.clock.now = match["startAt"] + 8500
        self.assertEqual(self.call("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": a, "log": make_match_log(match["seed"], 2400)})[0], 200)
        self.assertEqual(self.call("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": b, "log": make_match_log(match["seed"], 2000)})[0], 200)
        self.clock.now = match["startAt"] + 9000
        status, res = self.call(f"/v1/mp/result?matchId={match['matchId']}&deviceId={a}")
        self.assertEqual(status, 200)
        self.assertNotIn(a, json.dumps(res))
        self.assertNotIn(b, json.dumps(res))
        self.assertEqual(len(res["standings"]), 3)
        self.assertTrue(all(s.get("playerId") for s in res["standings"]))

        status, trophy = self.call("/v1/leaderboard?period=trophies&deviceId=" + a)
        self.assertEqual(status, 200)
        self.assertNotIn(a, json.dumps(trophy))
        self.assertNotIn(b, json.dumps(trophy))
        self.assertTrue(all(e.get("playerId") for e in trophy["entries"]))

        status, prof = self.call("/v1/profile?deviceId=" + a)
        self.assertEqual(status, 200)
        self.assertNotIn(a, json.dumps(prof))
        self.assertEqual(prof["playerId"], join_a["playerId"])

    def test_duplicate_reports_count_once_and_three_distinct_hide_and_force_rename(self):
        target = str(uuid.uuid4())
        r1, r2, r3 = str(uuid.uuid4()), str(uuid.uuid4()), str(uuid.uuid4())
        self.assertEqual(self.submit_solo(target, "BozukAd", 500)[0], 200)
        board = self.call("/v1/leaderboard?period=all")[1]
        pid = board["entries"][0]["playerId"]

        self.assertEqual(self.call("/v1/report", {"deviceId": target, "playerId": pid, "context": "leaderboard"})[0], 204)
        for ctx_name in ("leaderboard", "lobby", "match"):
            status, _ = self.call("/v1/report", {
                "deviceId": r1, "playerId": pid, "context": ctx_name, "matchId": "m-1", "reason": "Uygunsuz ad",
            })
            self.assertEqual(status, 204)
        self.assertEqual(self.call("/v1/leaderboard?period=all")[1]["entries"][0]["nickname"], "BozukAd")

        self.assertEqual(self.call("/v1/report", {"deviceId": r2, "playerId": pid, "context": "lobby"})[0], 204)
        self.assertEqual(self.call("/v1/leaderboard?period=all")[1]["entries"][0]["nickname"], "BozukAd")

        self.assertEqual(self.call("/v1/report", {"deviceId": r3, "playerId": pid, "context": "match", "matchId": "m-2", "reason": "Diğer"})[0], 204)

        masked = self.call("/v1/leaderboard?period=all")[1]["entries"][0]["nickname"]
        self.assertRegex(masked, r"^Oyuncu\d{4}$")
        self.assertEqual(self.call("/v1/profile?deviceId=" + target)[1]["nickname"], masked)

        status, body = self.submit_solo(target, "BozukAd", 600)
        self.assertEqual(status, 422)
        self.assertEqual(body["reason"], "nickname")

        status, body = self.submit_solo(target, "bozukad", 600)
        self.assertEqual(status, 422)
        self.assertEqual(body["reason"], "nickname")

        status, body = self.call("/v1/mp/join", {"deviceId": target, "nickname": "BozukAd"})
        self.assertEqual(status, 422)
        self.assertEqual(body["reason"], "nickname")

        status, body = self.submit_solo(target, "TemizAd", 600)
        self.assertEqual(status, 200)
        self.assertEqual(self.call("/v1/leaderboard?period=all")[1]["entries"][0]["nickname"], "TemizAd")
        self.assertEqual(self.call("/v1/profile?deviceId=" + target)[1]["nickname"], "TemizAd")

        status, body = self.call("/v1/mp/join", {"deviceId": target, "nickname": "TemizAd"})
        self.assertEqual(status, 200)

    def test_report_validation_rejects_bad_payloads(self):
        d = str(uuid.uuid4())
        self.assertEqual(self.call("/v1/report", {"deviceId": "bad", "playerId": "abc"})[0], 400)
        self.assertEqual(self.call("/v1/report", {"deviceId": d})[0], 400)
        self.assertEqual(self.call("/v1/report", {"deviceId": d, "playerId": "abc", "context": "unknown"})[0], 400)

    def test_delete_removes_all_rows_anonymises_matches_and_rate_limits(self):
        a, b = str(uuid.uuid4()), str(uuid.uuid4())
        self.store.db.execute("CREATE TABLE IF NOT EXISTS notifications (device_id TEXT PRIMARY KEY, token TEXT NOT NULL)")
        self.store.db.execute("INSERT INTO notifications (device_id, token) VALUES (?, ?)", (a, "tok-a"))
        self.store.db.execute("INSERT INTO notifications (device_id, token) VALUES (?, ?)", (b, "tok-b"))

        self.assertEqual(self.submit_solo(a, "Ayşe", 800)[0], 200)
        self.assertEqual(self.submit_solo(b, "Mehmet", 700)[0], 200)
        self.ctx.profiles.add_solo(a, 800, 1000)
        self.assertEqual(self.call("/v1/market/buy", {"deviceId": a, "itemId": "frame.leaf"})[0], 200)
        self.assertEqual(self.call("/v1/market/equip", {"deviceId": a, "itemId": "frame.leaf"})[0], 200)

        pid_b = self.call("/v1/profile?deviceId=" + b)[1]["playerId"]
        self.assertEqual(self.call("/v1/report", {"deviceId": a, "playerId": pid_b, "context": "leaderboard"})[0], 204)

        ta = self.call("/v1/mp/join", {"deviceId": a, "nickname": "Ayşe"})[1]["ticket"]
        self.call("/v1/mp/join", {"deviceId": b, "nickname": "Mehmet"})
        self.clock.now += 15000
        match = self.call("/v1/mp/lobby?ticket=" + ta)[1]["match"]
        self.clock.now = match["startAt"] + 8500
        self.call("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": a, "log": make_match_log(match["seed"], 2500)})
        self.call("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": b, "log": make_match_log(match["seed"], 2200)})
        self.clock.now = match["startAt"] + 9000
        self.assertEqual(self.call(f"/v1/mp/result?matchId={match['matchId']}&deviceId={b}")[1]["state"], "final")

        status, body = self.call("/v1/me/delete", {"deviceId": a})
        self.assertEqual((status, body), (200, {"deleted": True}))

        for table, col in (
            ("devices", "id"),
            ("runs", "device_id"),
            ("profiles", "device_id"),
            ("inventory", "device_id"),
            ("equipped", "device_id"),
            ("notifications", "device_id"),
        ):
            cnt = self.store.db.execute(f"SELECT COUNT(*) FROM {table} WHERE {col} = ?", (a,)).fetchone()[0]
            self.assertEqual(cnt, 0, f"expected 0 rows in {table}")
        rep_cnt = self.store.db.execute("SELECT COUNT(*) FROM reports WHERE reporter = ? OR target = ?", (a, a)).fetchone()[0]
        self.assertEqual(rep_cnt, 0)
        self.assertEqual(self.store.db.execute("SELECT COUNT(*) FROM notifications WHERE device_id = ?", (b,)).fetchone()[0], 1)

        raw_match = self.store.db.execute("SELECT data FROM mp_matches WHERE id = ?", (match["matchId"],)).fetchone()[0]
        self.assertNotIn(a, raw_match)
        self.assertNotIn("Ayşe", raw_match)
        stored = json.loads(raw_match)
        names = [s["nickname"] for s in stored["standings"]]
        self.assertIn("Silinmiş oyuncu", names)
        self.assertIn("Mehmet", names)

        self.ctx.matchmaker.matches.pop(match["matchId"], None)
        status, res_b = self.call(f"/v1/mp/result?matchId={match['matchId']}&deviceId={b}")
        self.assertEqual(status, 200)
        self.assertEqual(res_b["state"], "final")
        self.assertIn("Silinmiş oyuncu", [s["nickname"] for s in res_b["standings"]])
        self.assertEqual(res_b["you"]["rank"], 2)

        self.assertEqual(self.call("/v1/me/delete", {"deviceId": "nope"})[0], 400)
        for _ in range(4):
            self.assertEqual(self.call("/v1/me/delete", {"deviceId": a})[0], 200)
        self.assertEqual(self.call("/v1/me/delete", {"deviceId": a})[0], 429)

    def test_admin_cli_reports_unhide_and_rename(self):
        target = str(uuid.uuid4())
        self.assertEqual(self.submit_solo(target, "SorunluAd", 500)[0], 200)
        pid = self.call("/v1/leaderboard?period=all")[1]["entries"][0]["playerId"]
        for _ in range(3):
            self.assertEqual(self.call("/v1/report", {"deviceId": str(uuid.uuid4()), "playerId": pid, "context": "leaderboard"})[0], 204)

        env = dict(os.environ, PYTHONPATH=str(Path(__file__).resolve().parent.parent))
        proc = subprocess.run(
            [sys.executable, "-m", "harfsel_server.admin", "--db", self.db_path, "reports"],
            capture_output=True, text=True, env=env, check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn(pid, proc.stdout)
        self.assertIn("SorunluAd", proc.stdout)
        self.assertIn("hidden", proc.stdout)
        self.assertNotIn(target, proc.stdout)

        proc = subprocess.run(
            [sys.executable, "-m", "harfsel_server.admin", "--db", self.db_path, "unhide", pid],
            capture_output=True, text=True, env=env, check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(self.call("/v1/leaderboard?period=all")[1]["entries"][0]["nickname"], "SorunluAd")
        self.assertEqual(self.submit_solo(target, "SorunluAd", 550)[0], 200)

        proc = subprocess.run(
            [sys.executable, "-m", "harfsel_server.admin", "--db", self.db_path, "rename", pid, "S1kt1r"],
            capture_output=True, text=True, env=env, check=False,
        )
        self.assertNotEqual(proc.returncode, 0)

        proc = subprocess.run(
            [sys.executable, "-m", "harfsel_server.admin", "--db", self.db_path, "rename", pid, "YeniTemiz"],
            capture_output=True, text=True, env=env, check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(self.call("/v1/leaderboard?period=all")[1]["entries"][0]["nickname"], "YeniTemiz")

        self.assertEqual(admin.main(["--db", self.db_path, "unhide", "nonexistent"]), 1)


if __name__ == "__main__":
    unittest.main()
