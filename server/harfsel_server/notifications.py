import json
import secrets

SCHEMA = """
CREATE TABLE IF NOT EXISTS notifications (
    id TEXT PRIMARY KEY,
    device_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    read_at INTEGER,
    payload TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS notifications_device_created ON notifications(device_id, created_at DESC);
CREATE INDEX IF NOT EXISTS notifications_created ON notifications(created_at);
"""
NOTIF_TTL_MS = 30 * 24 * 60 * 60 * 1000
MAX_ITEMS = 50
MAX_READ_IDS = 100


def ensure_schema(db):
    db.executescript(SCHEMA)


def insert_unlocked(db, device_id, kind, payload, created_at):
    cutoff = created_at - NOTIF_TTL_MS
    db.execute("DELETE FROM notifications WHERE created_at < ?", (cutoff,))
    notif_id = secrets.token_hex(12)
    db.execute(
        "INSERT INTO notifications (id, device_id, kind, created_at, read_at, payload) VALUES (?, ?, ?, ?, NULL, ?)",
        (notif_id, device_id, kind, created_at, json.dumps(payload, separators=(",", ":"), ensure_ascii=False)),
    )
    return notif_id


class Notifications:
    def __init__(self, store, clock):
        self.store = store
        self.clock = clock
        with self.store.lock:
            ensure_schema(self.store.db)

    def insert(self, device_id, kind, payload, created_at=None):
        moment = self.clock() if created_at is None else created_at
        with self.store.lock:
            return insert_unlocked(self.store.db, device_id, kind, payload, moment)

    def list_for(self, device_id, limit=MAX_ITEMS):
        with self.store.lock:
            unread = self.store.db.execute(
                "SELECT COUNT(*) FROM notifications WHERE device_id = ? AND read_at IS NULL",
                (device_id,),
            ).fetchone()[0]
            rows = self.store.db.execute(
                "SELECT id, kind, created_at, read_at, payload FROM notifications "
                "WHERE device_id = ? ORDER BY created_at DESC, rowid DESC LIMIT ?",
                (device_id, limit),
            ).fetchall()
        items = [
            {
                "id": row[0],
                "kind": row[1],
                "createdAt": row[2],
                "readAt": row[3],
                "payload": json.loads(row[4]),
            }
            for row in rows
        ]
        return {"unread": unread, "items": items}

    def mark_read(self, device_id, ids=None, mark_all=False):
        moment = self.clock()
        with self.store.lock:
            if mark_all:
                self.store.db.execute(
                    "UPDATE notifications SET read_at = ? WHERE device_id = ? AND read_at IS NULL",
                    (moment, device_id),
                )
                return
            if not ids:
                return
            marks = ",".join("?" for _ in ids)
            self.store.db.execute(
                f"UPDATE notifications SET read_at = ? WHERE device_id = ? AND read_at IS NULL AND id IN ({marks})",
                (moment, device_id, *ids),
            )


def notifications_get(ctx, query, ip, valid_device):
    device = valid_device(query.get("deviceId", [""])[0])
    if device is None:
        return 400, {"status": "device"}
    if not ctx.notif_read_limit.allow(device, ctx.clock() / 1000.0):
        return 429, {"status": "rate"}
    return 200, ctx.notifications.list_for(device)


def notifications_read(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    if device is None:
        return 400, {"status": "device"}
    if not ctx.notif_write_limit.allow(device, ctx.clock() / 1000.0):
        return 429, {"status": "rate"}
    mark_all = body.get("all") is True
    if mark_all:
        ctx.notifications.mark_read(device, mark_all=True)
        return 204, None
    ids = body.get("ids")
    if not isinstance(ids, list) or len(ids) > MAX_READ_IDS:
        return 400, {"status": "bad"}
    if not all(isinstance(i, str) and 0 < len(i) <= 64 for i in ids):
        return 400, {"status": "bad"}
    ctx.notifications.mark_read(device, ids=ids)
    return 204, None


GET_ROUTES = {"/v1/notifications": notifications_get}
POST_ROUTES = {"/v1/notifications/read": notifications_read}
