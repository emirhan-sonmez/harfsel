import json
import sqlite3
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
import uuid
from http.server import ThreadingHTTPServer

from harfsel_server import catalog, cosmetics, market_routes, mp_routes
from harfsel_server.app import Context, make_handler, valid_device
from harfsel_server.profiles import Profiles
from harfsel_server.store import Store

LISTS = "abc123abc123"


class Clock:
    def __init__(self):
        self.now = 1_800_000_000_000

    def __call__(self):
        return self.now


def fake_replay(log):
    return {"finished": True, "finalScore": int(log.get("score", 0)), "kasa": int(log.get("kasa", 0))}


class MarketTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = Clock()
        self.store = Store(self.tmp.name + "/t.db")
        self.ctx = Context(self.store, (), fake_replay, LISTS, clock=self.clock)

    def tearDown(self):
        self.tmp.cleanup()

    def get_market(self, device):
        return market_routes.market_get(self.ctx, {"deviceId": [device]}, "1.2.3.4", valid_device)

    def buy(self, device, item_id):
        return market_routes.market_buy(self.ctx, {"deviceId": device, "itemId": item_id}, "1.2.3.4", valid_device)

    def equip(self, device, item_id):
        return market_routes.market_equip(self.ctx, {"deviceId": device, "itemId": item_id}, "1.2.3.4", valid_device)

    def grant_coins(self, device, coins):
        self.ctx.profiles.add_solo(device, 0, coins)

    def test_catalog_matches_spec_and_defaults_need_no_rows(self):
        self.assertEqual(len(catalog.ITEMS), 43)
        device = str(uuid.uuid4())
        status, body = self.get_market(device)
        self.assertEqual(status, 200)
        self.assertEqual(body["coins"], 0)
        by_id = {i["id"]: i for i in body["items"]}
        self.assertEqual(len(by_id), 43)
        for item_id in catalog.DEFAULT_IDS:
            self.assertTrue(by_id[item_id]["owned"])
        for kind, item_id in catalog.DEFAULTS.items():
            self.assertTrue(by_id[item_id]["equipped"])
        self.assertFalse(by_id["reaction.basic"]["equipped"])
        self.assertEqual(by_id["frame.silver"]["league"], "Gümüş")
        self.assertEqual(by_id["frame.gold"]["league"], "Altın")
        self.assertEqual(by_id["frame.diamond"]["league"], "Elmas")
        self.assertNotIn("league", by_id["frame.leaf"])
        count = self.store.db.execute("SELECT COUNT(*) FROM inventory").fetchone()[0]
        self.assertEqual(count, 0)

    def test_celebration_catalog_prices_kinds_and_purchase(self):
        expected = {
            "celebration.classic": 0,
            "celebration.confetti": 300,
            "celebration.stars": 500,
            "celebration.fireworks": 700,
            "celebration.letters": 900,
            "celebration.aurora": 1200,
            "celebration.firework_gold": 1600,
        }
        actual = {item.id: item.price for item in catalog.ITEMS if item.kind == "celebration"}
        self.assertEqual(actual, expected)
        self.assertEqual(catalog.DEFAULTS["celebration"], "celebration.classic")
        device = str(uuid.uuid4())
        self.grant_coins(device, 3700)
        status, body = self.get_market(device)
        self.assertEqual(status, 200)
        by_id = {item["id"]: item for item in body["items"]}
        for item_id, price in expected.items():
            with self.subTest(item=item_id):
                self.assertEqual(by_id[item_id]["price"], price)
                self.assertEqual(by_id[item_id]["kind"], "celebration")
                self.assertEqual(by_id[item_id]["owned"], price == 0)
                self.assertEqual(by_id[item_id]["equipped"], price == 0)
                self.assertIsNone(catalog.BY_ID[item_id].league)
        balance = 3700
        for item_id in ("celebration.letters", "celebration.aurora", "celebration.firework_gold"):
            with self.subTest(purchase=item_id):
                balance -= expected[item_id]
                self.assertEqual(self.equip(device, item_id)[0], 403)
                self.assertEqual(self.buy(device, item_id), (200, {"coins": balance, "owned": True}))
                self.assertEqual(self.equip(device, item_id)[0], 200)
                self.assertEqual(self.ctx.profiles.get(device)["coins"], balance)
        items = self.get_market(device)[1]["items"]
        self.assertEqual([item["id"] for item in items if item["kind"] == "celebration" and item["equipped"]],
                         ["celebration.firework_gold"])

    def test_buy_outcomes(self):
        device = str(uuid.uuid4())
        self.assertEqual(self.buy(device, "nope"), (404, {"reason": "unknown"}))
        self.assertEqual(self.buy(device, "frame.silver"), (403, {"reason": "league"}))
        self.assertEqual(self.buy(device, "tiles.classic"), (409, {"reason": "owned"}))
        self.assertEqual(self.buy(device, "reaction.basic"), (409, {"reason": "owned"}))
        self.assertEqual(self.buy(device, "tiles.paper"), (402, {"reason": "coins"}))
        self.grant_coins(device, 650)
        self.assertEqual(self.buy(device, "tiles.paper"), (200, {"coins": 150, "owned": True}))
        self.assertEqual(self.buy(device, "tiles.paper"), (409, {"reason": "owned"}))
        self.assertEqual(self.ctx.profiles.get(device)["coins"], 150)
        self.assertEqual(self.buy(device, "frame.leaf"), (402, {"reason": "coins"}))
        self.assertEqual(self.buy(device, "name.mint"), (200, {"coins": 0, "owned": True}))
        self.assertEqual(self.ctx.profiles.get(device)["coins"], 0)

    def test_concurrent_double_buy_same_item_cannot_overspend(self):
        device = str(uuid.uuid4())
        self.grant_coins(device, 500)
        n = 12
        barrier = threading.Barrier(n)
        results = []
        lock = threading.Lock()

        def worker():
            barrier.wait()
            res = self.ctx.market.buy(device, "tiles.paper")
            with lock:
                results.append(res)

        threads = [threading.Thread(target=worker) for _ in range(n)]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        statuses = [r[0] for r in results]
        self.assertEqual(statuses.count(200), 1)
        self.assertEqual(statuses.count(409), n - 1)
        self.assertEqual(self.ctx.profiles.get(device)["coins"], 0)

    def test_concurrent_buy_two_different_items_cannot_go_negative(self):
        device = str(uuid.uuid4())
        self.grant_coins(device, 500)
        barrier = threading.Barrier(2)
        results = []
        lock = threading.Lock()

        def worker(item_id):
            barrier.wait()
            res = self.ctx.market.buy(device, item_id)
            with lock:
                results.append(res)

        t1 = threading.Thread(target=worker, args=("tiles.paper",))
        t2 = threading.Thread(target=worker, args=("tiles.pastel",))
        t1.start()
        t2.start()
        t1.join()
        t2.join()
        statuses = sorted(r[0] for r in results)
        self.assertEqual(statuses, [200, 402])
        self.assertEqual(self.ctx.profiles.get(device)["coins"], 0)

    def test_equip_rules_and_profile_fields(self):
        device = str(uuid.uuid4())
        self.grant_coins(device, 1000)
        self.assertEqual(self.equip(device, "nope")[0], 404)
        self.assertEqual(self.equip(device, "reaction.basic")[0], 400)
        self.assertEqual(self.equip(device, "frame.leaf")[0], 403)
        self.assertEqual(self.buy(device, "frame.leaf")[0], 200)
        self.assertEqual(self.buy(device, "frame.wave")[0], 200)
        self.assertEqual(self.buy(device, "name.mint")[0], 200)
        status, body = self.equip(device, "frame.leaf")
        self.assertEqual(status, 200)
        self.assertEqual(body["equipped"]["frame"], "frame.leaf")
        self.assertEqual(self.equip(device, "frame.wave")[1]["equipped"]["frame"], "frame.wave")
        self.assertEqual(self.equip(device, "name.mint")[1]["equipped"]["name"], "name.mint")
        _, prof = mp_routes.profile(self.ctx, {"deviceId": [device]}, "1.2.3.4", valid_device)
        self.assertEqual(prof["equipped"]["frame"], "frame.wave")
        self.assertEqual(prof["equipped"]["name"], "name.mint")
        self.assertEqual(prof["equipped"]["tiles"], "tiles.classic")
        self.assertNotIn("reaction", prof["equipped"])
        self.assertEqual(prof["cosmetics"], {"frame": "frame.wave", "name": "name.mint"})
        self.assertEqual(self.equip(device, "frame.none")[1]["equipped"]["frame"], "frame.none")
        self.assertEqual(self.ctx.profiles.get(device)["cosmetics"]["frame"], "frame.none")

    def test_market_rate_limits(self):
        device = str(uuid.uuid4())
        for _ in range(60):
            self.assertEqual(self.get_market(device)[0], 200)
        self.assertEqual(self.get_market(device)[0], 429)
        self.clock.now += 60_000
        self.assertEqual(self.get_market(device)[0], 200)
        for _ in range(30):
            self.assertEqual(self.equip(device, "frame.none")[0], 200)
        self.assertEqual(self.buy(device, "tiles.paper")[0], 429)
        self.clock.now += 60_000
        self.assertEqual(self.buy(device, "tiles.paper")[0], 402)

    def test_migration_on_old_schema_db(self):
        path = self.tmp.name + "/old.db"
        conn = sqlite3.connect(path, isolation_level=None)
        conn.executescript(
            "CREATE TABLE devices (id TEXT PRIMARY KEY, nickname TEXT NOT NULL, hidden INTEGER NOT NULL DEFAULT 0, created REAL NOT NULL, updated REAL NOT NULL);"
            "CREATE TABLE runs (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id TEXT NOT NULL, seed TEXT NOT NULL, score INTEGER NOT NULL, created REAL NOT NULL, log TEXT NOT NULL, UNIQUE (device_id, seed));"
            "CREATE TABLE reports (reporter TEXT NOT NULL, target TEXT NOT NULL, created REAL NOT NULL, PRIMARY KEY (reporter, target));"
            "CREATE TABLE profiles (device_id TEXT PRIMARY KEY, trophies INTEGER NOT NULL DEFAULT 0, coins INTEGER NOT NULL DEFAULT 0, matches INTEGER NOT NULL DEFAULT 0, wins INTEGER NOT NULL DEFAULT 0, best_solo INTEGER NOT NULL DEFAULT 0, updated REAL NOT NULL);"
            "CREATE TABLE mp_matches (id TEXT PRIMARY KEY, created REAL NOT NULL, data TEXT NOT NULL);"
        )
        dev_silver = str(uuid.uuid4())
        dev_gold = str(uuid.uuid4())
        now = time.time()
        conn.execute("INSERT INTO profiles VALUES (?, 350, 100, 5, 3, 500, ?)", (dev_silver, now))
        conn.execute("INSERT INTO profiles VALUES (?, 900, 200, 15, 10, 900, ?)", (dev_gold, now))
        conn.close()
        store = Store(path)
        ctx = Context(store, (), fake_replay, LISTS, clock=self.clock)
        cols = {r[1] for r in store.db.execute("PRAGMA table_info(profiles)").fetchall()}
        self.assertIn("max_trophies", cols)
        self.assertEqual(store.db.execute("SELECT max_trophies FROM profiles WHERE device_id = ?", (dev_silver,)).fetchone()[0], 350)
        self.assertEqual(store.db.execute("SELECT max_trophies FROM profiles WHERE device_id = ?", (dev_gold,)).fetchone()[0], 900)
        ctx.profiles.get(dev_gold)
        items = {i["id"]: i for i in ctx.market.catalog_for(dev_gold)["items"]}
        self.assertTrue(items["frame.silver"]["owned"])
        self.assertTrue(items["frame.gold"]["owned"])
        self.assertFalse(items["frame.diamond"]["owned"])
        Profiles(store)
        self.assertEqual(store.db.execute("SELECT max_trophies FROM profiles WHERE device_id = ?", (dev_gold,)).fetchone()[0], 900)

    def test_http_endpoints(self):
        httpd = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.ctx))
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        base = "http://127.0.0.1:%d" % httpd.server_address[1]

        def call(path, body=None):
            data = None if body is None else json.dumps(body).encode()
            req = urllib.request.Request(base + path, data=data, headers={"Content-Type": "application/json"})
            try:
                with urllib.request.urlopen(req) as r:
                    raw = r.read()
                    return r.status, json.loads(raw) if raw else None
            except urllib.error.HTTPError as e:
                raw = e.read()
                return e.code, json.loads(raw) if raw else None

        try:
            device = str(uuid.uuid4())
            self.grant_coins(device, 400)
            status, body = call("/v1/market?deviceId=" + device)
            self.assertEqual((status, body["coins"]), (200, 400))
            status, body = call("/v1/market/buy", {"deviceId": device, "itemId": "frame.leaf"})
            self.assertEqual((status, body), (200, {"coins": 100, "owned": True}))
            status, body = call("/v1/market/equip", {"deviceId": device, "itemId": "frame.leaf"})
            self.assertEqual((status, body["equipped"]["frame"]), (200, "frame.leaf"))
            status, prof = call("/v1/profile?deviceId=" + device)
            self.assertEqual((status, prof["cosmetics"]["frame"]), (200, "frame.leaf"))
        finally:
            httpd.shutdown()
            httpd.server_close()


if __name__ == "__main__":
    unittest.main()
