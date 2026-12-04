import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from harfsel_server import app, engine
from harfsel_server.engine import (
    GuessRow,
    LetterState,
    RunEvent,
    SeededRandom,
    WordBankError,
    bank_from_lists,
    display,
    evaluate,
    final_fail_score,
    final_level_score,
    is_word,
    keyboard_states,
    load_bank_from_directory,
    lock_value,
    make_lock_reveal_order,
    normalize,
    reduce,
    replay,
    replay_with_bank,
    round_half_up,
    stage3_score,
    start,
    super_score,
    word_score,
)
from harfsel_server.verify import verify

VECTORS_DIR = Path(__file__).resolve().parents[2] / "docs" / "vectors"


class EnginePortVectorTests(unittest.TestCase):
    def test_golden_vectors_match_expect_exactly(self):
        for name in ("run-pass.json", "run-elim.json", "run-final-super.json"):
            with self.subTest(vector=name):
                data = json.loads((VECTORS_DIR / name).read_text(encoding="utf-8"))
                bank = bank_from_lists(data["bank"])
                self.assertEqual(bank.lists_hash, data["log"]["lists"])
                result = replay_with_bank(data["log"], data["bank"])
                expect = data["expect"]
                self.assertTrue(result["finished"])
                self.assertEqual(result["phase"], expect["phase"])
                self.assertEqual(result["kasa"], expect["kasa"])
                self.assertEqual(result["finalScore"], expect["finalScore"])
                self.assertEqual(result["stageScores"], expect["stageScores"])
                self.assertEqual(result["finalScore"], data["log"]["score"])

    def test_primitives_vectors_match_swift(self):
        data = json.loads((VECTORS_DIR / "primitives.json").read_text(encoding="utf-8"))

        for entry in data["rng"]:
            rng = SeededRandom(int(entry["seed"]))
            actual = []
            for _ in range(len(entry["outputs"])):
                val, rng = rng.next()
                actual.append(str(val))
            self.assertEqual(actual, entry["outputs"], f"rng seed={entry['seed']}")

        for entry in data["permutations"]:
            rng = SeededRandom(int(entry["seed"]))
            perm, _ = rng.permutation(entry["n"])
            self.assertEqual(list(perm), entry["result"])

        for entry in data["lockRevealOrders"]:
            rng = SeededRandom(int(entry["seed"]))
            order, _ = make_lock_reveal_order(entry["length"], rng)
            self.assertEqual(list(order), entry["order"])

        for entry in data["normalize"]:
            self.assertEqual(normalize(entry["input"]), entry["normalized"], repr(entry["input"]))
            self.assertEqual(display(entry["input"]), entry["displayed"], repr(entry["input"]))
            self.assertEqual(is_word(entry["input"]), entry["isWord"], repr(entry["input"]))

        for entry in data["evaluator"]:
            actual = [s.value for s in evaluate(entry["guess"], entry["answer"])]
            self.assertEqual(actual, entry["states"])

        sc = data["scoring"]
        for entry in sc["roundHalfUp"]:
            self.assertEqual(round_half_up(entry["numerator"], entry["denominator"]), entry["expected"])
        for entry in sc["wordScore"]:
            self.assertEqual(
                word_score(entry["length"], entry["attempt"], entry["remainingMs"], entry["wordTimeMs"]),
                entry["expected"],
            )
        for entry in sc["stage3Score"]:
            self.assertEqual(stage3_score(entry["length"], entry["attempt"]), entry["expected"])
        for entry in sc["lockValue"]:
            self.assertEqual(lock_value(entry["maxValue"], entry["length"], entry["revealed"]), entry["expected"])
        for entry in sc["finalLevelScore"]:
            self.assertEqual(final_level_score(entry["kasa"], entry["level"]), entry["expected"])
        for entry in sc["finalFailScore"]:
            self.assertEqual(final_fail_score(entry["kasa"], entry["failedStep"]), entry["expected"])
        for entry in sc["superScore"]:
            self.assertEqual(super_score(entry["currentScore"], entry["solved"]), entry["expected"])

    def test_fifty_random_runs_match_swift(self):
        data = json.loads((VECTORS_DIR / "random-runs.json").read_text(encoding="utf-8"))
        bank_lists = data["bank"]
        bank = bank_from_lists(bank_lists)
        runs = data["runs"]
        self.assertEqual(len(runs), 50)
        for idx, entry in enumerate(runs):
            with self.subTest(run=idx, seed=entry["log"]["seed"]):
                self.assertEqual(entry["log"]["lists"], bank.lists_hash)
                result = replay_with_bank(entry["log"], bank_lists)
                expect = entry["expect"]
                self.assertTrue(result["finished"])
                self.assertEqual(result["phase"], expect["phase"])
                self.assertEqual(result["kasa"], expect["kasa"])
                self.assertEqual(result["finalScore"], expect["finalScore"])
                self.assertEqual(result["stageScores"], expect["stageScores"])


