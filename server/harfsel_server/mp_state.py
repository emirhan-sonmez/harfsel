import bisect
from dataclasses import dataclass, field

from . import catalog


def default_public():
    return dict(catalog.DEFAULT_PUBLIC)


@dataclass
class Seat:
    ticket: str
    device: str
    nickname: str
    trophies: int
    cosmetics: dict = field(default_factory=default_public)


@dataclass
class Lobby:
    id: str
    created: int
    seats: list = field(default_factory=list)
    match_id: str | None = None

    def avg_trophies(self):
        humans = [s.trophies for s in self.seats]
        return sum(humans) / len(humans) if humans else 0


@dataclass
class Player:
    slot: int
    nickname: str
    trophies: int
    device: str | None
    bot: dict | None = None
    cosmetics: dict = field(default_factory=default_public)
    progress: dict = field(default_factory=dict)
    score: int | None = None
    finished_at: int | None = None
    last_seen: int = 0


@dataclass
class Match:
    id: str
    seed: int
    start_at: int
    players: list
    closed: dict | None = None
    reactions: list = field(default_factory=list)


def default_board_at(bot, elapsed):
    return None


def bot_progress(bot, elapsed):
    timeline = bot["timeline"]
    index = bisect.bisect_right([p["t"] for p in timeline], elapsed) - 1
    if index < 0:
        return {"stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0}
    entry = timeline[index]
    return {k: entry[k] for k in ("stage", "phase", "kasa", "wordsSolved")}
