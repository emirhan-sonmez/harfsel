from dataclasses import replace

from .bank import WordBank
from .config import STANDARD, GameConfig
from .evaluator import GuessRow, LetterState, evaluate
from .reducer_flow import (
    handle_bank,
    handle_continue,
    handle_skip,
    handle_super_accept,
    handle_super_decline,
)
from .reducer_lock import handle_lock_guess, handle_lock_hold, handle_lock_tick
from .reducer_words import (
    advance_after_stage_word,
    handle_word_exhausted,
    handle_word_solved,
    pick_word,
)
from .rng import MASK64, SeededRandom
from .scoring import final_fail_score, super_score
from .state import VALID_MODES, RunEvent, RunPhase, RunState, WordPuzzleState
from .text import normalize


def start(
    seed: int,
    bank: WordBank,
    config: GameConfig = STANDARD,
    mode: str = "solo",
) -> RunState:
    if mode not in VALID_MODES:
        raise ValueError(f"unknown mode: {mode}")
    masked_seed = seed & MASK64
    rng = SeededRandom(masked_seed)
    pool = bank.answers(config.stage1_word_length)
    word, rng = pick_word(pool, (), rng)
    word_time = config.stage1_word_time_ms
    puzzle = WordPuzzleState.create(
        answer=word,
        attempts_left=config.max_attempts,
        word_start_ms=0,
        word_time_ms=word_time,
        word_deadline_ms=word_time,
    )
    return RunState(
        phase=RunPhase.stage(1),
        seed=masked_seed,
        rng=rng,
        word_index=0,
        puzzle=puzzle,
        lock=None,
        stage_scores=(0, 0, 0),
        kasa=0,
        final_level=0,
        final_score=0,
        used_words=(word,),
        deadline_ms=word_time,
        final_ladder_remaining_ms=config.final_ladder_time_ms,
        last_event_time_ms=0,
        accepted_events=0,
        last_feedback=("none",),
        mode=mode,
    )


def _ignoring(state: RunState) -> RunState:
    return replace(state, last_feedback=("ignored",))


def _updating_timestamp(state: RunState, t: int) -> RunState:
    return replace(state, last_event_time_ms=max(state.last_event_time_ms, t))


def _handle_start(state: RunState, t: int) -> RunState:
    if (
        state.accepted_events != 0
        or state.phase != RunPhase.stage(1)
        or state.puzzle is None
    ):
        return _ignoring(state)
    deadline = t + state.puzzle.word_time_ms
    reanchored = replace(state.puzzle, word_start_ms=t, word_deadline_ms=deadline)
    return replace(
        state,
        puzzle=reanchored,
        lock=None,
        deadline_ms=deadline,
        last_event_time_ms=t,
        accepted_events=1,
        last_feedback=("none",),
    )


