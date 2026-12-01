from .config import STANDARD, GameConfig


def round_half_up(numerator: int, denominator: int) -> int:
    if denominator <= 0:
        raise ValueError("denominator must be positive")
    if numerator <= 0:
        return 0
    return (numerator * 2 + denominator) // (denominator * 2)


def _attempt_bonus_score(base: int, attempt: int, config: GameConfig) -> int:
    index = attempt - 1
    if index < 0 or index >= len(config.attempt_bonus_percent):
        return 0
    percent = config.attempt_bonus_percent[index]
    return round_half_up(base * percent, 100)


def word_score(
    length: int,
    attempt: int,
    remaining_ms: int,
    word_time_ms: int,
    config: GameConfig = STANDARD,
) -> int:
    if attempt < 1 or attempt > config.max_attempts:
        return 0
    base = config.base_score(length)
    if base <= 0:
        return 0
    attempt_bonus = _attempt_bonus_score(base, attempt, config)
    if word_time_ms > 0:
        clamped = max(0, min(remaining_ms, word_time_ms))
        speed_bonus = round_half_up(
            config.speed_bonus_max_percent * base * clamped,
            100 * word_time_ms,
        )
    else:
        speed_bonus = 0
    return base + attempt_bonus + speed_bonus


def stage3_score(length: int, attempt: int, config: GameConfig = STANDARD) -> int:
    if attempt < 1 or attempt > config.max_attempts:
        return 0
    base = config.base_score(length)
    if base <= 0:
        return 0
    return base + _attempt_bonus_score(base, attempt, config)


def lock_value(max_value: int, length: int, revealed: int) -> int:
    if length <= 0 or max_value <= 0:
        return 0
    hidden = max(0, length - max(0, revealed))
    if hidden <= 0:
        return 0
    return round_half_up(max_value * hidden, length)


def final_level_score(kasa: int, level: int) -> int:
    if kasa <= 0:
        return 0
    if level == 0:
        return 0
    if level == 1:
        return round_half_up(kasa, 2)
    if level == 2:
        return kasa
    if level == 3:
        return kasa * 2
    if level == 4:
        return kasa * 4
    return 0


def final_fail_score(kasa: int, failed_step: int) -> int:
    if kasa <= 0:
        return 0
    if failed_step == 0:
        return round_half_up(kasa, 4)
    if failed_step == 1:
        secured = final_level_score(kasa, 1)
        return round_half_up(secured, 2)
    if failed_step == 2:
        secured = final_level_score(kasa, 2)
        return round_half_up(secured, 2)
    return 0


def super_score(current_score: int, solved: bool) -> int:
    if current_score <= 0:
        return 0
    if solved:
        return current_score * 2
    return round_half_up(current_score, 2)
