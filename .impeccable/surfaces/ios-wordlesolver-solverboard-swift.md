---
version: 1
slug: "ios-wordlesolver-solverboard-swift"
primary_target: "ios/WordleSolver/SolverBoard.swift"
related_targets: ["ios/WordleSolver/StrategyTree.swift"]
superseded_by: "liquid-glass-spec"
---

# Solver board

Scope: the Solver tab (board, inline tile painting, strategy tree, possible answers) plus the shared tokens every tab inherits. Mode: Operate.

Audience and job: one daily Wordle player, phone in hand, Wordle on the same phone or beside it. Each turn: paint the five colors just seen, get the next word. Fastest path wins; explanation stays one tap away.

## Direction contract

THESIS: The board is the interface. The next word is already typed into the open row; you paint its five tiles where they sit and the answer count falls as you paint. Refuses the category default of a form or sheet for entering feedback.

OWN-WORLD: The category standard played straight, at NYT Games polish. System white / black grounds, SF Pro bold, flat square tiles with 2pt borders, feedback green #5A9A54, yellow #C9B458 with dark letters, gray #787C7E (dark-mode equivalents). Ink glass capsule for the committing action, tinted glass paint keys in one bottom dock; native lists, menus, alerts and tabs under system Liquid Glass. Content (tiles, word, counts, rows) stays flat.

STORY: The player sees which word to play and how sure the solver is, plays it, paints five tiles, watches 2,315 fall to 74, taps Submit, and the next word appears. A different word is typed straight into the open row. Possible answers and the strategy tree are one tap.

FIRST VIEWPORT: Inline nav bar with the word list as subtitle, undo leading, strategy tree and options menu trailing as glass buttons. Under it the next word large and bold, the live count line and the certainty claim (Optimal or Provisional, avg, max). Then the 6×5 grid centered, tiles sized to fit the viewport (40pt floor, 52pt cap), played rows colored, the open row holding the suggested letters with the selected tile outlined. The glass dock floats above the tab bar: Gray / Yellow / Green tinted keys over one capsule that carries the guidance ("Paint 2 more", problems) and becomes the ink Submit, beside a keyboard circle that turns the open row into the input. No links under the grid.

FORM: canon (standing exit, chosen by the user over the rolled hand); seed:3a97658fd21d7ab1. Signature interaction: painting tiles in place with the live narrowing count.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
