import tempfile
import time
import unittest
import uuid

from harfsel_server import catalog, cosmetics, market_routes, mp_routes
from harfsel_server.app import Context, handle_run, valid_device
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


def match_log(seed, score, last_t=8000):
    events = [{"t": 0, "e": "start"}, {"t": 4000, "e": "guess", "s": "kale"}, {"t": last_t, "e": "guess", "s": "masa"}]
    return {"v": 1, "lists": LISTS, "seed": str(seed), "m": "match", "events": events, "score": score}


class MarketMultiplayerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = Clock()
        self.store = Store(self.tmp.name + "/t.db")
        self.ctx = Context(self.store, (), fake_replay, LISTS, fake_bot, lambda t: 0.5, self.clock)

    def tearDown(self):
        self.tmp.cleanup()

    def post(self, path, body):
        routes = {**mp_routes.POST_ROUTES, **market_routes.POST_ROUTES}
        return routes[path](self.ctx, body, "1.2.3.4", valid_device)

    def get(self, path, query):
        routes = {**mp_routes.GET_ROUTES, **market_routes.GET_ROUTES}
        return routes[path](self.ctx, {k: [v] for k, v in query.items()}, "1.2.3.4", valid_device)

    def seed_profile(self, device, trophies, coins):
        self.store.db.execute(
            "INSERT OR REPLACE INTO profiles (device_id, trophies, max_trophies, coins, matches, wins, best_solo, updated) VALUES (?, ?, ?, ?, 1, 0, 0, ?)",
            (device, trophies, trophies, coins, time.time()),
        )

    def test_league_grant_on_match_close_and_persists_after_drop(self):
        device = str(uuid.uuid4())
        self.seed_profile(device, 280, 0)
        items = {i["id"]: i for i in self.get("/v1/market", {"deviceId": device})[1]["items"]}
        self.assertFalse(items["frame.silver"]["owned"])
        ticket = self.post("/v1/mp/join", {"deviceId": device, "nickname": "Ayşe"})[1]["ticket"]
        self.clock.now += 15000
        match = self.get("/v1/mp/lobby", {"ticket": ticket})[1]["match"]
        self.clock.now = match["startAt"] + 8500
        self.post("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": device, "log": match_log(match["seed"], 3000)})
        self.clock.now = match["startAt"] + 9000
        res = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]
        self.assertEqual(res["you"]["trophies"], 310)
        self.assertEqual(res["you"]["league"], "Gümüş")
        row = self.store.db.execute("SELECT 1 FROM inventory WHERE device_id = ? AND item_id = 'frame.silver'", (device,)).fetchone()
        self.assertIsNotNone(row)
        self.assertEqual(self.post("/v1/market/equip", {"deviceId": device, "itemId": "frame.silver"})[0], 200)
        self.ctx.profiles.apply_match("loss-1", [(device, -12, 0, False)], {"matchId": "loss-1", "standings": [], "payouts": {}})
        self.ctx.profiles.apply_match("loss-2", [(device, -12, 0, False)], {"matchId": "loss-2", "standings": [], "payouts": {}})
        prof = self.get("/v1/profile", {"deviceId": device})[1]
        self.assertEqual((prof["trophies"], prof["league"]), (286, "Bronz"))
        self.assertEqual(prof["cosmetics"]["frame"], "frame.silver")
        items = {i["id"]: i for i in self.get("/v1/market", {"deviceId": device})[1]["items"]}
        self.assertTrue(items["frame.silver"]["owned"])

    def test_cosmetics_in_leaderboards_lobby_progress_and_results(self):
        device = str(uuid.uuid4())
        self.seed_profile(device, 100, 1000)
        self.post("/v1/market/buy", {"deviceId": device, "itemId": "frame.leaf"})
        self.post("/v1/market/buy", {"deviceId": device, "itemId": "name.rose"})
        self.post("/v1/market/equip", {"deviceId": device, "itemId": "frame.leaf"})
        self.post("/v1/market/equip", {"deviceId": device, "itemId": "name.rose"})
        expected = {"frame": "frame.leaf", "name": "name.rose"}
        solo_log = {"v": 1, "lists": LISTS, "seed": "42", "events": [{"t": 0, "e": "start"}, {"t": 1000, "e": "guess", "s": "kale"}], "score": 800}
        handle_run(self.ctx, {"deviceId": device, "nickname": "Ayşe", "log": solo_log}, "1.2.3.4")
        for period in ("day", "week", "all"):
            board = self.store.leaderboard(period, device)
            self.assertEqual(board["entries"][0]["cosmetics"], expected)
        trophy_board = self.ctx.profiles.trophy_board(device)
        self.assertEqual(trophy_board["entries"][0]["cosmetics"], expected)
        ticket = self.post("/v1/mp/join", {"deviceId": device, "nickname": "Ayşe"})[1]["ticket"]
        waiting = self.get("/v1/mp/lobby", {"ticket": ticket})[1]
        self.assertEqual(waiting["seats"][0]["cosmetics"], expected)
        self.clock.now += 15000
        matched = self.get("/v1/mp/lobby", {"ticket": ticket})[1]
        self.assertEqual(matched["seats"][0]["cosmetics"], expected)
        self.assertEqual(matched["match"]["players"][0]["cosmetics"], expected)
        for p in matched["match"]["players"][1:]:
            self.assertIn(p["cosmetics"]["frame"], catalog.BY_ID)
            self.assertIn(p["cosmetics"]["name"], catalog.BY_ID)
            self.assertIsNone(catalog.BY_ID[p["cosmetics"]["frame"]].league)
        match = matched["match"]
        self.clock.now = match["startAt"] + 4000
        prog = self.post("/v1/mp/progress", {"matchId": match["matchId"], "deviceId": device, "stage": 1, "phase": "stage", "kasa": 100, "wordsSolved": 1})[1]
        self.assertEqual(prog["players"][0]["cosmetics"], expected)
        self.assertTrue(all("cosmetics" in p for p in prog["players"]))
        self.clock.now = match["startAt"] + 8500
        self.post("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": device, "log": match_log(match["seed"], 2600)})
        self.clock.now = match["startAt"] + 9000
        res = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]
        by_slot = {s["slot"]: s for s in res["standings"]}
        self.assertEqual(by_slot[0]["cosmetics"], expected)
        self.assertTrue(all("cosmetics" in s for s in res["standings"]))
        self.ctx.matchmaker.matches.pop(match["matchId"])
        stored = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]
        self.assertEqual({s["slot"]: s for s in stored["standings"]}[0]["cosmetics"], expected)

    def test_bot_cosmetics_respect_lobby_league_and_mostly_defaults(self):
        for trophies, forbidden in ((0, {"frame.silver", "frame.gold", "frame.diamond"}),
                                    (500, {"frame.gold", "frame.diamond"}),
                                    (1000, {"frame.diamond"})):
            default_frames = 0
            for seed in range(200):
                c = cosmetics.bot_cosmetics(trophies, seed, 1)
                self.assertNotIn(c["frame"], forbidden)
                self.assertEqual(catalog.BY_ID[c["frame"]].kind, "frame")
                self.assertEqual(catalog.BY_ID[c["name"]].kind, "name")
                if c["frame"] == "frame.none":
                    default_frames += 1
            self.assertGreater(default_frames, 100)
        self.assertEqual(cosmetics.bot_cosmetics(400, 999, 2), cosmetics.bot_cosmetics(400, 999, 2))

    def test_reactions_flow_validation_ttl_and_rate_limit(self):
        a, b = str(uuid.uuid4()), str(uuid.uuid4())
        self.seed_profile(b, 0, 500)
        ta = self.post("/v1/mp/join", {"deviceId": a, "nickname": "Ayşe"})[1]["ticket"]
        self.post("/v1/mp/join", {"deviceId": b, "nickname": "Mehmet"})
        self.clock.now += 15000
        match = self.get("/v1/mp/lobby", {"ticket": ta})[1]["match"]
        mid = match["matchId"]
        self.clock.now = match["startAt"] + 2000
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": a, "reaction": "bad"})[0], 400)
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": a, "reaction": "🔥"})[0], 403)
        self.assertEqual(self.post("/v1/mp/react", {"matchId": "missing", "deviceId": a, "reaction": "Helal!"})[0], 404)
        t0 = self.clock.now
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": a, "reaction": "Helal!"})[0], 204)
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": a, "reaction": "👏"})[0], 429)
        self.clock.now = t0 + 2999
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": a, "reaction": "👏"})[0], 429)
        self.assertEqual(self.post("/v1/market/buy", {"deviceId": b, "itemId": "reaction.fun"})[0], 200)
        self.clock.now = t0 + 3000
        t1 = self.clock.now
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": a, "reaction": "👏"})[0], 204)
        self.assertEqual(self.post("/v1/mp/react", {"matchId": mid, "deviceId": b, "reaction": "🔥"})[0], 204)
        prog = self.post("/v1/mp/progress", {"matchId": mid, "deviceId": a, "stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0})[1]
        self.assertEqual(prog["reactions"], [
            {"slot": 0, "reaction": "Helal!", "at": t0},
            {"slot": 0, "reaction": "👏", "at": t1},
            {"slot": 1, "reaction": "🔥", "at": t1},
        ])
        self.clock.now = t0 + 6001
        prog = self.post("/v1/mp/progress", {"matchId": mid, "deviceId": b, "stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0})[1]
        self.assertEqual(prog["reactions"], [
            {"slot": 0, "reaction": "👏", "at": t1},
            {"slot": 1, "reaction": "🔥", "at": t1},
        ])
        self.clock.now = t1 + 6001
        prog = self.post("/v1/mp/progress", {"matchId": mid, "deviceId": b, "stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0})[1]
        self.assertEqual(prog["reactions"], [])


if __name__ == "__main__":
    unittest.main()
