from dataclasses import dataclass

from . import rewards


@dataclass(frozen=True)
class Item:
    id: str
    kind: str
    price: int
    default: bool = False
    league: str | None = None
    reactions: tuple = ()


ITEMS = (
    Item("tiles.classic", "tiles", 0, default=True),
    Item("tiles.paper", "tiles", 500),
    Item("tiles.pastel", "tiles", 500),
    Item("tiles.wood", "tiles", 600),
    Item("tiles.marble", "tiles", 700),
    Item("tiles.neon", "tiles", 800),
    Item("frame.none", "frame", 0, default=True),
    Item("frame.leaf", "frame", 300),
    Item("frame.wave", "frame", 400),
    Item("frame.star", "frame", 600),
    Item("frame.flame", "frame", 1200),
    Item("frame.crown", "frame", 2000),
    Item("frame.silver", "frame", 0, league="Gümüş"),
    Item("frame.gold", "frame", 0, league="Altın"),
    Item("frame.diamond", "frame", 0, league="Elmas"),
    Item("name.default", "name", 0, default=True),
    Item("name.mint", "name", 150),
    Item("name.saffron", "name", 150),
    Item("name.iris", "name", 200),
    Item("name.rose", "name", 200),
    Item("name.gradient", "name", 1000),
    Item("bg.night", "bg", 0, default=True),
    Item("bg.sand", "bg", 400),
    Item("bg.forest", "bg", 400),
    Item("bg.dawn", "bg", 400),
    Item("bg.aurora", "bg", 900),
    Item("sound.classic", "sound", 0, default=True),
    Item("sound.typewriter", "sound", 500),
    Item("sound.chiptune", "sound", 500),
    Item("sound.piano", "sound", 600),
    Item("sound.marimba", "sound", 600),
    Item("celebration.classic", "celebration", 0, default=True),
    Item("celebration.confetti", "celebration", 300),
    Item("celebration.stars", "celebration", 500),
    Item("celebration.fireworks", "celebration", 700),
    Item("celebration.letters", "celebration", 900),
    Item("celebration.aurora", "celebration", 1200),
    Item("celebration.firework_gold", "celebration", 1600),
    Item("reaction.basic", "reaction", 0, default=True, reactions=("Helal!", "👏", "Az kaldı!", "😮")),
    Item("reaction.fun", "reaction", 300, reactions=("🔥", "Rövanş!", "😅", "Bravo!")),
    Item("share.classic", "share", 0, default=True),
    Item("share.tiles", "share", 300),
    Item("share.minimal", "share", 300),
)

BY_ID = {item.id: item for item in ITEMS}
EQUIPPABLE_KINDS = ("tiles", "frame", "name", "bg", "sound", "celebration", "share")
DEFAULTS = {item.kind: item.id for item in ITEMS if item.default and item.kind in EQUIPPABLE_KINDS}
DEFAULT_IDS = frozenset(item.id for item in ITEMS if item.default)
DEFAULT_PUBLIC = {"frame": DEFAULTS["frame"], "name": DEFAULTS["name"]}
LEAGUE_FLOOR = {name: floor for name, floor in rewards.LEAGUES}
LEAGUE_ITEMS = tuple((item.id, LEAGUE_FLOOR[item.league]) for item in ITEMS if item.league is not None)
BOUGHT_FRAMES = tuple(item.id for item in ITEMS if item.kind == "frame" and not item.default and item.league is None)
LEAGUE_FRAMES = tuple((item.id, LEAGUE_FLOOR[item.league]) for item in ITEMS if item.kind == "frame" and item.league is not None)
BOUGHT_NAMES = tuple(item.id for item in ITEMS if item.kind == "name" and not item.default and item.league is None)
REACTION_PACKS = {item.id: item.reactions for item in ITEMS if item.kind == "reaction"}
ALL_REACTIONS = frozenset(r for pack in REACTION_PACKS.values() for r in pack)
