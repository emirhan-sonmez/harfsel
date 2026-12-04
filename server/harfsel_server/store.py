import json
import sqlite3
import threading
import time
from datetime import datetime, timedelta, timezone

from . import cosmetics

ISTANBUL = timezone(timedelta(hours=3))
SCHEMA = """
CREATE TABLE IF NOT EXISTS devices (id TEXT PRIMARY KEY, nickname TEXT NOT NULL, hidden INTEGER NOT NULL DEFAULT 0, created REAL NOT NULL, updated REAL NOT NULL);
CREATE TABLE IF NOT EXISTS runs (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id TEXT NOT NULL, seed TEXT NOT NULL, score INTEGER NOT NULL, created REAL NOT NULL, log TEXT NOT NULL, UNIQUE (device_id, seed));
CREATE INDEX IF NOT EXISTS runs_created ON runs(created);
CREATE INDEX IF NOT EXISTS runs_device ON runs(device_id);
CREATE TABLE IF NOT EXISTS reports (reporter TEXT NOT NULL, target TEXT NOT NULL, created REAL NOT NULL, PRIMARY KEY (reporter, target));
"""
HIDE_AFTER_REPORTS = 3


def period_start(period, now):
    local = datetime.fromtimestamp(now, ISTANBUL)
    if period == "day":
        start = local.replace(hour=0, minute=0, second=0, microsecond=0)
    elif period == "week":
        start = (local - timedelta(days=local.weekday())).replace(hour=0, minute=0, second=0, microsecond=0)
    else:
        return 0.0
    return start.timestamp()


class Store:
    def __init__(self, path):
        self.db = sqlite3.connect(path, check_same_thread=False, isolation_level=None)
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.executescript(SCHEMA)
        cosmetics.ensure_schema(self.db)
        self.lock = threading.Lock()

    def upsert_device(self, device_id, nickname, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            row = self.db.execute("SELECT nickname FROM devices WHERE id = ?", (device_id,)).fetchone()
            if row is None:
                self.db.execute("INSERT INTO devices (id, nickname, created, updated) VALUES (?, ?, ?, ?)", (device_id, nickname, moment, moment))
            elif row[0] != nickname:
                self.db.execute("UPDATE devices SET nickname = ?, hidden = 0, updated = ? WHERE id = ?", (nickname, moment, device_id))
                self.db.execute("DELETE FROM reports WHERE target = ?", (device_id,))

    def add_run(self, device_id, score, log, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            existing = self.db.execute("SELECT score FROM runs WHERE device_id = ? AND seed = ?", (device_id, log["seed"])).fetchone()
            if existing is not None:
                return existing[0], False
            self.db.execute("INSERT INTO runs (device_id, seed, score, created, log) VALUES (?, ?, ?, ?, ?)",
                            (device_id, log["seed"], score, moment, json.dumps(log, separators=(",", ":"), ensure_ascii=False)))
            return score, True

    def leaderboard(self, period, device_id=None, limit=100, now=None):
        since = period_start(period, time.time() if now is None else now)
        with self.lock:
            rows = self.db.execute(
                "SELECT d.id, d.nickname, MAX(r.score) AS best, MIN(r.created) AS first FROM runs r JOIN devices d ON d.id = r.device_id "
                "WHERE r.created >= ? AND d.hidden = 0 GROUP BY d.id ORDER BY best DESC, first ASC", (since,)).fetchall()
            top = rows[:limit]
            cos_map = cosmetics.cosmetics_many_unlocked(self.db, [row[0] for row in top])
        entries = [{"rank": i + 1, "nickname": row[1], "score": row[2], "cosmetics": cos_map[row[0]]} for i, row in enumerate(top)]
        me = next(({"rank": i + 1, "score": row[2]} for i, row in enumerate(rows) if row[0] == device_id), None)
        return {"entries": entries, "me": me}

    def rank_of(self, device_id, period="all", now=None):
        board = self.leaderboard(period, device_id, limit=0, now=now)
        return board["me"]["rank"] if board["me"] else None

    def report(self, reporter, nickname, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            targets = [row[0] for row in self.db.execute("SELECT id FROM devices WHERE nickname = ? AND id != ?", (nickname, reporter))]
            for target in targets:
                self.db.execute("INSERT OR IGNORE INTO reports (reporter, target, created) VALUES (?, ?, ?)", (reporter, target, moment))
                count = self.db.execute("SELECT COUNT(*) FROM reports WHERE target = ?", (target,)).fetchone()[0]
                if count >= HIDE_AFTER_REPORTS:
                    self.db.execute("UPDATE devices SET hidden = 1 WHERE id = ?", (target,))
            return len(targets)

    def set_hidden(self, nickname, hidden):
        with self.lock:
            return self.db.execute("UPDATE devices SET hidden = ? WHERE nickname = ?", (1 if hidden else 0, nickname)).rowcount
