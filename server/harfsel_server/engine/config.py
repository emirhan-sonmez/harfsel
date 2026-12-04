from dataclasses import dataclass


@dataclass(frozen=True)
class GameConfig:
    stage1_word_count: int = 3
    stage1_word_length: int = 4
    stage1_word_time_ms: int = 45_000
    stage1_threshold: int = 330
    lock1_lengths: tuple[int, ...] = (9, 10)
    lock1_max_value: int = 300

    stage2_word_count: int = 3
    stage2_word_length: int = 5
    stage2_word_time_ms: int = 60_000
    stage2_threshold: int = 570
    lock2_lengths: tuple[int, ...] = (10, 11)
    lock2_max_value: int = 450

    stage3_total_time_ms: int = 120_000
    stage3_lengths: tuple[int, ...] = (4, 5)
    stage3_skip_penalty_ms: int = 5_000

    final_ladder_lengths: tuple[int, ...] = (4, 5, 6)
    final_ladder_time_ms: int = 90_000
    super_word_length: int = 7
    super_word_time_ms: int = 60_000

    max_attempts: int = 5
    base_scores: tuple[tuple[int, int], ...] = ((4, 100), (5, 150))
    attempt_bonus_percent: tuple[int, ...] = (60, 45, 30, 15, 0)
    speed_bonus_max_percent: int = 40
    lock_reveal_interval_ms: int = 1_500
    lock_wrong_guess_lockout_ms: int = 2_000
    lock_clue_ms: int = 3_000
    word_gap_ms: int = 1_800
    lock_hold_ms: int = 800
    lock_hold_cap_ms: int = 10_000
    eliminated_keeps_kasa: bool = True

    def stage_word_count(self, stage: int) -> int:
        return self.stage1_word_count if stage == 1 else self.stage2_word_count

    def stage_word_length(self, stage: int) -> int:
        return self.stage1_word_length if stage == 1 else self.stage2_word_length

    def stage_word_time_ms(self, stage: int) -> int:
        return self.stage1_word_time_ms if stage == 1 else self.stage2_word_time_ms

    def stage_threshold(self, stage: int) -> int:
        return self.stage1_threshold if stage == 1 else self.stage2_threshold

    def lock_lengths(self, stage: int) -> tuple[int, ...]:
        return self.lock1_lengths if stage == 1 else self.lock2_lengths

    def lock_max_value(self, stage: int) -> int:
        return self.lock1_max_value if stage == 1 else self.lock2_max_value

    def base_score(self, length: int) -> int:
        for k, v in self.base_scores:
            if k == length:
                return v
        return 0


STANDARD = GameConfig()
