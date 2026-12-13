from collections import Counter, defaultdict
import time
import unittest

from session import Session, feedback


class SessionTests(unittest.TestCase):
    def setUp(self):
        self.game = Session()
        self.addCleanup(self.game.close)

    def wait_for_proof(self, game=None):
        game = game or self.game
        allowed = game.guesses if game.allow_probes else game.candidates
        deadline = time.monotonic() + 5
        while not game.detail.startswith("Optimal") and time.monotonic() < deadline:
            game.poll()
            if game.recommendation is not None:
                self.assertIn(game.recommendation, allowed)
            time.sleep(0.005)
        self.assertTrue(game.detail.startswith("Optimal"), game.detail)
        self.assertIn(game.recommendation, allowed)

    def replay_book(self, game):
        self.assertEqual(len(set(game.answers)), 2315)
        self.assertEqual(len(game.guesses), 12972)
        self.assertTrue(set(game.answers) <= game.guesses)
        solved = {}

        def play():
            guess = game.recommendation
            self.assertIn(guess, game.guesses)
            if not game.allow_probes:
                self.assertIn(guess, game.candidates)
            self.assertLess(len(game.history), 6)
            branches = defaultdict(list)
            for answer in game.candidates:
                branches[feedback(guess, answer)].append(answer)
            for marks, answers in branches.items():
                game.submit(guess, marks)
                self.assertEqual(list(game.candidates), answers)
                if marks == "22222":
                    self.assertEqual(answers, [guess])
                    self.assertIsNone(game.recommendation)
                    solved[guess] = len(game.history)
                else:
                    play()
                game.undo()
                self.assertEqual(game.recommendation, guess)

        play()
        self.assertEqual(set(solved), set(game.answers))
        return solved

    def test_complete_candidate_policy(self):
        self.assertEqual(self.game.recommendation, "plate")
        solved = self.replay_book(self.game)
        self.assertEqual(Counter(solved.values()), {1: 1, 2: 130, 3: 992, 4: 996, 5: 170, 6: 26})
        self.assertEqual(sum(solved.values()), 8227)

    def test_complete_probe_policy(self):
        game = Session(allow_probes=True)
        self.addCleanup(game.close)
        self.assertEqual(game.recommendation, "salet")
        solved = self.replay_book(game)
        self.assertEqual(Counter(solved.values()), {2: 78, 3: 1225, 4: 971, 5: 41})
        self.assertEqual(sum(solved.values()), 7920)

    def test_manual_opener_preserves_colored_letters(self):
        game = self.game
        for marks in ("00020", "02000", "01110"):
            with self.subTest(marks=marks):
                game.reset()
                game.submit("salet", marks)
                self.wait_for_proof()
                self.assertEqual(feedback("salet", game.recommendation), marks)

    def test_feedback_with_repeated_letters_and_manual_probe(self):
        game = self.game
        game.submit("allee", "21002")
        self.assertEqual(game.candidates, ("agile", "aisle", "amble", "ample", "angle", "ankle", "apple"))
        self.wait_for_proof()
        original = game.recommendation
        # The unrestricted engine previously suggested APING here. It can
        # still be recorded if the player chose it independently.
        game.submit("aping", feedback("aping", "apple"))
        self.assertEqual(game.recommendation, "apple")
        game.undo()
        self.assertEqual(game.recommendation, original)
        game.undo()
        game.submit("sweet", "20120")
        self.wait_for_proof()
        self.assertEqual(game.recommendation.count("e"), 2)

    def test_live_search_can_probe_when_enabled(self):
        game = Session(allow_probes=True)
        self.addCleanup(game.close)
        game.submit("allee", "21002")
        self.wait_for_proof(game)
        self.assertNotIn(game.recommendation, game.candidates)
        self.assertIn("2.000 avg", game.detail)
        # Never reinterpret the cached probe or its turn budget as candidate-only advice.
        with self.assertRaises(AttributeError):
            game.allow_probes = False

    def test_extra_turn_triggers_fresh_search_then_reuses_result(self):
        game = self.game
        # These five answers are a four-turn branch in the PLATE book.
        game.submit("allee", "10202")
        self.assertEqual(game.candidates, ("false", "halve", "salve", "value", "valve"))
        self.assertIsNone(game.recommendation)
        self.wait_for_proof()
        result = (game.recommendation, game.detail)
        game.undo()
        game.submit("allee", "10202")
        self.assertEqual((game.recommendation, game.detail), result)

    def test_impossible_feedback_is_atomic(self):
        game = self.game
        self.assertEqual(feedback("allee", "apple"), "21002")
        self.assertEqual(feedback("belle", "label"), "11110")
        before = game.candidates
        for word, marks in (("zzzzz", "00000"), ("salet", "2120"), ("salet", "22222")):
            with self.assertRaises(ValueError):
                game.submit(word, marks)
            self.assertEqual(game.history, [])
            self.assertIs(game.candidates, before)
        game.submit("apple", "22222")
        with self.assertRaises(ValueError):
            game.submit("apple", "22222")
        game.undo()
        self.assertIs(game.candidates, before)

    def test_off_book_and_sixth_turn(self):
        game = self.game
        # This two-answer group is reached by a legal alternative opener.
        buckets = defaultdict(list)
        for answer in game.answers:
            buckets[feedback("crane", answer)].append(answer)
        marks, answers = next((k, v) for k, v in buckets.items() if len(v) == 2)
        for _ in range(5):
            game.submit("crane", marks)
        self.assertEqual(list(game.candidates), answers)
        self.wait_for_proof()
        self.assertIn("wins 1/2", game.detail)
        self.assertIn(game.recommendation, answers)
        other = next(a for a in answers if a != game.recommendation)
        word = game.recommendation
        game.submit(word, feedback(word, other))
        self.assertIsNone(game.recommendation)
        with self.assertRaises(ValueError):
            game.submit(other, "22222")
        game.reset()
        self.assertEqual(game.recommendation, "plate")

    def test_live_plan_matches_displayed_cost_and_survives_undo(self):
        game = self.game
        game.submit("crane", "21100")
        self.wait_for_proof()
        self.assertEqual(len(game.candidates), 8)
        self.assertIn("2.000 avg", game.detail)
        initial = (game.recommendation, game.detail)
        lengths = []
        for answer in game.candidates:
            while True:
                self.wait_for_proof()
                guess = game.recommendation
                marks = feedback(guess, answer)
                game.submit(guess, marks)
                if marks == "22222":
                    break
            lengths.append(len(game.history) - 1)
            while len(game.history) > 1:
                game.undo()
            self.assertEqual((game.recommendation, game.detail), initial)
        self.assertEqual(sum(lengths), 16)
        self.assertIn(f"{max(lengths)} max", game.detail)
