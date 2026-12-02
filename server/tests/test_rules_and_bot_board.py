import json
import unittest
from pathlib import Path

from harfsel_server.engine import (
    GameConfig,
    GuessRow,
    LetterState,
    RunEvent,
    bank_from_lists,
    board_at,
    keyboard_states,
    lists_hash,
    play_bot,
    reduce,
    replay,
    stage3_score,
    start,
    word_score,
)
from harfsel_server.engine.scoring import final_fail_score
from harfsel_server.verify import check_shape

VECTORS_DIR = Path(__file__).resolve().parents[2] / "docs" / "vectors"


class NewEngineRuleTests(unittest.TestCase):
    def setUp(self):
        vec = json.loads((VECTORS_DIR / "run-pass.json").read_text(encoding="utf-8"))
        self.bank = bank_from_lists(vec["bank"])

    def test_invalid_word_consumes_attempt_and_wrong_length_ignored(self):
        state = start(7, self.bank)
        answer = state.puzzle.answer
        initial_hint = state.puzzle.hint_row

        short = reduce(state, RunEvent(500, "guess", "kal"), self.bank)
        self.assertEqual(short.last_feedback, ("ignored",))
        self.assertEqual(short.puzzle.attempts_left, 5)
        self.assertEqual(short.puzzle.rows, ())

        long = reduce(state, RunEvent(700, "guess", "kalem"), self.bank)
        self.assertEqual(long.last_feedback, ("ignored",))
        self.assertEqual(long.puzzle.attempts_left, 5)
        self.assertEqual(long.puzzle.rows, ())

        after_inv = reduce(state, RunEvent(1_000, "guess", "zzzz"), self.bank)
        self.assertEqual(after_inv.last_feedback, ("invalidWord",))
        self.assertEqual(after_inv.puzzle.attempts_left, 4)
        self.assertEqual(len(after_inv.puzzle.rows), 1)
        self.assertEqual(
            after_inv.puzzle.rows[0],
            GuessRow("zzzz", (LetterState.INVALID,) * 4),
        )
        self.assertEqual(after_inv.puzzle.hint_row, initial_hint)
        self.assertEqual(keyboard_states(after_inv.puzzle.rows), {})

        solved = reduce(after_inv, RunEvent(5_000, "guess", answer), self.bank)
        expected = word_score(4, 2, 40_000, 45_000)
        self.assertEqual(solved.last_feedback, ("wordSolved", expected))
        self.assertEqual(solved.stage_scores[0], expected)

    def test_keyboard_states_ignores_invalid_rows(self):
        c, p, a, x = LetterState.CORRECT, LetterState.PRESENT, LetterState.ABSENT, LetterState.INVALID
        rows = (
            GuessRow("zzzzz", (x, x, x, x, x)),
            GuessRow("kekek", (c, p, a, a, a)),
            GuessRow("kqqqq", (x, x, x, x, x)),
        )
        self.assertEqual(keyboard_states(rows), {"k": c, "e": p})

    def test_last_attempt_invalid_fails_word_all_phases(self):
        state = start(11, self.bank)
        first_answer = state.puzzle.answer
        for i in range(1, 6):
            state = reduce(state, RunEvent(i * 1_000, "guess", "zzzz"), self.bank)
        self.assertEqual(state.last_feedback, ("wordFailed", first_answer))
        self.assertEqual(state.word_index, 1)
        self.assertEqual(state.stage_scores[0], 0)

        t = 10_000
        s = start(77, self.bank)
        for _ in range(3):
            t += 2_000
            s = reduce(s, RunEvent(t, "guess", s.puzzle.answer), self.bank)
        t += 1_000
        s = reduce(s, RunEvent(t, "lockGuess", s.lock.answer), self.bank)
        t += 500
        s = reduce(s, RunEvent(t, "continue"), self.bank)
        for _ in range(3):
            t += 2_000
            s = reduce(s, RunEvent(t, "guess", s.puzzle.answer), self.bank)
        t += 1_000
        s = reduce(s, RunEvent(t, "lockGuess", s.lock.answer), self.bank)
        t += 500
        s3 = reduce(s, RunEvent(t, "continue"), self.bank)
        self.assertEqual(s3.phase.canonical_name, "stage3")

        s3_inv = reduce(s3, RunEvent(t + 1_000, "guess", "zzzz"), self.bank)
        s3_solved = reduce(s3_inv, RunEvent(t + 2_000, "guess", s3_inv.puzzle.answer), self.bank)
        self.assertEqual(s3_solved.stage_scores[2], stage3_score(4, 2))

        s3_fail = s3_solved
        s3_fail_answer = s3_fail.puzzle.answer
        for i in range(1, 6):
            s3_fail = reduce(s3_fail, RunEvent(t + 2_000 + i * 1_000, "guess", "zzzzz"), self.bank)
        self.assertEqual(s3_fail.last_feedback, ("wordFailed", s3_fail_answer))
        self.assertEqual(s3_fail.puzzle.length, 4)

        s3_end = reduce(s3_solved, RunEvent(s3_solved.deadline_ms, "timeout"), self.bank)
        f0 = reduce(s3_end, RunEvent(s3_end.last_event_time_ms + 500, "continue"), self.bank)
        f0_fail = f0
        ft = f0.last_event_time_ms
        for i in range(1, 6):
            f0_fail = reduce(f0_fail, RunEvent(ft + i * 1_000, "guess", "zzzz"), self.bank)
        self.assertEqual(f0_fail.phase.canonical_name, "finished:finalFailed:0")
        self.assertEqual(f0_fail.final_score, final_fail_score(f0.kasa, 0))

        cur = f0
        for _ in range(3):
            ft += 3_000
            cur = reduce(cur, RunEvent(ft, "guess", cur.puzzle.answer), self.bank)
            if cur.phase.kind == "finalChoice":
                ft += 500
                cur = reduce(cur, RunEvent(ft, "continue"), self.bank)
        sw = reduce(cur, RunEvent(ft + 500, "superAccept"), self.bank)
        sw_fail = sw
        st = sw.last_event_time_ms
        for i in range(1, 6):
            sw_fail = reduce(sw_fail, RunEvent(st + i * 1_000, "guess", "zzzzzzz"), self.bank)
        self.assertEqual(sw_fail.phase.canonical_name, "finished:superLost")
        self.assertEqual(sw_fail.final_score, f0.kasa)

    def test_lock_clue_phase_delay_and_full_value(self):
        state = start(55, self.bank)
        t = 0
        for _ in range(3):
            t += 2_000
            state = reduce(state, RunEvent(t, "guess", state.puzzle.answer), self.bank)
        self.assertEqual(state.phase.canonical_name, "lock:1")
        cfg = GameConfig()
        self.assertEqual(cfg.lock_clue_ms, 3_000)
        entry_t = t
        reveal_start = entry_t + 3_000
        self.assertEqual(state.lock.start_time_ms, reveal_start)
        self.assertEqual(state.deadline_ms, reveal_start + state.lock.length * 1_500)
        self.assertEqual(state.lock.current_value, 300)

        solved_clue = reduce(state, RunEvent(entry_t + 1_000, "lockGuess", state.lock.answer), self.bank)
        self.assertEqual(solved_clue.phase.canonical_name, "stageResult:1:true")
        self.assertEqual(solved_clue.last_feedback, ("lockSolved", 300))

        mid_clue = reduce(state, RunEvent(entry_t + 2_999, "lockTick"), self.bank)
        self.assertEqual(mid_clue.lock.revealed_positions, ())
        self.assertEqual(mid_clue.lock.current_value, 300)

        before_first = reduce(mid_clue, RunEvent(reveal_start + 1_499, "lockTick"), self.bank)
        self.assertEqual(before_first.lock.revealed_positions, ())
        self.assertEqual(before_first.lock.current_value, 300)

        at_first = reduce(before_first, RunEvent(reveal_start + 1_500, "lockTick"), self.bank)
        self.assertEqual(len(at_first.lock.revealed_positions), 1)
        self.assertLess(at_first.lock.current_value, 300)


