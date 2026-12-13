# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
One player (the owner) solving the daily Wordle. Half the time Wordle runs on the same phone and the player switches apps, carrying the five tile colors in memory; half the time Wordle is on another screen beside the phone. The job each turn: report the colors just seen and get the next word, fast.

## Product Purpose
An offline Wordle solver. It reads the feedback from each guess, narrows the possible answers, and recommends the next guess from an exact search engine and a precomputed opening book. Success is fewer guesses per puzzle with the least time spent in the app between turns.

## Positioning
By default every suggestion fits all submitted colors and filters. The classic strategy starts with PLATE (3.554 average, 6 max). Players who enable exploratory guesses can use the unrestricted SALET strategy (3.421 average, 5 max). The live strategy tree shows each feedback outcome and its reply under the same rules as the board.

## Operating Context
- Used once a day, a few seconds per turn, between Wordle moves. Up to six turns per puzzle.
- Feedback is five tiles, each gray, yellow or green. Entering them is the core interaction and must work from memory as well as by looking.
- Custom guesses are allowed: the player may play a word other than the suggestion.
- Classic, Classic answers only and All accepted words support filters by recent daily answers and word frequency.

## Capabilities and Constraints
- SwiftUI, iOS 26+ (Liquid Glass), iPhone and iPad. All solving runs on device (C++ engine via Objective-C++ bridge).
- Current features: solver board, tile-color entry, custom guess typed into the open row with the system keyboard (checked against the active word list at the fifth letter), undo, new puzzle, possible-answers list, strategy tree, dictionary and filters, help; tabs for History (official daily answers), Dictionary (word frequencies) and My plays (archive). The user has placed no feature off-limits for redesign; function is preserved, form is open.
- Searches stream: a provisional word can appear before the exact search proves it.

## Brand Commitments
- Standing preference (chosen 2026-11-22 over three rolled directions): the category standard, played straight. A clean native iOS utility that speaks Wordle's own tile language: flat square tiles, green / yellow / gray feedback, bold sans letters.
- Craft bar: the NYT Games app. Its polish level is the target; its name, logo and typefaces are not to be copied.

## Evidence on Hand
- Opening book and dictionaries in `ios/WordleSolver` resources and `data/`; daily answer history since 2021-06-19; SUBTLEX-US frequencies.
- No testimonials, users beyond the owner, or published metrics. Do not invent any.

## Product Principles
1. The next word is the answer; everything else is one tap away.
2. Entering colors should take five taps, not a form.
3. Show the solver's certainty honestly: Optimal, Provisional and Estimated are different claims.
4. Every number shown (answers left, average, max) is true for the current position.

## Accessibility & Inclusion
Tile state never relies on color alone: every tile carries a VoiceOver label, and with Differentiate Without Color on, marks also show a symbol. Letters on tiles meet 3:1 contrast (yellow tiles carry dark letters). Dynamic Type through accessibility sizes, Reduce Motion honored.
