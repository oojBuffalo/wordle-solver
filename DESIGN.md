---
name: Wordle Solver
description: An offline Wordle solver that speaks Wordle's own tile language on a flat board, driven from one Liquid Glass control dock.
colors:
  correct: "#5A9A54"
  correct-dark: "#538D4E"
  misplaced: "#C9B458"
  misplaced-dark: "#B59F3B"
  absent: "#787C7E"
  absent-dark: "#3A3A3C"
  absent-on-card: "#787C7E"
  tile-ink-on-yellow: "#1A1A1A"
  tile-ink: "#FFFFFF"
  ink: "#000000"
  ink-dark: "#FFFFFF"
  ground: "#FFFFFF"
  ground-dark: "#000000"
  secondary-label: "rgba(60, 60, 67, 0.6)"
  secondary-label-dark: "rgba(235, 235, 245, 0.6)"
  tile-border: "#D3D6DA"
  tile-border-dark: "#3A3A3C"
  tile-border-typed: "#878A8C"
  tile-border-typed-dark: "#565758"
  problem: "#C4271C"
  problem-dark: "#FF6961"
typography:
  display:
    fontFamily: "SF Pro Display, -apple-system, system-ui, sans-serif"
    fontSize: "46px"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "0.08em"
  key-label:
    fontFamily: "SF Pro Display, -apple-system, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 700
    lineHeight: 1.25
  headline:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 600
    lineHeight: 1.29
    fontFeature: "\"tnum\" 1"
  body:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 400
    lineHeight: 1.29
  word:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 700
    lineHeight: 1.29
    letterSpacing: "2px"
  subheadline:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: 1.33
  label:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: 1.38
    fontFeature: "\"tnum\" 1"
  tile-letter:
    fontFamily: "SF Pro Display, -apple-system, system-ui, sans-serif"
    fontSize: "30px"
    fontWeight: 700
    lineHeight: 1
rounded:
  tile: "0px"
  key: "6px" # flat keys only (strategy tree filter)
  capsule: "9999px"
spacing:
  chip-gap: "2px"
  tile-gap: "6px"
  key-gap: "8px"
  dock-container-spacing: "8px"
  dock-gap: "10px"
  column: "16px"
  dock-inset: "16px"
  gutter: "20px"
components:
  tile-empty:
    backgroundColor: "transparent"
    rounded: "{rounded.tile}"
    size: "52px"
  tile-placeholder:
    textColor: "{colors.secondary-label}"
    rounded: "{rounded.tile}"
    size: "52px"
  tile-correct:
    backgroundColor: "{colors.correct}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.tile-letter}"
    rounded: "{rounded.tile}"
    size: "52px"
  tile-misplaced:
    backgroundColor: "{colors.misplaced}"
    textColor: "{colors.tile-ink-on-yellow}"
    typography: "{typography.tile-letter}"
    rounded: "{rounded.tile}"
    size: "52px"
  tile-absent:
    backgroundColor: "{colors.absent}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.tile-letter}"
    rounded: "{rounded.tile}"
    size: "52px"
  # Dock paint keys: regular glass tinted with the color; exact solid fill under Reduce Transparency or Increase Contrast.
  paint-key-correct:
    backgroundColor: "{colors.correct}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.key-label}"
    rounded: "{rounded.capsule}"
    height: "54px"
  paint-key-misplaced:
    backgroundColor: "{colors.misplaced}"
    textColor: "{colors.tile-ink-on-yellow}"
    typography: "{typography.key-label}"
    rounded: "{rounded.capsule}"
    height: "54px"
  paint-key-absent:
    backgroundColor: "{colors.absent}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.key-label}"
    rounded: "{rounded.capsule}"
    height: "54px"
  # Flat keys inside the strategy tree's list rows; never glass.
  paint-key-flat:
    backgroundColor: "{colors.correct}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.key-label}"
    rounded: "{rounded.key}"
    height: "40px"
  # Dock primary capsule, status states: untinted regular glass, primary-color text.
  dock-primary:
    textColor: "{colors.ink}"
    typography: "{typography.subheadline}"
    rounded: "{rounded.capsule}"
    padding: "0 16px"
    height: "52px"
  dock-primary-problem:
    textColor: "{colors.problem}"
    typography: "{typography.subheadline}"
    rounded: "{rounded.capsule}"
    padding: "0 16px"
    height: "52px"
  # Committing states (Submit, New puzzle): glass tinted with ink, label pinned to the ground color.
  dock-primary-commit:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.ground}"
    typography: "{typography.headline}"
    rounded: "{rounded.capsule}"
    padding: "0 16px"
    height: "52px"
  dock-revert:
    textColor: "{colors.ink}"
    typography: "{typography.subheadline}"
    rounded: "{rounded.capsule}"
    padding: "0 16px"
    height: "52px"
  dock-circle:
    textColor: "{colors.ink}"
    rounded: "{rounded.capsule}"
    size: "52px"
  pattern-chip:
    rounded: "{rounded.tile}"
    size: "14px"
