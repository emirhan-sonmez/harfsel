import math

from .bank import WordBank, bank_from_lists, bundled_bank
from .bot_board import board_at, serialize_event, timeline_entry
from .config import STANDARD, GameConfig
from .evaluator import LetterState, evaluate
from .reducer import reduce, start
from .rng import MASK64, SeededRandom
from .state import LockWordState, RunEvent, RunState, WordPuzzleState
from .text import ALPHABET

MIN_GUESS_GAP_MS = 800
STAGE_RESULT_WAIT_MS = 3_000
MAX_STEPS = 1_900


def skill_for_trophies(trophies: int) -> float:
    if trophies <= 0:
        return 0.25
    if trophies <= 800:
        return 0.25 + (trophies / 800.0) * 0.30
    if trophies < 1_500:
        return 0.55 + ((trophies - 800) / 700.0) * 0.25
    return 0.8


def _derive_bot_seed(seed: int, skill: float, mode: str) -> int:
    skill_bits = int(round(skill * 1_000_000))
    mode_bit = 1 if mode == "match" else 0
    mixed = (
        (seed & MASK64)
        ^ ((skill_bits * 0x9E3779B97F4A7C15) & MASK64)
        ^ (mode_bit * 0xBF58476D1CE4E5B9)
    ) & MASK64
    val, _ = SeededRandom(mixed).next()
    return val


def _random_unit(rng: SeededRandom) -> tuple[float, SeededRandom]:
    val, rng = rng.next()
    return (val >> 11) / float(1 << 53), rng


def _make_invalid_guess(
    first_letter: str,
    length: int,
    bank: WordBank,
    rng: SeededRandom,
) -> tuple[str | None, SeededRandom]:
    n = len(ALPHABET)
    for _ in range(8):
        chars = [first_letter]
        for _ in range(length - 1):
            idx, rng = rng.pick(n)
            chars.append(ALPHABET[idx])
        word = "".join(chars)
        if not bank.is_valid_guess(word, length):
            return word, rng
    fallback = first_letter + "ğ" * (length - 1)
    if not bank.is_valid_guess(fallback, length):
        return fallback, rng
    return None, rng


def _index_bank(bank: WordBank) -> dict[tuple[int, str], tuple[str, ...]]:
    buckets: dict[tuple[int, str], list[str]] = {}
    for (prefix, length), words in bank.lists.items():
        if prefix != "answer":
            continue
        for word in words:
            if word:
                buckets.setdefault((length, word[0]), []).append(word)
    return {key: tuple(vals) for key, vals in buckets.items()}


def _next_word_event(
    state: RunState,
    puzzle: WordPuzzleState,
    candidates: list[str],
    same_first: tuple[str, ...],
    bank: WordBank,
    now: int,
    last_guess_t: int | None,
    skill: float,
    rng: SeededRandom,
) -> tuple[RunEvent, SeededRandom]:
    base_now = max(now, state.last_event_time_ms)
    u_jitter, rng = _random_unit(rng)
    mean_think = 9_000.0 - 6_000.0 * skill
    think_ms = max(MIN_GUESS_GAP_MS, int(mean_think * (0.70 + 0.60 * u_jitter)))
    candidate_t = max(base_now, state.puzzle.word_start_ms if state.puzzle else 0) + think_ms
    if last_guess_t is not None and candidate_t < last_guess_t + MIN_GUESS_GAP_MS:
        candidate_t = last_guess_t + MIN_GUESS_GAP_MS

    if state.deadline_ms is not None and candidate_t >= state.deadline_ms:
        return RunEvent(state.deadline_ms, "timeout"), rng

    if state.phase.kind == "stage3" and len(puzzle.rows) >= 2 and len(candidates) > 4:
        u_skip, rng = _random_unit(rng)
        if u_skip > skill:
            return RunEvent(candidate_t, "skip"), rng

    if skill < 0.50:
        u_inv, rng = _random_unit(rng)
        if u_inv < (0.50 - skill) * 0.16:
            invalid_word, rng = _make_invalid_guess(puzzle.first_letter, puzzle.length, bank, rng)
            if invalid_word is not None:
                return RunEvent(candidate_t, "guess", invalid_word), rng

    follow_prob = 0.20 + 0.80 * skill
    u_follow, rng = _random_unit(rng)
    if candidates and u_follow < follow_prob:
        idx, rng = rng.pick(len(candidates))
        guess = candidates[idx]
    else:
        guessed = {row.word for row in puzzle.rows}
        pool = [w for w in same_first if w not in guessed]
        if pool:
            idx, rng = rng.pick(len(pool))
            guess = pool[idx]
        elif candidates:
            idx, rng = rng.pick(len(candidates))
            guess = candidates[idx]
        else:
            all_words = bank.answers(puzzle.length)
            idx, rng = rng.pick(len(all_words))
            guess = all_words[idx]
    return RunEvent(candidate_t, "guess", guess), rng


