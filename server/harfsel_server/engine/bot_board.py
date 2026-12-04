import bisect

from .evaluator import LetterState
from .state import RunEvent, RunPhase, RunState

TYPING_WINDOW_MS = 2_400
TYPING_STEP_MS = 400

STATE_CODE = {
    LetterState.CORRECT: "c",
    LetterState.PRESENT: "p",
    LetterState.ABSENT: "a",
    LetterState.INVALID: "x",
}


def stage_of(phase: RunPhase) -> int:
    if phase.kind in ("stage", "lock", "stageResult") and isinstance(phase.value, int):
        return phase.value
    if phase.kind == "stage3":
        return 3
    if phase.kind == "finished":
        if phase.value == "matchComplete":
            return 3
        if phase.value == "eliminated" and isinstance(phase.detail, int):
            return phase.detail
        return 4
    return 4


def serialize_event(event: RunEvent) -> dict:
    if event.text is not None:
        return {"t": event.t, "e": event.kind, "s": event.text}
    return {"t": event.t, "e": event.kind}


def board_from_state(state: RunState) -> dict | None:
    if state.puzzle is not None:
        rows = ["".join(STATE_CODE[s] for s in row.states) for row in state.puzzle.rows]
        return {"len": state.puzzle.length, "rows": rows, "typing": 0, "lock": False}
    if state.lock is not None:
        return {"len": state.lock.length, "rows": [], "typing": 0, "lock": True}
    return None


def timeline_entry(t: int, state: RunState, words_solved: int) -> dict:
    return {
        "t": t,
        "stage": stage_of(state.phase),
        "phase": state.phase.canonical_name,
        "kasa": state.kasa,
        "wordsSolved": words_solved,
        "board": board_from_state(state),
        "wordStart": state.puzzle.word_start_ms if state.puzzle else t,
    }


def board_at(bot_result: dict, elapsed_ms: int) -> dict | None:
    timeline = bot_result.get("timeline") or []
    if not timeline:
        return None
    index = bisect.bisect_right([p["t"] for p in timeline], elapsed_ms) - 1
    if index < 0:
        return None
    base_board = timeline[index].get("board")
    if base_board is None:
        return None

    events = bot_result.get("events") or []
    expected_kind = "lockGuess" if base_board["lock"] else "guess"
    next_t: int | None = None
    if len(events) == len(timeline):
        scan = index + 1
        while scan < len(events):
            ev_kind = events[scan].get("e")
            if ev_kind == expected_kind:
                next_t = events[scan]["t"]
                break
            if base_board["lock"] and ev_kind == "lockTick":
                scan += 1
                continue
            break
    else:
        for ev in events:
            ev_t = ev.get("t", -1)
            if ev_t <= elapsed_ms:
                continue
            ev_kind = ev.get("e")
            if ev_kind == expected_kind:
                next_t = ev_t
                break
            if base_board["lock"] and ev_kind == "lockTick":
                continue
            break

    typing = 0
    typing_from = max(next_t - TYPING_WINDOW_MS, timeline[index].get("wordStart", 0)) if next_t is not None else 0
    if next_t is not None and typing_from <= elapsed_ms < next_t:
        typing = min(
            base_board["len"],
            (elapsed_ms - typing_from) // TYPING_STEP_MS + 1,
        )

    return {
        "len": base_board["len"],
        "rows": list(base_board["rows"]),
        "typing": typing,
        "lock": base_board["lock"],
    }
