import json
import time
import unittest
from pathlib import Path

from harfsel_server.engine import (
    RunEvent,
    bank_from_lists,
    lists_hash,
    play_bot,
    reduce,
    replay,
    replay_with_bank,
    skill_for_trophies,
    start,
)
from harfsel_server.verify import check_shape

VECTORS_DIR = Path(__file__).resolve().parents[2] / "docs" / "vectors"


class MatchModePortTests(unittest.TestCase):
    def test_match_vectors_match_swift(self):
        data = json.loads((VECTORS_DIR / "match-runs.json").read_text(encoding="utf-8"))
        bank_lists = data["bank"]
        bank = bank_from_lists(bank_lists)
        runs = data["runs"]
        self.assertEqual(len(runs), 22)
        for idx, entry in enumerate(runs):
            with self.subTest(run=idx, seed=entry["log"]["seed"]):
                self.assertEqual(entry["log"]["lists"], bank.lists_hash)
                self.assertEqual(entry["log"].get("m"), "match")
                result = replay_with_bank(entry["log"], bank_lists)
                expect = entry["expect"]
                self.assertTrue(result["finished"])
                self.assertEqual(result["mode"], "match")
                self.assertEqual(result["phase"], "finished:matchComplete")
                self.assertEqual(result["phase"], expect["phase"])
                self.assertEqual(result["kasa"], expect["kasa"])
                self.assertEqual(result["finalScore"], expect["finalScore"])
                self.assertEqual(result["finalScore"], result["kasa"])
                self.assertEqual(result["stageScores"], expect["stageScores"])
                self.assertEqual(result["finalScore"], entry["log"]["score"])

    def test_replay_mode_field_and_validation(self):
        pass_vec = json.loads((VECTORS_DIR / "run-pass.json").read_text(encoding="utf-8"))
        bank_lists = pass_vec["bank"]
        solo_res = replay_with_bank(pass_vec["log"], bank_lists)
        self.assertEqual(solo_res["mode"], "solo")

        explicit_solo = dict(pass_vec["log"], m="solo")
        self.assertEqual(replay_with_bank(explicit_solo, bank_lists)["mode"], "solo")

        for bad_mode in ("other", 123, True, ""):
            with self.subTest(bad_mode=bad_mode):
                bad_log = dict(pass_vec["log"], m=bad_mode)
                with self.assertRaises(ValueError):
                    replay_with_bank(bad_log, bank_lists)

        bank = bank_from_lists(bank_lists)
        with self.assertRaises(ValueError):
            start(1, bank, mode="other")

    def test_match_mode_zero_score_completes_all_three_stages(self):
        pass_vec = json.loads((VECTORS_DIR / "run-pass.json").read_text(encoding="utf-8"))
        bank = bank_from_lists(pass_vec["bank"])
        state = start(123, bank, mode="match")
        for stage in (1, 2):
            for _ in range(5):
                state = reduce(state, RunEvent(state.deadline_ms, "timeout"), bank)
            self.assertEqual(state.phase.canonical_name, f"lock:{stage}")
            state = reduce(state, RunEvent(state.deadline_ms, "timeout"), bank)
            self.assertEqual(state.phase.canonical_name, f"stageResult:{stage}:true")
            state = reduce(state, RunEvent(state.last_event_time_ms + 3_000, "continue"), bank)
        self.assertEqual(state.phase.canonical_name, "stage3")
        state = reduce(state, RunEvent(state.deadline_ms, "timeout"), bank)
        self.assertEqual(state.phase.canonical_name, "stageResult:3:true")
        state = reduce(state, RunEvent(state.last_event_time_ms + 3_000, "continue"), bank)
        self.assertEqual(state.phase.canonical_name, "finished:matchComplete")
        self.assertEqual(state.kasa, 0)
        self.assertEqual(state.final_score, 0)


