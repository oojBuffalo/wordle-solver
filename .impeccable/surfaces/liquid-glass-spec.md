---
version: 1
slug: "liquid-glass-spec"
supersedes_direction: "ios-wordlesolver-solverboard-swift (flat shell, ink capsule, 6pt keys)"
primary_target: "ios/WordleSolver/SolverBoard.swift"
related_targets:
  - "ios/WordleSolver/BoardStyle.swift"
  - "ios/WordleSolver/SolverSheets.swift"
  - "ios/WordleSolver/StrategyTree.swift"
  - "ios/WordleSolver/CandidateSettings.swift"
  - "ios/WordleSolver/WordleSolverApp.swift"
  - "ios/WordleSolver/DailyHistoryView.swift"
  - "ios/WordleSolver/DictionaryView.swift"
  - "ios/WordleSolver/PlayArchiveView.swift"
  - "ios/WordleSolver.xcodeproj/project.pbxproj"
base_proposal: "A: Floating control dock (judges 24.5 / 36)"
version_bump: "MARKETING_VERSION 1.5, CURRENT_PROJECT_VERSION 7"
---

# Liquid Glass redesign: final build spec

Branch `feature/liquid-glass`, worktree `worktrees/liquid-glass`. One engineer, one pass.
Model files (`SolverSession.swift`, the `StrategyTree`/`StrategyNode` classes in
`StrategyTree.swift`, `DailyHistory.swift`, `PlayArchive.swift`, `WordCatalog.swift`, `Native/`)
are **not touched**. The 20 model-only XCTests must pass unchanged.

## 1. Thesis

The Solver has two layers. The **content layer** is the Wordle board: the next word, huge and
heavy; the live count and the honest certainty claim; six rows of flat square tiles. None of it
is glass. The **glass layer** is one control dock that floats in the thumb zone above the
system Liquid Glass tab bar: three paint keys tinted with Wordle's own colors, and under them
one wide capsule that is both the turn's readout and its Submit button. It reads "Paint each
tile to match Wordle", counts down "Paint 3 more", and on the fifth paint fills with ink and
reads "Submit". It never moves: five paints plus one tap, all inside a band about 130pt tall.
When the puzzle ends the keys melt away and the same capsule reads "New puzzle".
Everything that is not this turn's job (undo, strategy tree, options) is a system glass
toolbar button. Every other screen is a native list under system glass bars.

Principles still hold: the next word comes first (headline untouched, top of the viewport);
five taps (keys at the bottom, Submit fixed under them); certainty claims and counts are flat
text at full contrast, never on glass.

## 2. Decisions taken (conflict log)

Resolution order: job lens (fastest path to the next word), then HIG correctness.

| Question | Decision | Why |
|---|---|---|
| Where guidance / "N more" / "No answer fits" / errors live | Inside the dock's primary capsule (proposal A), not under the grid | Job: frees about 38pt, puts the reason Submit is unavailable on the Submit spot. HIG/craft concerns fixed: label is `.primary` (never `.secondary`) on `Glass.regular` (never `.clear`); solid underlay under Reduce Transparency / Increase Contrast; non-ready states are exposed to accessibility as static text whose name equals the visible text, so label-in-name holds (see 5.6). |
| Waiting state (no word yet) | Keys stay in place, disabled and dimmed; the capsule shows a spinner and "Finding the best word…"; the trailing circle stays a circle | Job + craft: no layout change under the thumb, no flicker between submit and the next streamed word. A's circle-to-capsule waiting morph is dropped. |
| Paint keys implementation | Explicit `.glassEffect(.regular.tint(mark.color).interactive(), in: .capsule)` applied to the Button itself (after `.buttonStyle(BareButton())` and `.contentShape(.capsule)`), never inside its label; the label stays plain with explicit `foregroundStyle(mark.foreground)` | Guarantees ink on yellow and reliable `glassEffectID` morphs. Interactive glass inside a Button label swallowed every tap in round 1 (no dock control fired), so the same rule covers the primary capsule, revert capsule and circle. `.glassProminent` keys rejected. |
| "Played a different word" glyph | `keyboard` | Clearer than `character.cursor.ibeam` at a glance (job lens). Menu item uses the same glyph. |
| Tab bar minimize | Leave at system `.automatic` (do not call `tabBarMinimizeBehavior`) | `.onScrollDown` would move the dock under the thumb mid-paint. |
| Bottom accessory, Dictionary as search tab, FocusLens, TileGlow, glass chips | Not built | Rejected by all three lenses (section 13). |
| Strategy tree filter keys | Flat (`PaintKeys(style: .flat, height: 40)`) | They sit inside List rows; no glass in content. |
| "Submit these colors" | Bottom `safeAreaBar` on depth-1 tree nodes, `.glassProminent` ink | Same thumb zone as the board's Submit; no glass in rows. |
| Small / short screens | Tile side is computed from the measured viewport (40pt floor, 52 / 78 cap) | Job lens: headline, six rows and dock fit without scrolling on iPhone 11 and 17 Pro; auto-scroll only when it truly overflows. |
| Sheet zoom sources | Tree toolbar button → Strategy tree. Possible answers (count line or menu) and other menu-launched sheets use the standard presentation (risk 6 applied, round 2) | Menu-as-zoom-source is the fragile case named by every lens; dropping it keeps the pass deterministic. |
| Deployment target | 26.0 everywhere, zero `#available` | Only user is on iOS 26+; no 26.1 or 27-only API is used. |
| `navigationSubtitle` | Yes: active word list (+ " · Filtered") | Optional idea from two lenses, cheap, honest about the bounds behind every count. |

## 3. Platform and project

### 3.1 Deployment target
`ios/WordleSolver.xcodeproj/project.pbxproj`: set `IPHONEOS_DEPLOYMENT_TARGET = 26.0;` at
lines 197 (project Debug) and 214 (project Release). The app and test targets do not override
it, so both inherit 26.0. Remove nothing else. No `#available` / `@available` branches
anywhere in the app.

