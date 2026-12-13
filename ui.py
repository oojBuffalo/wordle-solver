"""Keyboard and mouse interface for the Wordle solver."""
import argparse
import curses
import string
import sys
import textwrap

from session import Session, feedback


ENTER = {10, 13, curses.KEY_ENTER}
BACKSPACE = {8, 127, curses.KEY_BACKSPACE}
MARKS = "-~+"
HELP = (
    ("Enter", "Use the suggested word. Play it in Wordle, then copy its five tile colors here."),
    ("g", "Type a different allowed guess. Press Enter to enter its feedback."),
    ("0 / 1 / 2", "Mark the selected tile absent (-), misplaced (~), or correct (+). B, Y and G also work."),
    ("Left / Right", "Move between tiles. Space cycles a tile through the colors. You can also click a tile."),
    ("a", "Fill unmarked tiles with gray. Press Enter to check and apply the feedback."),
    ("/", "Browse possible answers. Type to filter, use arrows to select, then Enter to use a word."),
    ("u / r", "Undo the last submitted guess, or reset the puzzle after confirmation."),
    ("Strategy", "Suggestions follow every clue by default. Start with --allow-probes to also try words that can narrow the list but cannot be the answer."),
    ("Scores", "All classic answers are equally likely. Avg and max count guesses from this turn. A provisional guess is ready to play while exact search continues."),
    ("Esc / q", "Esc returns from an edit or panel. Press q on the board to quit."),
)


def palette():
    colors = dict(dim=curses.A_DIM, accent=curses.A_BOLD, error=curses.A_BOLD,
                  **{"0": curses.A_REVERSE, "1": curses.A_REVERSE, "2": curses.A_REVERSE,
                     "?": curses.A_NORMAL})
    if not curses.has_colors():
        return colors
    try:
        curses.use_default_colors()
        bg = -1
    except curses.error:
        bg = curses.COLOR_BLACK
    if curses.COLORS >= 256:
        values = [(246, bg), (81, bg), (215, bg), (255, 240), (16, 179), (16, 78), (252, 236)]
    else:
        c = curses
        values = [(c.COLOR_WHITE, bg), (c.COLOR_CYAN, bg), (c.COLOR_YELLOW, bg),
                  (c.COLOR_WHITE, c.COLOR_BLACK), (c.COLOR_BLACK, c.COLOR_YELLOW),
                  (c.COLOR_BLACK, c.COLOR_GREEN), (c.COLOR_WHITE, bg)]
    for i, (key, pair) in enumerate(zip(colors, values), 1):
        if i < curses.COLOR_PAIRS:
            curses.init_pair(i, *pair)
            colors[key] = curses.color_pair(i)
    return colors


