import json
import os
import re
import sys
import uuid
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

import time

from . import market_routes
from . import mp_routes
from . import nickname as nick
from . import notifications
from . import rewards
from .market import Market
from .mp import Matchmaker
from .notifications import Notifications
from .profiles import Profiles
from .ratelimit import RateLimiter
from .store import Store
from .verify import Rejected, verify_run

MAX_BODY = 256 * 1024
PAGES = Path(__file__).parent / "pages"
PAGE_ROUTES = {"/": "index.html", "/gizlilik": "gizlilik.html", "/privacy": "gizlilik.html", "/destek": "destek.html", "/support": "destek.html"}
UUID_RE = re.compile(r"^[0-9a-fA-F-]{36}$")


def epoch_ms():
    return int(time.time() * 1000)


class Context:
    def __init__(self, store, deny, replay, lists_hash, play_bot=None, skill_for_trophies=None, clock=epoch_ms, board_at=None):
        self.store = store
        self.deny = deny
        self.replay = replay
        self.lists_hash = lists_hash
        self.clock = clock
        self.profiles = Profiles(store)
        self.notifications = Notifications(store, clock)
        self.market = Market(store)
        self.matchmaker = Matchmaker(play_bot, skill_for_trophies or (lambda t: 0.5), mp_routes.match_verifier(self), self.profiles, clock, board_at)
        self.mp_join_limit = RateLimiter(30, 3600)
        self.mp_progress_limit = RateLimiter(4, 1)
        self.mp_finish_limit = RateLimiter(10, 3600)
        self.mp_react_limit = RateLimiter(1, 3)
        self.market_read_limit = RateLimiter(60, 60)
        self.market_write_limit = RateLimiter(30, 60)
        self.notif_read_limit = RateLimiter(60, 60)
        self.notif_write_limit = RateLimiter(30, 60)
        self.run_ip = RateLimiter(40, 3600)
        self.run_device = RateLimiter(25, 3600)
        self.read_ip = RateLimiter(120, 60)
        self.report_ip = RateLimiter(20, 3600)
        self.report_device = RateLimiter(20, 3600)
        self.delete_ip = RateLimiter(10, 3600)
        self.delete_device = RateLimiter(5, 3600)


def valid_device(value):
    if not isinstance(value, str) or not UUID_RE.match(value):
        return None
    try:
        return str(uuid.UUID(value))
    except ValueError:
        return None


def handle_run(ctx, body, ip):
    device = valid_device(body.get("deviceId"))
    if device is None:
        return 400, {"accepted": False, "reason": "device"}
    if not ctx.run_ip.allow(ip) or not ctx.run_device.allow(device):
        return 429, {"accepted": False, "reason": "rate"}
    name = nick.clean(body.get("nickname"))
    if name is None or nick.is_blocked(name, ctx.deny) or ctx.store.is_nickname_rejected(device, name):
        return 422, {"accepted": False, "reason": "nickname"}
    log = body.get("log")
    try:
        score, kasa = verify_run(log, ctx.replay, ctx.lists_hash)
    except Rejected as exc:
        sys.stderr.write("run rejected: %s\n" % exc)
        return 422, {"accepted": False, "reason": str(exc), "score": 0}
    except Exception as exc:
        sys.stderr.write("run replay error: %r\n" % exc)
        return 422, {"accepted": False, "reason": "replay", "score": 0}
    ctx.store.upsert_device(device, name)
    score, inserted = ctx.store.add_run(device, score, log)
    coins = rewards.solo_coins(score, kasa) if inserted else 0
    profile = ctx.profiles.add_solo(device, score, coins) if inserted else ctx.profiles.get(device)
    return 200, {"accepted": True, "score": score, "rank": ctx.store.rank_of(device, "all"), "coinsDelta": coins, "coins": profile["coins"]}


def handle_report(ctx, body, ip):
    device = valid_device(body.get("deviceId"))
    if device is None:
        return 400, {"status": "bad"}
    player_id = body.get("playerId")
    nickname = body.get("nickname")
    context = body.get("context", "leaderboard")
    match_id = body.get("matchId")
    reason = body.get("reason")
    if context not in ("leaderboard", "match", "lobby"):
        return 400, {"status": "bad"}
    if match_id is not None and (not isinstance(match_id, str) or len(match_id) > 64):
        return 400, {"status": "bad"}
    if reason is not None and (not isinstance(reason, str) or len(reason) > 64):
        return 400, {"status": "bad"}
    if player_id is not None:
        if not isinstance(player_id, str) or not player_id or len(player_id) > 64:
            return 400, {"status": "bad"}
        nickname = None
    elif isinstance(nickname, str) and len(nickname) <= 32:
        pass
    else:
        return 400, {"status": "bad"}
    if not ctx.report_ip.allow(ip) or not ctx.report_device.allow(device):
        return 429, {"status": "rate"}
    masked = ctx.store.report(device, nickname=nickname, player_id=player_id, context=context, match_id=match_id, reason=reason)
    for target_device, masked_name in masked:
        ctx.matchmaker.mask_device(target_device, masked_name)
    return 204, None


