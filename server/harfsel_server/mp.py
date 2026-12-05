import sys
import secrets
import threading

from . import cosmetics
from . import rewards
from .mp_state import Lobby, Match, Player, Seat, bot_progress, default_board_at

LOBBY_FILL_MS = 15000
START_DELAY_MS = 4000
MATCH_MAX_MS = 15 * 60 * 1000
INACTIVE_MS = 90 * 1000
SWEEP_INTERVAL_S = 5.0
FINISH_SLACK_MS = 5000
REACTION_TTL_MS = 6000
SEATS = 3
KEEP_MS = 60 * 60 * 1000
BOT_NAMES = ("KelimeKurdu", "HarfAvcısı", "SessizHarf", "Bilmece", "SözcükUstası", "Kalemtıraş", "GeceKuşu",
             "Papatya", "Yıldızcık", "MaviKalem", "Defne", "Atlas", "Lodos", "Pusula", "Fesleğen", "Mercan")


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
        self._stop_sweep = threading.Event()
        self._sweep_thread = None

    def sweep(self):
        with self.lock:
            return self._tick(self.clock())

    def start_sweeper(self, interval=SWEEP_INTERVAL_S):
        if self._sweep_thread is not None and self._sweep_thread.is_alive():
            return
        self._stop_sweep.clear()
        def loop():
            while not self._stop_sweep.wait(interval):
                try:
                    self.sweep()
                except Exception as exc:
                    sys.stderr.write("match sweep error: %r\n" % exc)
        self._sweep_thread = threading.Thread(target=loop, daemon=True)
        self._sweep_thread.start()

    def stop_sweeper(self):
        self._stop_sweep.set()

    def join(self, device, nickname, trophies, player_cosmetics=None):
        if player_cosmetics is None:
            player_cosmetics = self.profiles.get(device)["cosmetics"]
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
            lobby.seats.append(Seat(ticket, device, nickname, trophies, dict(player_cosmetics)))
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
                    "you": next((i for i, s in enumerate(lobby.seats) if s.ticket == ticket), None),
                    "seats": [{"playerId": self._player_id(s.device, s.nickname, False), "nickname": s.nickname,
                               "trophies": s.trophies, "bot": False, "cosmetics": s.cosmetics} for s in lobby.seats]}
            if lobby.match_id:
                match = self.matches[lobby.match_id]
                device = next(s.device for s in lobby.seats if s.ticket == ticket)
                you = next(p.slot for p in match.players if p.device == device)
                body["state"] = "matched"
                body["you"] = you
                body["seats"] = [self._public_player(p) for p in match.players]
                body["match"] = {"matchId": match.id, "seed": str(match.seed), "startAt": match.start_at,
                                 "you": you,
                                 "players": [self._public_player(p) for p in match.players]}
            return body

    def _player_id(self, device, nickname, is_bot):
        if is_bot:
            return self.profiles.store.bot_player_id(nickname)
        return self.profiles.store.player_id_for(device) if device else None

    def _public_player(self, player):
        return {"slot": player.slot, "playerId": self._player_id(player.device, player.nickname, player.bot is not None),
                "nickname": player.nickname, "trophies": player.trophies,
                "league": rewards.league(player.trophies), "bot": player.bot is not None,
                "cosmetics": player.cosmetics}

    def _tick(self, now):
        closed = 0
        for lobby in list(self.lobbies.values()):
            if lobby.match_id is None and lobby.seats and now >= lobby.created + LOBBY_FILL_MS:
                self._create_match(lobby, now)
            if lobby.created + KEEP_MS < now:
                self.lobbies.pop(lobby.id, None)
                for ticket in [t for t, l in self.tickets.items() if l == lobby.id]:
                    self.tickets.pop(ticket, None)
        for match in list(self.matches.values()):
            if match.closed is None and self._ready_to_close(match, now):
                self._close(match, now)
                closed += 1
            if match.start_at + KEEP_MS < now:
                self.matches.pop(match.id, None)
        return closed

    def _create_match(self, lobby, now):
        seed = secrets.randbits(63)
        start_at = now + START_DELAY_MS
        players = [Player(slot=i, nickname=s.nickname, trophies=s.trophies, device=s.device, cosmetics=dict(s.cosmetics), last_seen=start_at)
                   for i, s in enumerate(lobby.seats)]
        taken = {p.nickname for p in players}
        names = [n for n in BOT_NAMES if n not in taken]
        avg_trophies = int(lobby.avg_trophies())
        skill = self.skill_for_trophies(avg_trophies)
        while len(players) < SEATS:
            slot = len(players)
            name = names[secrets.randbelow(len(names))]
            names.remove(name)
            bot_skill = max(0.0, min(1.0, skill + (secrets.randbelow(21) - 10) / 100))
            bot = self.play_bot(seed, bot_skill, "match", secrets.randbits(32))
            trophies = max(0, avg_trophies + secrets.randbelow(81) - 40)
            bot_cos = cosmetics.bot_cosmetics(min(avg_trophies, trophies), seed, slot)
            players.append(Player(slot=slot, nickname=name, trophies=trophies, device=None, bot=bot, cosmetics=bot_cos))
        match = Match(id=secrets.token_hex(10), seed=seed, start_at=start_at, players=players)
        self.matches[match.id] = match
        lobby.match_id = match.id

    def has_player(self, match_id, device):
        with self.lock:
            return self._human(self.matches.get(match_id), device) is not None

    def react(self, match_id, device, reaction):
        with self.lock:
            match = self.matches.get(match_id)
            player = self._human(match, device)
            if player is None:
                return False
            now = self.clock()
            self._prune_reactions(match, now)
            match.reactions.append({"slot": player.slot, "reaction": reaction, "at": now})
            return True

    def _prune_reactions(self, match, now):
        cutoff = now - REACTION_TTL_MS
        match.reactions = [r for r in match.reactions if cutoff <= r["at"] <= now]

    def progress(self, match_id, device, payload):
        with self.lock:
            match = self.matches.get(match_id)
            player = self._human(match, device)
            if player is None:
                return None
            now = self.clock()
            player.last_seen = max(player.last_seen, now)
            if player.score is None:
                player.progress = {k: payload.get(k) for k in ("stage", "phase", "kasa", "wordsSolved", "board")}
            self._prune_reactions(match, now)
            return {"serverNow": now, "players": [self._live(match, p, now) for p in match.players], "reactions": list(match.reactions)}

    def _live(self, match, player, now):
        elapsed = now - match.start_at
        pid = self._player_id(player.device, player.nickname, player.bot is not None)
        if player.bot is not None:
            finished = elapsed >= player.bot["finishT"]
            entry = dict(bot_progress(player.bot, elapsed), slot=player.slot, playerId=pid, nickname=player.nickname, finished=finished,
                         board=None if finished else self.board_at(player.bot, elapsed), cosmetics=player.cosmetics)
            if finished:
                entry["score"] = player.bot["score"]
            return entry
        base = {"stage": 1, "phase": "stage", "kasa": 0, "wordsSolved": 0, "board": None}
        base.update({k: v for k, v in player.progress.items() if v is not None})
        if player.score is not None:
            base["board"] = None
        entry = dict(base, slot=player.slot, playerId=pid, nickname=player.nickname, finished=player.score is not None, cosmetics=player.cosmetics)
        if player.score is not None:
            entry["score"] = player.score
        return entry

    def mask_device(self, device_id, masked_name):
        with self.lock:
            for lobby in self.lobbies.values():
                for seat in lobby.seats:
                    if seat.device == device_id:
                        seat.nickname = masked_name
            for match in self.matches.values():
                for player in match.players:
                    if player.device == device_id:
                        player.nickname = masked_name

    def anonymise_device(self, device_id, player_id):
        with self.lock:
            for lobby_id, lobby in list(self.lobbies.items()):
                if lobby.match_id is not None:
                    continue
                removed = [s.ticket for s in lobby.seats if s.device == device_id]
                if not removed:
                    continue
                lobby.seats = [s for s in lobby.seats if s.device != device_id]
                for ticket in removed:
                    self.tickets.pop(ticket, None)
                if not lobby.seats:
                    self.lobbies.pop(lobby_id, None)
            for match in self.matches.values():
                for player in match.players:
                    if player.device == device_id:
                        player.nickname = "Silinmiş oyuncu"
                if match.closed:
                    payouts = match.closed.get("payouts")
                    deleted_rank = None
                    if isinstance(payouts, dict) and device_id in payouts:
                        info = payouts.pop(device_id)
                        deleted_rank = info.get("rank") if isinstance(info, dict) else None
                    for standing in match.closed.get("standings", []):
                        by_pid = player_id and standing.get("playerId") == player_id
                        by_rank = deleted_rank is not None and standing.get("rank") == deleted_rank and not standing.get("bot")
                        if by_pid or by_rank:
                            standing["nickname"] = "Silinmiş oyuncu"
                            standing.pop("playerId", None)

    def _human(self, match, device):
        if match is None:
            return None
        return next((p for p in match.players if p.device == device), None)

    def finish(self, match_id, device, log):
        with self.lock:
            match = self.matches.get(match_id)
            if match is None:
                stored = self.profiles.stored_match(match_id)
                if stored is not None and device in stored.get("payouts", {}):
                    return 200, {"accepted": False, "score": 0, "reason": "closed"}
                return 404, {"accepted": False, "reason": "match"}
            player = self._human(match, device)
            if player is None:
                return 404, {"accepted": False, "reason": "match"}
            if player.score is not None:
                return 200, {"accepted": True, "score": player.score}
            if match.closed is not None:
                return 200, {"accepted": False, "score": 0, "reason": "closed"}
            now = self.clock()
            player.last_seen = max(player.last_seen, now)
        try:
            score = self.verify_log(log, match.seed, now - match.start_at + FINISH_SLACK_MS)
            reason = None
        except Exception as exc:
            score, reason = 0, str(exc) or "replay"
            sys.stderr.write("match finish rejected: %s\n" % reason)
        with self.lock:
            if match.closed is not None:
                return 200, {"accepted": False, "score": 0, "reason": "closed"}
            if player.score is None:
                player.score = score
                player.finished_at = now
                player.last_seen = max(player.last_seen, now)
            if match.closed is None and self._ready_to_close(match, now):
                self._close(match, now)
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
        return all(
            p.score is not None or now - p.last_seen >= INACTIVE_MS
            for p in match.players
            if p.bot is None
        )

    def _close(self, match, now):
        entries = []
        for p in match.players:
            if p.bot is not None:
                score, finished, unfinished = p.bot["score"], match.start_at + p.bot["finishT"], False
            else:
                score, finished, unfinished = (p.score or 0), (p.finished_at or now), (p.score is None)
            entries.append({"slot": p.slot, "nickname": p.nickname, "score": score, "finishedAt": finished,
                            "bot": p.bot is not None, "device": p.device, "trophies": p.trophies,
                            "cosmetics": p.cosmetics, "unfinished": unfinished})
        ranked = rewards.rank_entries(entries)
        standings = [{k: e[k] for k in ("slot", "nickname", "score", "rank", "bot", "cosmetics")} for e in ranked]
        payouts = {}
        results = []
        notif_items = []
        for entry in ranked:
            if entry["bot"]:
                continue
            current = self.profiles.get(entry["device"])["trophies"]
            trophy_rank = 3 if entry["unfinished"] else entry["rank"]
            delta = rewards.trophy_change(current, trophy_rank)
            coins = rewards.match_coins(entry["score"], entry["rank"])
            payouts[entry["device"]] = {"rank": entry["rank"], "trophiesDelta": delta, "coinsDelta": coins}
            results.append((entry["device"], delta, coins, entry["rank"] == 1 and not entry["unfinished"]))
            notif_items.append((entry["device"], {
                "matchId": match.id,
                "rank": entry["rank"],
                "score": entry["score"],
                "you": entry["slot"],
                "standings": standings,
                "trophiesDelta": delta,
                "coinsDelta": coins,
            }))
        closed = {"matchId": match.id, "standings": standings, "payouts": payouts}
        self.profiles.apply_match(match.id, results, closed, notif_items, now)
        match.closed = closed

    def _result_body(self, closed, device, now):
        body = {"state": "final", "serverNow": now, "standings": closed["standings"]}
        payout = closed["payouts"].get(device)
        if payout:
            profile = self.profiles.get(device)
            body["you"] = dict(payout, trophies=profile["trophies"], coins=profile["coins"], league=profile["league"])
        return body
