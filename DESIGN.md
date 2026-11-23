---
name: Wordle Solver
description: An offline Wordle solver that speaks Wordle's own tile language inside a plain native iOS shell.
colors:
  correct: "#5A9A54"
  correct-dark: "#538D4E"
  misplaced: "#C9B458"
  misplaced-dark: "#B59F3B"
  absent: "#787C7E"
  absent-dark: "#3A3A3C"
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
  disabled-fill: "rgba(118, 118, 128, 0.12)"
  disabled-fill-dark: "rgba(118, 118, 128, 0.24)"
  problem: "#FF3B30"
  problem-dark: "#FF453A"
typography:
  display:
    fontFamily: "SF Pro Display, -apple-system, system-ui, sans-serif"
    fontSize: "46px"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "0.08em"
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
  key: "6px"
  capsule: "9999px"
spacing:
  chip-gap: "2px"
  tile-gap: "6px"
  key-gap: "8px"
  painter: "16px"
  column: "18px"
  gutter: "20px"
  column-end: "24px"
components:
  tile-empty:
    backgroundColor: "transparent"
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
  paint-key-correct:
    backgroundColor: "{colors.correct}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.headline}"
    rounded: "{rounded.key}"
    height: "54px"
  paint-key-misplaced:
    backgroundColor: "{colors.misplaced}"
    textColor: "{colors.tile-ink-on-yellow}"
    typography: "{typography.headline}"
    rounded: "{rounded.key}"
    height: "54px"
  paint-key-absent:
    backgroundColor: "{colors.absent}"
    textColor: "{colors.tile-ink}"
    typography: "{typography.headline}"
    rounded: "{rounded.key}"
    height: "54px"
  button-primary:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.ground}"
    typography: "{typography.headline}"
    rounded: "{rounded.capsule}"
    padding: "0 20px"
    height: "50px"
  button-primary-disabled:
    backgroundColor: "{colors.disabled-fill}"
    textColor: "{colors.secondary-label}"
    rounded: "{rounded.capsule}"
    height: "50px"
  button-secondary:
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    typography: "{typography.subheadline}"
    rounded: "{rounded.capsule}"
    padding: "0 16px"
    height: "44px"
  pattern-chip:
    rounded: "{rounded.tile}"
    size: "14px"
---

# Design System: Wordle Solver

## Overview

**Creative North Star: "The Board Is the Interface"**

The app is the Wordle category standard played straight, held to NYT Games polish. Everything that is not the board is plain iOS: system white or black grounds, system labels, SF Pro, inline navigation bars, native menus, alerts, sheets, searchable lists and a floating tab bar. Against that quiet shell the only color on screen is Wordle's own feedback language: green, yellow and gray on flat square tiles. The next word is set huge and heavy above a 6×5 grid; the open row already holds its letters, and the player paints them in place with three keys that wear the same colors.