def _next_lock_event(
    state: RunState,
    lock: LockWordState,
    now: int,
    last_guess_t: int | None,
    bank: WordBank,
    config: GameConfig,
    skill: float,
    rng: SeededRandom,
) -> tuple[RunEvent, SeededRandom]:
    deadline = state.deadline_ms
    if deadline is None:
        deadline = lock.start_time_ms + lock.length * config.lock_reveal_interval_ms
    base_now = max(now, state.last_event_time_ms)
    min_t = max(
        base_now + MIN_GUESS_GAP_MS,
        lock.lockout_until_ms or 0,
        (last_guess_t + MIN_GUESS_GAP_MS) if last_guess_t is not None else 0,
    )

    if lock.lockout_until_ms is None:
        u_wrong, rng = _random_unit(rng)
        if u_wrong < (1.0 - skill) * 0.40:
            decoy_pool = [w for w in bank.lock(lock.length) if w != lock.answer]
            if decoy_pool:
                u_step, rng = _random_unit(rng)
                wrong_t = max(min_t, lock.start_time_ms + int((2 + u_step * 3) * config.lock_reveal_interval_ms))
                if wrong_t + config.lock_wrong_guess_lockout_ms < deadline:
                    idx, rng = rng.pick(len(decoy_pool))
                    return RunEvent(wrong_t, "lockGuess", decoy_pool[idx]), rng

    u_thresh, rng = _random_unit(rng)
    raw_threshold = 1.05 - 0.75 * skill + (u_thresh - 0.5) * 0.30
    clamped = max(0.15, min(1.0, raw_threshold))
    needed_reveals = int(math.ceil(lock.length * clamped))
    if needed_reveals >= lock.length:
        return RunEvent(deadline, "timeout"), rng

    u_off, rng = _random_unit(rng)
    reveal_t = (
        lock.start_time_ms
        + needed_reveals * config.lock_reveal_interval_ms
        + int(u_off * 1_100)
    )
    guess_t = max(min_t, reveal_t)
    if guess_t >= deadline:
        return RunEvent(deadline, "timeout"), rng
    return RunEvent(guess_t, "lockGuess", lock.answer), rng


def play_bot(
    seed: int,
    skill: float,
    mode: str = "match",
    bot_seed: int | None = None,
    bank_lists: dict | None = None,
) -> dict:
    clamped_skill = max(0.0, min(1.0, float(skill)))
    bank = bundled_bank() if bank_lists is None else bank_from_lists(bank_lists)
    config: GameConfig = STANDARD
    actual_bot_seed = (
        _derive_bot_seed(seed, clamped_skill, mode)
        if bot_seed is None
        else (bot_seed & MASK64)
    )
    rng = SeededRandom(actual_bot_seed)
    by_first = _index_bank(bank)

    state = start(seed, bank, config, mode=mode)
    events: list[dict] = []
    timeline: list[dict] = []
    words_solved = 0
    now = 0
    last_guess_t: int | None = None

    def apply(event: RunEvent) -> None:
        nonlocal state, words_solved, now, last_guess_t
        events.append(serialize_event(event))
        state = reduce(state, event, bank, config)
        now = event.t
        if event.kind in ("guess", "lockGuess"):
            last_guess_t = event.t
        if state.last_feedback and state.last_feedback[0] in ("wordSolved", "lockSolved"):
            words_solved += 1
        timeline.append(timeline_entry(event.t, state, words_solved))

    apply(RunEvent(0, "start"))

    cached_key: tuple[object, ...] | None = None
    candidates: list[str] = []
    filtered_rows = 0

    for _ in range(MAX_STEPS):
        if state.phase.is_finished:
            break

        kind = state.phase.kind
        if kind == "stageResult":
            next_t = max(now, state.last_event_time_ms) + STAGE_RESULT_WAIT_MS
            apply(RunEvent(next_t, "continue"))
        elif kind in ("stage", "stage3", "finalLadder", "superWord"):
            puzzle = state.puzzle
            if puzzle is None:
                break
            key = (state.phase, state.word_index, puzzle.word_start_ms, puzzle.answer)
            same_first = by_first.get((puzzle.length, puzzle.first_letter), ())
            if key != cached_key:
                cached_key = key
                candidates = list(same_first)
                filtered_rows = 0
            while filtered_rows < len(puzzle.rows):
                row = puzzle.rows[filtered_rows]
                if LetterState.INVALID not in row.states:
                    candidates = [c for c in candidates if evaluate(row.word, c) == row.states]
                filtered_rows += 1
            event, rng = _next_word_event(
                state,
                puzzle,
                candidates,
                same_first,
                bank,
                now,
                last_guess_t,
                clamped_skill,
                rng,
            )
            apply(event)
        elif kind == "lock":
            lock = state.lock
            if lock is None:
                break
            event, rng = _next_lock_event(
                state,
                lock,
                now,
                last_guess_t,
                bank,
                config,
                clamped_skill,
                rng,
            )
            apply(event)
        elif kind == "finalChoice" and isinstance(state.phase.value, int):
            next_t = max(now, state.last_event_time_ms) + 1_000
            factor = 1.15 if state.phase.value == 0 else 0.85
            u_risk, rng = _random_unit(rng)
            risk = 0.35 + 0.55 * clamped_skill
            should_continue = state.final_ladder_remaining_ms > 18_000 and u_risk < risk * factor
            apply(RunEvent(next_t, "continue" if should_continue else "bank"))
        elif kind == "superOffer":
            next_t = max(now, state.last_event_time_ms) + 1_000
            u_super, rng = _random_unit(rng)
            accept = u_super < (0.25 + 0.55 * clamped_skill) * 0.70
            apply(RunEvent(next_t, "superAccept" if accept else "superDecline"))
        else:
            break

    finish_t = events[-1]["t"] if events else 0
    return {
        "score": state.final_score,
        "finishT": finish_t,
        "events": events,
        "timeline": timeline,
    }
