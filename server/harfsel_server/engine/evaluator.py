from dataclasses import dataclass
from enum import StrEnum


class LetterState(StrEnum):
    CORRECT = "correct"
    PRESENT = "present"
    ABSENT = "absent"
    INVALID = "invalid"

    @property
    def rank(self) -> int:
        if self is LetterState.INVALID:
            return 0
        if self is LetterState.ABSENT:
            return 1
        if self is LetterState.PRESENT:
            return 2
        return 3


@dataclass(frozen=True)
class GuessRow:
    word: str
    states: tuple[LetterState, ...]


def evaluate(guess: str, answer: str) -> tuple[LetterState, ...]:
    count = len(guess)
    if count != len(answer):
        return (LetterState.ABSENT,) * count

    result = [LetterState.ABSENT] * count
    remaining: dict[str, int] = {}

    for i in range(count):
        if guess[i] == answer[i]:
            result[i] = LetterState.CORRECT
        else:
            ch = answer[i]
            remaining[ch] = remaining.get(ch, 0) + 1

    for i in range(count):
        if result[i] is LetterState.CORRECT:
            continue
        ch = guess[i]
        available = remaining.get(ch, 0)
        if available > 0:
            result[i] = LetterState.PRESENT
            remaining[ch] = available - 1

    return tuple(result)


def keyboard_states(rows: tuple[GuessRow, ...]) -> dict[str, LetterState]:
    best: dict[str, LetterState] = {}
    for row in rows:
        for ch, state in zip(row.word, row.states):
            if state is LetterState.INVALID:
                continue
            existing = best.get(ch)
            if existing is not None and existing.rank >= state.rank:
                continue
            best[ch] = state
    return best