Do **not** use: `tabViewBottomAccessory(isEnabled:)` and `GlassButtonStyle.init(_:)` (iOS
26.1); `toolbarMinimizationBehavior`, `TabRole.prominent`, `presentationPlacement`,
`ToolbarContent.contentMarginsRemoved` (iOS 27 only; the simulator runtime is 26.2).

### 3.2 Version bump
Same file, app target only:
- `MARKETING_VERSION = 1.4;` → `1.5;` at lines 238 (Debug) and 260 (Release).
- `CURRENT_PROJECT_VERSION = 6;` → `7;` at lines 228 (Debug) and 250 (Release).

### 3.3 Docs that ship in the same change
- `PRODUCT.md` Capabilities: "SwiftUI, iOS 17+" → "SwiftUI, iOS 26+".
- `README.md` line 5: "Xcode 16 or later … an iOS 17+ simulator" → "Xcode 26 or later … an
  iOS 26+ simulator".
- `DESIGN.md`: rewrite per section 12.
- `.impeccable/surfaces/ios-wordlesolver-solverboard-swift.md`: update OWN-WORLD ("ink glass
  capsule" replaces "ink-black capsule"), FIRST VIEWPORT (dock above the tab bar; guidance in
  the dock; links gone) and add `superseded_by: liquid-glass-spec` in front matter.

### 3.4 Build and test command
```
xcodebuild -project ios/WordleSolver.xcodeproj -scheme WordleSolver \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.2' test
```
(xcrun/xcodebuild may need to run outside the sandbox if they fail on cache permissions.)

## 4. Verified APIs (iPhoneSimulator27.0.sdk, arm64 swiftinterface)

`CORE` = SwiftUICore.swiftinterface, `UI` = SwiftUI.swiftinterface. Only these are used.

| API | Availability | Where verified |
|---|---|---|
| `View.glassEffect(_ glass: Glass = .regular, in shape: some Shape)` | iOS 26.0 | CORE 3064 |
| `Glass.regular / .clear / .identity`, `.tint(_ Color?)`, `.interactive(_ Bool = true)` | iOS 26.0 | CORE 7245-7256 |
| `GlassEffectContainer(spacing: CGFloat? = nil, content:)` | iOS 26.0 | CORE 11523 |
| `View.glassEffectID(_:in: Namespace.ID)` | iOS 26.0 | CORE 22350 |
| `GlassEffectTransition.matchedGeometry / .materialize / .identity`, `View.glassEffectTransition(_:)` | iOS 26.0 | CORE 3498-3512 |
| `PrimitiveButtonStyle.glassProminent` | iOS 26.0 | UI 4335 |
| `View.buttonSizing(_:)` with `.flexible` | iOS 26.0 | CORE 4340 |
| `ControlSize.extraLarge` | iOS 17.0 | CORE 7778 |
| `ButtonRole.confirm`, `ButtonRole.close` | iOS 26.0 | UI 11768, 11770 |
| `Button(role:action:)` (label-less, system glyph) | iOS 26.0 | UI 29285 |
| `View.safeAreaBar(edge:alignment:spacing:content:)` | iOS 26.0 | UI 22280 |
| `ToolbarSpacer(_ sizing: SpacerSizing = .flexible, placement:)`, `SpacerSizing.fixed` | iOS 26.0 | UI 29114, 289 |
| `ToolbarContent.matchedTransitionSource(id:in:)` | iOS 26.0 | UI 20062 |
| `View.matchedTransitionSource(id:in:)` | iOS 18.0 | UI 19081 |
| `View.navigationTransition(_:)`, `.zoom(sourceID:in:)` | iOS 18.0 | UI 11053, 11089 |
| `View.navigationSubtitle(_:)` | iOS 26.0 | UI 24016-24021 |
| `Tab(_ title:, systemImage:, content:)` | iOS 18.0 | UI 18469+ |
| `View.scrollBounceBehavior(_:axes:)` | iOS 16.4 | UI 15633 |
| `View.onScrollGeometryChange(for:of:action:)`; `ScrollGeometry.contentSize / contentInsets / containerSize` | iOS 18.0 | UI 17538, CORE 245 |
| `View.onGeometryChange(for:of:action:)` | available | CORE 7710 |
| `ScrollViewReader` / `proxy.scrollTo(_:anchor:)` | iOS 14 | |
| `EnvironmentValues.accessibilityReduceTransparency`, `.colorSchemeContrast`, `.accessibilityDifferentiateWithoutColor`, `.accessibilityReduceMotion` | pre-26 | CORE 23398, 23855 |
| `AccessibilityNotification.Announcement(_:).post()` | iOS 17 | Accessibility.swiftinterface 222 |
| `View.accessibilityInputLabels(_:)` | iOS 14 | UI |
| `ContentTransition.symbolEffect(.replace)` | iOS 17 | Symbols `ReplaceSymbolEffect` |
| SF Symbols `keyboard`, `ellipsis`, `info` | 2019 set | CoreGlyphs name_availability |

Confirmed but deliberately unused: `glassEffectUnion` (needs identical glass variants),
`scrollEdgeEffectStyle` (system default is right), `tabBarMinimizeBehavior`,
`tabViewBottomAccessory`, `backgroundExtensionEffect`, `ConcentricRectangle`,
`sharedBackgroundVisibility`, `searchToolbarBehavior`, `.glass` button style.

## 5. SolverBoard.swift

### 5.1 State added / changed
```swift
private enum SheetSource: Hashable { case count, tree }
@State private var sheetSource: SheetSource?
@State private var viewport: CGFloat = 0        // visible height between nav bar and dock
@State private var headerHeight: CGFloat = 0    // archive notice + headline, measured
@State private var overflows = false            // content taller than viewport
@Namespace private var sheetNS
@Namespace private var dockNS
@Environment(\.accessibilityReduceMotion) private var reduceMotion
```
Remove `GeometryReader` (replaced by scroll geometry). Keep every existing action function
(`tap`, `paint`, `setMark`, `submit`, `useTypedWord`, `choose`, `clearRow`) unchanged.

