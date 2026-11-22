import curses
import unittest
from unittest.mock import patch

from session import Session, feedback
from ui import Screen


class InterfaceTest(unittest.TestCase):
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
