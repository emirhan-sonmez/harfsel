import json
import re
import tempfile
import threading
import unittest
import urllib.request
import urllib.error
import uuid
from http.server import ThreadingHTTPServer
from pathlib import Path

from harfsel_server import nickname as nick
from harfsel_server.app import Context, make_handler
from harfsel_server.store import Store, period_start


def fake_replay(log):
    return {"finished": True, "finalScore": int(log.get("score", 0))}


def make_log(score, gaps=1000, seed=None):
    events = [{"t": 0, "e": "start"}] + [{"t": (i + 1) * gaps, "e": "guess", "s": "kale"} for i in range(3)]
    return {"v": 1, "lists": "abc123abc123", "seed": seed or str(uuid.uuid4().int % 10**18), "events": events, "score": score}


class ServerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        deny = nick.load_deny(Path(__file__).resolve().parent.parent / "harfsel_server" / "nickname-deny.txt")
        self.ctx = Context(Store(self.tmp.name + "/t.db"), deny, fake_replay, "abc123abc123")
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
                return r.status, json.loads(raw) if raw and r.headers.get("Content-Type", "").startswith("application/json") else raw
        except urllib.error.HTTPError as e:
            raw = e.read()
            return e.code, json.loads(raw) if raw else None

    def submit(self, device, name, score, **kw):
        return self.call("/v1/runs", {"deviceId": device, "nickname": name, "log": make_log(score, **kw)})

    def test_submit_and_leaderboard_best_per_device(self):
        a, b = str(uuid.uuid4()), str(uuid.uuid4())
        self.assertEqual(self.submit(a, "Ayşe", 500)[1]["accepted"], True)
        self.submit(a, "Ayşe", 900)
        status, body = self.submit(b, "Mehmet_1", 700)
        self.assertEqual(body["rank"], 2)
        status, board = self.call("/v1/leaderboard?period=all&deviceId=" + b)
        self.assertEqual([(e["nickname"], e["score"]) for e in board["entries"]], [("Ayşe", 900), ("Mehmet_1", 700)])
        self.assertEqual(board["me"], {"rank": 2, "score": 700})

    def test_rejects_bad_nickname_device_lists_and_speed(self):
        d = str(uuid.uuid4())
        self.assertEqual(self.submit(d, "x", 1)[0], 422)
        self.assertEqual(self.submit(d, "S1kt1r", 1)[0], 422)
        self.assertEqual(self.submit("nope", "Ayşe", 1)[0], 400)
        self.assertEqual(self.submit(d, "Ayşe", 1, gaps=100)[1]["reason"], "speed")
        log = make_log(1)
        log["lists"] = "other"
        self.assertEqual(self.call("/v1/runs", {"deviceId": d, "nickname": "Ayşe", "log": log})[1]["reason"], "lists")

    def test_reports_hide_after_three(self):
        target = str(uuid.uuid4())
        self.submit(target, "Kötü Ad", 100)
        for _ in range(3):
            self.assertEqual(self.call("/v1/report", {"deviceId": str(uuid.uuid4()), "nickname": "Kötü Ad"})[0], 204)
        entries = self.call("/v1/leaderboard?period=all")[1]["entries"]
        self.assertEqual(len(entries), 1)
        self.assertRegex(entries[0]["nickname"], r"^Oyuncu\d{4}$")
        self.assertEqual(self.submit(target, "Kötü Ad", 100)[0], 422)
        self.assertEqual(self.submit(target, "Yeni Ad", 100)[0], 200)
        entries = self.call("/v1/leaderboard?period=all")[1]["entries"]
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]["nickname"], "Yeni Ad")

    def test_resubmitting_same_run_is_idempotent(self):
        d = str(uuid.uuid4())
        self.assertEqual(self.submit(d, "Ayşe", 500, seed="7")[1]["score"], 500)
        self.assertEqual(self.submit(d, "Ayşe", 900, seed="7")[1]["score"], 500)
        self.assertEqual(self.call("/v1/leaderboard?period=all")[1]["entries"][0]["score"], 500)

    def test_pages_and_404(self):
        status, body = self.call("/gizlilik")
        self.assertEqual(status, 200)
        self.assertIn(b"Gizlilik", body)
        self.assertEqual(self.call("/nope")[0], 404)

    def test_period_start_istanbul(self):
        self.assertEqual(period_start("day", 1764633600) % 86400, 75600)
        self.assertEqual(period_start("all", 1764633600), 0.0)

    def test_turkish_fold(self):
        self.assertEqual(nick.fold("SİKTİR"), "siktir")
        self.assertTrue(nick.is_blocked("Ş1kt1r", ("siktir",)))
        self.assertFalse(nick.is_blocked("Kitap Kurdu", ("siktir",)))
        self.assertTrue(nick.is_blocked("s i k t i r", ("siktir",)))


if __name__ == "__main__":
    unittest.main()