def _apply_timeout(
    state: RunState,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    kind = state.phase.kind
    if kind == "stage" and isinstance(state.phase.value, int):
        answer = state.puzzle.answer if state.puzzle is not None else ""
        return advance_after_stage_word(
            state, state.phase.value, 0, ("wordFailed", answer), t, bank, config
        )
    if kind == "lock" and isinstance(state.phase.value, int):
        stage_index = state.phase.value
        answer = state.lock.answer if state.lock is not None else ""
        passed = (
            state.mode == "match"
            or state.stage_scores[stage_index - 1] >= config.stage_threshold(stage_index)
        )
        return replace(
            state,
            phase=RunPhase.stage_result(stage_index, passed),
            puzzle=None,
            lock=None,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("lockFailed", answer),
        )
    if kind == "stage3":
        answer = state.puzzle.answer if state.puzzle is not None else ""
        return replace(
            state,
            phase=RunPhase.stage_result(3, True),
            puzzle=None,
            lock=None,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordFailed", answer),
        )
    if kind == "finalLadder" and isinstance(state.phase.value, int):
        step = state.phase.value
        answer = state.puzzle.answer if state.puzzle is not None else ""
        fail_score = final_fail_score(state.kasa, step)
        return replace(
            state,
            phase=RunPhase.finished("finalFailed", step),
            puzzle=None,
            lock=None,
            final_score=fail_score,
            deadline_ms=None,
            final_ladder_remaining_ms=0,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordFailed", answer),
        )
    if kind == "superWord":
        answer = state.puzzle.answer if state.puzzle is not None else ""
        halved = super_score(state.final_score, False)
        return replace(
            state,
            phase=RunPhase.finished("superLost"),
            puzzle=None,
            lock=None,
            final_score=halved,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordFailed", answer),
        )
    return state


def _merge_hints(
    existing: tuple[str | None, ...],
    guess: str,
    states: tuple[LetterState, ...],
) -> tuple[str | None, ...]:
    result = list(existing)
    for i in range(min(len(guess), len(states))):
        if states[i] is LetterState.CORRECT and i < len(result):
            result[i] = guess[i]
    return tuple(result)


def _handle_guess(
    state: RunState,
    text: str,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    if state.puzzle is None or state.phase.kind not in (
        "stage",
        "stage3",
        "finalLadder",
        "superWord",
    ):
        return _ignoring(state)

    puzzle = state.puzzle
    if t < puzzle.word_start_ms:
        return _ignoring(state)
    normalized = normalize(text)
    if len(normalized) != puzzle.length:
        return _ignoring(state)

    attempt_number = len(puzzle.rows) + 1
    remaining_attempts = puzzle.attempts_left - 1
    is_valid = bank.is_valid_guess(normalized, puzzle.length)

    if is_valid and normalized == puzzle.answer:
        return handle_word_solved(state, puzzle, attempt_number, t, bank, config)
    if remaining_attempts <= 0:
        return handle_word_exhausted(state, puzzle, t, bank, config)

    states = (
        evaluate(normalized, puzzle.answer)
        if is_valid
        else (LetterState.INVALID,) * puzzle.length
    )
    row = GuessRow(normalized, states)
    updated_hints = (
        _merge_hints(puzzle.hint_row, normalized, states)
        if is_valid
        else puzzle.hint_row
    )
    updated_puzzle = replace(
        puzzle,
        rows=puzzle.rows + (row,),
        hint_row=updated_hints,
        attempts_left=remaining_attempts,
    )
    return replace(
        state,
        puzzle=updated_puzzle,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=("guessEvaluated",) if is_valid else ("invalidWord",),
    )


def _apply_event(
    state: RunState,
    event: RunEvent,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    if event.kind == "guess" and event.text is not None:
        return _handle_guess(state, event.text, event.t, bank, config)
    if event.kind == "skip":
        return handle_skip(state, event.t, bank, config)
    if event.kind == "bank":
        return handle_bank(state, event.t)
    if event.kind == "continue":
        return handle_continue(state, event.t, bank, config)
    if event.kind == "superAccept":
        return handle_super_accept(state, event.t, bank, config)
    if event.kind == "superDecline":
        return handle_super_decline(state, event.t)
    if event.kind == "lockGuess" and event.text is not None:
        return handle_lock_guess(state, event.text, event.t, config)
    if event.kind == "lockTick":
        return handle_lock_tick(state, event.t, config)
    if event.kind == "lockHold":
        return handle_lock_hold(state, event.t, config)
    return _ignoring(state)


def reduce(
    state: RunState,
    event: RunEvent,
    bank: WordBank,
    config: GameConfig = STANDARD,
) -> RunState:
    if event.t < state.last_event_time_ms:
        return _ignoring(state)

    if event.kind == "start":
        return _handle_start(state, event.t)

    if state.phase.is_finished:
        return _ignoring(state)

    current = state
    applied_timeout = False
    while current.deadline_ms is not None and event.t >= current.deadline_ms:
        current = _apply_timeout(current, current.deadline_ms, bank, config)
        applied_timeout = True

    if event.kind == "timeout":
        if not applied_timeout:
            return _ignoring(state)
        return _updating_timestamp(current, event.t)

    if current.phase.is_finished:
        return _updating_timestamp(current, event.t)

    return _apply_event(current, event, bank, config)
