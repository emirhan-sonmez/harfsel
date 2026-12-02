from dataclasses import replace

from .config import GameConfig
from .scoring import lock_value
from .state import LockWordState, RunPhase, RunState
from .text import normalize


def refresh_lock(lock: LockWordState, t: int, config: GameConfig) -> LockWordState:
    elapsed = max(0, t - lock.start_time_ms)
    revealed_count = min(lock.length, elapsed // config.lock_reveal_interval_ms)
    positions = lock.reveal_order[:revealed_count]
    value = lock_value(lock.max_value, lock.length, revealed_count)
    return replace(
        lock,
        revealed_positions=positions,
        current_value=value,
    )


def _lock_step_state(
    state: RunState,
    lock: LockWordState,
    t: int,
    feedback: tuple[object, ...],
) -> RunState:
    return replace(
        state,
        puzzle=None,
        lock=lock,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=feedback,
    )


def handle_lock_tick(state: RunState, t: int, config: GameConfig) -> RunState:
    if state.phase.kind != "lock" or state.lock is None:
        return replace(state, last_feedback=("ignored",))
    refreshed = refresh_lock(state.lock, t, config)
    return replace(
        state,
        puzzle=None,
        lock=refreshed,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=("none",),
    )


def handle_lock_guess(
    state: RunState,
    text: str,
    t: int,
    config: GameConfig,
) -> RunState:
    if state.phase.kind != "lock" or state.lock is None or not isinstance(state.phase.value, int):
        return replace(state, last_feedback=("ignored",))
    stage_index = state.phase.value
    refreshed = refresh_lock(state.lock, t, config)
    if refreshed.lockout_until_ms is not None and t < refreshed.lockout_until_ms:
        return _lock_step_state(state, refreshed, t, ("lockLockedOut",))

    normalized = normalize(text)
    if len(normalized) != refreshed.length:
        return _lock_step_state(state, refreshed, t, ("invalidWord",))

    if normalized == refreshed.answer:
        points = refreshed.current_value
        scores = list(state.stage_scores)
        scores[stage_index - 1] += points
        new_scores = (scores[0], scores[1], scores[2])
        kasa = sum(new_scores)
        passed = (
            state.mode == "match"
            or new_scores[stage_index - 1] >= config.stage_threshold(stage_index)
        )
        return replace(
            state,
            phase=RunPhase.stage_result(stage_index, passed),
            puzzle=None,
            lock=None,
            stage_scores=new_scores,
            kasa=kasa,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("lockSolved", points),
        )

    locked_out = replace(
        refreshed,
        lockout_until_ms=t + config.lock_wrong_guess_lockout_ms,
    )
    return _lock_step_state(state, locked_out, t, ("wrongLock",))
