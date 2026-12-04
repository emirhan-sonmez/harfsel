import json
import unittest
from dataclasses import replace
from pathlib import Path

from harfsel_server.engine import RunEvent, bank_from_lists, reduce, replay_with_bank, start
from harfsel_server.engine.config import STANDARD, GameConfig
from harfsel_server.engine.replay import (
    CURRENT_VERSION,
    SUPPORTED_VERSIONS,
    config_for_version,
    parse_event,
)
from harfsel_server.verify import Rejected, check_shape

VECTORS_DIR = Path(__file__).resolve().parents[2] / "docs" / "vectors"
SNAKE = {
    "stage1WordCount": "stage1_word_count",
    "stage2WordCount": "stage2_word_count",
    "stage1Threshold": "stage1_threshold",
    "stage2Threshold": "stage2_threshold",
    "wordGapMs": "word_gap_ms",
    "lockHoldMs": "lock_hold_ms",
    "lockHoldCapMs": "lock_hold_cap_ms",
    "eliminatedKeepsKasa": "eliminated_keeps_kasa",
}


def load(name):
    return json.loads((VECTORS_DIR / name).read_text(encoding="utf-8"))


class VersionTests(unittest.TestCase):
    def test_versions_constants(self):
        self.assertEqual(CURRENT_VERSION, 3)
        self.assertEqual(SUPPORTED_VERSIONS, (1, 2, 3))

    def test_standard_defaults_are_v3(self):
        self.assertEqual(STANDARD.stage1_word_count, 3)
        self.assertEqual(STANDARD.stage2_word_count, 3)
        self.assertEqual(STANDARD.stage1_threshold, 330)
        self.assertEqual(STANDARD.stage2_threshold, 570)
        self.assertEqual(STANDARD.word_gap_ms, 1_800)
        self.assertEqual(STANDARD.lock_hold_ms, 800)
        self.assertEqual(STANDARD.lock_hold_cap_ms, 10_000)
        self.assertTrue(STANDARD.eliminated_keeps_kasa)
        self.assertIs(config_for_version(3, STANDARD), STANDARD)

    def test_legacy_configs(self):
        for version in (1, 2):
            cfg = config_for_version(version, STANDARD)
            self.assertEqual(
                (cfg.stage1_word_count, cfg.stage2_word_count, cfg.stage1_threshold, cfg.stage2_threshold),
                (5, 5, 550, 950),
            )
            self.assertEqual(cfg.lock_hold_ms, 0)
            self.assertFalse(cfg.eliminated_keeps_kasa)
        self.assertEqual(config_for_version(1, STANDARD).word_gap_ms, 0)
        self.assertEqual(config_for_version(2, STANDARD).word_gap_ms, 1_800)

    def test_custom_config_is_not_rewritten(self):
        custom = replace(STANDARD, stage1_threshold=1)
        self.assertIs(config_for_version(1, custom), custom)

    def test_python_configs_match_swift_for_version(self):
        for entry in load("versions.json"):
            cfg = config_for_version(entry["v"], STANDARD)
            for swift_key, py_key in SNAKE.items():
                with self.subTest(v=entry["v"], key=swift_key):
                    self.assertEqual(int(getattr(cfg, py_key)), entry[swift_key])

    def test_verify_accepts_versions_one_to_three(self):
        for v in (1, 2, 3):
            check_shape({"v": v, "seed": "1", "events": [{"t": 0, "e": "start"}]})
        with self.assertRaises(Rejected):
            check_shape({"v": 4, "seed": "1", "events": [{"t": 0, "e": "start"}]})

    def test_lock_hold_event_parses(self):
        event = parse_event({"t": 5, "e": "lockHold"})
        self.assertEqual((event.t, event.kind, event.text), (5, "lockHold", None))


class VectorTests(unittest.TestCase):
    def test_hold_and_v2_vectors_replay(self):
        for name, version in (("run-hold.json", 3), ("run-v2.json", 2)):
            with self.subTest(vector=name):
                data = load(name)
                self.assertEqual(data["log"]["v"], version)
                result = replay_with_bank(data["log"], data["bank"])
                expect = data["expect"]
                self.assertEqual(result["phase"], expect["phase"])
                self.assertEqual(result["kasa"], expect["kasa"])
                self.assertEqual(result["finalScore"], expect["finalScore"])
                self.assertEqual(result["stageScores"], expect["stageScores"])
                self.assertEqual(result["finalScore"], data["log"]["score"])

    def test_hold_vector_keeps_kasa_when_eliminated(self):
        data = load("run-hold.json")
        result = replay_with_bank(data["log"], data["bank"])
        self.assertEqual(result["phase"], "finished:eliminated:2")
        self.assertEqual(result["finalScore"], result["kasa"])
        self.assertGreater(result["kasa"], 0)


