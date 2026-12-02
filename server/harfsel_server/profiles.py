import json
import time

from .rewards import league

SCHEMA = """
CREATE TABLE IF NOT EXISTS profiles (device_id TEXT PRIMARY KEY, trophies INTEGER NOT NULL DEFAULT 0, coins INTEGER NOT NULL DEFAULT 0, matches INTEGER NOT NULL DEFAULT 0, wins INTEGER NOT NULL DEFAULT 0, best_solo INTEGER NOT NULL DEFAULT 0, updated REAL NOT NULL);
CREATE TABLE IF NOT EXISTS mp_matches (id TEXT PRIMARY KEY, created REAL NOT NULL, data TEXT NOT NULL);
"""


class Profiles:
    def __init__(self, store):
        self.store = store
        self.store.db.executescript(SCHEMA)

    def get(self, device_id):
        with self.store.lock:
            return self._get(device_id)

    def _get(self, device_id):
        row = self.store.db.execute("SELECT trophies, coins, matches, wins, best_solo FROM profiles WHERE device_id = ?", (device_id,)).fetchone()
        trophies, coins, matches, wins, best = row if row else (0, 0, 0, 0, 0)
        return {"trophies": trophies, "coins": coins, "league": league(trophies), "matches": matches, "wins": wins, "bestSolo": best}

    def _ensure(self, device_id):
        self.store.db.execute("INSERT OR IGNORE INTO profiles (device_id, updated) VALUES (?, ?)", (device_id, time.time()))

    def add_solo(self, device_id, score, coins):
        with self.store.lock:
            self._ensure(device_id)
            self.store.db.execute("UPDATE profiles SET coins = coins + ?, best_solo = MAX(best_solo, ?), updated = ? WHERE device_id = ?",
                                  (coins, score, time.time(), device_id))
            return self._get(device_id)

    def apply_match(self, match_id, results, data):
        with self.store.lock:
            if self.store.db.execute("SELECT 1 FROM mp_matches WHERE id = ?", (match_id,)).fetchone():
                return
            for device_id, trophies_delta, coins_delta, won in results:
                self._ensure(device_id)
                self.store.db.execute(
                    "UPDATE profiles SET trophies = MAX(0, trophies + ?), coins = coins + ?, matches = matches + 1, wins = wins + ?, updated = ? WHERE device_id = ?",
                    (trophies_delta, coins_delta, 1 if won else 0, time.time(), device_id))
            self.store.db.execute("INSERT INTO mp_matches (id, created, data) VALUES (?, ?, ?)",
                                  (match_id, time.time(), json.dumps(data, ensure_ascii=False)))

    def stored_match(self, match_id):
        with self.store.lock:
            row = self.store.db.execute("SELECT data FROM mp_matches WHERE id = ?", (match_id,)).fetchone()
        return json.loads(row[0]) if row else None

    def trophy_board(self, device_id=None, limit=100):
        with self.store.lock:
            rows = self.store.db.execute(
                "SELECT p.device_id, d.nickname, p.trophies FROM profiles p JOIN devices d ON d.id = p.device_id "
                "WHERE d.hidden = 0 AND p.matches > 0 ORDER BY p.trophies DESC, p.updated ASC").fetchall()
        entries = [{"rank": i + 1, "nickname": r[1], "score": r[2]} for i, r in enumerate(rows[:limit])]
        me = next(({"rank": i + 1, "score": r[2]} for i, r in enumerate(rows) if r[0] == device_id), None)
        return {"entries": entries, "me": me}