class Screen:
    def __init__(self, window, session):
        self.win = window
        self.session = session
        self.color = palette()
        self.mode = "board"
        self.overlay = None
        self.word = ""
        self.marks = ["?"] * 5
        self.tile = 0
        self.message = ""
        self.hits = []
        self.too_small = False

    @property
    def finished(self):
        history = self.session.history
        return len(history) >= 6 or bool(history and history[-1][1] == "22222")

    @property
    def visible_answers(self):
        return self.draft_candidates if self.mode == "feedback" else self.session.candidates

    @property
    def is_probe(self):
        guess = self.session.recommendation
        return guess is not None and guess not in self.session.candidates

    def put(self, y, x, value, attr=0, action=None):
        if not 0 <= y < self.height or not 0 <= x < self.width:
            return
        value = str(value)[:self.width - x]
        if action is not None:
            self.hits.append((y, x, x + len(value), action))
        try:
            self.win.addstr(y, self.left + x, value, attr)
        except curses.error:
            pass  # Some terminals report an error after writing the last cell.

    def wrap(self, y, x, value, width, lines, attr=0):
        for i, line in enumerate(textwrap.wrap(value, max(1, width))[:lines]):
            self.put(y + i, x, line, attr)

    def draw(self):
        self.height, available = self.win.getmaxyx()
        self.width = min(112, available)
        self.left = (available - self.width) // 2
        self.hits.clear()
        self.win.erase()
        self.too_small = self.width < 35 or self.height < 14
        if self.too_small:
            self.put(0, 0, "Wordle Solver   q quit")
            self.put(2, 0, "Resize to 35 columns by 14 rows.")
        else:
            self.put(0, 1, "WORDLE", self.color["accent"] | curses.A_BOLD)
            self.put(0, 8, "/  Solver")
            if self.width >= 66:
                strategy = "Probes allowed" if self.session.allow_probes else "Candidates only"
                self.put(0, 21, f"Classic · {strategy}", self.color["dim"])
            if self.overlay is None:
                self.put(0, self.width - 17, "? Help", self.color["dim"], ord("?"))
            if self.overlay is None and self.mode == "board":
                self.put(0, self.width - 7, "q Quit", self.color["dim"], ord("q"))
            else:
                self.put(0, self.width - 9, "Esc Back", self.color["dim"], 27)
            self.put(1, 0, "─" * self.width, self.color["dim"])
            if self.overlay == "help":
                self.draw_help()
            elif self.overlay == "answers":
                self.draw_answers()
            else:
                self.draw_board()
        self.win.refresh()

    def draw_board(self):
        history = self.session.history
        candidates = self.visible_answers
        n = len(history)
        won = bool(history and history[-1][1] == "22222")
        detail = self.session.detail
        if won:
            heading, result = "SOLVED", history[-1][0]
        elif n == 6:
            heading, result = "OUT OF TURNS", "—"
        elif self.mode == "feedback":
            heading, result = "YOUR GUESS", self.word
            detail = f"{5 - self.marks.count('?')} of 5 tiles marked"
        else:
            heading = "PROBE · INFORMATION ONLY" if self.is_probe else "SUGGESTED GUESS"
            result = self.session.recommendation or "…"
        wide = self.width >= 74 and self.height >= 19
        spacious = self.height >= 24
        if wide:
            split = min(49, self.width // 2)
            right = split + 3
            area = self.width - right - 1
            for y in range(3, self.height - 5):
                self.put(y, split, "│", self.color["dim"])
            self.put(3, right, heading, self.color["dim"])
            self.put(5, right, " ".join(result.upper()), self.color["accent"] | curses.A_BOLD,
                     10 if self.mode == "board" and not self.finished else None)
            self.wrap(7, right, detail, area, 3)
            label = "MATCHING TILES" if self.mode == "feedback" else "POSSIBLE ANSWERS"
            self.put(11, right, f"{label}   {len(candidates):,}", self.color["dim"], ord("/"))
            if not candidates:
                self.put(13, right, "Check the entered colors.", self.color["error"])
            self.wrap(13, right, "   ".join(w.upper() for w in candidates[:10]), area,
                      max(1, min(3, self.height - 18)))
            self.put(self.height - 5, right, "/ Browse answers", self.color["accent"], ord("/"))
            title_y = 3
        else:
            self.put(2, 1, f"{heading}  {result.upper()}", self.color["accent"] | curses.A_BOLD)
            self.put(3, 1, detail, self.color["dim"])
            title_y = 4
        attempt = n if self.finished else n + 1
        self.put(title_y, 1, f"GUESS BOARD    {attempt} / 6", self.color["dim"])
        if not wide:
            label = f"/ {len(candidates):,} left"
            self.put(title_y, self.width - len(label) - 1, label, self.color["accent"], ord("/"))
        step = 2 if spacious or (wide and self.height >= 22) else 1
        first = title_y + (2 if spacious else 1)
        for row in range(6):
            active = row == n and not self.finished
            if row < n:
                word, marks = history[row]
            elif active and self.mode in ("guess", "feedback"):
                word, marks = self.word, self.marks
            else:
                word, marks = "", "?????"
            y = first + row * step
            self.put(y, 1, ("›" if active else " ") + f" {row + 1}", self.color["accent" if active else "dim"])
            for col, mark in enumerate(marks):
                char = word[col].upper() if col < len(word) else "·"
                symbol = MARKS[int(mark)] if mark != "?" else " "
                focus = active and ((self.mode == "feedback" and col == self.tile)
                                    or (self.mode == "guess" and col == min(len(self.word), 4)))
                attr = self.color[mark]
                if focus:
                    attr |= curses.A_UNDERLINE | curses.A_BOLD
                label = f"[{char}{symbol}]" if focus else f" {char}{symbol} "
                self.put(y, 6 + col * 5, label, attr, ("tile", col) if active else None)
        self.draw_controls()

    def draw_controls(self):
        bottom = self.height
        if self.overlay == "reset":
            prompt = "Start a new puzzle?  Enter resets · Esc cancels"
            actions = [("Enter Reset", 10), ("Esc Cancel", 27)]
        elif self.mode == "guess":
            prompt = "Type the five-letter word you played."
            actions = [("Enter Use word", 10), ("Esc Cancel", 27)]
        elif self.mode == "feedback":
            prompt = f"Mark tile {self.tile + 1}   0 absent (-)   1 misplaced (~)   2 correct (+)"
            actions = [("Enter Apply", 10), ("a Fill gray", ord("a")), ("Esc Back", 27)]
        elif self.finished:
            won = self.session.history[-1][1] == "22222"
            prompt = "Puzzle solved." if won else "No turns left. Undo a row or start again."
            actions = [("r New puzzle", ord("r")), ("u Undo", ord("u")), ("/ Answers", ord("/"))]
        else:
            prompt = ("This probe can narrow the list but cannot be the answer." if self.is_probe
                      else "Play the suggested word in Wordle, then enter its colors.")
            actions = [("Enter Use guess", 10), ("g Type guess", ord("g")), ("/ Answers", ord("/"))]
            if self.session.history:
                actions += [("u Undo", ord("u")), ("r Reset", ord("r"))]
        # Leave the last six-row board visible on short terminals.
        if bottom >= 16:
            self.put(bottom - 4, 0, "─" * self.width, self.color["dim"])
        message_y = bottom - 3
        if self.mode == "feedback" and self.width < 59:
            prompt = "0 gray (-)   1 yellow (~)   2 green (+)"
        self.wrap(message_y, 1, self.message or prompt, self.width - 2, 2,
                  self.color["error"] if self.message else curses.A_NORMAL)
        x = 1
        for label, key in actions:
            if x + len(label) >= self.width:
                break
            self.put(bottom - 1, x, label, self.color["accent"] | curses.A_BOLD, key)
            x += len(label) + 3

    def draw_help(self):
        self.put(3, 1, "HOW TO USE THE SOLVER", self.color["accent"] | curses.A_BOLD)
        y = 5 - self.help_scroll
        for label, body in HELP:
            lines = textwrap.wrap(body, self.width - 18)
            for i, line in enumerate(lines):
                if 5 <= y < self.height - 2:
                    if i == 0:
                        self.put(y, 1, label, curses.A_BOLD)
                    self.put(y, 16, line)
                y += 1
            y += 1
        self.help_limit = max(0, y + self.help_scroll - self.height + 2)
        self.put(self.height - 1, 1, "Esc Back", self.color["accent"], 27)
        if self.help_limit:
            self.put(self.height - 1, 13, "↑ ↓ Scroll", self.color["dim"])

    def draw_answers(self):
        label = "MATCHING TILES" if self.mode == "feedback" else "POSSIBLE ANSWERS"
        self.put(2, 1, f"{label}    {len(self.matches):,}", self.color["accent"] | curses.A_BOLD)
        self.put(4, 1, "Filter  " + self.query.upper() + "▏", curses.A_BOLD)
        rows = self.height - 9
        self.columns = min(8, (self.width - 2) // 10)
        self.page_size = rows * self.columns
        first = self.selection // self.page_size * self.page_size
        for i, word in enumerate(self.matches[first:first + self.page_size], first):
            y, col = divmod(i - first, self.columns)
            self.put(6 + y, 1 + 10 * col, " " + word.upper() + " ",
                     curses.A_REVERSE if i == self.selection else curses.A_NORMAL, ("word", i))
        if not self.matches:
            self.put(6, 1, "No matching answers.", self.color["dim"])
        else:
            self.put(self.height - 3, 1,
                     f"{self.selection + 1:,} of {len(self.matches):,}    PgUp / PgDn", self.color["dim"])
        self.put(self.height - 1, 1, "Esc Back", self.color["accent"], 27)
        if self.matches and self.mode != "feedback" and not self.finished:
            self.put(self.height - 1, 13, "Enter Use answer", self.color["accent"], 10)

    def begin_feedback(self, word):
        try:
            self.session.validate_guess(word)
        except ValueError as exc:
            self.message = str(exc)
            return
        self.word, self.mode, self.overlay = word, "feedback", None
        self.marks, self.tile = ["?"] * 5, 0
        self.patterns = [(w, feedback(word, w)) for w in self.session.candidates]
        self.draft_candidates = self.session.candidates

    def mouse(self):
        try:
            _, x, y, _, event = curses.getmouse()
        except curses.error:
            return
        if event & getattr(curses, "BUTTON4_PRESSED", 0):
            return curses.KEY_UP
        if event & getattr(curses, "BUTTON5_PRESSED", 0):
            return curses.KEY_DOWN
        if event & (curses.BUTTON1_CLICKED | curses.BUTTON1_DOUBLE_CLICKED | curses.BUTTON1_PRESSED):
            for line, start, end, action in reversed(self.hits):
                if line == y and start <= x - self.left < end:
                    return action

    def handle(self, key):
        if key == curses.KEY_RESIZE:
            return True
        if self.too_small:
            return key not in (27, ord("q"))
        if key == curses.KEY_MOUSE:
            key = self.mouse()
        if key is None:
            return True
        self.message = ""
        if self.overlay == "help":
            if key in (27, ord("?"), ord("q"), 10, 13):
                self.overlay = None
            elif key in (curses.KEY_DOWN, curses.KEY_UP):
                self.help_scroll = min(self.help_limit, max(0, self.help_scroll + (1 if key == curses.KEY_DOWN else -1)))
        elif self.overlay == "reset":
            if key in ENTER or key in (ord("y"), ord("Y")):
                self.session.reset()
                self.mode, self.overlay = "board", None
            elif key in (27, ord("n"), ord("q")):
                self.overlay = None
        elif self.overlay == "answers":
            self.answer_key(key)
        elif key == ord("?"):
            self.overlay, self.help_scroll = "help", 0
        elif key in (ord("/"), 9):
            self.overlay, self.query, self.selection = "answers", "", 0
            self.matches = sorted(self.visible_answers)
        elif self.mode == "guess":
            if key == 27:
                self.mode = "board"
            elif key in BACKSPACE:
                self.word = self.word[:-1]
            elif key in ENTER:
                self.begin_feedback(self.word)
            elif isinstance(key, int) and 0 <= key < 128 and chr(key) in string.ascii_letters and len(self.word) < 5:
                self.word += chr(key).lower()
        elif self.mode == "feedback":
            previous = tuple(self.marks)
            self.feedback_key(key)
            if self.mode == "feedback" and tuple(self.marks) != previous:
                colored = [(i, mark) for i, mark in enumerate(self.marks) if mark != "?"]
                self.draft_candidates = [word for word, pattern in self.patterns
                                         if all(pattern[i] == mark for i, mark in colored)]
        elif key in (ord("q"), 27):
            return False
        elif key == ord("u"):
            self.session.undo()
        elif key == ord("r") and self.session.history:
            self.overlay = "reset"
        elif not self.finished:
            if key == ord("g") or (isinstance(key, tuple) and key[0] == "tile"):
                self.mode, self.word, self.marks = "guess", "", ["?"] * 5
            elif key in ENTER:
                if self.session.recommendation:
                    self.begin_feedback(self.session.recommendation)
                else:
                    self.message = "Searching. Press g to enter your own guess."
        return True

    def feedback_key(self, key):
        if key == 27:
            self.mode = "guess"
            self.marks = ["?"] * 5
        elif key in (curses.KEY_LEFT, curses.KEY_RIGHT):
            self.tile = (self.tile + (1 if key == curses.KEY_RIGHT else -1)) % 5
        elif key == ord(" ") or isinstance(key, tuple) and key[0] == "tile":
            if isinstance(key, tuple):
                self.tile = key[1]
            old = self.marks[self.tile]
            self.marks[self.tile] = str((int(old) + 1) % 3) if old != "?" else "0"
        elif key in map(ord, "012bygBYG"):
            self.marks[self.tile] = {"b": "0", "y": "1", "g": "2"}.get(chr(key).lower(), chr(key))
            self.tile = min(4, self.tile + 1)
        elif key == ord("a"):
            self.marks = ["0" if m == "?" else m for m in self.marks]
        elif key in BACKSPACE:
            if self.marks[self.tile] == "?":
                self.tile = max(0, self.tile - 1)
            self.marks[self.tile] = "?"
        elif key in ENTER:
            if "?" in self.marks:
                self.tile = self.marks.index("?")
                self.message = "Mark all five tiles, or press a to fill blanks with gray."
                return
            try:
                self.session.submit(self.word, "".join(self.marks))
            except ValueError as exc:
                self.message = str(exc)
            else:
                self.mode = "board"

    def answer_key(self, key):
        if key == 27:
            self.overlay = None
        elif isinstance(key, tuple) and key[0] == "word":
            if self.selection == key[1] and self.mode != "feedback" and not self.finished:
                self.begin_feedback(self.matches[self.selection])
            else:
                self.selection = key[1]
        elif key in ENTER:
            if self.matches and self.mode != "feedback" and not self.finished:
                self.begin_feedback(self.matches[self.selection])
        elif key in BACKSPACE or isinstance(key, int) and 0 <= key < 128 and chr(key) in string.ascii_letters:
            self.query = self.query[:-1] if key in BACKSPACE else (self.query + chr(key).lower())[:5]
            self.matches = sorted(w for w in self.visible_answers if self.query in w)
            self.selection = 0
        else:
            moves = {curses.KEY_LEFT: -1, curses.KEY_RIGHT: 1, curses.KEY_UP: -self.columns,
                     curses.KEY_DOWN: self.columns, curses.KEY_NPAGE: self.page_size, curses.KEY_PPAGE: -self.page_size}
            self.selection = max(0, min(len(self.matches) - 1, self.selection + moves.get(key, 0)))


def run(session):
    def main(window):
        try:
            curses.curs_set(0)
        except curses.error:
            pass
        if hasattr(curses, "set_escdelay"):
            curses.set_escdelay(30)
        curses.mousemask(curses.ALL_MOUSE_EVENTS)
        window.keypad(True)
        window.timeout(100)
        screen = Screen(window, session)
        screen.draw()
        while True:
            key = window.getch()
            if key != -1 and not screen.handle(key):
                break
            if session.poll() or key != -1:
                screen.draw()
    curses.wrapper(main)


def main(argv=None):
    parser = argparse.ArgumentParser(description="Suggest guesses that match all submitted Wordle clues.")
    parser.add_argument("--allow-probes", action="store_true",
                        help="also suggest words that narrow the list but cannot be the answer")
    args = parser.parse_args(argv)
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        sys.exit("Run make play in an interactive terminal.")
    session = Session(allow_probes=args.allow_probes)
    try:
        run(session)
    except KeyboardInterrupt:
        pass
    except curses.error as error:
        sys.exit(f"Terminal display unavailable ({error}). Check your TERM setting.")
    finally:
        session.close()


if __name__ == "__main__":
    main()