Add `func open(_ p: Panel, from source: SheetSource? = nil) { sheetSource = source; panel = p }`
and route every `panel = …` assignment through it (`open(.answers, from: .count)` from the count
line, `open(.tree, from: .tree)` from the toolbar, `open(.answers)` / `open(.filters)` /
`open(.help)` from the menu).

### 5.2 Page structure
```swift
NavigationStack {
  ScrollViewReader { proxy in
    ScrollView {
      VStack(spacing: 16) {
        header                                   // notice + headline
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
        grid
      }
      .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 16)
      .frame(maxWidth: sizeClass == .regular ? 560 : 440)
      .frame(maxWidth: .infinity)
      .frame(minHeight: sizeClass == .regular ? viewport : 0)   // iPad vertical centering
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollEdgeEffectStyle(dynamicTypeSize.isAccessibilitySize ? .hard : .automatic, for: .top)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewport = $0 }
    .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, new in contentHeight = new }
    // overflows = viewport > 0 && contentHeight > viewport + 1 (computed)
    .safeAreaBar(edge: .bottom, spacing: 0) { dock }
    .onChange(of: session.history.count) { scrollToFocus(proxy) }
    .onAppear { scrollToFocus(proxy) }
  }
  .navigationTitle(title)
  .navigationSubtitle(subtitle)
  .navigationBarTitleDisplayMode(.inline)
  .toolbar { toolbar }
}
```
- `header` = `VStack(spacing: 16) { notice (if any); headline }` (notice unchanged: footnote,
  secondary, `exclamationmark.circle`).
- No `.background` on the ScrollView or the bar. The system soft edge effect blurs rows that
  scroll under the nav bar and under the dock; only at accessibility type sizes the top edge is
  `.hard`, because the soft edge let the scrolled headline collide with the nav title (round 1, SE AX2).
  Round 2 fallback: iOS 26.2 still draws the soft edge under this nav bar (verified by log that the
  `.hard` branch is taken at AX5, on the ScrollView and on the NavigationStack root). So at
  accessibility sizes each header line and grid row also carries a `scrollTransition`
  (`.visible(0.9)` threshold, `.topLeading` → opacity 0, 0.15s ease-out) and fades out as it starts
  to slide under the bar. No `toolbarBackground`.
- `subtitle`: `session.rules.dictionary.title`, plus `" · Filtered"` when
  `session.rules.recent != .any || session.rules.minimumFrequency != nil || session.rules.maximumFrequency != nil`.
  Read-only use of existing model properties.
- Viewport (verified round 2 on iPhone 11 by temporary log): `onGeometryChange` on the ScrollView,
  placed inside `.safeAreaBar`, reports `size.height = 579` with `safeAreaInsets` 102 / 215 lying
  outside that frame, so `size.height` alone is the visible band. The round-1
  `containerSize - contentInsets` subtracted the bars twice and pinned tiles to the 40pt floor.

### 5.3 Tile sizing (fits iPhone 11 / 17 Pro without scrolling)
```swift
private var tileSide: CGFloat {
  guard viewport > 0, headerHeight > 0 else { return tileCap }
  let fit = ((viewport - headerHeight - 6 - 16 - 16 - 5 * 6) / 6).rounded(.down)
  return min(tileCap, max(40, fit))
}
```
`tileCap` stays 52 (compact) / 78 (regular). `grid` uses `.frame(maxWidth: 5 * tileSide + 4 * 6)`.
Open-row tile buttons get `.contentShape(Rectangle().inset(by: -2))` so the hit area stays at
least 44pt when tiles shrink to 40. Budget on iPhone 11 (414x896) and 17 Pro (402x874) at
default type: header about 125pt, grid 342pt, dock 132pt: tiles stay at 52.

### 5.4 Auto-scroll (only when content overflows)
Give each grid row `.id(index)` (0…5). Focus row = `session.finished ? max(session.history.count - 1, 0) : min(session.history.count, 5)`.
```swift
private func scrollToFocus(_ proxy: ScrollViewProxy) {
  guard overflows else { return }
  if reduceMotion { proxy.scrollTo(focusRow, anchor: .bottom) }
  else { withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(focusRow, anchor: .bottom) } }
}
```
Never scrolls when the board fits (iPad centering and the default iPhone layout never jump).

### 5.5 Headline (content, flat, unchanged except two details)
Unchanged: 46pt heavy `@ScaledMetric(relativeTo: .largeTitle)`, tracking 0.08em, single line,
`minimumScaleFactor(0.5)`, `.contentTransition(.interpolate)` + `.smooth(0.3)`, header trait,
"Next guess, SALET" label; count line with strike-through old count, arrow, bold new count with
`.numericText(value:)` and `.snappy(0.25)`; certainty line (Optimal · avg · max / mini spinner +
"Provisional, still checking" / "Estimated") in `.secondary`; finished text ("Solved in 4 of 6" /
"Six guesses used. Undo to fix a row, or start over."); no-word state (large spinner + `session.detail`).

Changes:
1. Count-line Button: action `open(.answers)`, a standard sheet (risk 6 applied, round 2: the zoom
   hid its source and blanked the count line at the medium detent). While any tile is painted the
   sheet lists the matching answers, headed "N answers fit these colors". With nothing matching,
   the line reads "~~2,315~~ → 0 answers fit" in `Theme.problem`, with no chevron, and is not a button.
   The label falls back through `ViewThatFits` (one line; old count over "N answers fit ›";
   "N answers fit ›"; number over noun), numerals never wrap, and accessibility sizes drop the
   struck count unless the whole line fits. Hit area 44pt via `contentShape(inset -5)`.
2. Nothing else on the headline gets glass, tint or background.

### 5.6 The dock (new, signature surface)
Lives in `safeAreaBar(edge: .bottom)`. Width capped 440 / 560, `.padding(.horizontal, 16)`,
`.padding(.vertical, 8)`, `.frame(maxWidth: …)`.