class EnginePortPrimitiveTests(unittest.TestCase):
    def test_splitmix64_seed_0_and_1001_first_outputs(self):
        rng0 = SeededRandom(0)
        out0 = []
        for _ in range(3):
            v, rng0 = rng0.next()
            out0.append(v)
        self.assertEqual(
            out0,
            [16294208416658607535, 7960286522194355700, 487617019471545679],
        )

        rng1001 = SeededRandom(1001)
        out1001 = []
        for _ in range(3):
            v, rng1001 = rng1001.next()
            out1001.append(v)
        self.assertEqual(
            out1001,
            [5998232818650842836, 4234890295383215704, 4212179000090341297],
        )

    def test_turkish_normalization_table(self):
        cases = [
            ("İ", "i"),
            ("I", "ı"),
            ("ı", "ı"),
            ("i", "i"),
            ("İiIı", "iiıı"),
            ("I\u0307", "i"),
            ("i\u0307", "i"),
            ("I\u0307stanbul", "istanbul"),
            ("i\u0307ncir", "incir"),
            ("â", "a"),
            ("Â", "a"),
            ("î", "i"),
            ("Î", "i"),
            ("û", "u"),
            ("Û", "u"),
            ("a\u0302i\u0302u\u0302", "aiu"),
            ("c\u0327g\u0306o\u0308s\u0327u\u0308", "çğöşü"),
            ("k\u0307a\u0301i\u0307\u0307ı\u0307ab", "ab"),
        ]
        for raw, expected in cases:
            with self.subTest(raw=raw):
                self.assertEqual(normalize(raw), expected)

    def test_evaluator_duplicates_and_keyboard_states(self):
        c, p, a = LetterState.CORRECT, LetterState.PRESENT, LetterState.ABSENT
        self.assertEqual(evaluate("kekek", "kalem"), (c, a, a, c, a))
        self.assertEqual(evaluate("aaaaa", "anane"), (c, a, c, a, a))
        self.assertEqual(evaluate("naaan", "anane"), (p, p, c, a, p))
        self.assertEqual(evaluate("anane", "anane"), (c, c, c, c, c))
        self.assertEqual(evaluate("bbbbb", "anane"), (a, a, a, a, a))

        rows = (
            GuessRow("kekek", (c, p, a, a, a)),
            GuessRow("kader", (c, a, a, c, a)),
        )
        kb = keyboard_states(rows)
        self.assertEqual(kb["k"], c)
        self.assertEqual(kb["e"], c)
        self.assertEqual(kb["a"], a)
        self.assertEqual(kb["d"], a)
        self.assertEqual(kb["r"], a)

    def test_scoring_table(self):
        self.assertEqual(word_score(4, 1, 45_000, 45_000), 200)
        self.assertEqual(word_score(4, 1, 0, 45_000), 160)
        self.assertEqual(word_score(4, 2, 22_500, 45_000), 165)
        self.assertEqual(word_score(4, 5, 0, 45_000), 100)
        self.assertEqual(stage3_score(5, 1), 240)
        self.assertEqual(stage3_score(5, 2), 218)
        self.assertEqual(stage3_score(5, 3), 195)
        self.assertEqual(stage3_score(5, 4), 173)
        self.assertEqual(stage3_score(5, 5), 150)
        self.assertEqual(word_score(5, 2, 30_000, 60_000), 248)
        self.assertEqual(word_score(5, 1, 60_000, 60_000), 300)
        self.assertEqual(lock_value(300, 10, 0), 300)
        self.assertEqual(lock_value(300, 10, 1), 270)
        self.assertEqual(lock_value(300, 9, 1), 267)
        self.assertEqual(final_level_score(1001, 1), 501)
        self.assertEqual(final_fail_score(1001, 0), 250)
        self.assertEqual(final_fail_score(1002, 0), 251)
        self.assertEqual(final_fail_score(1001, 1), 251)
        self.assertEqual(final_fail_score(1001, 2), 501)
        self.assertEqual(super_score(2002, True), 4004)
        self.assertEqual(super_score(2002, False), 1001)


