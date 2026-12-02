import tempfile
import unittest
import uuid

from harfsel_server import nickname as nick
from harfsel_server import rewards
from harfsel_server.app import Context, handle_run, valid_device
from harfsel_server import mp_routes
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


class MultiplayerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = Clock()
        self.ctx = Context(Store(self.tmp.name + "/t.db"), (), fake_replay, LISTS, fake_bot, lambda t: 0.5, self.clock)

    def tearDown(self):
        self.tmp.cleanup()

    def post(self, path, body):
        return mp_routes.POST_ROUTES[path](self.ctx, body, "1.2.3.4", valid_device)

    def get(self, path, query):
        return mp_routes.GET_ROUTES[path](self.ctx, {k: [v] for k, v in query.items()}, "1.2.3.4", valid_device)

    def join(self, name):
        device = str(uuid.uuid4())
        status, body = self.post("/v1/mp/join", {"deviceId": device, "nickname": name})
        self.assertEqual(status, 200)
        return device, body["ticket"]

    def test_lone_player_gets_bots_after_fill_timeout(self):
        device, ticket = self.join("Ayşe")
        self.assertEqual(self.get("/v1/mp/lobby", {"ticket": ticket})[1]["state"], "waiting")
        self.clock.now += 15000
        body = self.get("/v1/mp/lobby", {"ticket": ticket})[1]
        self.assertEqual(body["state"], "matched")
        players = body["match"]["players"]
        self.assertEqual([p["bot"] for p in players], [False, True, True])
        self.assertEqual(body["match"]["startAt"], self.clock.now + 4000)
        self.assertEqual(body["match"]["you"], 0)

    def test_three_humans_match_immediately_and_rejoin_returns_same_ticket(self):
        a, ta = self.join("Ayşe")
        self.assertEqual(self.post("/v1/mp/join", {"deviceId": a, "nickname": "Ayşe"})[1]["ticket"], ta)
        self.join("Mehmet")
        c, tc = self.join("Zeynep")
        body = self.get("/v1/mp/lobby", {"ticket": tc})[1]
        self.assertEqual(body["state"], "matched")
        self.assertFalse(any(p["bot"] for p in body["match"]["players"]))

    def test_leave_while_waiting(self):
        device, ticket = self.join("Ayşe")
        self.assertEqual(self.post("/v1/mp/leave", {"ticket": ticket})[0], 204)
        self.assertEqual(self.get("/v1/mp/lobby", {"ticket": ticket})[1]["state"], "expired")

    def start_bot_match(self):
        device, ticket = self.join("Ayşe")
        self.clock.now += 15000
        match = self.get("/v1/mp/lobby", {"ticket": ticket})[1]["match"]
        return device, match

    def test_full_match_flow_with_rewards(self):
        device, match = self.start_bot_match()
        self.clock.now = match["startAt"] + 5000
        status, prog = self.post("/v1/mp/progress", {"matchId": match["matchId"], "deviceId": device, "stage": 1, "phase": "stage", "kasa": 300, "wordsSolved": 3})
        self.assertEqual(status, 200)
        self.assertEqual(prog["players"][0]["kasa"], 300)
        self.assertEqual(prog["players"][1]["kasa"], 500)
        board = {"len": 5, "rows": ["ccpaa", "xxxxx"], "typing": 2, "lock": False}
        self.post("/v1/mp/progress", {"matchId": match["matchId"], "deviceId": device, "stage": 1, "phase": "stage", "kasa": 300, "wordsSolved": 3, "board": board})
        status, prog = self.post("/v1/mp/progress", {"matchId": match["matchId"], "deviceId": device, "stage": 1, "phase": "stage", "kasa": 300, "wordsSolved": 3, "board": {"len": 5, "rows": ["KALEM"]}})
        self.assertIsNone(prog["players"][0]["board"])
        self.clock.now = match["startAt"] + 8500
        status, fin = self.post("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": device, "log": match_log(match["seed"], 2500)})
        self.assertEqual((status, fin["score"]), (200, 2500))
        self.assertEqual(self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]["state"], "pending")
        self.clock.now = match["startAt"] + 9000
        result = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]
        self.assertEqual(result["state"], "final")
        self.assertEqual(result["you"]["rank"], 1)
        self.assertEqual(result["you"]["trophiesDelta"], 30)
        self.assertEqual(result["you"]["coinsDelta"], 25)
        again = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]
        self.assertEqual(again["you"]["trophies"], 30)
        profile = self.get("/v1/profile", {"deviceId": device})[1]
        self.assertEqual((profile["trophies"], profile["matches"], profile["wins"], profile["league"]), (30, 1, 1, "Bronz"))
        self.assertEqual(self.ctx.profiles.trophy_board(device)["me"], {"rank": 1, "score": 30})

    def test_finish_rejects_wrong_seed_mode_and_future_events(self):
        device, match = self.start_bot_match()
        self.clock.now = match["startAt"] + 6000
        bad_seed = match_log(int(match["seed"]) + 1, 100)
        self.assertEqual(self.post("/v1/mp/finish", {"matchId": match["matchId"], "deviceId": device, "log": bad_seed})[1]["reason"], "seed")
        device2, match2 = self.start_bot_match()
        self.clock.now = match2["startAt"] + 1000
        status, body = self.post("/v1/mp/finish", {"matchId": match2["matchId"], "deviceId": device2, "log": match_log(match2["seed"], 100, last_t=60000)})
        self.assertEqual(body["reason"], "time")
        device3, match3 = self.start_bot_match()
        self.clock.now = match3["startAt"] + 9000
        solo = match_log(match3["seed"], 100)
        solo.pop("m")
        self.assertEqual(self.post("/v1/mp/finish", {"matchId": match3["matchId"], "deviceId": device3, "log": solo})[1]["reason"], "mode")

    def test_unfinished_human_gets_last_place_at_deadline(self):
        device, match = self.start_bot_match()
        self.clock.now = match["startAt"] + 15 * 60 * 1000
        result = self.get("/v1/mp/result", {"matchId": match["matchId"], "deviceId": device})[1]
        self.assertEqual(result["you"]["rank"], 3)
        self.assertEqual(result["you"]["trophiesDelta"], 0)

    def test_solo_run_pays_coins_once(self):
        device = str(uuid.uuid4())
        log = {"v": 1, "lists": LISTS, "seed": "77", "events": [{"t": 0, "e": "start"}, {"t": 1000, "e": "guess", "s": "kale"}], "score": 1250}
        status, body = handle_run(self.ctx, {"deviceId": device, "nickname": "Ayşe", "log": log}, "1.2.3.4")
        self.assertEqual((body["coinsDelta"], body["coins"]), (12, 12))
        status, body = handle_run(self.ctx, {"deviceId": device, "nickname": "Ayşe", "log": log}, "1.2.3.4")
        self.assertEqual((body["coinsDelta"], body["coins"]), (0, 12))

    def test_eliminated_run_pays_coins_from_kasa_and_big_scores_are_capped(self):
        device = str(uuid.uuid4())
        events = [{"t": 0, "e": "start"}, {"t": 1000, "e": "guess", "s": "kale"}]
        eliminated = {"v": 1, "lists": LISTS, "seed": "78", "events": events, "score": 0, "kasa": 480}
        body = handle_run(self.ctx, {"deviceId": device, "nickname": "Ayşe", "log": eliminated}, "1.2.3.4")[1]
        self.assertEqual((body["score"], body["coinsDelta"]), (0, 4))
        huge = {"v": 1, "lists": LISTS, "seed": "79", "events": events, "score": 64000, "kasa": 8000}
        body = handle_run(self.ctx, {"deviceId": device, "nickname": "Ayşe", "log": huge}, "1.2.3.4")[1]
        self.assertEqual((body["coinsDelta"], body["coins"]), (100, 104))

    def test_rewards_helpers(self):
        self.assertEqual(rewards.league(299), "Bronz")
        self.assertEqual(rewards.league(800), "Altın")
        self.assertEqual(rewards.trophy_change(5, 3), -5)
        ranked = rewards.rank_entries([{"slot": 0, "score": 10, "finishedAt": 5}, {"slot": 1, "score": 10, "finishedAt": 3}])
        self.assertEqual([e["slot"] for e in ranked], [1, 0])


if __name__ == "__main__":
    unittest.main()