**Derived state** (not stored):
```swift
enum DockState: Equatable { case waiting, painting(left: Int), problem(String), ready, finished }

private var dockState: DockState {
  if session.finished { return .finished }
  if let message { return .problem(message) }
  guard openWord != nil else { return .waiting }
  if marks.contains(where: { $0 != nil }) && matches.isEmpty { return .problem("No answer fits these colors") }
  let left = marks.filter { $0 == nil }.count
  return left == 0 ? .ready : .painting(left: left)
}
private var showsRevert: Bool {
  !session.finished && playedWord != nil && session.recommendation != nil && playedWord != session.recommendation
}
```

**Structure**
```swift
GlassEffectContainer(spacing: 8) {
  VStack(spacing: 10) {
    if dockState != .finished {
      PaintKeys(style: .glass(dockNS), paint: paint)          // row 1, 54pt
        .disabled(openWord == nil)
    }
    HStack(spacing: 10) {                                      // row 2, 52pt
      primaryCapsule                                            // flexible width
      if showsRevert { revertCapsule }                          // fitted width
      otherCircle                                               // 52 x 52
    }
  }
}
.animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35, extraBounce: 0.04),
           value: DockKey(state: dockState, revert: showsRevert))
.dynamicTypeSize(...DynamicTypeSize.accessibility2)
.accessibilityElement(children: .contain)
.accessibilityLabel("Paint and submit")
```
`DockKey` is a private `Equatable` struct of the two values. Container spacing (8) is below the
layout gaps (10): shapes stay distinct at rest and blend only in flight. Every glass element
carries `.glassEffect(…)`, `.glassEffectID(…, in: dockNS)` and a `.contentShape` of the same
shape, all applied to the Button after `.buttonStyle(BareButton())` (section 6.4), never inside the
label: glass inside a label swallows the tap. The glass's own interactive response is the press
feedback. The dock fades out (`opacity 0`, same animation) while any sheet is up, so its tinted
keys never show through a medium-detent glass sheet.

**Primary capsule** (`glassEffectID("primary")`, minHeight 52, `frame(maxWidth: .infinity)`, capsule):

| State | Glass | Visible label | Action | Accessibility |
|---|---|---|---|---|
| waiting | `.regular` (not interactive) | `ProgressView().controlSize(.small)` + "Finding the best word…", subheadline semibold, `.primary`. Label appears after a 0.2s debounce (`.task(id: dockState == .waiting)` + `Task.sleep`) so a sub-200ms gap after Submit shows the previous text, not a flash | none (disabled) | static text, `accessibilityRemoveTraits(.isButton)`, label "Finding the best word" |
| painting(5) | `.regular` | "Paint each tile to match Wordle", subheadline semibold, `.primary` | none | static text, label = visible text, hint "Submit appears here when all five tiles are painted." |
| painting(n<5) | `.regular` | "Paint \(n) more", `.contentTransition(.numericText(value: Double(n)))` | none | static text, label "Paint \(n) more" (same hint) |
| problem(msg) | `.regular` | `Label(msg, systemImage: "exclamationmark.triangle.fill")`, subheadline semibold, `Theme.problem`, lineLimit 2, minimumScaleFactor 0.8 | none | static text, label = msg |
| ready | `.regular.tint(.primary).interactive()` | "Submit", headline, `foregroundStyle(Color(uiColor: .systemBackground))` pinned (never trust vibrancy on a `.primary` tint) | `submit()` | button, label "Submit", value "\(word uppercased): Gray, Yellow, …", `accessibilityInputLabels(["Submit"])` |
| finished | `.regular.tint(.primary).interactive()` | "New puzzle", same type and pinned foreground | `session.reset()` (no confirmation, as today) | button, label "New puzzle" |

The visible text always equals the accessible name (label-in-name). Non-ready states are not
buttons (`.disabled(true)` plus trait removal), so VoiceOver never announces a disabled
"Submit" whose text reads otherwise. On the transition into `.ready` only, post
`AccessibilityNotification.Announcement("Ready to submit").post()` from
`.onChange(of: dockState == .ready) { _, ready in if ready { … } }`.

**Revert capsule** (`glassEffectID("revert")`): "Use \(suggested.uppercased())", subheadline
semibold, `.primary`, horizontal padding 16, minHeight 52, lineLimit 1, minimumScaleFactor 0.7,
`.regular.interactive()`, action `choose(suggested)`. Enters/leaves with
`.glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)` so it grows out of the
circle and the primary capsule narrows. Replaces the old inline "Use SALET" link.

**Other circle** (`glassEffectID("other")`, 52x52, `.circle`, `.regular.interactive()`,
`Image(systemName:)` `.font(.title3.weight(.semibold))`, `.primary`,
`.contentTransition(.symbolEffect(.replace))`):
- not finished: `keyboard`, label "Played a different word", action `askWord = true` (existing alert, unchanged).
- finished: `arrow.uturn.backward`, label "Undo last guess", action `session.undo()`.

Superseded by direct-typing-spec.md: the alert is gone; the circle and the menu item start typing in the row.

**Keys** (row 1): see `PaintKeys(.glass)` in 6.3. While `openWord == nil` they are disabled and
dimmed but keep their place. In `.ready` and `.problem` they stay live so a tile can be
repainted (tap the tile, then a key). On `.finished` the row leaves with
`.glassEffectTransition(reduceMotion ? .identity : .materialize)` and the dock shrinks to one
row (about 68pt).

**Solid mode** (shared flag, section 6.2): when `reduceTransparency || colorSchemeContrast == .increased || GlassTuning.solidFills`:
- keys: solid `Capsule().fill(mark.color)` behind the label, glass becomes untinted `.regular`;
- ready / finished capsule: solid `Capsule().fill(Color.primary)` behind the label;
- status capsule: solid `Capsule().fill(Color(uiColor: .secondarySystemBackground))` behind the label.
The fill is a `.background` applied before `.glassEffect`, so it sits in front of the glass and
the glass only shows at the rim.

