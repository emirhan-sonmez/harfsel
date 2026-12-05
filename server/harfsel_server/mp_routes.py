from urllib.parse import parse_qs

from . import nickname as nick
from .verify import verify


def match_verifier(ctx):
    def run(log, seed, max_t):
        return verify(log, ctx.replay, ctx.lists_hash, mode="match", seed=seed, max_t=max_t)
    return run


def mp_join(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    if device is None:
        return 400, {"status": "device"}
    if not ctx.mp_join_limit.allow(device):
        return 429, {"status": "rate"}
    name = nick.clean(body.get("nickname"))
    if name is None or nick.is_blocked(name, ctx.deny) or ctx.store.is_nickname_rejected(device, name):
        return 422, {"status": "nickname", "reason": "nickname"}
    ctx.store.upsert_device(device, name)
    prof = ctx.profiles.get(device)
    ticket = ctx.matchmaker.join(device, name, prof["trophies"], prof["cosmetics"])
    return 200, {"ticket": ticket, "serverNow": ctx.clock(), "playerId": ctx.store.player_id_for(device)}


def mp_leave(ctx, body, ip, valid_device):
    ticket = body.get("ticket")
    if not isinstance(ticket, str) or len(ticket) > 64:
        return 400, {"status": "ticket"}
    ctx.matchmaker.leave(ticket)
    return 204, None


def mp_progress(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    match_id = body.get("matchId")
    if device is None or not isinstance(match_id, str) or len(match_id) > 64:
        return 400, {"status": "bad"}
    if not ctx.mp_progress_limit.allow(device):
        return 429, {"status": "rate"}
    payload = {
        "stage": body.get("stage") if isinstance(body.get("stage"), int) and 0 <= body.get("stage") <= 4 else None,
        "phase": body.get("phase") if isinstance(body.get("phase"), str) and len(body.get("phase")) <= 24 else None,
        "kasa": body.get("kasa") if isinstance(body.get("kasa"), int) and 0 <= body.get("kasa") <= 100000 else None,
        "wordsSolved": body.get("wordsSolved") if isinstance(body.get("wordsSolved"), int) and 0 <= body.get("wordsSolved") <= 200 else None,
    }
    payload["board"] = clean_board(body.get("board"))
    result = ctx.matchmaker.progress(match_id, device, payload)
    return (404, {"status": "match"}) if result is None else (200, result)


def clean_board(board):
    if not isinstance(board, dict):
        return None
    length, rows, typing = board.get("len"), board.get("rows"), board.get("typing", 0)
    if not isinstance(length, int) or not 4 <= length <= 12 or not isinstance(rows, list) or len(rows) > 6:
        return None
    if not all(isinstance(r, str) and len(r) == length and set(r) <= set("cpax") for r in rows):
        return None
    if not isinstance(typing, int) or not 0 <= typing <= length:
        typing = 0
    return {"len": length, "rows": rows, "typing": typing, "lock": board.get("lock") is True}


def mp_finish(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    match_id = body.get("matchId")
    if device is None or not isinstance(match_id, str) or len(match_id) > 64:
        return 400, {"accepted": False, "reason": "bad"}
    if not ctx.mp_finish_limit.allow(device):
        return 429, {"accepted": False, "reason": "rate"}
    return ctx.matchmaker.finish(match_id, device, body.get("log"))


def mp_react(ctx, body, ip, valid_device):
    device = valid_device(body.get("deviceId"))
    match_id = body.get("matchId")
    reaction = body.get("reaction")
    if device is None or not isinstance(match_id, str) or not match_id or len(match_id) > 64:
        return 400, {"status": "bad"}
    if not isinstance(reaction, str) or not reaction or len(reaction) > 32:
        return 400, {"status": "bad"}
    check = ctx.market.can_react(device, reaction)
    if check == "invalid":
        return 400, {"reason": "reaction"}
    if check == "owned":
        return 403, {"reason": "not_owned"}
    if not ctx.matchmaker.has_player(match_id, device):
        return 404, {"status": "match"}
    if not ctx.mp_react_limit.allow(device, ctx.clock() / 1000.0):
        return 429, {"status": "rate"}
    if not ctx.matchmaker.react(match_id, device, reaction):
        return 404, {"status": "match"}
    return 204, None


def mp_lobby(ctx, query, ip, valid_device):
    ticket = query.get("ticket", [""])[0]
    if not ticket or len(ticket) > 64:
        return 400, {"status": "ticket"}
    return 200, ctx.matchmaker.lobby_state(ticket)


def mp_result(ctx, query, ip, valid_device):
    device = valid_device(query.get("deviceId", [""])[0])
    match_id = query.get("matchId", [""])[0]
    if device is None or not match_id or len(match_id) > 64:
        return 400, {"status": "bad"}
    result = ctx.matchmaker.result(match_id, device)
    return (404, {"status": "match"}) if result is None else (200, result)


def profile(ctx, query, ip, valid_device):
    device = valid_device(query.get("deviceId", [""])[0])
    if device is None:
        return 400, {"status": "device"}
    return 200, ctx.profiles.get(device)


POST_ROUTES = {"/v1/mp/join": mp_join, "/v1/mp/leave": mp_leave, "/v1/mp/progress": mp_progress, "/v1/mp/finish": mp_finish, "/v1/mp/react": mp_react}
GET_ROUTES = {"/v1/mp/lobby": mp_lobby, "/v1/mp/result": mp_result, "/v1/profile": profile}
