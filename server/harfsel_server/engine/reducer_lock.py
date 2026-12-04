from dataclasses import replace

from .config import GameConfig
from .scoring import lock_value
from .state import LockWordState, RunPhase, RunState
from .text import normalize


def advance_lock_clock(lock: LockWordState, t: int) -> LockWordState:
    if t <= lock.sync_ms:
        return lock
    paused_end = min(t, max(lock.sync_ms, lock.hold_until_ms))
    return replace(
        lock,
        clock_ms=lock.clock_ms + (t - paused_end),
        sync_ms=t,
        paused_ms=lock.paused_ms + (paused_end - lock.sync_ms),
    )


def refresh_lock(lock: LockWordState, t: int, config: GameConfig) -> LockWordState:
    advanced = advance_lock_clock(lock, t)
    revealed_count = min(
        lock.length, max(0, advanced.clock_ms) // config.lock_reveal_interval_ms
    )
    positions = lock.reveal_order[:revealed_count]
    value = lock_value(lock.max_value, lock.length, revealed_count)
    return replace(advanced, revealed_positions=positions, current_value=value)


def lock_deadline_ms(lock: LockWordState, config: GameConfig) -> int:
    base = max(lock.sync_ms, lock.hold_until_ms)
    return base + lock.length * config.lock_reveal_interval_ms - lock.clock_ms


def apply_hold(lock: LockWordState, t: int, config: GameConfig) -> LockWordState:
    remaining_cap = config.lock_hold_cap_ms - lock.paused_ms
    if config.lock_hold_ms <= 0 or lock.clock_ms < 0 or remaining_cap <= 0:
        return lock
    return replace(lock, hold_until_ms=t + min(config.lock_hold_ms, remaining_cap))


def handle_lock_hold(state: RunState, t: int, config: GameConfig) -> RunState:
    if state.phase.kind != "lock" or state.lock is None:
        return replace(state, last_feedback=("ignored",))
    held = apply_hold(refresh_lock(state.lock, t, config), t, config)
    return _lock_step_state(state, held, t, ("none",), config)


def _lock_step_state(
    state: RunState,
    lock: LockWordState,
    t: int,
    feedback: tuple[object, ...],
    config: GameConfig,
) -> RunState:
    return replace(
        state,
        puzzle=None,
        lock=lock,
        deadline_ms=lock_deadline_ms(lock, config),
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
        deadline_ms=lock_deadline_ms(refreshed, config),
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
        return _lock_step_state(state, refreshed, t, ("lockLockedOut",), config)

    normalized = normalize(text)
    if len(normalized) != refreshed.length:
        return _lock_step_state(state, refreshed, t, ("invalidWord",), config)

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
    return _lock_step_state(state, locked_out, t, ("wrongLock",), config)