---

# Design System: Wordle Solver

## Overview

**Creative North Star: "The Board Is the Interface"**

The app is the Wordle category standard played straight, held to NYT Games polish, on iOS 26's Liquid Glass. The Solver has two layers. The content layer is the board: the next word set huge and heavy, the live count and the honest certainty claim, and a 6×5 grid of flat square tiles whose open row already holds its letters and takes a typed word in place when the player played something else. None of it is glass. The control layer is one dock that floats in the thumb zone above the system glass tab bar: three paint keys tinted with Wordle's own colors, and under them one wide capsule that reads out the turn ("Paint 3 more") and on the fifth paint fills with ink and reads "Submit". Everything that is not this turn's job (undo, strategy tree, options) is a system glass toolbar button.

Density is low on the Solver tab (one centered column, one job per turn) and native-normal everywhere else (inset grouped lists under system glass bars). The shell is monochrome by doctrine: the app tint is `.primary`, so toolbar glyphs, tab selection and the committing capsule render in ink, never in an accent hue. Against that quiet shell the only color on screen is Wordle's feedback language: green, yellow and gray on tiles, keys and pattern chips.

This system replaced an earlier cream, serif and terracotta look, and then its own flat ink-capsule painter; nothing of either should return.

**Key Characteristics:**
- Ink on white (white on black in dark mode); no brand accent anywhere in the chrome.
- Feedback colors appear only where they mean feedback: tiles, paint keys, pattern chips.
- Flat square tiles with 2pt borders; the selected tile takes a 3pt ink border.
- Glass is the control layer only: system chrome, the Solver dock and the tree's bottom Submit.
- One ink-tinted glass capsule per screen for the committing action; status lives inside it.
- SF Pro only, heavy for the word, bold for letters and keys, semibold for actions.
- Native lists, menus, alerts, sheets and tabs carry every secondary task.

## Colors

A monochrome system shell with Wordle's three feedback colors as the only hues; every color has a light and a dark value resolved through the trait collection.

### Primary
- **Ink** (`ink` / `ink-dark`): The system primary label. Headline word, letters on unpainted tiles, dock status text, the tint of the committing glass capsule (Submit, New puzzle, Submit colors for PLATE), the selected tile's border, the app-wide tint (toolbar glyphs, tab selection).

### Feedback (the tile language)
- **Wordle Green** (`correct` / `correct-dark`): Right letter, right spot. The light value is deepened from Wordle's stock green so white letters hold at least 3:1.
- **Wordle Yellow** (`misplaced` / `misplaced-dark`): In the word, wrong spot. Too light for white letters, so it always carries near-black ink (`tile-ink-on-yellow`).
- **Wordle Gray** (`absent` / `absent-dark`): Not in the word. In dark mode it is the same charcoal as an empty tile's border, as in Wordle itself.
- **Card Gray** (`absent-on-card`): Gray marks on a raised list or sheet card (strategy tree, play details, the help legend) keep the light gray in both modes, because the dark charcoal nearly vanishes on a dark card.