class BotBoardAndInvalidWordTests(unittest.TestCase):
    def test_low_skill_bot_plays_rare_invalid_words_and_replays_cleanly(self):
        digest = lists_hash()
        invalid_rows_seen = 0
        high_invalid_rows = 0

        for i in range(15):
            seed = 30_000 + i * 313
            low = play_bot(seed=seed, skill=0.1, mode="match")
            log = {"v": 3, "lists": digest, "seed": str(seed), "events": low["events"], "score": low["score"], "m": "match"}
            check_shape(log)
            self.assertEqual(replay(log)["finalScore"], low["score"])
            for entry in low["timeline"]:
                board = entry["board"]
                if board is not None and not board["lock"]:
                    invalid_rows_seen += sum(1 for row in board["rows"] if set(row) == {"x"})

        for i in range(5):
            high = play_bot(seed=40_000 + i * 197, skill=0.85, mode="match")
            for entry in high["timeline"]:
                board = entry["board"]
                if board is not None and not board["lock"]:
                    high_invalid_rows += sum(1 for row in board["rows"] if "x" in row)

        self.assertGreater(invalid_rows_seen, 0)
        self.assertEqual(high_invalid_rows, 0)

    def test_timeline_board_format_all_phases(self):
        out = play_bot(seed=1234, skill=0.35, mode="match")
        seen_puzzle = False
        seen_lock = False
        seen_none = False
        for entry in out["timeline"]:
            self.assertIn("board", entry)
            board = entry["board"]
            phase = entry["phase"]
            if phase.startswith("stage:") or phase == "stage3":
                seen_puzzle = True
                self.assertIsNotNone(board)
                self.assertFalse(board["lock"])
                self.assertEqual(board["typing"], 0)
                self.assertIn(board["len"], (4, 5))
                for row in board["rows"]:
                    self.assertEqual(len(row), board["len"])
                    self.assertTrue(set(row).issubset({"c", "p", "a", "x"}))
            elif phase.startswith("lock:"):
                seen_lock = True
                self.assertIsNotNone(board)
                self.assertTrue(board["lock"])
                self.assertEqual(board["rows"], [])
                self.assertEqual(board["typing"], 0)
                self.assertGreaterEqual(board["len"], 9)
            else:
                seen_none = True
                self.assertIsNone(board)
        self.assertTrue(seen_puzzle)
        self.assertTrue(seen_lock)
        self.assertTrue(seen_none)

    def test_board_at_simulated_typing_exact_formula_and_edge_cases(self):
        fake = {
            "events": [
                {"t": 0, "e": "start"},
                {"t": 6_000, "e": "guess", "s": "kale"},
                {"t": 12_000, "e": "timeout"},
                {"t": 20_000, "e": "lockGuess", "s": "bilgisayar"},
                {"t": 23_000, "e": "continue"},
            ],
            "timeline": [
                {"t": 0, "stage": 1, "phase": "stage:1", "kasa": 0, "wordsSolved": 0,
                 "board": {"len": 4, "rows": [], "typing": 0, "lock": False}},
                {"t": 6_000, "stage": 1, "phase": "stage:1", "kasa": 0, "wordsSolved": 0,
                 "board": {"len": 4, "rows": ["cpaa"], "typing": 0, "lock": False}},
                {"t": 12_000, "stage": 1, "phase": "lock:1", "kasa": 0, "wordsSolved": 0,
                 "board": {"len": 10, "rows": [], "typing": 0, "lock": True}},
                {"t": 20_000, "stage": 1, "phase": "stageResult:1:true", "kasa": 300, "wordsSolved": 1,
                 "board": None},
                {"t": 23_000, "stage": 2, "phase": "finished:matchComplete", "kasa": 300, "wordsSolved": 1,
                 "board": None},
            ],
        }

        self.assertIsNone(board_at(fake, -1))
        self.assertEqual(board_at(fake, 0), {"len": 4, "rows": [], "typing": 0, "lock": False})
        self.assertEqual(board_at(fake, 3_599)["typing"], 0)
        self.assertEqual(board_at(fake, 3_600)["typing"], 1)
        self.assertEqual(board_at(fake, 3_999)["typing"], 1)
        self.assertEqual(board_at(fake, 4_000)["typing"], 2)
        self.assertEqual(board_at(fake, 4_400)["typing"], 3)
        self.assertEqual(board_at(fake, 4_800)["typing"], 4)
        self.assertEqual(board_at(fake, 5_999)["typing"], 4)

        at_six = board_at(fake, 6_000)
        self.assertEqual(at_six, {"len": 4, "rows": ["cpaa"], "typing": 0, "lock": False})
        self.assertEqual(board_at(fake, 11_500)["typing"], 0)

        self.assertEqual(board_at(fake, 17_599), {"len": 10, "rows": [], "typing": 0, "lock": True})
        self.assertEqual(board_at(fake, 17_600)["typing"], 1)
        self.assertEqual(board_at(fake, 18_000)["typing"], 2)
        self.assertEqual(board_at(fake, 19_600)["typing"], 6)
        self.assertEqual(board_at(fake, 19_999)["typing"], 6)

        self.assertIsNone(board_at(fake, 20_000))
        self.assertIsNone(board_at(fake, 25_000))
        self.assertEqual(fake["timeline"][0]["board"]["typing"], 0)

    def test_board_at_on_real_bot_run(self):
        out = play_bot(seed=505, skill=0.55, mode="match")
        first_guess = next(ev for ev in out["events"] if ev["e"] == "guess")
        b_before = board_at(out, first_guess["t"] - 1_200)
        self.assertIsNotNone(b_before)
        self.assertGreater(b_before["typing"], 0)
        self.assertLessEqual(b_before["typing"], b_before["len"])
        self.assertIsNone(board_at(out, out["finishT"]))


if __name__ == "__main__":
    unittest.main()
