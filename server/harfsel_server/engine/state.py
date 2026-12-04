from dataclasses import dataclass

from .evaluator import GuessRow
from .rng import SeededRandom


VALID_MODES = frozenset({"solo", "match"})


@dataclass(frozen=True)
class RunEvent:
    t: int
    kind: str
    text: str | None = None


@dataclass(frozen=True)
class RunPhase:
    kind: str
    value: int | str | None = None
    passed: bool | None = None
    detail: int | None = None

    @staticmethod
    def stage(index: int) -> "RunPhase":
        return RunPhase("stage", index)

    @staticmethod
    def lock(index: int) -> "RunPhase":
        return RunPhase("lock", index)

    @staticmethod
    def stage_result(index: int, passed: bool) -> "RunPhase":
        return RunPhase("stageResult", index, passed)

    @staticmethod
    def stage3() -> "RunPhase":
        return RunPhase("stage3")

    @staticmethod
    def final_ladder(step: int) -> "RunPhase":
        return RunPhase("finalLadder", step)

    @staticmethod
    def final_choice(step: int) -> "RunPhase":
        return RunPhase("finalChoice", step)

    @staticmethod
    def super_offer() -> "RunPhase":
        return RunPhase("superOffer")

    @staticmethod
    def super_word() -> "RunPhase":
        return RunPhase("superWord")

    @staticmethod
    def finished(reason: str, detail: int | None = None) -> "RunPhase":
        return RunPhase("finished", reason, None, detail)

    @property
    def is_finished(self) -> bool:
        return self.kind == "finished"

    @property
    def canonical_name(self) -> str:
        if self.kind == "stage":
            return f"stage:{self.value}"
        if self.kind == "lock":
            return f"lock:{self.value}"
        if self.kind == "stageResult":
            passed_str = "true" if self.passed else "false"
            return f"stageResult:{self.value}:{passed_str}"
        if self.kind == "stage3":
            return "stage3"
        if self.kind == "finalLadder":
            return f"finalLadder:{self.value}"
        if self.kind == "finalChoice":
            return f"finalChoice:{self.value}"
        if self.kind == "superOffer":
            return "superOffer"
        if self.kind == "superWord":
            return "superWord"
        if self.kind == "finished":
            if self.detail is not None:
                return f"finished:{self.value}:{self.detail}"
            return f"finished:{self.value}"
        raise ValueError(f"unknown phase: {self.kind}")


@dataclass(frozen=True)
class WordPuzzleState:
    answer: str
    length: int
    first_letter: str
    rows: tuple[GuessRow, ...]
    hint_row: tuple[str | None, ...]
    attempts_left: int
    word_start_ms: int
    word_time_ms: int
    word_deadline_ms: int | None

    @staticmethod
    def create(
        answer: str,
        attempts_left: int,
        word_start_ms: int,
        word_time_ms: int,
        word_deadline_ms: int | None,
        rows: tuple[GuessRow, ...] = (),
        hint_row: tuple[str | None, ...] | None = None,
    ) -> "WordPuzzleState":
        if not answer:
            raise ValueError("answer must not be empty")
        length = len(answer)
        first = answer[0]
        if hint_row is None:
            hints: tuple[str | None, ...] = (first,) + (None,) * (length - 1)
        else:
            hints = hint_row
        return WordPuzzleState(
            answer=answer,
            length=length,
            first_letter=first,
            rows=rows,
            hint_row=hints,
            attempts_left=attempts_left,
            word_start_ms=word_start_ms,
            word_time_ms=word_time_ms,
            word_deadline_ms=word_deadline_ms,
        )


@dataclass(frozen=True)
class LockWordState:
    answer: str
    length: int
    max_value: int
    start_time_ms: int
    reveal_order: tuple[int, ...]
    revealed_positions: tuple[int, ...]
    current_value: int
    lockout_until_ms: int | None = None
    clock_ms: int = 0
    sync_ms: int = 0
    hold_until_ms: int = 0
    paused_ms: int = 0

    @staticmethod
    def create(
        answer: str,
        max_value: int,
        start_time_ms: int,
        reveal_order: tuple[int, ...],
        revealed_positions: tuple[int, ...] = (),
        current_value: int = 0,
        lockout_until_ms: int | None = None,
        clock_ms: int = 0,
        sync_ms: int | None = None,
        hold_until_ms: int = 0,
        paused_ms: int = 0,
    ) -> "LockWordState":
        return LockWordState(
            answer=answer,
            length=len(answer),
            max_value=max_value,
            start_time_ms=start_time_ms,
            reveal_order=reveal_order,
            revealed_positions=revealed_positions,
            current_value=current_value,
            lockout_until_ms=lockout_until_ms,
            clock_ms=clock_ms,
            sync_ms=start_time_ms if sync_ms is None else sync_ms,
            hold_until_ms=hold_until_ms,
            paused_ms=paused_ms,
        )


@dataclass(frozen=True)
class RunState:
    phase: RunPhase
    seed: int
    rng: SeededRandom
    word_index: int
    puzzle: WordPuzzleState | None
    lock: LockWordState | None
    stage_scores: tuple[int, int, int]
    kasa: int
    final_level: int
    final_score: int
    used_words: tuple[str, ...]
    deadline_ms: int | None
    final_ladder_remaining_ms: int
    last_event_time_ms: int
    accepted_events: int
    last_feedback: tuple[object, ...]
    mode: str = "solo"