### Neutral
- **Ground** (`ground` / `ground-dark`): System background behind the board, and the pinned label color on the ink capsule (vibrancy is never trusted on an ink tint).
- **Secondary Label** (`secondary-label`): Status claims (Optimal · avg · max), the struck-through old count, the nav subtitle, list metadata. Never on glass.
- **Empty Tile Border** (`tile-border`): 2pt border of an empty, letterless tile. Under Increase Contrast it takes the typed-border value so the empty grid stays visible.
- **Typed Tile Border** (`tile-border-typed`): 2pt border of an unpainted tile that holds a letter.
- **Problem Red** (`problem` / `problem-dark`): Errors only ("No answer fits these colors" in the dock, the zero count line, invalid filters, archive notices). Darker than system red in light mode and lighter in dark so it holds 4.5:1 on regular glass.

### Named Rules
**The Tile Language Rule.** Green, yellow and gray mean Wordle feedback and nothing else. They never decorate, never mark success or selection in the chrome, and never appear on a surface that is not a tile, a paint key or a pattern chip. Paint keys may be tinted glass; under Reduce Transparency or Increase Contrast they are exact solid fills.

**The Ink Tint Rule.** The app tint is the primary label color. No accent hue for toolbar items, tabs or prominent buttons; interactivity reads from SF Symbols, glass and weight.

**The Ink-On-Yellow Rule.** Yellow surfaces carry near-black letters; green and gray carry white. A new feedback surface follows the same pairing.

## Typography

**Display Font:** SF Pro (system font, `.heavy`)
**Body Font:** SF Pro (system text styles)

**Character:** One family, weights doing all the work. The suggested word is set heavy and widely tracked like a game title; everything else uses Dynamic Type text styles so the shell scales with the system.

