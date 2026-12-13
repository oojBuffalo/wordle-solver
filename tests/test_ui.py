import curses
from collections import defaultdict
import unittest
from unittest.mock import Mock, patch

from session import Session, feedback
from ui import Screen, main


class InterfaceTest(unittest.TestCase):
    def test_probes_require_opt_in_and_are_labeled(self):
        with patch("ui.sys.stdin.isatty", return_value=True), \
             patch("ui.sys.stdout.isatty", return_value=True), patch("ui.run") as run:
            main([])
            default = run.call_args.args[0]
            self.assertIn(default.recommendation, default.candidates)
            main(["--allow-probes"])
            session = run.call_args.args[0]
        self.assertEqual(session.recommendation, "salet")
        window = Mock()
        with patch("ui.palette", return_value=defaultdict(int)):
            screen = Screen(window, session)

        def board_text(size):
            window.getmaxyx.return_value = size
            window.addstr.reset_mock()
            screen.draw()
            return " ".join(call.args[2] for call in window.addstr.call_args_list)

        for size in ((14, 35), (24, 90)):
            self.assertIn("PROBE", board_text(size))
        session.submit("salet", "02000")
        # CORNY is a classic answer but conflicts with the green A.
        self.assertEqual(session.recommendation, "corny")
        self.assertIn("PROBE", board_text((24, 90)))
        screen.handle(10)
        screen.handle(ord("0"))
        self.assertNotIn("PROBE", board_text((24, 90)))

    def test_feedback_correction_undo_and_answer_picker(self):
        session = Session()
        self.addCleanup(session.close)
        with patch("ui.palette", return_value={}):
            screen = Screen(None, session)
        guess = session.recommendation
        screen.handle(10)
        screen.handle(10)
        self.assertIn("five tiles", screen.message)
        # Four greens and one yellow is impossible for any guess.
        for key in "22221":
            screen.handle(ord(key))
        self.assertEqual(screen.visible_answers, [])
        screen.handle(10)
        self.assertEqual(session.history, [])
        self.assertIn("No classic answer", screen.message)
        screen.handle(127)
        self.assertEqual(screen.marks, list("2222?"))
        screen.handle(ord("1"))
        screen.handle(curses.KEY_RIGHT)
        marks = feedback(guess, "crane")
        for key in marks:
            screen.handle(ord(key))
        matching = list(screen.visible_answers)
        self.assertIn("crane", matching)
        screen.handle(10)
        self.assertEqual(list(session.candidates), matching)
        self.assertEqual(session.history, [(guess, marks)])
        screen.handle(ord("u"))
        self.assertEqual(session.history, [])
        screen.handle(ord("/"))
        for key in "crane":
            screen.handle(ord(key))
        self.assertEqual(screen.matches, ["crane"])
        screen.handle(10)
        for key in "22222":
            screen.handle(ord(key))
        screen.handle(10)
        self.assertTrue(screen.finished)
        screen.handle(ord("r"))
        screen.handle(10)
        self.assertFalse(screen.finished)
