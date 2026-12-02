import random
import time

from . import catalog

SCHEMA = """
CREATE TABLE IF NOT EXISTS inventory (device_id TEXT NOT NULL, item_id TEXT NOT NULL, acquired REAL NOT NULL, PRIMARY KEY (device_id, item_id));
CREATE TABLE IF NOT EXISTS equipped (device_id TEXT NOT NULL, kind TEXT NOT NULL, item_id TEXT NOT NULL, PRIMARY KEY (device_id, kind));
"""


def ensure_schema(db):
    db.executescript(SCHEMA)


def grant_league_unlocked(db, device_id, max_trophies, now=None):
    eligible = [item_id for item_id, floor in catalog.LEAGUE_ITEMS if max_trophies >= floor]
    if not eligible:
        return []
    marks = ",".join("?" for _ in eligible)
    have = {r[0] for r in db.execute(f"SELECT item_id FROM inventory WHERE device_id = ? AND item_id IN ({marks})", (device_id, *eligible))}
    missing = [item_id for item_id in eligible if item_id not in have]
    if not missing:
        return []
    moment = time.time() if now is None else now
    for item_id in missing:
        db.execute("INSERT OR IGNORE INTO inventory (device_id, item_id, acquired) VALUES (?, ?, ?)", (device_id, item_id, moment))
    return missing


def owned_ids_unlocked(db, device_id):
    rows = db.execute("SELECT item_id FROM inventory WHERE device_id = ?", (device_id,)).fetchall()
    return set(catalog.DEFAULT_IDS) | {r[0] for r in rows}


def equipped_unlocked(db, device_id):
    result = dict(catalog.DEFAULTS)
    rows = db.execute("SELECT kind, item_id FROM equipped WHERE device_id = ?", (device_id,)).fetchall()
    for kind, item_id in rows:
        item = catalog.BY_ID.get(item_id)
        if kind in catalog.EQUIPPABLE_KINDS and item is not None and item.kind == kind:
            result[kind] = item_id
    return result


def public_from_equipped(equipped):
    return {"frame": equipped["frame"], "name": equipped["name"]}


def cosmetics_many_unlocked(db, device_ids):
    result = {d: dict(catalog.DEFAULT_PUBLIC) for d in device_ids}
    if not result:
        return result
    unique = list(result)
    for start in range(0, len(unique), 500):
        chunk = unique[start:start + 500]
        marks = ",".join("?" for _ in chunk)
        rows = db.execute(
            f"SELECT device_id, kind, item_id FROM equipped WHERE kind IN ('frame', 'name') AND device_id IN ({marks})",
            chunk,
        ).fetchall()
        for device_id, kind, item_id in rows:
            item = catalog.BY_ID.get(item_id)
            if item is not None and item.kind == kind:
                result[device_id][kind] = item_id
    return result


def owned_reactions_unlocked(db, device_id):
    owned = owned_ids_unlocked(db, device_id)
    reactions = set()
    for pack_id, entries in catalog.REACTION_PACKS.items():
        if pack_id in owned:
            reactions.update(entries)
    return reactions


def bot_cosmetics(lobby_trophies, seed, slot):
    rng = random.Random(((seed & ((1 << 63) - 1)) << 4) ^ (slot + 1))
    allowed_league = [item_id for item_id, floor in catalog.LEAGUE_FRAMES if lobby_trophies >= floor]
    roll = rng.random()
    if roll < 0.65:
        frame = catalog.DEFAULTS["frame"]
    elif roll < 0.90:
        frame = rng.choice(catalog.BOUGHT_FRAMES)
    elif allowed_league:
        frame = rng.choice(allowed_league)
    else:
        frame = catalog.DEFAULTS["frame"]
    name = catalog.DEFAULTS["name"] if rng.random() < 0.70 else rng.choice(catalog.BOUGHT_NAMES)
    return {"frame": frame, "name": name}
