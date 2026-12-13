"""Game state and nonblocking communication with the exact search engine."""

from __future__ import annotations

import os
from collections import defaultdict
from pathlib import Path
import select
import subprocess

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "data"
SLOT_COUNT = 5
TURN_LIMIT = 6
GREEN = "22222"


def feedback(guess: str, answer: str) -> str:
    """Reserve greens first, then give each remaining letter to one yellow."""
    marks = ["0"] * SLOT_COUNT
    unmatched = []
    for i, (letter, target) in enumerate(zip(guess, answer)):
        if letter == target:
            marks[i] = "2"
        else:
            unmatched.append(target)
    for i, letter in enumerate(guess):
        if marks[i] == "0" and letter in unmatched:
            marks[i] = "1"
            unmatched.remove(letter)
    return "".join(marks)


def load_book(allow_probes=False):
    paths = {}
    filename = "book.txt" if allow_probes else "strict-book.txt"
    for line in (DATA / filename).read_text().splitlines():
        path = line.split()
        paths[path[-1]] = path

    book = {}

    def visit(answers, depth):
        (guess,) = {paths[answer][depth] for answer in answers}
        costs = [len(paths[answer]) - depth for answer in answers]
        book[frozenset(answers)] = (guess, sum(costs), max(costs), TURN_LIMIT - depth)
        branches = defaultdict(list)
        for answer in answers:
            if answer != guess:
                branches[feedback(guess, answer)].append(answer)
        for branch in branches.values():
            visit(branch, depth + 1)

    visit(paths.keys(), 0)
    return book


class Session:
    def __init__(self, *, allow_probes=False):
        self.answers = tuple((DATA / "answers.txt").read_text().split())
        self.guesses = frozenset((DATA / "guesses.txt").read_text().split())
        self._allow_probes = allow_probes
        self._book = load_book(allow_probes)
        self._search = None
        self._results = {}
        self.history = []
        self.reset()

    @property
    def allow_probes(self):
        """The strategy book, cached proofs and deadlines all belong to this policy."""
        return self._allow_probes

    @property
    def candidates(self):
        return self._states[-1][0]

    def reset(self):
        self.history.clear()
        self._states = [(self.answers, TURN_LIMIT)]
        self._recommend()

    def undo(self):
        if self.history:
            self.history.pop()
            self._states.pop()
            self._recommend()

    def validate_guess(self, word):
        if self.history and self.history[-1][1] == GREEN:
            raise ValueError("Puzzle solved. Undo or start a new puzzle.")
        if len(self.history) >= TURN_LIMIT:
            raise ValueError("Six guesses used. Undo or start a new puzzle.")
        if len(word) != SLOT_COUNT or not word.isascii() or not word.isalpha():
            raise ValueError("Enter a five-letter word.")
        if word not in self.guesses:
            raise ValueError(f"{word.upper()} is outside the classic guess list.")

    def submit(self, word, marks):
        self.validate_guess(word)
        if len(marks) != SLOT_COUNT or any(mark not in "012" for mark in marks):
            raise ValueError("Choose a color for all five tiles.")
        matches = tuple(w for w in self.candidates if feedback(word, w) == marks)
        if not matches:
            raise ValueError("No classic answer matches. Check the tiles or undo a row.")
        turns = TURN_LIMIT - len(self.history) - 1
        if word == self.recommendation and self._worst is not None:
            # Preserve the shown maximum even if the next search breaks a tie differently.
            turns = min(turns, self._worst - 1)
        self.history.append((word, marks))
        self._states.append((matches, turns))
        self._recommend()

    def close(self):
        proc = self._search
        if proc is not None:
            if proc.poll() is None:
                proc.terminate()
            proc.wait()
            proc.stdout.close()
            self._search = None

    def _optimal(self, guess, total, worst):
        self.recommendation = guess
        self._worst = worst
        mean = total / len(self.candidates)
        self.detail = f"Optimal · {mean:.3f} avg · {worst} max"

    def _can_suggest(self, word):
        return word in (self.guesses if self.allow_probes else self.candidates)

    def _recommend(self):
        self.close()
        self.recommendation = None
        self._worst = None
        candidates, turns = self._states[-1]
        if self.history and self.history[-1][1] == GREEN:
            self.detail = f"Solved in {len(self.history)}/6"
            return
        if not turns:
            self.detail = "Six guesses used"
            return
        if len(self.candidates) == 1:
            self._optimal(self.candidates[0], 1, 1)
            return
        book = self._book.get(frozenset(self.candidates))
        if book is not None:
            # Reaching a branch earlier can make a cheaper, deeper plan possible.
            guess, total, worst, budget = book
            if worst <= turns <= budget and self._can_suggest(guess):
                self._optimal(guess, total, worst)
                return

        cached = self._results.get((candidates, turns))
        if cached:
            self.recommendation, self.detail, self._worst = cached
            return
        self.detail = "Searching for an optimal guess…"
        self._buffer = b""
        pool = str(DATA / "guesses.txt") if self.allow_probes else "--candidates-only"
        try:
            self._search = subprocess.Popen(
                [str(ROOT / "wordle-engine"), pool, str(turns)],
                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            )
            try:
                self._search.stdin.write(("\n".join(self.candidates) + "\n").encode("ascii"))
            finally:
                self._search.stdin.close()
        except OSError:
            self.close()
            self.detail = "Search unavailable. Rebuild with make."

    def poll(self):
        """Consume available search results without holding up keyboard input."""
        proc = self._search
        if proc is None or not select.select([proc.stdout], [], [], 0)[0]:
            return False
        chunk = os.read(proc.stdout.fileno(), 4096)
        if not chunk:
            self.close()
            self.detail = "Search stopped before proving a result. Undo to retry."
            return True
        self._buffer += chunk
        while b"\n" in self._buffer:
            line, self._buffer = self._buffer.split(b"\n", 1)
            kind, guess, *stats = line.decode("ascii").split("\t")
            if not self._can_suggest(guess):
                if kind == "preview":
                    continue
                self.close()
                self.recommendation = None
                self.detail = "Search returned an invalid guess. Rebuild with make."
                return True
            if kind == "preview":
                self.recommendation = guess
                self.detail = "Provisional · exact search in progress"
            elif kind == "optimal":
                self._optimal(guess, *map(int, stats))
            elif kind == "no-guarantee":
                solved, total = map(int, stats)
                count = len(self.candidates)
                self.recommendation = guess
                self.detail = f"Optimal · wins {solved}/{count} · {total/count:.3f} avg"
            if kind in ("optimal", "no-guarantee"):
                self._results[self._states[-1]] = (self.recommendation, self.detail, self._worst)
                self.close()
                break
        return True
