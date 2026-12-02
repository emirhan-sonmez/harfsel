from dataclasses import replace

from .bank import WordBank
from .config import GameConfig
from .reducer_lock import lock_deadline_ms
from .rng import SeededRandom
from .scoring import final_fail_score, final_level_score, stage3_score, super_score, word_score
from .state import LockWordState, RunPhase, RunState, WordPuzzleState


def pick_word(
    pool: tuple[str, ...],
    used_words: tuple[str, ...],
    rng: SeededRandom,
) -> tuple[str, SeededRandom]:
    if not pool:
        raise ValueError("word pool must not be empty")
    used_set = set(used_words)
    if all(word in used_set for word in pool):
        idx, rng = rng.pick(len(pool))
        return pool[idx], rng
    while True:
        idx, rng = rng.pick(len(pool))
        candidate = pool[idx]
        if candidate not in used_set:
            return candidate, rng


def make_lock_reveal_order(length: int, rng: SeededRandom) -> tuple[tuple[int, ...], SeededRandom]:
    if length <= 1:
        return ((0,) if length == 1 else ()), rng
    order, rng = rng.permutation(length)
    while order[0] == 0:
        order, rng = rng.permutation(length)
    return order, rng


def advance_after_stage_word(
    state: RunState,
    stage: int,
    points: int,
    feedback: tuple[object, ...],
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    scores = list(state.stage_scores)
    scores[stage - 1] += points
    new_scores = (scores[0], scores[1], scores[2])
    kasa = sum(new_scores)
    rng = state.rng
    used = state.used_words

    next_word_index = state.word_index + 1
    if next_word_index < config.stage_word_count(stage):
        length = config.stage_word_length(stage)
        word, rng = pick_word(bank.answers(length), used, rng)
        used = used + (word,)
        word_time = config.stage_word_time_ms(stage)
        start = t + config.word_gap_ms
        deadline = start + word_time
        puzzle = WordPuzzleState.create(
            answer=word,
            attempts_left=config.max_attempts,
            word_start_ms=start,
            word_time_ms=word_time,
            word_deadline_ms=deadline,
        )
        return replace(
            state,
            phase=RunPhase.stage(stage),
            rng=rng,
            word_index=next_word_index,
            puzzle=puzzle,
            lock=None,
            stage_scores=new_scores,
            kasa=kasa,
            used_words=used,
            deadline_ms=deadline,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=feedback,
        )

    lock_pool = bank.lock_words(config.lock_lengths(stage))
    lock_word, rng = pick_word(lock_pool, used, rng)
    used = used + (lock_word,)
    reveal_order, rng = make_lock_reveal_order(len(lock_word), rng)
    max_value = config.lock_max_value(stage)
    lock_start_ms = t + config.lock_clue_ms
    lock_state = LockWordState.create(
        answer=lock_word,
        max_value=max_value,
        start_time_ms=lock_start_ms,
        reveal_order=reveal_order,
        revealed_positions=(),
        current_value=max_value,
        lockout_until_ms=None,
        clock_ms=-config.lock_clue_ms,
        sync_ms=t,
    )
    lock_deadline = lock_deadline_ms(lock_state, config)
    return replace(
        state,
        phase=RunPhase.lock(stage),
        rng=rng,
        word_index=0,
        puzzle=None,
        lock=lock_state,
        stage_scores=new_scores,
        kasa=kasa,
        used_words=used,
        deadline_ms=lock_deadline,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=feedback,
    )


def advance_stage3_word(
    state: RunState,
    points: int,
    deadline_ms: int,
    feedback: tuple[object, ...],
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    scores = list(state.stage_scores)
    scores[2] += points
    new_scores = (scores[0], scores[1], scores[2])
    kasa = sum(new_scores)
    next_index = state.word_index + 1
    length = config.stage3_lengths[next_index % len(config.stage3_lengths)]
    word, rng = pick_word(bank.answers(length), state.used_words, state.rng)
    used = state.used_words + (word,)
    puzzle = WordPuzzleState.create(
        answer=word,
        attempts_left=config.max_attempts,
        word_start_ms=t,
        word_time_ms=config.stage3_total_time_ms,
        word_deadline_ms=deadline_ms,
    )
    return replace(
        state,
        phase=RunPhase.stage3(),
        rng=rng,
        word_index=next_index,
        puzzle=puzzle,
        lock=None,
        stage_scores=new_scores,
        kasa=kasa,
        used_words=used,
        deadline_ms=deadline_ms,
        last_event_time_ms=t,
        accepted_events=state.accepted_events + 1,
        last_feedback=feedback,
    )


def handle_word_solved(
    state: RunState,
    puzzle: WordPuzzleState,
    attempt: int,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    kind = state.phase.kind
    if kind == "stage" and isinstance(state.phase.value, int):
        deadline = puzzle.word_deadline_ms if puzzle.word_deadline_ms is not None else t
        remaining = max(0, deadline - t)
        points = word_score(puzzle.length, attempt, remaining, puzzle.word_time_ms, config)
        return advance_after_stage_word(
            state, state.phase.value, points, ("wordSolved", points), t, bank, config
        )
    if kind == "stage3":
        points = stage3_score(puzzle.length, attempt, config)
        deadline = state.deadline_ms if state.deadline_ms is not None else t
        return advance_stage3_word(
            state, points, deadline, ("wordSolved", points), t, bank, config
        )
    if kind == "finalLadder" and isinstance(state.phase.value, int):
        step = state.phase.value
        level = step + 1
        secured = final_level_score(state.kasa, level)
        deadline = state.deadline_ms if state.deadline_ms is not None else t
        remaining = max(0, deadline - t)
        next_phase = (
            RunPhase.final_choice(step)
            if step < len(config.final_ladder_lengths) - 1
            else RunPhase.super_offer()
        )
        return replace(
            state,
            phase=next_phase,
            puzzle=None,
            lock=None,
            final_level=level,
            final_score=secured,
            deadline_ms=None,
            final_ladder_remaining_ms=remaining,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordSolved", secured),
        )
    if kind == "superWord":
        doubled = super_score(state.final_score, True)
        return replace(
            state,
            phase=RunPhase.finished("superWon"),
            puzzle=None,
            lock=None,
            final_level=4,
            final_score=doubled,
            deadline_ms=None,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordSolved", doubled),
        )
    return replace(state, last_feedback=("ignored",))


def handle_word_exhausted(
    state: RunState,
    puzzle: WordPuzzleState,
    t: int,
    bank: WordBank,
    config: GameConfig,
) -> RunState:
    kind = state.phase.kind
    if kind == "stage" and isinstance(state.phase.value, int):
        return advance_after_stage_word(
            state, state.phase.value, 0, ("wordFailed", puzzle.answer), t, bank, config
        )
    if kind == "stage3":
        deadline = state.deadline_ms if state.deadline_ms is not None else t
        return advance_stage3_word(
            state, 0, deadline, ("wordFailed", puzzle.answer), t, bank, config
        )
    if kind == "finalLadder" and isinstance(state.phase.value, int):
        step = state.phase.value
        fail_score = final_fail_score(state.kasa, step)
        deadline = state.deadline_ms if state.deadline_ms is not None else t
        remaining = max(0, deadline - t)
        return replace(
            state,
            phase=RunPhase.finished("finalFailed", step),
            puzzle=None,
            lock=None,
            final_score=fail_score,
            deadline_ms=None,
            final_ladder_remaining_ms=remaining,
            last_event_time_ms=t,
            accepted_events=state.accepted_events + 1,
            last_feedback=("wordFailed", puzzle.answer),
        )
    if kind == "superWord":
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
            last_feedback=("wordFailed", puzzle.answer),
        )
    return replace(state, last_feedback=("ignored",))
