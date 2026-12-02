import bisect
import secrets
import threading
from dataclasses import dataclass, field

from . import rewards

LOBBY_FILL_MS = 15000
START_DELAY_MS = 4000
MATCH_MAX_MS = 15 * 60 * 1000
FINISH_SLACK_MS = 5000
SEATS = 3
KEEP_MS = 60 * 60 * 1000
BOT_NAMES = ("KelimeKurdu", "HarfAvcısı", "SessizHarf", "Bilmece", "SözcükUstası", "Kalemtıraş", "GeceKuşu",
             "Papatya", "Yıldızcık", "MaviKalem", "Defne", "Atlas", "Lodos", "Pusula", "Fesleğen", "Mercan")


@dataclass
class Seat:
    ticket: str
    device: str
    nickname: str
    trophies: int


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
    progress: dict = field(default_factory=dict)
    score: int | None = None
    finished_at: int | None = None


@dataclass
class Match:
    id: str
    seed: int
    start_at: int
    players: list
    closed: dict | None = None


def default_board_at(bot, elapsed):
    return None


def bot_progress(bot, elapsed):
    timeline = bot["timeline"]
    index = bisect.bisect_right([p["t"] for p in timeline], elapsed) - 1
    if index < 0:
        return {"stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0}
    entry = timeline[index]
    return {k: entry[k] for k in ("stage", "phase", "kasa", "wordsSolved")}


class Matchmaker:
    def __init__(self, play_bot, skill_for_trophies, verify_log, profiles, clock, board_at=None):
        self.board_at = board_at or default_board_at
        self.play_bot = play_bot
        self.skill_for_trophies = skill_for_trophies
        self.verify_log = verify_log
        self.profiles = profiles
        self.clock = clock
        self.lock = threading.RLock()
        self.lobbies = {}
        self.tickets = {}
        self.matches = {}

    def join(self, device, nickname, trophies):
        with self.lock:
            now = self.clock()
            self._tick(now)
            for ticket, lobby_id in self.tickets.items():
                lobby = self.lobbies.get(lobby_id)
                if lobby and lobby.match_id is None and any(s.device == device for s in lobby.seats):
                    return ticket
            open_lobbies = [l for l in self.lobbies.values() if l.match_id is None and len(l.seats) < SEATS]
            lobby = min(open_lobbies, key=lambda l: abs(l.avg_trophies() - trophies), default=None)
            if lobby is None:
                lobby = Lobby(id=secrets.token_hex(8), created=now)
                self.lobbies[lobby.id] = lobby
            ticket = secrets.token_urlsafe(16)
            lobby.seats.append(Seat(ticket, device, nickname, trophies))
            self.tickets[ticket] = lobby.id
            if len(lobby.seats) == SEATS:
                self._create_match(lobby, now)
            return ticket

    def leave(self, ticket):
        with self.lock:
            lobby = self.lobbies.get(self.tickets.get(ticket))
            if lobby is None or lobby.match_id is not None:
                return False
            lobby.seats = [s for s in lobby.seats if s.ticket != ticket]
            self.tickets.pop(ticket, None)
            if not lobby.seats:
                self.lobbies.pop(lobby.id, None)
            return True

    def lobby_state(self, ticket):
        with self.lock:
            now = self.clock()
            self._tick(now)
            lobby = self.lobbies.get(self.tickets.get(ticket))
            if lobby is None:
                return {"state": "expired", "seats": [], "fillAt": None, "serverNow": now}
            body = {"state": "waiting", "fillAt": lobby.created + LOBBY_FILL_MS, "serverNow": now,
                    "seats": [{"nickname": s.nickname, "trophies": s.trophies, "bot": False} for s in lobby.seats]}
            if lobby.match_id:
                match = self.matches[lobby.match_id]
                device = next(s.device for s in lobby.seats if s.ticket == ticket)
                body["state"] = "matched"
                body["seats"] = [self._public_player(p) for p in match.players]
                body["match"] = {"matchId": match.id, "seed": str(match.seed), "startAt": match.start_at,
                                 "you": next(p.slot for p in match.players if p.device == device),
                                 "players": [self._public_player(p) for p in match.players]}
            return body

    def _public_player(self, player):
        return {"slot": player.slot, "nickname": player.nickname, "trophies": player.trophies,
                "league": rewards.league(player.trophies), "bot": player.bot is not None}

    def _tick(self, now):
        for lobby in list(self.lobbies.values()):
            if lobby.match_id is None and lobby.seats and now >= lobby.created + LOBBY_FILL_MS:
                self._create_match(lobby, now)
            if lobby.created + KEEP_MS < now:
                self.lobbies.pop(lobby.id, None)
                for ticket in [t for t, l in self.tickets.items() if l == lobby.id]:
                    self.tickets.pop(ticket, None)
        for match in list(self.matches.values()):
            if match.start_at + KEEP_MS < now:
                self.matches.pop(match.id, None)

    def _create_match(self, lobby, now):
        seed = secrets.randbits(63)
        players = [Player(slot=i, nickname=s.nickname, trophies=s.trophies, device=s.device) for i, s in enumerate(lobby.seats)]
        taken = {p.nickname for p in players}
        names = [n for n in BOT_NAMES if n not in taken]
        skill = self.skill_for_trophies(int(lobby.avg_trophies()))
        while len(players) < SEATS:
            slot = len(players)
            name = names[secrets.randbelow(len(names))]
            names.remove(name)
            bot_skill = max(0.0, min(1.0, skill + (secrets.randbelow(21) - 10) / 100))
            bot = self.play_bot(seed, bot_skill, "match", secrets.randbits(32))
            trophies = max(0, int(lobby.avg_trophies()) + secrets.randbelow(81) - 40)
            players.append(Player(slot=slot, nickname=name, trophies=trophies, device=None, bot=bot))
        match = Match(id=secrets.token_hex(10), seed=seed, start_at=now + START_DELAY_MS, players=players)
        self.matches[match.id] = match
        lobby.match_id = match.id

    def progress(self, match_id, device, payload):
        with self.lock:
            match = self.matches.get(match_id)
            player = self._human(match, device)
            if player is None:
                return None
            now = self.clock()
            if player.score is None:
                player.progress = {k: payload.get(k) for k in ("stage", "phase", "kasa", "wordsSolved", "board")}
            return {"serverNow": now, "players": [self._live(match, p, now) for p in match.players]}

    def _live(self, match, player, now):
        elapsed = now - match.start_at
        if player.bot is not None:
            finished = elapsed >= player.bot["finishT"]
            entry = dict(bot_progress(player.bot, elapsed), slot=player.slot, nickname=player.nickname, finished=finished,
                         board=None if finished else self.board_at(player.bot, elapsed))
            if finished:
                entry["score"] = player.bot["score"]
            return entry
        base = {"stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0, "board": None}
        base.update({k: v for k, v in player.progress.items() if v is not None})
        if player.score is not None:
            base["board"] = None
        entry = dict(base, slot=player.slot, nickname=player.nickname, finished=player.score is not None)
        if player.score is not None:
            entry["score"] = player.score
        return entry

    def _human(self, match, device):
        if match is None:
            return None
        return next((p for p in match.players if p.device == device), None)

    def finish(self, match_id, device, log):
        with self.lock:
            match = self.matches.get(match_id)
            player = self._human(match, device)
            if player is None:
                return 404, {"accepted": False, "reason": "match"}
            if player.score is not None:
                return 200, {"accepted": True, "score": player.score}
            now = self.clock()
        try:
            score = self.verify_log(log, match.seed, now - match.start_at + FINISH_SLACK_MS)
            reason = None
        except Exception as exc:
            score, reason = 0, str(exc) or "replay"
        with self.lock:
            if player.score is None:
                player.score = score
                player.finished_at = now
        if reason:
            return 422, {"accepted": False, "score": 0, "reason": reason}
        return 200, {"accepted": True, "score": score}

    def result(self, match_id, device):
        with self.lock:
            now = self.clock()
            match = self.matches.get(match_id)
            if match is None:
                stored = self.profiles.stored_match(match_id)
                return self._result_body(stored, device, now) if stored else None
            if self._human(match, device) is None:
                return None
            if match.closed is None and self._ready_to_close(match, now):
                self._close(match, now)
            if match.closed is None:
                return {"state": "pending", "serverNow": now, "standings": [], "players": [self._live(match, p, now) for p in match.players]}
            return self._result_body(match.closed, device, now)

    def _ready_to_close(self, match, now):
        elapsed = now - match.start_at
        if elapsed >= MATCH_MAX_MS:
            return True
        humans_done = all(p.score is not None for p in match.players if p.bot is None)
        bots_done = all(elapsed >= p.bot["finishT"] for p in match.players if p.bot is not None)
        return humans_done and bots_done

    def _close(self, match, now):
        entries = []
        for p in match.players:
            if p.bot is not None:
                score, finished = p.bot["score"], match.start_at + p.bot["finishT"]
            else:
                score, finished = (p.score or 0), (p.finished_at or now)
            entries.append({"slot": p.slot, "nickname": p.nickname, "score": score, "finishedAt": finished,
                            "bot": p.bot is not None, "device": p.device, "trophies": p.trophies})
        ranked = rewards.rank_entries(entries)
        payouts = {}
        results = []
        for entry in ranked:
            if entry["bot"]:
                continue
            current = self.profiles.get(entry["device"])["trophies"]
            delta = rewards.trophy_change(current, entry["rank"])
            coins = rewards.match_coins(entry["score"], entry["rank"])
            payouts[entry["device"]] = {"rank": entry["rank"], "trophiesDelta": delta, "coinsDelta": coins}
            results.append((entry["device"], delta, coins, entry["rank"] == 1))
        closed = {"matchId": match.id, "standings": [{k: e[k] for k in ("slot", "nickname", "score", "rank", "bot")} for e in ranked],
                  "payouts": payouts}
        self.profiles.apply_match(match.id, results, closed)
        match.closed = closed

    def _result_body(self, closed, device, now):
        body = {"state": "final", "serverNow": now, "standings": closed["standings"]}
        payout = closed["payouts"].get(device)
        if payout:
            profile = self.profiles.get(device)
            body["you"] = dict(payout, trophies=profile["trophies"], coins=profile["coins"], league=profile["league"])
        return body
