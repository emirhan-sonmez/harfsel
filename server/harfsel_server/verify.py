MIN_GUESS_GAP_MS = 450
MAX_EVENTS = 2000
GUESS_EVENTS = {"guess", "lockGuess"}


class Rejected(Exception):
    pass


def check_shape(log):
    if not isinstance(log, dict) or log.get("v") not in (1, 2, 3):
        raise Rejected("version")
    events = log.get("events")
    if not isinstance(events, list) or not 0 < len(events) <= MAX_EVENTS:
        raise Rejected("events")
    if not isinstance(log.get("seed"), str) or not log["seed"].isdigit() or int(log["seed"]) >= 2 ** 64:
        raise Rejected("seed")
    last_t = -1
    last_guess = None
    for event in events:
        if not isinstance(event, dict) or not isinstance(event.get("t"), int) or not isinstance(event.get("e"), str):
            raise Rejected("event")
        if event["t"] < last_t:
            raise Rejected("order")
        last_t = event["t"]
        if event["e"] in GUESS_EVENTS:
            if not isinstance(event.get("s"), str) or len(event["s"]) > 24:
                raise Rejected("guess")
            if last_guess is not None and event["t"] - last_guess < MIN_GUESS_GAP_MS:
                raise Rejected("speed")
            last_guess = event["t"]


def verify(log, replay, lists_hash, mode=None, seed=None, max_t=None):
    return verify_run(log, replay, lists_hash, mode, seed, max_t)[0]


def verify_run(log, replay, lists_hash, mode=None, seed=None, max_t=None):
    check_shape(log)
    if log.get("lists") != lists_hash:
        raise Rejected("lists")
    if ({"solo": None}.get(log.get("m"), log.get("m")) or None) != mode:
        raise Rejected("mode")
    if seed is not None and int(log["seed"]) != seed:
        raise Rejected("seed")
    if max_t is not None and log["events"][-1]["t"] > max_t:
        raise Rejected("time")
    state = replay(log)
    if not state.get("finished"):
        raise Rejected("unfinished")
    return int(state.get("finalScore") or 0), int(state.get("kasa") or 0)
