import json
import sqlite3
import threading
import time
from datetime import datetime, timedelta, timezone

from . import cosmetics
from . import handles
from . import nickname as nick

ISTANBUL = timezone(timedelta(hours=3))
SCHEMA = """
CREATE TABLE IF NOT EXISTS devices (id TEXT PRIMARY KEY, nickname TEXT NOT NULL, hidden INTEGER NOT NULL DEFAULT 0, player_id TEXT, rejected_nickname TEXT, created REAL NOT NULL, updated REAL NOT NULL);
CREATE TABLE IF NOT EXISTS runs (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id TEXT NOT NULL, seed TEXT NOT NULL, score INTEGER NOT NULL, created REAL NOT NULL, log TEXT NOT NULL, UNIQUE (device_id, seed));
CREATE INDEX IF NOT EXISTS runs_created ON runs(created);
CREATE INDEX IF NOT EXISTS runs_device ON runs(device_id);
CREATE TABLE IF NOT EXISTS reports (reporter TEXT NOT NULL, target TEXT NOT NULL, created REAL NOT NULL, context TEXT NOT NULL DEFAULT 'leaderboard', match_id TEXT, reason TEXT, PRIMARY KEY (reporter, target));
"""
HIDE_AFTER_REPORTS = 3
DELETED_PLAYER_NAME = "Silinmiş oyuncu"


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
        self.path = path
        self.secret = handles.load_secret(path)
        self.db = sqlite3.connect(path, check_same_thread=False, isolation_level=None)
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.executescript(SCHEMA)
        cosmetics.ensure_schema(self.db)
        self.lock = threading.Lock()
        self._migrate()

    def _migrate(self):
        with self.lock:
            dcols = {row[1] for row in self.db.execute("PRAGMA table_info(devices)").fetchall()}
            if "player_id" not in dcols:
                self.db.execute("ALTER TABLE devices ADD COLUMN player_id TEXT")
            if "rejected_nickname" not in dcols:
                self.db.execute("ALTER TABLE devices ADD COLUMN rejected_nickname TEXT")
            self.db.execute("CREATE INDEX IF NOT EXISTS devices_player_id ON devices(player_id)")
            missing = self.db.execute("SELECT id FROM devices WHERE player_id IS NULL OR player_id = ''").fetchall()
            for (device_id,) in missing:
                self.db.execute("UPDATE devices SET player_id = ? WHERE id = ?", (self.player_id_for(device_id), device_id))
            rcols = {row[1] for row in self.db.execute("PRAGMA table_info(reports)").fetchall()}
            if "context" not in rcols:
                self.db.execute("ALTER TABLE reports ADD COLUMN context TEXT NOT NULL DEFAULT 'leaderboard'")
            if "match_id" not in rcols:
                self.db.execute("ALTER TABLE reports ADD COLUMN match_id TEXT")
            if "reason" not in rcols:
                self.db.execute("ALTER TABLE reports ADD COLUMN reason TEXT")

    def player_id_for(self, device_id):
        return handles.player_id(self.secret, device_id)

    def bot_player_id(self, name):
        return handles.bot_id(self.secret, name)

    def displayed_nickname(self, nickname, hidden, handle):
        return handles.masked_nickname(handle) if hidden else nickname

    def is_nickname_rejected(self, device_id, candidate):
        with self.lock:
            row = self.db.execute("SELECT nickname, hidden, rejected_nickname FROM devices WHERE id = ?", (device_id,)).fetchone()
        if row is None:
            return False
        stored_name, hidden, rejected = row
        folded = nick.fold(candidate)
        if hidden and nick.fold(stored_name) == folded:
            return True
        if rejected and nick.fold(rejected) == folded:
            return True
        return False

    def upsert_device(self, device_id, nickname, now=None):
        moment = time.time() if now is None else now
        pid = self.player_id_for(device_id)
        with self.lock:
            row = self.db.execute("SELECT nickname, player_id FROM devices WHERE id = ?", (device_id,)).fetchone()
            if row is None:
                self.db.execute(
                    "INSERT INTO devices (id, nickname, hidden, player_id, created, updated) VALUES (?, ?, 0, ?, ?, ?)",
                    (device_id, nickname, pid, moment, moment),
                )
            elif row[0] != nickname:
                self.db.execute(
                    "UPDATE devices SET nickname = ?, hidden = 0, player_id = ?, updated = ? WHERE id = ?",
                    (nickname, pid, moment, device_id),
                )
                self.db.execute("DELETE FROM reports WHERE target = ?", (device_id,))
            elif not row[1]:
                self.db.execute("UPDATE devices SET player_id = ? WHERE id = ?", (pid, device_id))

    def add_run(self, device_id, score, log, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            existing = self.db.execute("SELECT score FROM runs WHERE device_id = ? AND seed = ?", (device_id, log["seed"])).fetchone()
            if existing is not None:
                return existing[0], False
            self.db.execute(
                "INSERT INTO runs (device_id, seed, score, created, log) VALUES (?, ?, ?, ?, ?)",
                (device_id, log["seed"], score, moment, json.dumps(log, separators=(",", ":"), ensure_ascii=False)),
            )
            return score, True

    def leaderboard(self, period, device_id=None, limit=100, now=None):
        since = period_start(period, time.time() if now is None else now)
        with self.lock:
            rows = self.db.execute(
                "SELECT d.id, d.nickname, d.hidden, d.player_id, MAX(r.score) AS best, MIN(r.created) AS first "
                "FROM runs r JOIN devices d ON d.id = r.device_id "
                "WHERE r.created >= ? GROUP BY d.id ORDER BY best DESC, first ASC",
                (since,),
            ).fetchall()
            top = rows[:limit]
            cos_map = cosmetics.cosmetics_many_unlocked(self.db, [row[0] for row in top])
        entries = []
        for i, row in enumerate(top):
            pid = row[3] or self.player_id_for(row[0])
            entries.append({
                "rank": i + 1,
                "playerId": pid,
                "nickname": self.displayed_nickname(row[1], row[2], pid),
                "score": row[4],
                "cosmetics": cos_map[row[0]],
            })
        me = next(({"rank": i + 1, "score": row[4]} for i, row in enumerate(rows) if row[0] == device_id), None)
        body = {"entries": entries, "me": me}
        if device_id is not None:
            body["selfPlayerId"] = self.player_id_for(device_id)
        return body

    def rank_of(self, device_id, period="all", now=None):
        board = self.leaderboard(period, device_id, limit=0, now=now)
        return board["me"]["rank"] if board["me"] else None

    def report(self, reporter, nickname=None, player_id=None, context="leaderboard", match_id=None, reason=None, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            if player_id is not None:
                targets = self.db.execute(
                    "SELECT id, nickname, player_id FROM devices WHERE player_id = ? AND id != ?",
                    (player_id, reporter),
                ).fetchall()
            else:
                targets = self.db.execute(
                    "SELECT id, nickname, player_id FROM devices WHERE nickname = ? AND id != ?",
                    (nickname, reporter),
                ).fetchall()
            masked = []
            for target_id, target_name, target_pid in targets:
                self.db.execute(
                    "INSERT OR IGNORE INTO reports (reporter, target, created, context, match_id, reason) VALUES (?, ?, ?, ?, ?, ?)",
                    (reporter, target_id, moment, context, match_id, reason),
                )
                count = self.db.execute("SELECT COUNT(*) FROM reports WHERE target = ?", (target_id,)).fetchone()[0]
                if count >= HIDE_AFTER_REPORTS:
                    self.db.execute(
                        "UPDATE devices SET hidden = 1, rejected_nickname = ? WHERE id = ?",
                        (target_name, target_id),
                    )
                    pid = target_pid or self.player_id_for(target_id)
                    masked.append((target_id, handles.masked_nickname(pid)))
            return masked

    def set_hidden(self, nickname, hidden):
        with self.lock:
            if hidden:
                return self.db.execute(
                    "UPDATE devices SET hidden = 1, rejected_nickname = nickname WHERE nickname = ?",
                    (nickname,),
                ).rowcount
            return self.db.execute(
                "UPDATE devices SET hidden = 0, rejected_nickname = NULL WHERE nickname = ?",
                (nickname,),
            ).rowcount

    def list_reports(self):
        with self.lock:
            rows = self.db.execute(
                "SELECT d.player_id, d.nickname, d.hidden, COUNT(r.reporter) AS cnt, MAX(r.created) AS last_at "
                "FROM devices d LEFT JOIN reports r ON r.target = d.id "
                "WHERE d.hidden = 1 OR r.target IS NOT NULL "
                "GROUP BY d.id ORDER BY cnt DESC, last_at DESC"
            ).fetchall()
        return [
            {"playerId": row[0], "nickname": row[1], "hidden": bool(row[2]), "reports": row[3], "lastReport": row[4]}
            for row in rows
        ]

    def unhide_player(self, player_id, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            row = self.db.execute("SELECT id, nickname FROM devices WHERE player_id = ?", (player_id,)).fetchone()
            if row is None:
                return False, None
            device_id, nickname = row
            self.db.execute(
                "UPDATE devices SET hidden = 0, rejected_nickname = NULL, updated = ? WHERE id = ?",
                (moment, device_id),
            )
            self.db.execute("DELETE FROM reports WHERE target = ?", (device_id,))
            return True, nickname

    def rename_player(self, player_id, new_nickname, now=None):
        moment = time.time() if now is None else now
        with self.lock:
            row = self.db.execute("SELECT id, nickname, hidden FROM devices WHERE player_id = ?", (player_id,)).fetchone()
            if row is None:
                return False, None
            device_id, old_nickname, hidden = row
            if hidden:
                self.db.execute(
                    "UPDATE devices SET nickname = ?, hidden = 0, rejected_nickname = ?, updated = ? WHERE id = ?",
                    (new_nickname, old_nickname, moment, device_id),
                )
            else:
                self.db.execute(
                    "UPDATE devices SET nickname = ?, hidden = 0, updated = ? WHERE id = ?",
                    (new_nickname, moment, device_id),
                )
            self.db.execute("DELETE FROM reports WHERE target = ?", (device_id,))
            return True, new_nickname

    def delete_device(self, device_id):
        computed_pid = self.player_id_for(device_id)
        with self.lock:
            self.db.execute("BEGIN IMMEDIATE")
            try:
                row = self.db.execute("SELECT player_id FROM devices WHERE id = ?", (device_id,)).fetchone()
                pids = {computed_pid}
                if row and row[0]:
                    pids.add(row[0])
                tables = {r[0] for r in self.db.execute("SELECT name FROM sqlite_master WHERE type = 'table'").fetchall()}
                self.db.execute("DELETE FROM runs WHERE device_id = ?", (device_id,))
                self.db.execute("DELETE FROM reports WHERE reporter = ? OR target = ?", (device_id, device_id))
                self.db.execute("DELETE FROM devices WHERE id = ?", (device_id,))
                if "profiles" in tables:
                    self.db.execute("DELETE FROM profiles WHERE device_id = ?", (device_id,))
                if "inventory" in tables:
                    self.db.execute("DELETE FROM inventory WHERE device_id = ?", (device_id,))
                if "equipped" in tables:
                    self.db.execute("DELETE FROM equipped WHERE device_id = ?", (device_id,))
                if "notifications" in tables:
                    ncols = {r[1] for r in self.db.execute("PRAGMA table_info(notifications)").fetchall()}
                    if "device_id" in ncols:
                        self.db.execute("DELETE FROM notifications WHERE device_id = ?", (device_id,))
                if "mp_matches" in tables:
                    matches = self.db.execute("SELECT id, data FROM mp_matches").fetchall()
                    for match_id, raw in matches:
                        data = json.loads(raw)
                        payouts = data.get("payouts")
                        in_payouts = isinstance(payouts, dict) and device_id in payouts
                        standings = data.get("standings", [])
                        in_standings = any(s.get("playerId") in pids for s in standings)
                        if not in_payouts and not in_standings:
                            continue
                        deleted_rank = None
                        if in_payouts:
                            payout = payouts.pop(device_id)
                            deleted_rank = payout.get("rank") if isinstance(payout, dict) else None
                        for standing in standings:
                            by_pid = standing.get("playerId") in pids
                            by_rank = deleted_rank is not None and standing.get("rank") == deleted_rank and not standing.get("bot")
                            if by_pid or by_rank:
                                standing["nickname"] = DELETED_PLAYER_NAME
                                standing.pop("playerId", None)
                        self.db.execute(
                            "UPDATE mp_matches SET data = ? WHERE id = ?",
                            (json.dumps(data, ensure_ascii=False), match_id),
                        )
                self.db.execute("COMMIT")
            except Exception:
                if self.db.in_transaction:
                    self.db.execute("ROLLBACK")
                raise
        return computed_pid