class EnginePortReplayAndIntegrationTests(unittest.TestCase):
    def setUp(self):
        self.pass_vec = json.loads((VECTORS_DIR / "run-pass.json").read_text(encoding="utf-8"))

    def test_replay_does_not_check_lists_hash(self):
        log = dict(self.pass_vec["log"])
        log["lists"] = "deadbeefcafe"
        result = replay_with_bank(log, self.pass_vec["bank"])
        self.assertEqual(result["finalScore"], self.pass_vec["expect"]["finalScore"])

    def test_replay_unfinished_run(self):
        log = {
            "v": 1,
            "lists": "ignored",
            "seed": "1001",
            "events": [{"t": 0, "e": "start"}],
            "score": 0,
        }
        result = replay_with_bank(log, self.pass_vec["bank"])
        self.assertFalse(result["finished"])
        self.assertEqual(result["phase"], "stage:1")
        self.assertEqual(result["finalScore"], 0)

    def test_version_one_logs_replay_without_word_gap(self):
        from harfsel_server.engine.replay import config_for_version
        from harfsel_server.engine.config import STANDARD
        self.assertEqual(config_for_version(1, STANDARD).word_gap_ms, 0)
        self.assertEqual(config_for_version(2, STANDARD).word_gap_ms, 1800)

    def test_replay_raises_value_error_on_bad_version_or_events(self):
        bank = self.pass_vec["bank"]
        bad_logs = [
            "not-a-dict",
            {"v": 4, "seed": "1", "events": []},
            {"v": True, "seed": "1", "events": []},
            {"v": 1, "seed": 123, "events": []},
            {"v": 1, "seed": "-1", "events": []},
            {"v": 1, "seed": str(1 << 64), "events": []},
            {"v": 1, "seed": "1", "events": "nope"},
            {"v": 1, "seed": "1", "events": ["bad"]},
            {"v": 1, "seed": "1", "events": [{"t": "0", "e": "start"}]},
            {"v": 1, "seed": "1", "events": [{"t": True, "e": "start"}]},
            {"v": 1, "seed": "1", "events": [{"t": 0, "e": "unknown"}]},
            {"v": 1, "seed": "1", "events": [{"t": 0, "e": "guess"}]},
            {"v": 1, "seed": "1", "events": [{"t": 0, "e": "guess", "s": 123}]},
            {"v": 1, "seed": "1", "events": [{"t": 0, "e": "lockGuess"}]},
        ]
        for bad in bad_logs:
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    replay_with_bank(bad, bank)

    def test_bundled_dir_hash_and_empty_or_missing_mirrors_swift_error(self):
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop("HARFSEL_WORDS_DIR", None)
            digest = engine.lists_hash()
            self.assertRegex(digest, r"^[0-9a-f]{12}$")

        with tempfile.TemporaryDirectory() as tmp:
            missing = str(Path(tmp) / "does-not-exist")
            with mock.patch.dict(os.environ, {"HARFSEL_WORDS_DIR": missing}):
                with self.assertRaises(WordBankError):
                    engine.lists_hash()

            with mock.patch.dict(os.environ, {"HARFSEL_WORDS_DIR": tmp}):
                with self.assertRaises(WordBankError):
                    engine.lists_hash()

    def test_load_engine_and_verify_with_words_dir_override(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            for filename, words in self.pass_vec["bank"].items():
                (tmp_path / filename).write_text("\n".join(words) + "\n", encoding="utf-8")

            loaded = load_bank_from_directory(tmp_path)
            self.assertEqual(loaded.lists_hash, self.pass_vec["log"]["lists"])

            with mock.patch.dict(os.environ, {"HARFSEL_WORDS_DIR": tmp}):
                replay_fn, lists_hash_val = app.load_engine()[:2]
                self.assertEqual(lists_hash_val, self.pass_vec["log"]["lists"])
                result = replay_fn(self.pass_vec["log"])
                self.assertEqual(result["phase"], self.pass_vec["expect"]["phase"])
                self.assertEqual(result["finalScore"], self.pass_vec["expect"]["finalScore"])
                verified_score = verify(self.pass_vec["log"], replay_fn, lists_hash_val)
                self.assertEqual(verified_score, self.pass_vec["expect"]["finalScore"])

    def test_reducer_edge_cases(self):
        bank = bank_from_lists(self.pass_vec["bank"])
        state = start(42, bank)
        state = reduce(state, RunEvent(500, "start"), bank)
        self.assertEqual(state.deadline_ms, 45_500)
        ignored_start = reduce(state, RunEvent(600, "start"), bank)
        self.assertEqual(ignored_start.last_feedback, ("ignored",))

        state = reduce(state, RunEvent(2_000, "guess", "zzzz"), bank)
        self.assertEqual(state.last_feedback, ("invalidWord",))
        back = reduce(state, RunEvent(1_999, "guess", state.puzzle.answer), bank)
        self.assertEqual(back.last_feedback, ("ignored",))
        self.assertEqual(back.last_event_time_ms, 2_000)

        early_to = reduce(state, RunEvent(45_499, "timeout"), bank)
        self.assertEqual(early_to.last_feedback, ("ignored",))

        late_state = reduce(state, RunEvent(120_000, "timeout"), bank)
        self.assertEqual(late_state.word_index, 2)
        self.assertEqual(late_state.last_event_time_ms, 120_000)

    def test_lock_stage2_elim_final_and_super_branches(self):
        bank = bank_from_lists(self.pass_vec["bank"])
        state = start(77, bank)
        t = 0
        for _ in range(3):
            t += 3_000
            state = reduce(state, RunEvent(t, "guess", state.puzzle.answer), bank)
        self.assertEqual(state.phase.canonical_name, "lock:1")
        short = reduce(state, RunEvent(t + 500, "lockGuess", "kısa"), bank)
        self.assertEqual(short.last_feedback, ("invalidWord",))
        self.assertIsNone(short.lock.lockout_until_ms)

        wrong_lock = "a" * state.lock.length
        locked = reduce(state, RunEvent(t + 1_000, "lockGuess", wrong_lock), bank)
        self.assertEqual(locked.last_feedback, ("wrongLock",))
        blocked = reduce(locked, RunEvent(t + 2_500, "lockGuess", state.lock.answer), bank)
        self.assertEqual(blocked.last_feedback, ("lockLockedOut",))
        solved = reduce(blocked, RunEvent(t + 3_000, "lockGuess", display(state.lock.answer)), bank)
        self.assertEqual(solved.phase.canonical_name, "stageResult:1:true")

        t = solved.last_event_time_ms + 500
        s2 = reduce(solved, RunEvent(t, "continue"), bank)
        self.assertEqual(s2.phase.canonical_name, "stage:2")

        s2_fail = s2
        for _ in range(3):
            s2_fail = reduce(s2_fail, RunEvent(s2_fail.deadline_ms, "timeout"), bank)
        s2_fail = reduce(s2_fail, RunEvent(s2_fail.deadline_ms, "timeout"), bank)
        self.assertEqual(s2_fail.phase.canonical_name, "stageResult:2:false")
        s2_elim = reduce(s2_fail, RunEvent(s2_fail.last_event_time_ms + 500, "continue"), bank)
        self.assertEqual(s2_elim.phase.canonical_name, "finished:eliminated:2")
        self.assertEqual(s2_elim.final_score, s2_elim.kasa)
        self.assertGreater(s2_elim.kasa, 0)

        for _ in range(3):
            t += 3_000
            s2 = reduce(s2, RunEvent(t, "guess", s2.puzzle.answer), bank)
        t += 1_000
        s2 = reduce(s2, RunEvent(t, "lockGuess", s2.lock.answer), bank)
        t += 500
        s3 = reduce(s2, RunEvent(t, "continue"), bank)
        self.assertEqual(s3.phase.canonical_name, "stage3")
        s3_end = reduce(s3, RunEvent(s3.deadline_ms, "timeout"), bank)
        f0 = reduce(s3_end, RunEvent(s3_end.last_event_time_ms + 500, "continue"), bank)
        self.assertEqual(f0.phase.canonical_name, "finalLadder:0")

        f0_fail = reduce(f0, RunEvent(f0.deadline_ms, "timeout"), bank)
        self.assertEqual(f0_fail.phase.canonical_name, "finished:finalFailed:0")
        self.assertEqual(f0_fail.final_score, final_fail_score(f0.kasa, 0))

        t = f0.last_event_time_ms + 5_000
        fc0 = reduce(f0, RunEvent(t, "guess", f0.puzzle.answer), bank)
        f1 = reduce(fc0, RunEvent(t + 500, "continue"), bank)
        f1_fail = reduce(f1, RunEvent(f1.deadline_ms, "timeout"), bank)
        self.assertEqual(f1_fail.phase.canonical_name, "finished:finalFailed:1")
        self.assertEqual(f1_fail.final_score, final_fail_score(f0.kasa, 1))

        t = f1.last_event_time_ms + 5_000
        fc1 = reduce(f1, RunEvent(t, "guess", f1.puzzle.answer), bank)
        f2 = reduce(fc1, RunEvent(t + 500, "continue"), bank)
        f2_fail = reduce(f2, RunEvent(f2.deadline_ms, "timeout"), bank)
        self.assertEqual(f2_fail.phase.canonical_name, "finished:finalFailed:2")
        self.assertEqual(f2_fail.final_score, final_fail_score(f0.kasa, 2))

        t = f2.last_event_time_ms + 5_000
        offer = reduce(f2, RunEvent(t, "guess", f2.puzzle.answer), bank)
        self.assertEqual(offer.phase.canonical_name, "superOffer")
        declined = reduce(offer, RunEvent(t + 500, "superDecline"), bank)
        self.assertEqual(declined.phase.canonical_name, "finished:superDeclined")
        self.assertEqual(declined.final_score, f0.kasa * 2)

        sw = reduce(offer, RunEvent(t + 500, "superAccept"), bank)
        sw_lost = reduce(sw, RunEvent(sw.deadline_ms, "timeout"), bank)
        self.assertEqual(sw_lost.phase.canonical_name, "finished:superLost")
        self.assertEqual(sw_lost.final_score, f0.kasa)


if __name__ == "__main__":
    unittest.main()
