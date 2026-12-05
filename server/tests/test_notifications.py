import json
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
import uuid
from http.server import ThreadingHTTPServer

from harfsel_server import mp_routes, notifications
from harfsel_server.app import Context, make_handler, valid_device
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
    return {"score": score, "finishT": 180_000, "events": [], "timeline": timeline}


def match_log(seed, score, last_t=8000):
    events = [{"t": 0, "e": "start"}, {"t": 4000, "e": "guess", "s": "kale"}, {"t": last_t, "e": "guess", "s": "masa"}]
    return {"v": 1, "lists": LISTS, "seed": str(seed), "m": "match", "events": events, "score": score}


class NotificationsAndClosingTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = Clock()
        self.store = Store(self.tmp.name + "/t.db")
        self.ctx = Context(self.store, (), fake_replay, LISTS, fake_bot, lambda t: 0.5, self.clock)

    def tearDown(self):
        self.tmp.cleanup()

    def post(self, path, body):
        routes = {**mp_routes.POST_ROUTES, **notifications.POST_ROUTES}
        return routes[path](self.ctx, body, "1.2.3.4", valid_device)

    def get(self, path, query):
        routes = {**mp_routes.GET_ROUTES, **notifications.GET_ROUTES}
        return routes[path](self.ctx, {k: [v] for k, v in query.items()}, "1.2.3.4", valid_device)

    def join(self, name):
        device = str(uuid.uuid4())
        status, body = self.post("/v1/mp/join", {"deviceId": device, "nickname": name})
        self.assertEqual(status, 200)
        return device, body["ticket"]

    def start_bot_match(self, name="Ayşe"):
        device, ticket = self.join(name)
        self.clock.now += 15000
        match = self.get("/v1/mp/lobby", {"ticket": ticket})[1]["match"]
        return device, match

    def start_two_human_match(self):
        a, ta = self.join("Ayşe")
        b, tb = self.join("Mehmet")
        self.clock.now += 15000
        match = self.get("/v1/mp/lobby", {"ticket": ta})[1]["match"]
        return a, b, match

    def test_all_bot_match_closes_immediately_when_human_finishes(self):
        device, match = self.start_bot_match()
        self.clock.now = match["startAt"] + 10_000
        status, fin = self.post("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": device, "log": match_log(match["seed"], 2500)})
        self.assertEqual((status, fin["accepted"], fin["score"]), (200, True, 2500))
        self.assertIsNotNone(self.ctx.profiles.stored_match(match["matchId"]))
        res_status, res = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})
        self.assertEqual(res_status, 200)
        self.assertEqual(res["state"], "final")
        self.assertEqual(res["you"]["rank"], 1)
        n_status, inbox = self.get("/v1/notifications", {"deviceId": device})
        self.assertEqual(n_status, 200)
        self.assertEqual(inbox["unread"], 1)
        self.assertEqual(len(inbox["items"]), 1)
        item = inbox["items"][0]
        self.assertEqual(item["kind"], "matchResult")
        payload = item["payload"]
        self.assertEqual(payload["matchId"], match["matchId"])
        self.assertEqual(payload["rank"], 1)
        self.assertEqual(payload["score"], 2500)
        self.assertEqual(payload["trophiesDelta"], 30)
        self.assertEqual(payload["coinsDelta"], 36)
        self.assertEqual(payload["trophies"], 30)
        self.assertEqual(payload["league"], "Bronz")
        self.assertEqual(len(payload["standings"]), 3)
        self.assertNotIn(device, json.dumps(inbox))

    def test_two_humans_one_inactive_closes_after_90s_via_sweep_without_result_call(self):
        a, b, match = self.start_two_human_match()
        mid = match["matchId"]
        self.clock.now = match["startAt"] + 10_000
        self.post("/v1/mp/progress", {"matchId": mid, "deviceId": b, "stage": 1, "phase": "stage", "kasa": 200, "wordsSolved": 2})
        self.clock.now = match["startAt"] + 20_000
        status, fin = self.post("/v1/mp/finish", {"matchId": mid, "deviceId": a, "log": match_log(match["seed"], 2800, last_t=19000)})
        self.assertEqual((status, fin["accepted"]), (200, True))
        self.assertIsNone(self.ctx.profiles.stored_match(mid))

        self.clock.now = match["startAt"] + 99_999
        self.assertEqual(self.ctx.matchmaker.sweep(), 0)
        self.assertIsNone(self.ctx.profiles.stored_match(mid))

        self.clock.now = match["startAt"] + 100_000
        self.assertEqual(self.ctx.matchmaker.sweep(), 1)
        self.assertIsNotNone(self.ctx.profiles.stored_match(mid))
        self.assertEqual(self.ctx.matchmaker.sweep(), 0)

        inbox_a = self.get("/v1/notifications", {"deviceId": a})[1]
        inbox_b = self.get("/v1/notifications", {"deviceId": b})[1]
        self.assertEqual((inbox_a["unread"], len(inbox_a["items"])), (1, 1))
        self.assertEqual((inbox_b["unread"], len(inbox_b["items"])), (1, 1))
        pa = inbox_a["items"][0]["payload"]
        pb = inbox_b["items"][0]["payload"]
        self.assertEqual((pa["matchId"], pa["rank"], pa["score"], pa["trophiesDelta"], pa["trophies"], pa["league"]),
                         (mid, 1, 2800, 30, 30, "Bronz"))
        self.assertEqual((pb["matchId"], pb["rank"], pb["score"], pb["trophiesDelta"], pb["coinsDelta"], pb["trophies"], pb["league"]),
                         (mid, 3, 0, 0, 0, 0, "Bronz"))
        for standing in pa["standings"]:
            for key in ("nickname", "score", "rank", "bot"):
                self.assertIn(key, standing)
        raw_a = json.dumps(inbox_a)
        raw_b = json.dumps(inbox_b)
        self.assertNotIn(a, raw_a)
        self.assertNotIn(b, raw_a)
        self.assertNotIn(a, raw_b)
        self.assertNotIn(b, raw_b)

    def test_late_finish_after_close_is_ignored_safely(self):
        a, b, match = self.start_two_human_match()
        mid = match["matchId"]
        self.clock.now = match["startAt"] + 12_000
        self.post("/v1/mp/finish", {"matchId": mid, "deviceId": a, "log": match_log(match["seed"], 2400, last_t=11000)})
        self.clock.now = match["startAt"] + 90_000
        self.assertEqual(self.ctx.matchmaker.sweep(), 1)
        before_stored = self.ctx.profiles.stored_match(mid)

        self.clock.now = match["startAt"] + 120_000
        status, body = self.post("/v1/mp/finish", {"matchId": mid, "deviceId": b, "log": match_log(match["seed"], 5000, last_t=119000)})
        self.assertEqual(status, 200)
        self.assertFalse(body["accepted"])
        self.assertEqual(body["reason"], "closed")
        self.assertEqual(self.ctx.profiles.stored_match(mid), before_stored)
        self.assertEqual(len(self.get("/v1/notifications", {"deviceId": b})[1]["items"]), 1)

        self.ctx.matchmaker.matches.pop(mid, None)
        status2, body2 = self.post("/v1/mp/finish", {"matchId": mid, "deviceId": b, "log": match_log(match["seed"], 5000, last_t=119000)})
        self.assertEqual(status2, 200)
        self.assertFalse(body2["accepted"])
        self.assertEqual(body2["reason"], "closed")

    def test_notifications_read_ids_all_isolation_and_validation(self):
        a, b, match1 = self.start_two_human_match()
        self.clock.now = match1["startAt"] + 90_000
        self.ctx.matchmaker.sweep()
        _, match2 = self.start_bot_match()
        self.clock.now = match2["startAt"] + 90_000
        self.ctx.matchmaker.sweep()

        self.ctx.notifications.insert(a, "matchResult", {"matchId": "extra-2", "rank": 2, "score": 1500, "standings": [], "trophiesDelta": 10, "coinsDelta": 22, "trophies": 40, "league": "Bronz"})
        self.clock.now += 1000
        self.ctx.notifications.insert(a, "matchResult", {"matchId": "extra-3", "rank": 1, "score": 3000, "standings": [], "trophiesDelta": 30, "coinsDelta": 43, "trophies": 70, "league": "Bronz"})

        inbox = self.get("/v1/notifications", {"deviceId": a})[1]
        self.assertEqual(inbox["unread"], 3)
        self.assertEqual([i["payload"]["matchId"] for i in inbox["items"]], ["extra-3", "extra-2", match1["matchId"]])

        first_id = inbox["items"][0]["id"]
        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": b, "ids": [first_id]})[0], 204)
        self.assertEqual(self.get("/v1/notifications", {"deviceId": a})[1]["unread"], 3)

        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": a, "ids": [first_id]})[0], 204)
        inbox_after_one = self.get("/v1/notifications", {"deviceId": a})[1]
        self.assertEqual(inbox_after_one["unread"], 2)
        self.assertIsNotNone(inbox_after_one["items"][0]["readAt"])
        self.assertIsNone(inbox_after_one["items"][1]["readAt"])

        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": a, "all": True})[0], 204)
        inbox_after_all = self.get("/v1/notifications", {"deviceId": a})[1]
        self.assertEqual(inbox_after_all["unread"], 0)
        self.assertTrue(all(i["readAt"] is not None for i in inbox_after_all["items"]))

        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": "bad", "all": True})[0], 400)
        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": a})[0], 400)
        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": a, "ids": [123]})[0], 400)
        self.assertEqual(self.get("/v1/notifications", {"deviceId": "bad"})[0], 400)

    def test_notifications_prune_older_than_30_days_and_cap_50_newest_first(self):
        device = str(uuid.uuid4())
        t0 = self.clock.now
        self.ctx.notifications.insert(device, "matchResult", {"matchId": "old", "rank": 1, "score": 100, "standings": [], "trophiesDelta": 30, "coinsDelta": 2, "trophies": 30, "league": "Bronz"}, created_at=t0)
        self.clock.now = t0 + 31 * 24 * 60 * 60 * 1000
        for i in range(55):
            self.clock.now += 1000
            self.ctx.notifications.insert(device, "matchResult", {"matchId": f"m-{i}", "rank": 2, "score": 100 + i, "standings": [], "trophiesDelta": 10, "coinsDelta": 2, "trophies": 40, "league": "Bronz"})
        inbox = self.get("/v1/notifications", {"deviceId": device})[1]
        self.assertEqual(len(inbox["items"]), 50)
        self.assertEqual(inbox["unread"], 55)
        self.assertEqual(inbox["items"][0]["payload"]["matchId"], "m-54")
        self.assertEqual(inbox["items"][-1]["payload"]["matchId"], "m-5")
        remaining = self.store.db.execute("SELECT COUNT(*) FROM notifications WHERE device_id = ?", (device,)).fetchone()[0]
        self.assertEqual(remaining, 55)

    def test_both_inactive_humans_receive_third_place_trophy_change(self):
        a, b, match = self.start_two_human_match()
        self.store.db.execute(
            "INSERT OR REPLACE INTO profiles (device_id, trophies, max_trophies, coins, matches, wins, best_solo, updated) VALUES (?, 100, 100, 0, 1, 0, 0, 0)",
            (a,),
        )
        self.store.db.execute(
            "INSERT OR REPLACE INTO profiles (device_id, trophies, max_trophies, coins, matches, wins, best_solo, updated) VALUES (?, 100, 100, 0, 1, 0, 0, 0)",
            (b,),
        )
        self.clock.now = match["startAt"] + 90_000
        self.assertEqual(self.ctx.matchmaker.sweep(), 1)
        pa = self.get("/v1/notifications", {"deviceId": a})[1]["items"][0]["payload"]
        pb = self.get("/v1/notifications", {"deviceId": b})[1]["items"][0]["payload"]
        self.assertEqual((pa["score"], pa["trophiesDelta"], pa["trophies"]), (0, -12, 88))
        self.assertEqual((pb["score"], pb["trophiesDelta"], pb["trophies"]), (0, -12, 88))

    def test_notifications_http_routes_and_rate_limits(self):
        device = str(uuid.uuid4())
        self.ctx.notifications.insert(device, "matchResult", {"matchId": "http-1", "rank": 1, "score": 2100, "standings": [], "trophiesDelta": 30, "coinsDelta": 30, "trophies": 30, "league": "Bronz"})
        httpd = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.ctx))
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        base = "http://127.0.0.1:%d" % httpd.server_address[1]
        try:
            with urllib.request.urlopen(base + "/v1/notifications?deviceId=" + device) as r:
                self.assertEqual(r.status, 200)
                inbox = json.loads(r.read())
            self.assertEqual(inbox["unread"], 1)
            self.assertEqual(inbox["items"][0]["payload"]["matchId"], "http-1")
            req = urllib.request.Request(
                base + "/v1/notifications/read",
                data=json.dumps({"deviceId": device, "all": True}).encode(),
                headers={"Content-Type": "application/json"},
            )
            with urllib.request.urlopen(req) as r:
                self.assertEqual(r.status, 204)
            with urllib.request.urlopen(base + "/v1/notifications?deviceId=" + device) as r:
                self.assertEqual(json.loads(r.read())["unread"], 0)
        finally:
            httpd.shutdown()
            httpd.server_close()

        other = str(uuid.uuid4())
        for _ in range(60):
            self.assertEqual(self.get("/v1/notifications", {"deviceId": other})[0], 200)
        self.assertEqual(self.get("/v1/notifications", {"deviceId": other})[0], 429)
        for _ in range(30):
            self.assertEqual(self.post("/v1/notifications/read", {"deviceId": other, "all": True})[0], 204)
        self.assertEqual(self.post("/v1/notifications/read", {"deviceId": other, "all": True})[0], 429)


if __name__ == "__main__":
    unittest.main()