class LockHoldTests(unittest.TestCase):
    def setUp(self):
        data = load("run-pass.json")
        self.bank = bank_from_lists(data["bank"])

    def lock_entry(self, config=STANDARD):
        state = start(91, self.bank, config)
        t = 0
        for _ in range(config.stage1_word_count):
            t += 5_000
            state = reduce(state, RunEvent(t, "guess", state.puzzle.answer), self.bank, config)
        self.assertEqual(state.phase.canonical_name, "lock:1")
        return state, state.last_event_time_ms, state.lock.start_time_ms

    def step(self, state, t, kind="lockHold", config=STANDARD):
        return reduce(state, RunEvent(t, kind), self.bank, config)

    def test_hold_pauses_reveals_value_and_moves_deadline(self):
        entry, _, start_ms = self.lock_entry()
        base = entry.deadline_ms
        self.assertEqual(base, start_ms + entry.lock.length * 1_500)
        held = self.step(entry, start_ms + 1_000)
        self.assertEqual(held.deadline_ms, base + 800)
        held = self.step(held, start_ms + 1_500, "lockTick")
        self.assertEqual(held.lock.revealed_positions, ())
        self.assertEqual(held.lock.current_value, held.lock.max_value)
        self.assertEqual(self.step(entry, start_ms + 1_500, "lockTick").lock.revealed_positions.__len__(), 1)
        held = self.step(held, start_ms + 2_300, "lockTick")
        self.assertEqual(held.lock.clock_ms, 1_500)
        self.assertEqual(len(held.lock.revealed_positions), 1)
        self.assertEqual(held.deadline_ms, base + 800)

    def test_hold_in_clue_phase_is_ignored(self):
        entry, entry_t, _ = self.lock_entry()
        held = self.step(entry, entry_t + 1_000)
        self.assertEqual(held.lock.hold_until_ms, 0)
        self.assertEqual(held.deadline_ms, entry.deadline_ms)

    def test_holds_do_not_stack(self):
        entry, _, start_ms = self.lock_entry()
        state = self.step(entry, start_ms + 1_000)
        state = self.step(state, start_ms + 1_400)
        self.assertEqual(state.lock.hold_until_ms, start_ms + 2_200)
        state = self.step(state, start_ms + 3_000, "lockTick")
        self.assertEqual(state.lock.paused_ms, 1_200)
        self.assertEqual(state.lock.clock_ms, 1_800)
        self.assertEqual(state.deadline_ms, entry.deadline_ms + 1_200)

    def test_cap_limits_total_pause(self):
        config = GameConfig(lock_hold_cap_ms=1_000)
        entry, _, start_ms = self.lock_entry(config)
        state = self.step(entry, start_ms + 500, config=config)
        self.assertEqual(state.lock.hold_until_ms, start_ms + 1_300)
        state = self.step(state, start_ms + 1_400, config=config)
        self.assertEqual(state.lock.paused_ms, 800)
        self.assertEqual(state.lock.hold_until_ms, start_ms + 1_600)
        state = self.step(state, start_ms + 2_000, config=config)
        self.assertEqual(state.lock.paused_ms, 1_000)
        self.assertEqual(state.lock.hold_until_ms, start_ms + 1_600)

    def test_zero_hold_ms_matches_plain_ticks(self):
        config = GameConfig(lock_hold_ms=0)
        entry, _, start_ms = self.lock_entry(config)
        held = self.step(entry, start_ms + 1_000, config=config)
        self.assertEqual(held.deadline_ms, entry.deadline_ms)
        a = self.step(held, start_ms + 4_000, "lockTick", config)
        b = self.step(entry, start_ms + 4_000, "lockTick", config)
        self.assertEqual(a.lock, b.lock)

    def test_lock_survives_old_deadline_and_fails_at_moved_one(self):
        entry, _, start_ms = self.lock_entry()
        old = entry.deadline_ms
        state = self.step(entry, start_ms + 1_000)
        state = self.step(state, old, "lockTick")
        self.assertEqual(state.phase.canonical_name, "lock:1")
        state = self.step(state, old + 799, "lockTick")
        self.assertEqual(state.phase.canonical_name, "lock:1")
        state = self.step(state, old + 800, "lockTick")
        self.assertEqual(state.phase.canonical_name, "stageResult:1:true")

    def test_hold_outside_lock_is_ignored(self):
        state = start(5, self.bank)
        self.assertEqual(self.step(state, 1_000).last_feedback, ("ignored",))

    def test_elimination_respects_config(self):
        for keeps in (True, False):
            config = GameConfig(eliminated_keeps_kasa=keeps)
            state = start(33, self.bank, config)
            t = 5_000
            state = reduce(state, RunEvent(t, "guess", state.puzzle.answer), self.bank, config)
            for _ in range(config.stage1_word_count - 1):
                state = reduce(state, RunEvent(state.deadline_ms, "timeout"), self.bank, config)
            state = reduce(state, RunEvent(state.deadline_ms, "timeout"), self.bank, config)
            state = reduce(state, RunEvent(state.last_event_time_ms + 500, "continue"), self.bank, config)
            self.assertEqual(state.phase.canonical_name, "finished:eliminated:1")
            self.assertGreater(state.kasa, 0)
            self.assertEqual(state.final_score, state.kasa if keeps else 0)


if __name__ == "__main__":
    unittest.main()
