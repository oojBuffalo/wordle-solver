"""Compare the native search with exhaustive play on small, duplicate-heavy boards."""
import functools
import itertools
from pathlib import Path
import random
import subprocess
import tempfile
import unittest

from session import feedback

ROOT = Path(__file__).resolve().parents[1]


class ExactSearchTest(unittest.TestCase):
    def test_invalid_candidates_never_produce_suggestions(self):
        for pool, words in itertools.product(
            ("--candidates-only", ROOT / "data" / "guesses.txt"),
            ("", "apple apple", "apple pear", "apple b4ker"),
        ):
            with self.subTest(pool=pool, words=words):
                proc = subprocess.run(
                    [ROOT / "wordle-engine", pool, "6"], input=words,
                    text=True, capture_output=True, timeout=5,
                )
                self.assertEqual(proc.returncode, 1)
                self.assertTrue(proc.stderr)
                self.assertEqual(proc.stdout, "")

    def test_against_full_game_tree(self):
        families = (
            ("bight", "eight", "fight", "light", "might", "night", "right", "sight",
             "fling", "befit", "sober", "birch"),
            ("allee", "belle", "belie", "eerie", "elite", "level", "leave", "lever",
             "leper", "never", "seven", "revel", "peels", "repel"),
            # In three turns SOBER can solve all eight only by using a later
            # probe like BLIND after it has been eliminated. Strict play wins seven.
            ("eight", "fight", "light", "night", "right", "sight", "blind", "sober"),
        )
        randomizer = random.Random(91)
        with tempfile.TemporaryDirectory() as directory:
            dictionary = Path(directory) / "guesses.txt"
            for guesses in families:
                dictionary.write_text("\n".join(guesses))
                clues = {(g, a): feedback(g, a) for g in guesses for a in guesses}

                def play(guess, state, turns, strict):
                    groups = {}
                    for answer in state:
                        if answer != guess:
                            groups.setdefault(clues[guess, answer], []).append(answer)
                    misses, cost = 0, len(state)
                    max_depths = {1}
                    for group in groups.values():
                        lost, extra, child_depths = oracle(tuple(group), turns - 1, strict)
                        misses += lost
                        cost += extra
                        max_depths = {max(d, 1 + child) for d, child in itertools.product(max_depths, child_depths)}
                    return misses, cost, max_depths

                @functools.lru_cache(None)
                def oracle(state, turns, strict):
                    if turns == 0:
                        return len(state), 0, {0}
                    legal = state if strict else guesses
                    options = [play(guess, state, turns, strict) for guess in legal]
                    best = min(item[:2] for item in options)
                    depths = set.union(*(item[2] for item in options if item[:2] == best))
                    return best[0], best[1], depths

                full = guesses[:8]
                states = [full] + [tuple(sorted(randomizer.sample(guesses, n))) for n in range(1, 9)]
                for state, turns, strict in itertools.product(states, range(1, 7), (False, True)):
                    with self.subTest(state=state, turns=turns, strict=strict):
                        legal = state if strict else guesses
                        proc = subprocess.run(
                            [ROOT / "wordle-engine", "--candidates-only" if strict else dictionary, str(turns)],
                            input=" ".join(state),
                            text=True, capture_output=True, check=True, timeout=5,
                        )
                        *previews, result = proc.stdout.splitlines()
                        self.assertTrue(previews)
                        for preview in previews:
                            kind, word = preview.split("\t")
                            self.assertEqual(kind, "preview")
                            self.assertIn(word, legal)
                        kind, word, x, y = result.split("\t")
                        self.assertIn(word, legal)
                        lost, total, depths = play(word, state, turns, strict)
                        self.assertEqual((lost, total), oracle(state, turns, strict)[:2])
                        if lost:
                            self.assertEqual((kind, int(x), int(y)), ("no-guarantee", len(state) - lost, total))
                        else:
                            self.assertEqual((kind, int(x)), ("optimal", total))
                            self.assertIn(int(y), depths)