### 5.7 Grid (content, flat)
Unchanged tiles, borders, quarter flip, 6pt gaps, played-row and open-row accessibility. Only
additions: row `.id(index)`, `tileSide` sizing, open-row `contentShape` inset, and tapping the
selected tile cycles its color starting at Gray when unpainted (a second way to paint that does
not depend on the dock). No glass, no
rounding, no shadow anywhere inside the ScrollView.

### 5.8 Toolbar
```swift
ToolbarItem(placement: .topBarLeading) {
  Button("Undo last guess", systemImage: "arrow.uturn.backward") { session.undo() }
    .disabled(session.history.isEmpty)
}
ToolbarItem(placement: .topBarTrailing) {
  Button("Strategy tree", systemImage: "point.3.connected.trianglepath.dotted") { open(.tree, from: .tree) }
    .disabled(!canExplore)
}
.matchedTransitionSource(id: SheetSource.tree, in: sheetNS)
ToolbarSpacer(.fixed, placement: .topBarTrailing)
ToolbarItem(placement: .topBarTrailing) {
  Menu { … } label: { Label("Solver options", systemImage: "ellipsis") }
}
```
Menu items and order unchanged (Possible answers `list.bullet`; Played a different word, now
`keyboard`, unfinished only; Dictionary & filters `slider.horizontal.3`; How to use
`questionmark.circle`; destructive New puzzle section when history is non-empty, still behind the
"Start a new puzzle?" alert). No `toolbarBackground`. Title strings unchanged.

Superseded by direct-typing-spec.md: the alert is gone; the circle and the menu item start typing in the row.

