import time

from . import catalog
from . import cosmetics


class Market:
    def __init__(self, store):
        self.store = store
        cosmetics.ensure_schema(store.db)

    def _profile_numbers(self, device_id):
        row = self.store.db.execute("SELECT coins, max_trophies FROM profiles WHERE device_id = ?", (device_id,)).fetchone()
        return (row[0], row[1]) if row else (0, 0)

    def catalog_for(self, device_id):
        with self.store.lock:
            coins, max_trophies = self._profile_numbers(device_id)
            cosmetics.grant_league_unlocked(self.store.db, device_id, max_trophies)
            owned = cosmetics.owned_ids_unlocked(self.store.db, device_id)
            equipped = cosmetics.equipped_unlocked(self.store.db, device_id)
        items = []
        for item in catalog.ITEMS:
            entry = {
                "id": item.id,
                "kind": item.kind,
                "price": item.price,
                "owned": item.id in owned,
                "equipped": equipped.get(item.kind) == item.id,
            }
            if item.league is not None:
                entry["league"] = item.league
            items.append(entry)
        return {"coins": coins, "items": items}

    def buy(self, device_id, item_id):
        item = catalog.BY_ID.get(item_id)
        if item is None:
            return 404, {"reason": "unknown"}
        if item.league is not None:
            return 403, {"reason": "league"}
        if item.default:
            return 409, {"reason": "owned"}
        now = time.time()
        with self.store.lock:
            self.store.db.execute("BEGIN IMMEDIATE")
            try:
                if self.store.db.execute("SELECT 1 FROM inventory WHERE device_id = ? AND item_id = ?", (device_id, item.id)).fetchone():
                    self.store.db.execute("ROLLBACK")
                    return 409, {"reason": "owned"}
                row = self.store.db.execute("SELECT coins FROM profiles WHERE device_id = ?", (device_id,)).fetchone()
                coins = row[0] if row else 0
                if coins < item.price:
                    self.store.db.execute("ROLLBACK")
                    return 402, {"reason": "coins"}
                cur = self.store.db.execute(
                    "UPDATE profiles SET coins = coins - ?, updated = ? WHERE device_id = ? AND coins >= ?",
                    (item.price, now, device_id, item.price),
                )
                if cur.rowcount != 1:
                    self.store.db.execute("ROLLBACK")
                    return 402, {"reason": "coins"}
                self.store.db.execute(
                    "INSERT INTO inventory (device_id, item_id, acquired) VALUES (?, ?, ?)",
                    (device_id, item.id, now),
                )
                self.store.db.execute("COMMIT")
            except Exception:
                if self.store.db.in_transaction:
                    self.store.db.execute("ROLLBACK")
                raise
        return 200, {"coins": coins - item.price, "owned": True}

    def equip(self, device_id, item_id):
        item = catalog.BY_ID.get(item_id)
        if item is None:
            return 404, {"reason": "unknown"}
        if item.kind not in catalog.EQUIPPABLE_KINDS:
            return 400, {"reason": "kind"}
        with self.store.lock:
            if item.league is not None:
                _, max_trophies = self._profile_numbers(device_id)
                cosmetics.grant_league_unlocked(self.store.db, device_id, max_trophies)
            if not item.default:
                owned = self.store.db.execute(
                    "SELECT 1 FROM inventory WHERE device_id = ? AND item_id = ?",
                    (device_id, item.id),
                ).fetchone()
                if not owned:
                    return 403, {"reason": "not_owned"}
            if item.default:
                self.store.db.execute("DELETE FROM equipped WHERE device_id = ? AND kind = ?", (device_id, item.kind))
            else:
                self.store.db.execute(
                    "INSERT OR REPLACE INTO equipped (device_id, kind, item_id) VALUES (?, ?, ?)",
                    (device_id, item.kind, item.id),
                )
            equipped = cosmetics.equipped_unlocked(self.store.db, device_id)
        return 200, {"equipped": equipped}

    def can_react(self, device_id, reaction):
        if reaction not in catalog.ALL_REACTIONS:
            return "invalid"
        with self.store.lock:
            owned = cosmetics.owned_reactions_unlocked(self.store.db, device_id)
        return "ok" if reaction in owned else "owned"