class BotTests(unittest.TestCase):
    def test_skill_for_trophies_piecewise_linear(self):
        self.assertAlmostEqual(skill_for_trophies(-100), 0.25)
        self.assertAlmostEqual(skill_for_trophies(0), 0.25)
        self.assertAlmostEqual(skill_for_trophies(400), 0.40)
        self.assertAlmostEqual(skill_for_trophies(800), 0.55)
        self.assertAlmostEqual(skill_for_trophies(1150), 0.675)
        self.assertAlmostEqual(skill_for_trophies(1500), 0.8)
        self.assertAlmostEqual(skill_for_trophies(3000), 0.8)

    def test_bot_events_replay_exactly_and_timeline_is_valid(self):
        digest = lists_hash()
        for idx, (seed, skill, mode) in enumerate(
            [
                (101, 0.0, "match"),
                (202, 0.25, "match"),
                (303, 0.55, "match"),
                (404, 0.9, "match"),
                (505, 1.0, "match"),
                (606, 0.6, "solo"),
            ]
        ):
            with self.subTest(case=idx, seed=seed, skill=skill, mode=mode):
                t0 = time.perf_counter()
                out = play_bot(seed=seed, skill=skill, mode=mode)
                elapsed = time.perf_counter() - t0
                self.assertLess(elapsed, 1.0)

                events = out["events"]
                timeline = out["timeline"]
                self.assertGreater(len(events), 0)
                self.assertEqual(len(timeline), len(events))
                self.assertEqual(timeline[-1]["t"], out["finishT"])
                self.assertEqual(events[-1]["t"], out["finishT"])

                prev_t = -1
                prev_kasa = -1
                prev_solved = -1
                for entry in timeline:
                    self.assertGreaterEqual(entry["t"], prev_t)
                    self.assertGreaterEqual(entry["kasa"], prev_kasa)
                    self.assertGreaterEqual(entry["wordsSolved"], prev_solved)
                    self.assertIsInstance(entry["stage"], int)
                    self.assertIsInstance(entry["phase"], str)
                    prev_t = entry["t"]
                    prev_kasa = entry["kasa"]
                    prev_solved = entry["wordsSolved"]

                last_guess = None
                for ev in events:
                    if ev["e"] in ("guess", "lockGuess"):
                        if last_guess is not None:
                            self.assertGreaterEqual(ev["t"] - last_guess, 800)
                        last_guess = ev["t"]

                log = {
                    "v": 2,
                    "lists": digest,
                    "seed": str(seed),
                    "events": events,
                    "score": out["score"],
                }
                if mode == "match":
                    log["m"] = "match"
                check_shape(log)
                replayed = replay(log)
                self.assertTrue(replayed["finished"])
                self.assertEqual(replayed["mode"], mode)
                self.assertEqual(replayed["finalScore"], out["score"])
                if mode == "match":
                    self.assertEqual(replayed["phase"], "finished:matchComplete")
                    self.assertEqual(timeline[-1]["phase"], "finished:matchComplete")

    def test_bot_determinism_and_custom_bank_lists(self):
        match_vec = json.loads((VECTORS_DIR / "match-runs.json").read_text(encoding="utf-8"))
        bank_lists = match_vec["bank"]
        bank = bank_from_lists(bank_lists)

        a = play_bot(seed=777, skill=0.6, mode="match", bank_lists=bank_lists)
        b = play_bot(seed=777, skill=0.6, mode="match", bank_lists=bank_lists)
        self.assertEqual(a, b)

        c = play_bot(seed=777, skill=0.6, mode="match", bot_seed=999, bank_lists=bank_lists)
        d = play_bot(seed=777, skill=0.6, mode="match", bot_seed=999, bank_lists=bank_lists)
        self.assertEqual(c, d)

        log = {
            "v": 2,
            "lists": bank.lists_hash,
            "seed": "777",
            "events": c["events"],
            "score": c["score"],
            "m": "match",
        }
        replayed = replay_with_bank(log, bank_lists)
        self.assertTrue(replayed["finished"])
        self.assertEqual(replayed["finalScore"], c["score"])

    def test_bot_skill_monotonicity_over_thirty_seeds(self):
        low_scores = []
        high_scores = []
        for i in range(30):
            seed = 20_000 + i * 997
            low = play_bot(seed=seed, skill=0.2, mode="match")
            high = play_bot(seed=seed, skill=0.9, mode="match")
            low_scores.append(low["score"])
            high_scores.append(high["score"])
        avg_low = sum(low_scores) / len(low_scores)
        avg_high = sum(high_scores) / len(high_scores)
        self.assertGreater(avg_high, avg_low)


if __name__ == "__main__":
    unittest.main()