### 5.9 Sheets plumbing
Single `.sheet(item: $panel)` as today. Root:
```swift
NavigationStack { switch destination { … unchanged content … } }
  .zoomTransition(from: sheetSource, in: sheetNS)        // helper, 6.5
  .presentationDetents(destination.detents)
  .presentationDragIndicator(.visible)
```
`Panel.detents`: `.answers` and `.help` → `[.medium, .large]`; `.filters` and `.tree` → `[.large]`.
Clear `sheetSource = nil` in `onDismiss`. Remove the sheet's `.tint(.primary)` (the app tint is
inherited; checklist verifies no system blue). Tree `apply` closure unchanged (errors land in
`message` and therefore in the dock's problem state).

### 5.10 Haptics (unchanged)
`.selection` on marks change, `.impact(weight: .light)` on submit, `.success` on win, `.selection`
on undo, `.error` on `message`.

### 5.11 Deleted from SolverBoard.swift
`painter`, `countLine`, `finishedActions`, the inline links `HStack` ("Played a different word",
"Use SALET"), the `GeometryReader`, the sheet `.tint(.primary)`, `ellipsis.circle`,
`character.cursor.ibeam`, the `PrimaryAction` / `SecondaryAction` uses.

## 6. BoardStyle.swift

### 6.1 Theme
Add contrast-aware borders (Increase Contrast keeps the empty grid visible):
```swift
static let tileBorder = dynamic(0xD3D6DA, 0x3A3A3C, highContrast: (0x878A8C, 0x565758))
static let tileBorderTyped = dynamic(0x878A8C, 0x565758)
static func dynamic(_ light: Int, _ dark: Int, highContrast: (Int, Int)? = nil) -> Color
  // inside the UIColor provider: if traits.accessibilityContrast == .high, let hc = highContrast { use hc }
```
`TileMark.color` / `.foreground` / `.symbol` / `.colorName` unchanged. Two round-2 contrast fixes:
- `Theme.problem = dynamic(0xC4271C, 0xFF6961)` (system red text was about 3.5:1 on light glass; these are at least 4.5:1).
- `Theme.absentOnCard = #787C7E` in both modes, used through `TileMark.color(onCard:)` when the
  `marksOnCard` environment value is true (strategy tree list, play details list). Dark #3A3A3C on a
  #2C2C2E card was about 1.2:1. The board's black ground keeps #3A3A3C.
- `PatternChips` honor Differentiate Without Color: side grows to at least 20 and each chip draws its mark symbol.

### 6.2 Glass tuning flag
```swift
/// Flip to true if tinted glass misreads the tile colors on device; keys then use exact solid fills.
enum GlassTuning { static let solidFills = false }
```

### 6.3 PaintKeys
```swift
struct PaintKeys: View {
  enum Style { case glass(Namespace.ID), flat }
  var style: Style = .flat
  var height: CGFloat = 54
  let paint: (TileMark) -> Void
  @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.isEnabled) private var enabled
}
```
- Layout: `HStack(spacing: style is glass ? 10 : 8)`, order Gray, Yellow, Green, equal flexible widths.
- Label (both styles): `HStack(spacing: 6) { if withoutColor { Image(systemName: mark.symbol) }; Text(mark.colorName) }`,
  `.font(height < 50 ? .subheadline.weight(.semibold) : .headline)`, `.foregroundStyle(mark.foreground)`,
  `.lineLimit(1)`, `.minimumScaleFactor(0.75)`, `.frame(maxWidth: .infinity, minHeight: height)`.
  Accessibility label "Paint gray/yellow/green" (unchanged). Text labels stay at every type size (no icon-only keys).
- `.glass(ns)`: `Button { paint(mark) } label: { label.background { if solid { Capsule().fill(mark.color) } }
  .opacity(enabled ? 1 : 0.45) }.buttonStyle(BareButton()).contentShape(.capsule)
  .glassEffect(solid ? .regular.interactive(enabled) : .regular.tint(mark.color).interactive(enabled), in: .capsule)
  .glassEffectID("key-\(mark.rawValue)", in: ns)`. Glass on the Button, not the label (section 2).
- Differentiate Without Color label: `ViewThatFits(in: .horizontal) { HStack { icon; text }; VStack { icon; text } }`
  so the glyph stacks above the name at large sizes instead of truncating it. `solid = reduceTransparency || contrast == .increased || GlassTuning.solidFills`.
- `.flat`: existing `RoundedRectangle(cornerRadius: 6)` fill + `Pressable()` (strategy tree only).

### 6.4 BareButton
```swift
/// Glass elements press with their own interactive glass; the style adds nothing.
struct BareButton: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label } }
```

### 6.5 Zoom helper
```swift
extension View {
  @ViewBuilder func zoomTransition<S: Hashable>(from source: S?, in ns: Namespace.ID) -> some View {
    if let source { navigationTransition(.zoom(sourceID: source, in: ns)) } else { self }
  }
}
```

### 6.6 Unchanged / deleted
Keep `Pressable` (tiles, count line, flat keys), `Tile`, `PatternChips`. **Delete**
`PrimaryAction` and `SecondaryAction`.

## 7. SolverSheets.swift

**AnswerList**: content unchanged (inset grouped list, "N words" header, uppercase tracked bold
words, "N per million" footnote secondary, footer hint, `ContentUnavailableView.search`,
`.searchable(… .navigationBarDrawer(displayMode: .always), prompt: "Filter words")`). Toolbar:
replace "Done" with `ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }`.
Opens at `.medium` (board and painted row visible above), drag to `.large`. Picking a word still
plays it and dismisses. States: populated / filtered-empty (search unavailable view) / read-only
when finished (no footer, rows not buttons).

**SolverHelp**: same four sections; close role button; detents medium/large. Copy changes:
- Each turn 1: "Play the word at the top in Wordle. Then paint the same five colors with the Gray, Yellow and Green keys at the bottom: the next tile is selected for you. Tap a tile to select it, and tap it again to change its color."
- Each turn 2: "The wide button under the keys counts the tiles left to paint and turns into Submit when the row is complete. The count under the word shows how many answers still fit."
- Changing course 1: "Played something else? Tap the keyboard button beside Submit, or pick the word from the list of possible answers."
Colors legend keeps its flat 28pt squares. "Changing course 2" and "How sure the solver is" unchanged.

## 8. StrategyTree.swift (views only)

`StrategyTreeScreen` / `StrategyNodeView` / `BranchRow` / `StrategyBranch`; the model classes above
line 125 are untouched.
- Toolbar: `ToolbarItem(placement: .topBarTrailing) { Button(role: .close, action: onClose) }` replaces "Done".
- Path section: tiles unchanged (40pt flat); **remove** the in-section "Submit these colors" button and its row insets.
- New, on the `List`:
  ```swift
  .safeAreaBar(edge: .bottom) {
    if path.count == 1, let row = path.first {
      Button { apply(row) } label: {
        Text("Submit these colors").font(.headline)
          .foregroundStyle(Color(uiColor: .systemBackground))
      }
      .buttonStyle(.glassProminent).tint(.primary)
      .controlSize(.extraLarge).buttonSizing(.flexible)
      .padding(.horizontal, 20).padding(.bottom, 8)
    }
  }
  ```
  The outcomes list scrolls beneath it with the system edge effect. If the prominent style
  overrides the pinned label color or fails 4.5:1 in dark mode, replace it with the dock's ink
  capsule recipe (`.glassEffect(.regular.tint(.primary).interactive(), in: .capsule)` + `BareButton`).
- Filter section: `PaintKeys(style: .flat, height: 40) { … }` (same closure), keeps `.buttonStyle(.borderless)` on the VStack; tiles keep `Pressable`. "Clear" header button unchanged.
- Outcome rows, "Show all N outcomes", footer status, provisional spinners, `.listSectionSpacing(.compact)`: unchanged.
- States: searching root ("Searching…" title + spinner section), outcomes (≤6 shown, show-all), filtering (N matching / "No outcome has these colors…"), solved / out-of-guesses leaves, depth-1 with the bottom bar.

## 9. CandidateSettings.swift
Form content and validation unchanged. Toolbar:
```swift
ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
ToolbarItem(placement: .confirmationAction) {
  Button("Apply", role: .confirm) { … unchanged body … }.disabled(parsedRules == nil)
}
```
Titled buttons keep "Cancel" / "Apply" visible and spoken. `.confirm` renders as the system
prominent glass confirm in ink. States: valid (count shown), invalid ("Enter a positive
lookback…" red, Apply disabled), apply error (red text), incomplete-history warning (red footer).

## 10. WordleSolverApp.swift
Replace the four `.tabItem` children:
```swift
TabView {
  Tab("Solver", systemImage: "square.grid.3x3") { SolverBoard(library: library) }
  Tab("History", systemImage: "calendar") { NavigationStack { DailyHistoryView(history: library.history) } }
  Tab("Dictionary", systemImage: "character.book.closed") { NavigationStack { DictionaryView(library: library) } }
  Tab("My plays", systemImage: "tray.full") { NavigationStack { PlayArchiveView(archive: library.archive) } }
}
.tint(.primary)
```
Everything else (`PuzzleLibrary`, `.task(id: phase)`, `onReceive`, `onChange`s, `backgroundTask`)
unchanged. No `tabBarMinimizeBehavior`, no `tabViewBottomAccessory`, no tab bar appearance code.

## 11. DailyHistoryView.swift, DictionaryView.swift, PlayArchiveView.swift
- **DailyHistoryView**: delete `.tint(.primary)`. Everything else unchanged: large title "Wordle
  history", default-placement `.searchable` (iOS 26 puts it in the bottom glass search field on
  iPhone), refreshing row, error row + "Retry update", "Reveal today's answer" borderless button,
  rows, `.refreshable`, empty `ContentUnavailableView`.
- **DictionaryView**: toolbar glyph `info.circle` → `info` (glass draws the circle). Sheet:
  `NavigationStack { CandidateSettings(library: library) }.presentationDetents([.large])`, delete
  its `.tint(.primary)`. List, picker, footer, rows unchanged.
- **PlayArchiveView / PlayDetail**: no code change. They pick up the glass nav bar, back button and
  tab bar. Notice section, empty state, 48pt flat tiles unchanged.

## 12. DESIGN.md rewrite (same commit)
- Front matter: delete `button-primary`, `button-primary-disabled`, `button-secondary`; re-spec
  `paint-key-*` as `rounded: "{rounded.capsule}"`, `height: 54px`, note "tinted glass"; add
  `dock-primary` (capsule, 52px, glass regular; ink tint when committing) and `dock-circle`
  (52px circle); `rounded.key: 6px` scoped to "flat keys (strategy tree filter)"; add
  `dock-gap: 10px`, `dock-container-spacing: 8px`.
- Replace "Elevation & Depth / System Depth Rule" with **The Glass Layer Rule**: glass is the
  control layer only (system bars, toolbar items, menus, alerts, partial sheets, the Solver dock,
  the tree's bottom Submit). Content (tiles, words, numbers, list rows) is never glass. No glass
  inside a ScrollView or List. No glass on glass. No app-drawn shadows or blurs.
- Buttons section: one ink element per screen is now the ink-tinted glass capsule; outline
  capsule and text links retired; status lives in the primary capsule.
- Tile Language Rule: add "paint keys may be tinted glass; under Reduce Transparency or Increase
  Contrast they are exact solid fills".
- Layout: dock in a bottom safe-area bar; tile side fits the viewport (40pt floor).

## 13. Rejected (do not build)
FocusLens glass behind tiles; TileGlow blurred colored backdrop; glass count/claim chips in the
headline; fusing the three keys into one pill (spacing 12 over 4pt gaps); Submit budding beside
the keys and shrinking them; Dictionary as `Tab(role: .search)`; `tabViewBottomAccessory`;
`searchToolbarBehavior(.minimize)` on History; glass or `.glassProminent` keys inside tree List
rows; app-wide `.tabBarMinimizeBehavior(.onScrollDown)`; `.glassProminent` paint keys relying on
automatic label color; icon-only keys at accessibility sizes; `.secondary` text on glass;
circle-to-capsule waiting morph; dematerializing keys while waiting; any `toolbarBackground`,
`presentationBackground`, `scrollContentBackground` or custom bar background; `AnyView` style
switching; any model change.

## 14. What stays flat
All content, opaque, on the system ground: the 6x5 board and every `Tile` (0 radius, 2/3pt
borders, solid green/yellow/gray, quarter flip, DWC corner symbol); the headline word; the live
count line; the certainty claim; the archive notice; pattern chips; read-only tile rows in the
tree path and in PlayDetail; the How to use color legend; the tree's "Find what Wordle showed"
tiles and flat keys; every list row in Possible answers, How to use, Candidate filters, Strategy
tree, History, Dictionary and My plays. Glass appears only in: system chrome (nav bars, toolbar
buttons, menus, alerts, tab bar, search fields, partial-detent sheets, close/confirm buttons),
the Solver dock, and the tree's bottom "Submit these colors". SF Pro only; ink tint; green /
yellow / gray only on tiles, paint keys and chips.

## 15. Motion
One animation per container, driven by derived state.
1. Paint: key gives interactive-glass press response; the tile quarter-flips (70° in 0.09s, back
   in 0.16s); selection border 0.15s; headline count `.numericText` (snappy 0.25s); capsule
   "Paint N more" counts down with `.numericText`.
2. Fifth paint (painting → ready): same `glassEffectID("primary")`, glass changes from clear to
   ink tint and the label cross-fades to "Submit" (`.smooth(0.35, extraBounce: 0.04)`). Nothing
   changes position.
3. Submit (ready → painting): row commits, headline word `.interpolate`s (smooth 0.3s), ink drains
   out over 0.35s; auto-scroll only if overflowing.
4. Custom word: "Use SALET" grows out of the circle (`matchedGeometry`), primary narrows; reverses on revert.
5. Finish: keys leave with `.materialize`, dock contracts to one row, "Submit" → "New puzzle",
   circle symbol `.replace`s to `arrow.uturn.backward`. Undo plays it in reverse.
6. Waiting: no movement; capsule text changes after a 0.2s debounce.
7. Sheets: Strategy tree zooms from its toolbar button; Possible answers and the others use the
   standard sheet. Menus and alerts use system glass motion.
No looping or ambient animation.

Reduce Motion: dock animation `.easeInOut(duration: 0.2)`; every `glassEffectTransition` →
`.identity`; tile flip → existing 0.2s cross-fade; headline `.interpolate` and every `.numericText`
→ `.opacity` with `.easeInOut(duration: 0.2)`; `Pressable` drops scale; auto-scroll without
animation; zoom transitions left to the system's reduced presentation.

## 16. Accessibility matrix

| Setting | Behavior |
|---|---|
| Reduce Transparency | System frosts its glass. Solid mode (5.6): keys exact solid tile colors, ink capsule solid `Color.primary`, status capsule solid `secondarySystemBackground`. Content was never translucent. |
| Increase Contrast | Same solid mode; empty-tile border uses the typed-border value; system adds glass borders. |
| Reduce Motion | Section 15. |
| VoiceOver | Order: headline (header, "Next guess, SALET"), count line ("9 of 74 answers fit these colors", hint "Shows the possible answers"), claim, played rows ("Guess 2, crane, Gray, …"), open-row tiles ("Tile 3, L", value, select/change hints, selected trait), then the "Paint and submit" container: keys ("Paint gray/yellow/green"), primary (static status text or "Submit" with pattern value / "New puzzle"), revert ("Use SALET"), circle ("Played a different word" / "Undo last guess"). Verify the dock is read after the board; if not, `.accessibilitySortPriority(1)` on the scroll column. "Ready to submit" announcement on entering ready only. Close buttons speak the system "Close"; filters speak "Cancel" / "Apply". |
| Voice Control | Visible text equals accessible names; Submit adds `accessibilityInputLabels(["Submit"])`. |
| Dynamic Type | Headline scales via `@ScaledMetric`, shrinks to 50%. Dock capped at `.accessibility2`; key labels `minimumScaleFactor(0.75)`; primary label 2 lines at 0.8; revert 0.7. Tiles size from the viewport (floor 40, 44pt hit area); board scrolls beneath the dock and auto-scrolls the open row clear when overflowing. Lists scale natively. |
| Differentiate Without Color | Tile corner symbols (existing); keys in both styles prefix the mark symbol (minus / arrow.left.arrow.right / checkmark). |
| Contrast | Yellow key/tile ink #1A1A1A-ish (`Color(white: 0.1)`), green/gray white, at least 3:1. Ink capsule label pinned to `systemBackground`, at least 4.5:1 in light and dark (measure). Status text `.primary` / `Theme.problem` (#C4271C light, #FF6961 dark, at least 4.5:1) on regular glass. Gray marks on cards use #787C7E (at least 3:1 on dark cards). |
| Light / dark | All tile colors dynamic pairs; ink tint follows `.primary`. |
| Targets | Dock elements ≥ 52pt; everything else ≥ 44pt. |

## 17. Acceptance checklist (screenshots on the iOS 26.2 simulator)

Devices: **iPhone 11** (light and dark), **iPhone 17 Pro** (default), **iPad** (any 26.2 iPad, portrait).

Build / project
- [ ] `IPHONEOS_DEPLOYMENT_TARGET = 26.0` in both project configs; `MARKETING_VERSION = 1.5` and `CURRENT_PROJECT_VERSION = 7` in both app configs; no `#available` in `ios/WordleSolver/`.
- [ ] Builds with no warnings introduced; all 20 XCTests pass; model files show no diff.
- [ ] `grep -r "PrimaryAction\|SecondaryAction\|ellipsis.circle\|character.cursor.ibeam\|tabItem" ios/WordleSolver` returns nothing.

iPhone 11, light, mid-paint (3 of 5 painted)
- [ ] Headline word, count line ("2,315 → N answers fit ›") and claim are flat text on white, above the grid, fully visible.
- [ ] All six rows visible without scrolling; tiles are 52pt squares, hard corners, no glass.
- [ ] Dock floats above the tab bar: three separate tinted capsules (Gray, Yellow, Green) with readable labels (dark ink on Yellow); under them the clear capsule reads "Paint 2 more" in primary color, plus the keyboard circle.
- [ ] Yellow and Green keys read as the same hues as the painted tiles (else flip `GlassTuning.solidFills`).
- [ ] Nav bar: "Guess 1 of 6" with subtitle "Classic"; Undo leading; tree and ellipsis as two separate glass circles trailing.

iPhone 11, dark, ready (5 painted)
- [ ] Primary capsule is ink (white) glass reading "Submit" in black, ≥ 4.5:1; it sits exactly where "Paint N more" was.
- [ ] Gray key is distinguishable from the black ground and from untinted glass.
- [ ] No system blue anywhere.

Problem
- [ ] Painting an impossible pattern shows red "No answer fits these colors" with the triangle in the primary capsule; keys stay live; error haptic only from `message`.

Finished (won)
- [ ] Keys are gone; dock is one row: ink "New puzzle" capsule + undo circle; solved row sits fully clear above the dock; headline shows the solved word and "Solved in N of 6".

Waiting
- [ ] With no recommendation yet, keys stay in place dimmed; capsule shows spinner + "Finding the best word…"; nothing jumps when the word arrives.

Custom word
- [ ] After "Played a different word", a "Use SALET" capsule sits left of the circle and the primary capsule narrows; tapping it restores the suggestion.

Strategy tree (iPhone 11, depth 1)
- [ ] Large sheet zooms out of the tree toolbar button; close (xmark) glass button top trailing; path tiles flat; filter keys flat 6pt rectangles inside the list.
- [ ] "Submit these colors" is a full-width ink glass button pinned at the bottom; outcome rows scroll beneath it; label legible light and dark.

A sheet: Possible answers (iPhone 11)
- [ ] Opens as a standard sheet at medium, the count line still visible; lists the painted matches when tiles are painted; the board visible above; search field visible; close xmark; rows flat; dragging to large works.

History tab (iPhone 11)
- [ ] Large title "Wordle history", native rows, system glass search field, floating glass tab bar with ink selection; list scrolls under the bars with the soft edge; tab bar does not minimize unexpectedly.

iPad portrait
- [ ] Column ≤ 560pt, centered vertically between bars; tiles up to 78pt; dock ≤ 560pt wide at the bottom; tab bar in system iPad placement; no auto-scroll jump on appear.

Accessibility spot checks (iPhone 17 Pro)
- [ ] Reduce Transparency and Increase Contrast: keys and ink capsule become exact solid fills; empty-tile borders darken under Increase Contrast.
- [ ] Differentiate Without Color: key symbols show on dock and tree keys; tile corner symbols show.
- [ ] Reduce Motion: no morphs or flips; cross-fades only.
- [ ] AX3 text: dock capped, labels legible; board scrolls under the dock; open row auto-scrolls above it after each Submit.
- [ ] VoiceOver: order as in section 16; the not-ready capsule is not announced as a "Submit" button; "Ready to submit" announced once per turn.

Docs
- [ ] DESIGN.md, PRODUCT.md, README.md and the previous direction contract updated per 3.3 and 12.

## 18. Risks and fallbacks
1. **Tinted glass hue fidelity** (yellow on white, dark gray #3A3A3C on black, white on translucent green): set `GlassTuning.solidFills = true`. One flag, exact colors, glass at the rim.
2. **Ink glass in dark mode** may be too translucent for black text: same flag also forces the solid ink fill; or raise only the ink capsule to solid.
3. **Glass value change on one `glassEffectID` may snap** instead of animating: acceptable (state is still right); if it looks broken, cross-fade the label with `.contentTransition(.opacity)` and keep the snap.
4. **Container spacing 8 vs gaps 10**: tune on device; keys must never touch at rest.
5. **`contentInsets` may not include bar insets**: use the alternative measurement in 5.2.
6. **Zoom + medium detent** on Possible answers glitches: pass `nil` source for answers (standard sheet). Applied in round 2.
7. **`.glassProminent` overrides the pinned tree label color**: use the dock ink recipe (section 8).
8. **safeAreaBar inside a Tab's NavigationStack** overlapping the floating tab bar or doubling insets with the alert keyboard: verify on iPhone 11 and 17 Pro; the bar must sit above the tab bar.
9. **Deployment target 26.0** is one-way; acceptable for the single iOS 26+ user.