### Hierarchy
- **Display** (heavy, 46pt scaled relative to Large Title, tracking 0.08em, single line, shrinks to 50%): The next suggested word, or the solved word, at the top of the Solver tab. Uppercase.
- **Tile letter** (bold, 58% of the tile's width, shrinks to 30%): Letters inside tiles; the size follows the tile so iPad's bigger board keeps phone proportions. The token value shown is the phone tile.
- **Key label** (Title 3 bold, 20pt, shrinks to 75%): The color name on every paint key, glass or flat. Bold 20pt is large text, which white on gray and green needs to pass contrast. Dock keys inset the label 10pt from the capsule ends and cap it at xxx-Large (26pt, never below 19.5pt).
- **Headline** (semibold to bold, 17pt, tabular figures): The live count line ("12 → 9 answers fit"), the committing capsule (Submit, New puzzle, Submit colors for PLATE), list row titles in the tree.
- **Word** (bold, 17pt body, tracking 2pt, uppercase): A word as a list row: possible answers, daily history, dictionary.
- **Body** (regular, 17pt): List and help prose.
- **Subheadline** (regular 15pt; semibold on glass): Certainty claim and finished text on the board; dock status ("Paint each tile to match Wordle", "Paint 2 more", "Finding the best word…", problems) and the revert capsule in semibold.
- **Label** (footnote / caption, 12–13pt, tabular figures where numeric): Frequencies, dates, counts in list rows, the archive notice.

### Named Rules
**The One Family Rule.** SF Pro only, through system text styles wherever a role allows it. No second typeface, no serif, no custom display face.

**The Uppercase Word Rule.** Any word the solver plays or lists is uppercase and tracked (0.08em display, 1–2pt in rows). Sentences and labels stay sentence case.

**The Primary-On-Glass Rule.** Text on glass is primary ink, problem red, or the pinned ground color on ink; never secondary label, and never on clear glass.

## Layout

The Solver tab is one centered scrolling column: 20pt side gutters, 16pt between the header (notice and headline) and the grid, 6pt above and 16pt below, capped at 440pt wide on iPhone and 560pt on iPad. On iPad the column is also centered vertically. The grid is six rows of five square tiles with 6pt gaps. Tile side fits the visible viewport: it is computed from the measured height between the bars minus the header, floored at 40pt and capped at 52pt on iPhone and 78pt on iPad, so headline, six rows and dock fit one screen on an iPhone 11 or 17 Pro. Open-row tiles keep a 44pt hit area when they shrink. The board scrolls only when it truly overflows (accessibility type sizes), and then the open row auto-scrolls clear of the dock after each Submit.

The dock lives in a bottom safe-area bar above the floating tab bar, inset 16pt at the sides and 8pt top and bottom, at the column's maximum width. Row one is the three paint keys (54pt, 10pt gaps); row two is the primary capsule (flexible, 52pt), an optional revert capsule and the 52pt circle, 10pt apart. The whole dock is about 130pt tall and nothing in it moves while painting; when the puzzle ends the keys leave and it contracts to one row. Its type is capped at Accessibility 2, and the paint keys' at xxx-Large so their labels stay off the capsule rims. While typing, tile size is frozen at its resting value and the board scrolls the open row above the one-row dock. At accessibility sizes the revert capsule takes a full-width row of its own above the status row, and the circle's glyph stops scaling at xx-Large so it keeps its inset in the fixed 52pt circle.

Every other screen is a native inset grouped list; the strategy tree uses compact section spacing and pins "Submit colors for PLATE" in its own bottom safe-area bar (20pt sides). Rows of read-only tiles inside lists are 40–48pt per tile. Dock targets are at least 52pt; every other tappable target is at least 44pt.

## Elevation & Depth

Two layers. Content is flat and opaque on the system ground: tiles, the headline, counts and claims, pattern chips and every list row. Controls float on Liquid Glass: system bars, toolbar buttons, menus, alerts, the tab bar, search fields, partial-detent sheets, close and confirm buttons, the Solver dock, and the tree's bottom Submit. The app draws no shadows, gradients or blurs of its own; all translucency is the system's glass material, applied with `glassEffect` to the control itself (never inside a button's label, where interactive glass swallows the tap). The dock's glass shapes share one container with 8pt merge spacing under 10pt gaps, so they stay distinct at rest and blend only in flight. The dock fades out while any sheet is up.

Under Reduce Transparency or Increase Contrast the control layer turns solid: paint keys and the primary capsule drop glass for exact fills with a separator rim and the shared press feedback: tile colors on the keys, ink on the committing capsule, the secondary system background on the status capsule.

### Named Rules
**The Glass Layer Rule.** Glass is the control layer only: system bars, toolbar items, menus, alerts, partial sheets, the Solver dock, the tree's bottom Submit. Content (tiles, words, numbers, list rows) is never glass. No glass inside a ScrollView or List. No glass on glass. No app-drawn shadows or blurs.

## Shapes

Three shapes, each with one meaning. Tiles and pattern chips are hard squares (0 radius): they are the Wordle board. Controls on glass are capsules, and the dock's single-glyph button is a circle. The strategy tree's flat filter keys are gently rounded rectangles (6pt) so they read as keys, not tiles, inside list rows. Borders are 2pt on tiles (3pt when selected); solid-mode keys carry a hairline separator rim; nothing else has a border.

## Components

### Tile
The signature element: flat, square, letter centered.
- **Empty:** transparent, 2pt `tile-border`.
- **Typed (unpainted):** transparent, 2pt `tile-border-typed`, ink letter.
- **Selected:** 3pt ink border, painted or not; animates over 0.15s. Tapping the selected tile again cycles its color, starting at Gray.
- **Insertion point:** while typing, the 3pt ink border marks the slot the next letter fills. It moves left to right, is static and never blinks.
- **Placeholder:** a word about to be replaced. Letters in secondary label on empty borders, with the insertion point on the first tile, until the first key: a letter replaces the whole word, Delete keeps all but its last letter (CRANE → CRAN).
- **Trim mark:** on a placeholder, the last letter (the one Delete removes) takes a dashed 2pt typed border (4pt dash, 3pt gap).
- **Rejected word:** the row shakes once (6pt, 0.3s, settling) with an error haptic and keeps its letters; Reduce Motion keeps the haptic and drops the shake. Taps on the typing row do nothing: they never select or paint.
- **Painted:** filled with the feedback color, no border, letter in its paired ink.
- **Paint transition:** a quarter flip on the X axis (to 70° in 0.09s, back in 0.16s) as each color lands; Reduce Motion replaces it with a 0.2s cross-fade.
- **Differentiate Without Color:** a bold SF Symbol (22% of the tile, at least 8pt) in the bottom-trailing corner (minus, arrows, checkmark); the letter shifts up-left to clear it.
- Tiles are always `accessibilityHidden`; the row or the tile button carries the spoken label.

### Paint Keys
Gray / Yellow / Green, in that order, equal width, labeled with the color name in Key label type and the paired ink. They are the only way colors get painted, on the board and in the tree; each press paints the selected tile and advances to the next unpainted one.
- **Dock (glass):** capsules, 54pt, 10pt gaps, regular glass tinted with the feedback color and interactive (the glass's own press response is the feedback). While no word is ready they stay in place, disabled at 45% opacity.
- **Solid mode:** under Reduce Transparency or Increase Contrast, exact solid tile fills with a separator rim and the shared press feedback; no glass in the color path.
- **Flat:** 6pt rounded rectangles, 40pt tall, 8pt gaps, inside the strategy tree's filter section; card gray for Gray.
- **Differentiate Without Color:** the mark symbol leads the name, stacking above it when the row is narrow. Names never drop to icons.

### Dock
The Solver's signature control surface, in a bottom safe-area bar.
- **Primary capsule:** flexible width, 52pt, 16pt padding, up to two lines at 80%. Status states sit on untinted regular glass and are static text, not buttons: "Paint each tile to match Wordle", "Paint N more" (numeric countdown), a small spinner with "Finding the best word…" (after a 0.2s debounce), or a problem with a filled triangle in problem red. On the fifth paint the same capsule becomes ink-tinted interactive glass reading "Submit" in the pinned ground color; when the puzzle ends it reads "New puzzle".
- **Revert capsule:** "Use PLATE" on interactive regular glass, subheadline semibold, fitted width that never truncates (the primary capsule gives way); grows out of the circle when a different word was played, and the primary capsule narrows. At accessibility sizes it sits on its own row. It hides while a typed word is rejected, so the problem stays on one line. Switching words keeps painted colors.
- **Circle:** 52pt interactive regular glass with a Title 3 semibold symbol: `keyboard` (Type a word) while playing, `keyboard.chevron.compact.down` (Hide keyboard) while typing, `arrow.uturn.backward` (Undo last guess) when finished; the symbol replaces in place.
- **Typing state:** entered from the circle, the options menu's "Type a word", or a tile's VoiceOver action; opening a sheet or alert, or leaving the tab, cancels it with nothing lost. The paint keys dematerialize, and the dock is one row: the status capsule ("Type the word you played", "Type a new word, or ⌫ to edit" shortened to "Type a new word" where it does not fit, "N more letters", or a problem: "Not an accepted word" / "Not in Classic answers only", cleared by Delete), the revert capsule only when it differs from cancelling, and the circle `keyboard.chevron.compact.down` (Hide keyboard). It rides the system keyboard through the bottom safe-area bar. The keyboard is the system ASCII keyboard with capital keycaps, a Done key, and no autocorrect, predictions or smart punctuation; pasted or dictated text keeps only its letters. Done never discards: on an empty or untouched row it closes, on a partial word it stays open and says what is left. The fifth valid letter commits and the keys return; for 0.4s after the keyboard has gone the dock ignores taps and Return, so a tap aimed at the keyboard's Done key cannot reopen typing, revert or paint.
- **Hardware keyboard:** ⌘K toggles typing, `1` `2` `3` paint, Return submits and Esc cancels. Starting to type with a bare letter on the idle board did not ship: it failed the gate in direct-typing-spec 14.5, because the focusable board was an invisible Full Keyboard Access stop that took focus back after every cancel.
- **Motion:** one smooth 0.35s animation (slight bounce) driven by the dock's state; keys leave with a materialize transition on finish. Reduce Motion: 0.2s ease-in-out and no glass morphs.

### Buttons
- **Primary (ink-tinted glass capsule):** one per screen, the committing action: the dock's Submit / New puzzle, and the strategy tree's full-width "Submit colors for PLATE" (system prominent glass tinted ink, extra-large, headline label pinned to the ground color). The filter sheet's Apply is the system confirm button.
- **Status lives in the primary:** there is no disabled Submit; until the row is complete the capsule says what is left.
- **Secondary actions** are glass circles or toolbar buttons (undo, tree, options, close). The outline capsule and inline text links are retired.
- **Press feedback:** glass controls use interactive glass. Tiles, the count line, flat keys and solid-mode keys use opacity 0.7 and scale 0.97, snappy 0.1s in and 0.22s out; Reduce Motion drops the scale.

### Pattern Chips
Five hard squares (14pt default, 16pt in tree rows) with 2pt gaps showing one feedback pattern without letters. With Differentiate Without Color they grow to at least 20pt and each carries its mark symbol. Used as the leading element of strategy-tree outcome rows.

### Lists
Native inset grouped lists for answers, help, filters, history, dictionary, archive and tree. Words in rows follow the Word style; numbers use tabular figures in secondary label. Possible answers and dictionary use the system search field, always visible. Possible answers and help open at a medium detent and drag to large; filters and the tree open large. Sheets close with the system close (xmark) button and show a drag indicator.

### Navigation
A floating system glass tab bar (Solver, History, Dictionary, My plays) tinted ink, left at the system minimize behavior. The Solver tab uses an inline title ("Guess 2 of 6") with the active word list as subtitle ("Classic", plus " · Filtered"); undo leading, the strategy tree and an `ellipsis` options menu trailing as two separate glass buttons. Secondary features live in that menu and open as sheets; the strategy tree zooms out of its toolbar button.

### Live Count
The headline's status line, flat text: while tiles are painted, the old count is struck through in secondary label, an arrow, then the new count in bold with a numeric content transition ("12 → 9 answers fit ›"). Tapping it opens the possible answers. With nothing matching it reads in problem red, without a chevron, and is not a button. The secondary label shows Optimal (with avg and max), Provisional with a mini spinner, or Estimated. When the player enters a word or starts painting, the headline identifies it as their guess until submission. With exploratory guesses enabled, words outside the remaining answers are labeled on the board and in the tree.

## Do's and Don'ts

### Do:
- **Do** keep the chrome monochrome: tint `.primary`, system background, system labels, system glass.
- **Do** use the paired dynamic value for every color (`correct` / `correct-dark` and so on); never a single static hex.
- **Do** put yellow letters in near-black ink and green or gray letters in white.
- **Do** reuse `Tile`, `PaintKeys` and `PatternChips` wherever feedback appears, so the tile language has one implementation.
- **Do** give each screen at most one ink-tinted glass capsule, and put the reason it is unavailable inside it.
- **Do** apply `glassEffect` to the Button itself, with a matching content shape, never inside its label.
- **Do** switch every app-drawn glass surface to its solid fill under Reduce Transparency or Increase Contrast.
- **Do** take the word in the open row with the system keyboard; validate at the fifth letter and keep the letters on error.
- **Do** honor Reduce Motion (flip becomes cross-fade, no press scale, no glass morphs) and Differentiate Without Color (tile, key and chip symbols).

### Don't:
- **Don't** use green, yellow or gray outside tiles, paint keys and pattern chips, and never as success, warning or accent colors in the chrome.
- **Don't** introduce an accent hue, a second typeface, or the retired cream, serif and terracotta palette.
- **Don't** put glass on content: no glass tiles, headline chips, count or claim backgrounds, and no glass inside a ScrollView or List.
- **Don't** round tiles or chips; only controls are rounded (capsules, the dock circle, 6pt flat keys).
- **Don't** add app-drawn shadows, gradients or blurs, or custom bar, sheet or list backgrounds.
- **Don't** put secondary-label text on glass, or rely on automatic vibrancy for a label on an ink tint.
- **Don't** bring back the outline capsule, inline text links or a disabled Submit.
- **Don't** replace native lists, menus, alerts or tabs with custom cards.
- **Don't** draw a letter keyboard or color any key by game state; word entry uses the system keyboard only.
- **Don't** ask for the word in an alert, sheet or separate field.
- **Don't** copy the NYT Games name, logo or typefaces; only its polish level is the bar.
