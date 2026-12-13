# Wordle Solver

## Run on iPhone or iPad

Open [WordleSolver.xcodeproj](ios/WordleSolver.xcodeproj) in Xcode 26 or later. Select the **WordleSolver** scheme and an iOS 26+ simulator, then press **⌘R**. To run on your own device, select it as the destination and choose your development team under **Signing & Capabilities**.

Play the suggested word in Wordle, then paint the same five colors with the Gray, Yellow and Green keys and tap **Submit**. If you played another word, tap the keyboard button (or press ⌘K on a hardware keyboard) and type it straight into the open row. The count of possible answers falls as you paint. Undo, the strategy tree and the options menu sit in the navigation bar. The opening book, dictionaries and exact search engine run entirely on the device.

**History** shows official daily answers, searchable by word, date, or puzzle number. Today's answer is hidden until you reveal it. The app bundles history from June 19, 2021, checks for missing dates when opened and at the change of day, and requests a daily background refresh. iOS controls when background refresh runs. Pull down in History to retry an update. Downloaded answers stay available offline.

**Dictionary & filters** lets you choose Classic, Classic answers only, or All accepted words. You can include or exclude answers used in the previous N calendar days, weeks, or months and set inclusive minimum and maximum frequencies in occurrences per million words. The lookback ends the day before the play started. Larger custom positions may show an **Estimated** suggestion while smaller positions use the exact solver.

Every suggestion matches all submitted colors and answer filters by default. This includes the exact number of repeated letters when you see a mix of gray and colored copies. You can always record a different guess from your selected dictionary. Switch on **Allow exploratory guesses** to let the solver test letters with words that cannot be the answer. The board and strategy tree label these guesses. Leave it off for Hard Mode.

**Dictionary** lists the answers that pass your filters before any guesses, with both SUBTLEX-US frequency and title coverage. Search or sort by frequency or alphabetically. To see only the answers that also fit your tiles, tap the answer count on the board. [Frequency data and attribution](data/README.md#five-letter-word-frequency)

**My plays** saves submitted guesses and tile colors on the device, along with timestamps, candidate counts, dictionary settings, and outcomes. Reopening the app resumes the current board. Undo corrects the saved row, and starting a new puzzle keeps the previous play in the archive.

Press **⌘U** in Xcode to run the iOS solver tests.

## Run in a terminal

Run `make play` in a macOS or Linux terminal. The first run builds the search engine. You need Python 3.9+ with curses, Make and a C++17 compiler. The dictionaries and opening strategy are included for offline play.

To allow exploratory guesses, run `make` and then `python3 -B ui.py --allow-probes`.

## Play alongside Wordle

1. Play the suggested word in your puzzle and press **Enter** here. If you played a different word, press **g**, type it and press **Enter**.
2. Copy the five tiles using **0** for gray, **1** for yellow and **2** for green. You can also click a tile to cycle its color. Press **Enter** to apply.
3. The board shows the remaining answers and the next guess. Press **/** to browse or filter answers, **u** to undo a row, **r** to start over or **?** for the controls.

## What the solver optimizes

The classic dictionary contains 12,972 accepted guesses and 2,315 equally likely original answers. The solver maximizes the chance of solving within six turns, then minimizes the expected number of guesses used. A missed answer consumes all remaining turns. The displayed average and maximum count from the next guess, including the guess that solves the puzzle.

With suggestions restricted to remaining answers, the optimal classic opener is **PLATE**. The solver uses 8,227 guesses across all 2,315 answers, averaging **3.554** and solving every answer in at most six guesses.

With exploratory guesses enabled, the unrestricted classic opener is **SALET**. Its strategy uses 7,920 guesses, averaging **3.421** with a maximum of five. That total matches the published lower bound for unrestricted guesses. [Optimality proof, section 5](https://arxiv.org/pdf/2305.09111) · [Strategies and dictionary provenance](data/README.md)

After a custom guess the solver reuses an optimal continuation when the remaining answers match a known branch and enough turns remain. Otherwise it searches the legal guesses and their feedback branches in the background. **Provisional** marks a playable suggestion while that search runs. **Optimal** means the result is proven for the current position. A position with many remaining answers can take longer. If a win is no longer guaranteed, the solver displays how many possible answers its policy can still solve.

Run `make test` to replay both strategies across the dictionary and check feedback, live search and input handling.

[Daily Wordle answers by date (CSV)](data/history.csv) · [Archive sources and coverage](data/README.md#daily-answer-history)

[Five-letter word frequencies (CSV)](data/word_frequencies.csv) · [Corpus, measures and historical check](data/README.md#five-letter-word-frequency)
