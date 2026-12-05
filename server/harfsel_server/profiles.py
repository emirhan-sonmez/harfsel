import json
import time

from . import cosmetics
from . import notifications
from .rewards import league

SCHEMA = """
CREATE TABLE IF NOT EXISTS profiles (device_id TEXT PRIMARY KEY, trophies INTEGER NOT NULL DEFAULT 0, max_trophies INTEGER NOT NULL DEFAULT 0, coins INTEGER NOT NULL DEFAULT 0, matches INTEGER NOT NULL DEFAULT 0, wins INTEGER NOT NULL DEFAULT 0, best_solo INTEGER NOT NULL DEFAULT 0, updated REAL NOT NULL);
CREATE TABLE IF NOT EXISTS mp_matches (id TEXT PRIMARY KEY, created REAL NOT NULL, data TEXT NOT NULL);
"""


class Profiles:
    def __init__(self, store):
        self.store = store
        with self.store.lock:
            self.store.db.executescript(SCHEMA)
            cosmetics.ensure_schema(self.store.db)
            notifications.ensure_schema(self.store.db)
            cols = {row[1] for row in self.store.db.execute("PRAGMA table_info(profiles)").fetchall()}
            if "max_trophies" not in cols:
                self.store.db.execute("ALTER TABLE profiles ADD COLUMN max_trophies INTEGER NOT NULL DEFAULT 0")
                self.store.db.execute("UPDATE profiles SET max_trophies = trophies WHERE max_trophies < trophies")

    def get(self, device_id):
        with self.store.lock:
            return self._get(device_id)

    def _get(self, device_id):
        row = self.store.db.execute(
            "SELECT trophies, max_trophies, coins, matches, wins, best_solo FROM profiles WHERE device_id = ?",
            (device_id,),
        ).fetchone()
        trophies, max_trophies, coins, matches, wins, best = row if row else (0, 0, 0, 0, 0, 0)
        cosmetics.grant_league_unlocked(self.store.db, device_id, max(trophies, max_trophies))
        equipped = cosmetics.equipped_unlocked(self.store.db, device_id)
        drow = self.store.db.execute("SELECT nickname, hidden, player_id FROM devices WHERE id = ?", (device_id,)).fetchone()
        pid = (drow[2] if drow and drow[2] else None) or self.store.player_id_for(device_id)
        body = {
            "playerId": pid,
            "trophies": trophies,
            "coins": coins,
            "league": league(trophies),
            "matches": matches,
            "wins": wins,
            "bestSolo": best,
            "equipped": equipped,
            "cosmetics": cosmetics.public_from_equipped(equipped),
        }
        if drow is not None:
            body["nickname"] = self.store.displayed_nickname(drow[0], drow[1], pid)
        return body

    def _ensure(self, device_id):
        self.store.db.execute("INSERT OR IGNORE INTO profiles (device_id, updated) VALUES (?, ?)", (device_id, time.time()))

    def add_solo(self, device_id, score, coins):
        with self.store.lock:
            self._ensure(device_id)
            self.store.db.execute(
                "UPDATE profiles SET coins = coins + ?, best_solo = MAX(best_solo, ?), updated = ? WHERE device_id = ?",
                (coins, score, time.time(), device_id),
            )
            return self._get(device_id)

    def _attach_player_ids(self, data):
        payouts = data.get("payouts") or {}
        rank_to_device = {
            info["rank"]: dev
            for dev, info in payouts.items()
            if isinstance(info, dict) and "rank" in info
        }
        for standing in data.get("standings", []):
            if "playerId" in standing:
                continue
            if standing.get("bot"):
                standing["playerId"] = self.store.bot_player_id(standing["nickname"])
            elif standing.get("rank") in rank_to_device:
                standing["playerId"] = self.store.player_id_for(rank_to_device[standing["rank"]])

    def apply_match(self, match_id, results, data, notif_items=None, now_ms=None):
        now = time.time()
        self._attach_player_ids(data)
        with self.store.lock:
            self.store.db.execute("BEGIN IMMEDIATE")
            try:
                if self.store.db.execute("SELECT 1 FROM mp_matches WHERE id = ?", (match_id,)).fetchone():
                    self.store.db.execute("ROLLBACK")
                    return
                updated_profiles = {}
                for device_id, trophies_delta, coins_delta, won in results:
                    self._ensure(device_id)
                    self.store.db.execute(
                        "UPDATE profiles SET trophies = MAX(0, trophies + ?), max_trophies = MAX(max_trophies, MAX(0, trophies + ?)), "
                        "coins = coins + ?, matches = matches + 1, wins = wins + ?, updated = ? WHERE device_id = ?",
                        (trophies_delta, trophies_delta, coins_delta, 1 if won else 0, now, device_id),
                    )
                    trophies, max_t, coins = self.store.db.execute(
                        "SELECT trophies, max_trophies, coins FROM profiles WHERE device_id = ?",
                        (device_id,),
                    ).fetchone()
                    updated_profiles[device_id] = (trophies, coins)
                    cosmetics.grant_league_unlocked(self.store.db, device_id, max_t, now)
                self.store.db.execute(
                    "INSERT INTO mp_matches (id, created, data) VALUES (?, ?, ?)",
                    (match_id, now, json.dumps(data, ensure_ascii=False)),
                )
                if notif_items:
                    created_at = int(now * 1000) if now_ms is None else int(now_ms)
                    for device_id, payload in notif_items:
                        trophies, coins = updated_profiles[device_id]
                        full_payload = dict(payload, trophies=trophies, coins=coins, league=league(trophies))
                        notifications.insert_unlocked(self.store.db, device_id, "matchResult", full_payload, created_at)
                self.store.db.execute("COMMIT")
            except Exception:
                if self.store.db.in_transaction:
                    self.store.db.execute("ROLLBACK")
                raise

    def stored_match(self, match_id):
        with self.store.lock:
            row = self.store.db.execute("SELECT data FROM mp_matches WHERE id = ?", (match_id,)).fetchone()
        if not row:
            return None
        data = json.loads(row[0])
        self._attach_player_ids(data)
        return data

    def trophy_board(self, device_id=None, limit=100):
        with self.store.lock:
            rows = self.store.db.execute(
                "SELECT p.device_id, d.nickname, d.hidden, d.player_id, p.trophies FROM profiles p JOIN devices d ON d.id = p.device_id "
                "WHERE p.matches > 0 ORDER BY p.trophies DESC, p.updated ASC"
            ).fetchall()
            top = rows[:limit]
            cos_map = cosmetics.cosmetics_many_unlocked(self.store.db, [r[0] for r in top])
        entries = []
        for i, r in enumerate(top):
            pid = r[3] or self.store.player_id_for(r[0])
            entries.append({
                "rank": i + 1,
                "playerId": pid,
                "nickname": self.store.displayed_nickname(r[1], r[2], pid),
                "score": r[4],
                "cosmetics": cos_map[r[0]],
            })
        me = next(({"rank": i + 1, "score": r[4]} for i, r in enumerate(rows) if r[0] == device_id), None)
        body = {"entries": entries, "me": me}
        if device_id is not None:
            body["selfPlayerId"] = self.store.player_id_for(device_id)
        return body
