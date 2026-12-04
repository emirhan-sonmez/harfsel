from dataclasses import replace

from .bank import WordBank
from .config import GameConfig
from .reducer_words import advance_stage3_word, pick_word
from .scoring import final_level_score
from .state import RunPhase, RunState, WordPuzzleState


def _deal_puzzle_state(
    state: RunState,
    phase: RunPhase,
    word_index: int,
    length: int,
    word_time_ms: int,
    deadline_ms: int,
    final_level: int,
    final_score: int,
    final_ladder_remaining_ms: int,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    word, rng = pick_word(bank.answers(length), state.used_words, state.rng)
    used = state.used_words + (word,)
    puzzle = WordPuzzleState.create(
        answer=word,
        attempts_left=config.max_attempts,
        word_start_ms=t,
        word_time_ms=word_time_ms,
        word_deadline_ms=deadline_ms,
    )
    return replace(
        state,
        phase=phase,
        rng=rng,
        word_index=word_index,
        puzzle=puzzle,
        lock=None,
        final_level=final_level,
        final_score=final_score,
        used_words=used,
        deadline_ms=deadline_ms,
        final_ladder_remaining_ms=final_ladder_remaining_ms,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=("none",),
    )


def handle_skip(state: RunState, t: int, bank: WordBank, config: GameConfig) -> RunState:
    if state.phase.kind != "stage3" or state.puzzle is None or state.deadline_ms is None:
        return replace(state, last_feedback=("ignored",))
    new_deadline = state.deadline_ms - config.stage3_skip_penalty_ms
    if t >= new_deadline:
        return replace(
            state,
            phase=RunPhase.stage_result(3, True),
            puzzle=None,
            lock=None,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordSkipped", state.puzzle.answer),
        )
    return advance_stage3_word(
        state,
        0,
        new_deadline,
        ("wordSkipped", state.puzzle.answer),
        t,
        bank,
        config,
    )


def _continue_from_stage_result(
    state: RunState,
    stage_index: int,
    passed: bool,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    if not passed and state.mode != "match":
        return replace(
            state,
            phase=RunPhase.finished("eliminated", stage_index),
            word_index=0,
            puzzle=None,
            lock=None,
            final_level=0,
            final_score=state.kasa if config.eliminated_keeps_kasa else 0,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("none",),
        )
    if stage_index == 1:
        return _deal_puzzle_state(
            state,
            RunPhase.stage(2),
            0,
            config.stage2_word_length,
            config.stage2_word_time_ms,
            t + config.stage2_word_time_ms,
            state.final_level,
            state.final_score,
            state.final_ladder_remaining_ms,
            t,
            bank,
            config,
        )
    if stage_index == 2:
        return _deal_puzzle_state(
            state,
            RunPhase.stage3(),
            0,
            config.stage3_lengths[0],
            config.stage3_total_time_ms,
            t + config.stage3_total_time_ms,
            state.final_level,
            state.final_score,
            state.final_ladder_remaining_ms,
            t,
            bank,
            config,
        )
    if state.mode == "match":
        return replace(
            state,
            phase=RunPhase.finished("matchComplete"),
            word_index=0,
            puzzle=None,
            lock=None,
            final_level=0,
            final_score=state.kasa,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("none",),
        )
    return _deal_puzzle_state(
        state,
        RunPhase.final_ladder(0),
        0,
        config.final_ladder_lengths[0],
        config.final_ladder_time_ms,
        t + config.final_ladder_time_ms,
        0,
        0,
        config.final_ladder_time_ms,
        t,
        bank,
        config,
    )


def _continue_from_final_choice(
    state: RunState,
    step: int,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    next_step = step + 1
    if next_step >= len(config.final_ladder_lengths):
        return replace(state, last_feedback=("ignored",))
    return _deal_puzzle_state(
        state,
        RunPhase.final_ladder(next_step),
        next_step,
        config.final_ladder_lengths[next_step],
        config.final_ladder_time_ms,
        t + state.final_ladder_remaining_ms,
        state.final_level,
        state.final_score,
        state.final_ladder_remaining_ms,
        t,
        bank,
        config,
    )


def handle_continue(state: RunState, t: int, bank: WordBank, config: GameConfig) -> RunState:
    if (
        state.phase.kind == "stageResult"
        and isinstance(state.phase.value, int)
        and isinstance(state.phase.passed, bool)
    ):
        return _continue_from_stage_result(
            state, state.phase.value, state.phase.passed, t, bank, config
        )
    if state.phase.kind == "finalChoice" and isinstance(state.phase.value, int):
        return _continue_from_final_choice(state, state.phase.value, t, bank, config)
    return replace(state, last_feedback=("ignored",))


def handle_bank(state: RunState, t: int) -> RunState:
    if state.phase.kind != "finalChoice" or not isinstance(state.phase.value, int):
        return replace(state, last_feedback=("ignored",))
    step = state.phase.value
    score = final_level_score(state.kasa, step + 1)
    return replace(
        state,
        phase=RunPhase.finished("banked", step),
        puzzle=None,
        lock=None,
        final_level=step + 1,
        final_score=score,
        deadline_ms=None,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=("none",),
    )


def handle_super_accept(state: RunState, t: int, bank: WordBank, config: GameConfig) -> RunState:
    if state.phase.kind != "superOffer":
        return replace(state, last_feedback=("ignored",))
    return _deal_puzzle_state(
        state,
        RunPhase.super_word(),
        0,
        config.super_word_length,
        config.super_word_time_ms,
        t + config.super_word_time_ms,
        state.final_level,
        state.final_score,
        state.final_ladder_remaining_ms,
        t,
        bank,
        config,
    )


def handle_super_decline(state: RunState, t: int) -> RunState:
    if state.phase.kind != "superOffer":
        return replace(state, last_feedback=("ignored",))
    score = final_level_score(state.kasa, 3)
    return replace(
        state,
        phase=RunPhase.finished("superDeclined"),
        puzzle=None,
        lock=None,
        final_level=3,
        final_score=score,
        deadline_ms=None,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=("none",),
    )