Density is low on the Solver tab (one centered column, one job per turn) and native-normal everywhere else (inset grouped lists). The shell is monochrome by doctrine: the app tint is `.primary`, so links, toolbar icons and tab selection render in ink, never in an accent hue. Depth comes from the system (sheets, menus, the tab bar's material), never from the app's own surfaces.

This system replaced an earlier cream, serif and terracotta look; nothing of it remains and nothing of it should return.

**Key Characteristics:**
- Ink on white (white on black in dark mode); no brand accent anywhere in the chrome.
- Feedback colors appear only where they mean feedback: tiles, paint keys, pattern chips.
- Flat square tiles with 2pt borders; the selected tile takes a 3pt ink border.
- One filled ink capsule per screen for the committing action.
- SF Pro only, heavy for the word, bold for letters, semibold for actions.
- Native lists, menus, alerts, sheets and tabs carry every secondary task.

## Colors

A monochrome system shell with Wordle's three feedback colors as the only hues; every color has a light and a dark value resolved through the trait collection.

### Primary
- **Ink** (`ink` / `ink-dark`): The system primary label. Headline word, letters on unpainted tiles, the filled Submit / New puzzle capsule, the selected tile's border, the app-wide tint (links, toolbar glyphs, tab selection, sheet tint).

### Feedback (the tile language)
- **Wordle Green** (`correct` / `correct-dark`): Right letter, right spot. The light value is deepened from Wordle's stock green so white letters hold at least 3:1.
- **Wordle Yellow** (`misplaced` / `misplaced-dark`): In the word, wrong spot. Too light for white letters, so it always carries near-black ink (`tile-ink-on-yellow`).
- **Wordle Gray** (`absent` / `absent-dark`): Not in the word. In dark mode it is the same charcoal as an empty tile's border, as in Wordle itself.

### Neutral
- **Ground** (`ground` / `ground-dark`): System background behind the board and as the label color on the ink capsule.
- **Secondary Label** (`secondary-label`): Status claims (Optimal · avg · max), painting guidance, the struck-through old count, list metadata.
- **Empty Tile Border** (`tile-border`): 2pt border of an empty, letterless tile.
- **Typed Tile Border** (`tile-border-typed`): 2pt border of an unpainted tile that holds a letter.
- **Disabled Fill** (`disabled-fill`): System tertiary fill behind a disabled primary capsule.
- **Problem Red** (`problem`): System red, only for errors ("No answer fits these colors", invalid filters, archive notices).

### Named Rules
**The Tile Language Rule.** Green, yellow and gray mean Wordle feedback and nothing else. They never decorate, never mark success or selection in the chrome, and never appear on a surface that is not a tile, a paint key or a pattern chip.

**The Ink Tint Rule.** The app tint is the primary label color. No accent hue for links, toolbar items or tabs; interactivity reads from SF Symbols, chevrons and weight.

**The Ink-On-Yellow Rule.** Yellow surfaces carry near-black letters; green and gray carry white. A new feedback surface follows the same pairing.

## Typography

**Display Font:** SF Pro (system font, `.heavy`)
**Body Font:** SF Pro (system text styles)

**Character:** One family, weights doing all the work. The suggested word is set heavy and widely tracked like a game title; everything else uses Dynamic Type text styles so the shell scales with the system.

### Hierarchy
- **Display** (heavy, 46pt scaled relative to Large Title, tracking 0.08em, single line, shrinks to 50%): The next suggested word, or the solved word, at the top of the Solver tab. Uppercase.
- **Tile letter** (bold, 58% of the tile's width, shrinks to 30%): Letters inside tiles; the size follows the tile so iPad's bigger board keeps phone proportions. The token value shown is the phone tile.
- **Headline** (semibold to bold, 17pt, tabular figures): The live count line ("12 → 9 answers fit"), the Submit capsule, full-height paint keys, list row titles in the tree.
- **Word** (bold, 17pt body, tracking 2pt, uppercase): A word as a list row: possible answers, daily history, dictionary.
- **Body** (regular, 17pt): List and help prose.
- **Subheadline** (regular 15pt; semibold for actions): Status claim, painting guidance, secondary capsule, text links ("Played a different word").
- **Label** (footnote / caption, 12–13pt, tabular figures where numeric): Frequencies, dates, counts in list rows.

### Named Rules
**The One Family Rule.** SF Pro only, through system text styles wherever a role allows it. No second typeface, no serif, no custom display face.

**The Uppercase Word Rule.** Any word the solver plays or lists is uppercase and tracked (0.08em display, 1–2pt in rows). Sentences and labels stay sentence case.

## Layout

The Solver tab is one centered column: 20pt side gutters, 18pt between headline, grid and painter, 6pt above and 24pt below, capped at 440pt wide on iPhone and 560pt on iPad. On iPad the column is also centered vertically. The grid is six rows of five square tiles with 6pt gaps, sized to the column and capped at 52pt tiles on iPhone (all six rows, the keys and Submit fit one screen) and 78pt on iPad.

Beneath the grid, the painter stacks at 16pt: three equal paint keys (8pt gaps, 54pt tall), a guidance line, the Submit capsule, then a row of text links at 44pt minimum height. Every other screen is a native inset grouped list; the strategy tree uses compact section spacing. Rows of read-only tiles inside lists are capped at 40–48pt per tile.

Every tappable target is at least 44pt; the count line is 34pt high inside a padded hit area.

## Elevation & Depth

Flat. The app draws no shadows, gradients or blurs of its own. Tiles, keys and capsules sit directly on the system background. Depth comes only from system components: the floating tab bar and navigation bar materials, sheets with a visible drag indicator, menus and alerts.

### Named Rules
**The System Depth Rule.** If something needs to float, it is a system sheet, menu or alert. App-drawn surfaces stay flat.

## Shapes

Three shapes, each with one meaning. Tiles and pattern chips are hard squares (0 radius): they are the Wordle board. Paint keys are gently rounded rectangles (6pt) so they read as keys rather than tiles. Actions are capsules: the filled ink capsule for the committing action, a 1pt ink-outline capsule for the step below it. Borders are 2pt on tiles (3pt when selected), 1pt on the secondary capsule, none elsewhere.

## Components

### Tile
The signature element: flat, square, letter centered.
- **Empty:** transparent, 2pt `tile-border`.
- **Typed (unpainted):** transparent, 2pt `tile-border-typed`, ink letter.
- **Selected:** 3pt ink border, painted or not; animates over 0.15s.
- **Painted:** filled with the feedback color, no border, letter in its paired ink.
- **Paint transition:** a quarter flip on the X axis (to 70° in 0.09s, back in 0.16s) as each color lands; Reduce Motion replaces it with a 0.2s cross-fade.
- **Differentiate Without Color:** a 9pt bold SF Symbol in the bottom-trailing corner (minus, arrows, checkmark).
- Tiles are always `accessibilityHidden`; the row or the tile button carries the spoken label.

### Paint Keys
Gray / Yellow / Green, in that order, equal width with 8pt gaps, 6pt corners, filled with the feedback colors and labeled with the color name. Headline weight at the default 54pt; subheadline semibold in the 40pt compact variant used inside the strategy tree's filter. Painting a key colors the selected tile and advances selection to the next unpainted tile. They are the only way colors get painted, on the board and in the tree.

### Buttons
- **Primary (ink capsule):** full width, 50pt minimum height, 20pt horizontal padding, headline text in the ground color on ink. One per screen: Submit, New puzzle, Submit these colors.
- **Primary disabled:** tertiary system fill with secondary label text; enabling animates over 0.2s.
- **Secondary (outline capsule):** full width, 44pt, 1pt ink border at 85% opacity, subheadline semibold ink text. Used below a primary ("Undo last guess").
- **Text links:** plain ink, subheadline semibold, 44pt rows.
- **Press feedback (all custom buttons and tile taps):** opacity 0.7 and scale 0.97, snappy 0.1s in and 0.22s out; Reduce Motion drops the scale.

### Pattern Chips
Five hard squares (14pt default, 16pt in tree rows) with 2pt gaps showing one feedback pattern without letters. Used as the leading element of strategy-tree outcome rows.

### Lists
Native inset grouped lists for answers, help, filters, history, dictionary, archive and tree. Words in rows follow the Word style; numbers use tabular figures in secondary label. Possible answers and dictionary use the system search field, always visible. Sheets get a Done confirmation button and a drag indicator.

### Navigation
A floating native tab bar (Solver, History, Dictionary, My plays) tinted ink. The Solver tab uses an inline title ("Guess 2 of 6"), undo leading, strategy tree and an options menu trailing; secondary features live in that menu and open as sheets.

### Live Count
The headline's status line: while tiles are painted, the old count is struck through in secondary label, an arrow, then the new count in bold with a numeric content transition ("12 → 9 answers fit ›"). Tapping it opens the possible answers. Below it, the certainty claim in secondary label: Optimal (with avg and max), Provisional with a mini spinner, or Estimated.

## Do's and Don'ts

### Do:
- **Do** keep the chrome monochrome: tint `.primary`, system background, system labels.
- **Do** use the paired dynamic value for every color (`correct` / `correct-dark` and so on); never a single static hex.
- **Do** put yellow letters in near-black ink and green or gray letters in white.
- **Do** reuse `Tile`, `PaintKeys` and `PatternChips` wherever feedback appears, so the tile language has one implementation.
- **Do** give each screen at most one ink capsule, with the outline capsule or a text link for everything below it.
- **Do** honor Reduce Motion (flip becomes cross-fade, no press scale) and Differentiate Without Color (tile symbols).

### Don't:
- **Don't** use green, yellow or gray outside tiles, paint keys and pattern chips, and never as success, warning or accent colors in the chrome.
- **Don't** introduce an accent hue, a second typeface, or the retired cream, serif and terracotta palette.
- **Don't** round tiles or chips; only keys (6pt) and capsules are rounded.
- **Don't** add shadows, gradients or custom blurred surfaces; floating UI is a system sheet, menu or alert.
- **Don't** replace native lists, menus, alerts or tabs with custom cards.
- **Don't** copy the NYT Games name, logo or typefaces; only its polish level is the bar.
