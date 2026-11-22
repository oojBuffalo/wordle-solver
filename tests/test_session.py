from collections import Counter, defaultdict
import time
import unittest

from session import Session, feedback


class SessionTests(unittest.TestCase):
    def setUp(self):
        self.game = Session()
        self.addCleanup(self.game.close)

    def wait_for_proof(self):
        deadline = time.monotonic() + 5
        while not self.game.detail.startswith("Optimal") and time.monotonic() < deadline:
            self.game.poll()
            time.sleep(0.005)
        self.assertTrue(self.game.detail.startswith("Optimal"), self.game.detail)

    def test_complete_opening_policy(self):
        game = self.game
        self.assertEqual(len(set(game.answers)), 2315)
        self.assertEqual(len(game.guesses), 12972)
        self.assertTrue(set(game.answers) <= game.guesses)
        self.assertEqual(game.recommendation, "salet")
        solved = {}

        def play():
            guess = game.recommendation
            self.assertIn(guess, game.guesses)
            self.assertLess(len(game.history), 5)
            branches = defaultdict(list)
            for answer in game.candidates:
                branches[feedback(guess, answer)].append(answer)
            for marks, answers in branches.items():
                game.submit(guess, marks)
                self.assertEqual(list(game.candidates), answers)
                if marks == "22222":
                    self.assertEqual(answers, [guess])
                    solved[guess] = len(game.history)
                else:
                    play()
                game.undo()

        play()
        self.assertEqual(set(solved), set(game.answers))
        self.assertEqual(Counter(solved.values()), {2: 78, 3: 1225, 4: 971, 5: 41})
        self.assertEqual(sum(solved.values()), 7920)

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
        self.assertEqual(game.recommendation, "salet")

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