def handle_delete(ctx, body, ip):
    device = valid_device(body.get("deviceId"))
    if device is None:
        return 400, {"status": "device"}
    if not ctx.delete_ip.allow(ip) or not ctx.delete_device.allow(device):
        return 429, {"status": "rate"}
    player_id = ctx.store.delete_device(device)
    ctx.matchmaker.anonymise_device(device, player_id)
    return 200, {"deleted": True}


def make_handler(ctx):
    class Handler(BaseHTTPRequestHandler):
        server_version = "Harfsel"
        sys_version = ""

        def client_ip(self):
            if self.client_address[0] in ("127.0.0.1", "::1"):
                return self.headers.get("X-Real-IP", self.client_address[0])
            return self.client_address[0]

        def send_json(self, status, payload):
            data = b"" if payload is None else json.dumps(payload, ensure_ascii=False).encode()
            self.send_response(status)
            if payload is not None:
                self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(data)

        def send_page(self, name):
            data = (PAGES / name).read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "public, max-age=600")
            self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:")
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            url = urlparse(self.path)
            if url.path in PAGE_ROUTES:
                return self.send_page(PAGE_ROUTES[url.path])
            if url.path == "/v1/health":
                return self.send_json(200, {"ok": True, "lists": ctx.lists_hash})
            get_routes = {**mp_routes.GET_ROUTES, **market_routes.GET_ROUTES, **notifications.GET_ROUTES}
            if url.path in get_routes:
                if not ctx.read_ip.allow(self.client_ip()):
                    return self.send_json(429, {"status": "rate"})
                status, payload = get_routes[url.path](ctx, parse_qs(url.query), self.client_ip(), valid_device)
                return self.send_json(status, payload)
            if url.path == "/v1/leaderboard":
                if not ctx.read_ip.allow(self.client_ip()):
                    return self.send_json(429, {"entries": [], "me": None})
                query = parse_qs(url.query)
                period = query.get("period", ["all"])[0]
                if period not in ("day", "week", "all", "trophies"):
                    return self.send_json(400, {"entries": [], "me": None})
                device = valid_device(query.get("deviceId", [""])[0])
                if period == "trophies":
                    return self.send_json(200, ctx.profiles.trophy_board(device))
                return self.send_json(200, ctx.store.leaderboard(period, device))
            return self.send_json(404, {"status": "not found"})

        def do_POST(self):
            url = urlparse(self.path)
            routes = {"/v1/runs": handle_run, "/v1/report": handle_report, "/v1/me/delete": handle_delete}
            post_routes = {**mp_routes.POST_ROUTES, **market_routes.POST_ROUTES, **notifications.POST_ROUTES}
            routes.update({path: (lambda fn: lambda c, b, ip: fn(c, b, ip, valid_device))(fn) for path, fn in post_routes.items()})
            if url.path not in routes:
                return self.send_json(404, {"status": "not found"})
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                length = -1
            if not 0 < length <= MAX_BODY:
                return self.send_json(413, {"status": "size"})
            try:
                body = json.loads(self.rfile.read(length))
            except (ValueError, UnicodeDecodeError):
                return self.send_json(400, {"status": "json"})
            if not isinstance(body, dict):
                return self.send_json(400, {"status": "json"})
            status, payload = routes[url.path](ctx, body, self.client_ip())
            return self.send_json(status, payload)

        def log_message(self, fmt, *args):
            sys.stderr.write("%s %s\n" % (self.command, self.path.split("?")[0]))

    return Handler


def load_engine():
    from . import engine
    try:
        from .engine import bot
        return engine.replay, engine.lists_hash(), bot.play_bot, bot.skill_for_trophies, getattr(bot, "board_at", None)
    except ImportError:
        return engine.replay, engine.lists_hash(), None, None, None


def main():
    data_dir = Path(os.environ.get("HARFSEL_DATA", Path.home() / ".local/share/harfsel"))
    data_dir.mkdir(parents=True, exist_ok=True)
    replay, lists_hash, play_bot, skill, board_at = load_engine()
    deny = nick.load_deny(Path(__file__).parent / "nickname-deny.txt")
    ctx = Context(Store(str(data_dir / "harfsel.db")), deny, replay, lists_hash, play_bot, skill, board_at=board_at)
    ctx.matchmaker.start_sweeper()
    port = int(os.environ.get("HARFSEL_PORT", "8795"))
    try:
        ThreadingHTTPServer(("127.0.0.1", port), make_handler(ctx)).serve_forever()
    finally:
        ctx.matchmaker.stop_sweeper()


if __name__ == "__main__":
    main()
