---
version: 1
slug: "direct-typing-spec"
builds_on: "liquid-glass-spec (feature/liquid-glass, uncommitted)"
primary_target: "ios/WordleSolver/SolverBoard.swift"
related_targets:
  - "ios/WordleSolver/WordDraft.swift (new)"
  - "ios/WordleSolver/BoardStyle.swift"
  - "ios/WordleSolver/SolverSheets.swift"
  - "ios/WordleSolverTests/WordDraftTests.swift (new)"
  - "ios/WordleSolver.xcodeproj/project.pbxproj"
  - "DESIGN.md, README.md, PRODUCT.md, .impeccable/surfaces/*.md"
base_proposal: "A: The open row is the text field (judges 8 / 8 / 7, total 23 of 30)"
grafted_from: "B (Done = accept, revert only when it differs, onKeyPress start), C (row shake, 1/2/3 keys, gated count)"
version_bump: "MARKETING_VERSION 1.6, CURRENT_PROJECT_VERSION 8"
owner_request: "I want to be able to directly type in the word."
---

# Direct word typing: final build spec

Branch `feature/liquid-glass`, worktree `worktrees/liquid-glass`. Build this on top of the
uncommitted Liquid Glass work, in one pass. Model files are **not touched**: `SolverSession.swift`,
`WordCatalog.swift`, `StrategyTree.swift` (model part), `DailyHistory.swift`, `PlayArchive.swift`
and `Native/`. The 20 existing XCTests must pass unchanged. 7 new tests cover the new view-side
value type (section 6.6).

## 1. Thesis

The board already holds the colors. With this change it holds the word too. Tap the keyboard
circle in the dock and the open row becomes the input. The system keyboard rises, the dock
shrinks to one glass row riding on top of it, and each letter lands in the next tile. The
existing 3pt ink "selected" border marks the slot the next letter fills. On the fifth letter the
word is checked at once:
- If it is valid, it commits with no confirm step. The keyboard drops, the paint keys come back
  and the first unpainted tile is selected.
- If it is invalid, the letters stay on the row and the status capsule turns red with the
  reason. One Delete fixes it.

Colors already painted are kept, because they are what Wordle showed for the word actually
played. Nothing changes until commit, so cancelling costs nothing.

Playing the suggestion does not change at all: the row is pre-filled, tile taps still select and
cycle colors, the keyboard never appears, 5 paints plus Submit. No alert. No letter keyboard is
drawn.

**Tap counts**

| Path | Today | After |
|---|---|---|
| Play the suggestion | 5 paints + Submit = 6 | 6 (unchanged, no keyboard) |
| Own word | circle + 5 letters in an alert + "Use word" + 5 paints + Submit = 13 | circle + 5 letters (auto-commit) + 5 paints + Submit = **12** |
| Typo the list rejects (CRANX) | 13 + reopen + 5 + confirm = 20 | **+2** (Delete, letter) |
| Valid typo already committed (CRANK) | +7 | circle + Delete + letter = **+3** (colors kept) |
| Painted SALET, then remembered CRANE (WE-4) | 7 + 5 repaints + Submit = 13 | circle + 5 letters + Submit = **7** |
| Hardware keyboard, own word | not possible | 5 letters (the first one starts typing) + 1/2/3 ×5 + Return = 11 keys, 0 touches |

## 2. Decisions (conflict log)

Conflicts are resolved by the speed lens first (next word, fastest path), then by native
correctness.

| Question | Decision | Why / source |
|---|---|---|
| Base | Proposal A: the open row's five tiles are the input; the 3pt ink border is the insertion point | Top score from all three judges; the only proposal where the board is the input and not a mirror of it |
| Input mechanism | A `UIKeyInput` `UIView` wrapped in `UIViewRepresentable`, placed once outside the grid | Allows autocorrect, spell check, inline prediction, smart insert and Writing Tools to all be turned off, and empties the input assistant. With no QuickType strip, the SE keeps 44pt. Gives no caret, no edit menu, and Delete-on-empty fires. Hidden clear-tint TextField (C) rejected; a visible dock field (B) rejected |
| Tile tap on an unpainted row opens the keyboard (A) | **Dropped** | All three judges: it breaks tap-to-select and tap-to-cycle on the suggestion path, for touch and for VoiceOver. Tile taps are unchanged; during typing they do nothing |
| Entry points | Dock circle (`keyboard`), the menu item "Type a word", ⌘K, and the first hardware letter | One action, `startTyping()`, behind all four |
| Placeholder | On the suggestion, the row **empties** and the headline still says SALET. On the player's own committed word, the row shows it **dimmed** ("pristine"): a letter replaces it, Delete trims it to four letters | J3 rejects a dimmed suggestion. All three want cheap re-entry on the player's own word (J1/J2 pristine, J3 "Delete trims the committed word") |
| Commit | Auto-commit on the fifth valid letter; no "Use CRANE" step | Speed lens; B's confirm step is rejected by two judges. A valid typo is cheap to fix (circle + Delete + letter) |
| Return / Done | Means accept, never discard. With nothing typed, or a pristine word, it closes (the row keeps its word). With a partial word it stays open and speaks "N more letters". With an invalid word it repeats the error | J2 (native correctness) over A's Done-cancels |
| Cancel | Hide-keyboard circle, Esc, ⌘K, opening any sheet or alert, Undo / Submit from the tree (history change), tab switch, external resign | Nothing is mutated while typing, so cancel is just `draft = nil` |
| Swipe to dismiss / tap outside | `.scrollDismissesKeyboard(.never)`; tapping the board outside the row does nothing | Protects a half-typed word (A/J2). Rejects B's state where the keyboard is down but entry is still open |
| Marks when the word changes | **Kept**, for a typed commit **and** for `choose()` (Possible answers, "Use SALET"). One policy, behind `EntryTuning.keepsMarksOnWordChange` | WE-4; J3 "pick one policy for both". The flag falls back to clearing |
| "Use SALET" while typing | Shown only when it differs from cancel, i.e. when the row held the player's own word (`showsRevert`) | J2 |
| Dock while typing | One row: status capsule + optional revert + circle `keyboard.chevron.compact.down`. The paint keys dematerialize | A/J1/J2/J3. The critique's `ToolbarItemGroup(.keyboard)` accessory bar is rejected: it would be glass on glass, and a second bar |
| Hardware start | `.focusable(interactions: .edit)` + `.onKeyPress(characters: .letters)` on the board column, **gated by the verification in 14.5**. ⌘K on the circle is always present | J1 + J2 include it, J3 defers it. Speed lens includes it; native lens adds the gate. The GCKeyboard always-armed responder (A) is rejected by all three |
| Hardware paint / submit | Bare-key `1` `2` `3` on the glass paint keys; Return = `.defaultAction` on Submit | J1/J2. Software-keyboard digits never paint: the paint keys are not in the hierarchy while typing, and the responder drops non-letters |
| Invalid-word motion | Short row shake (Reduce Motion: none) + `.error` haptic + red capsule | Critique, J3. A generic iOS passcode idiom, not the NYT toast |
| Error copy | "Not an accepted word" / "Not in Classic answers only", mapped in the view | Every judge; WE-8. Deliberately not NYT's "Not in word list" |
| Completion chips, custom QWERTY, interleaved type-and-paint | Not built | Rejected by the judges (section 13) |

## 3. Critique and audit findings

### Adopted in this change
| ID | Finding | How |
|---|---|---|
| WE-1 / audit P1 | Modal alert for routine input | Alert, `askWord`, `draftWord` and `useTypedWord()` deleted; typing happens in the open row |
| WE-2 / audit P2 | An invalid word throws the letters away | Letters stay; problem in the capsule; one Delete clears it |
| WE-3 | No constraints, no preview | Five slots, A–Z only, extra input ignored, a "N more letters" countdown |
| WE-4 | Changing the word erases colors | Marks kept on every word change (flag `EntryTuning.keepsMarksOnWordChange`) |
| WE-5 | The claim describes SALET while the row holds CRANE | While `showsRevert`, the claim reads "For SALET: Optimal · 3.421 avg · 5 max" |
| WE-6 | One concept, four names | One name, **"Type a word"**: circle label, menu item, ⌘K title, help. The status while typing reads "Type the word you played" |
| WE-7 (copy only) | The answers footer claims it is where you enter a played word | Footer becomes "Tap a word to play it instead." |
| WE-8 | Jargon error copy | `SolverSession.entryProblem(_:)` (an extension in a view-side file) maps the copy for typing **and** for `submit()` errors |
| WE-9 / audit P2 hardware (part) | No hardware-keyboard path | Letters start typing; typing, Delete, Return and Esc go through the responder; 1/2/3 paint; Return submits; ⌘K |
| B-1 | Status wraps beside "Use SALET" | With the revert shown, the untouched-row status is "Paint each tile" |
| B-2 | Help says "beside Submit" | Help rewritten (6.4) |
| B-4 | SE open row under the keyboard | Frozen tile size + one-row dock + auto-scroll (section 9) |
| Audit P2 perf (part) | Matching recomputed every render | `painted` is false while typing, so no `matching` runs per keystroke |

### Left for later (named so they are not lost)
- WE-7 list source: make Possible answers independent of `openWord` and `matches`.
- B-3: "New puzzle" asks for confirmation in the menu but not in the dock.
- B-5: AX "Yellow" label at the capsule edge.
- Audit P2 iPad: the title and subtitle are lost under the top tab bar.
- Audit P2 iPhone landscape: no compact-height layout. Typing in landscape works but shows about one row.
- Audit P2 perf: memoize `matches` per `(openWord, marks)`.
- Audit P3: claim contrast.
- Audit P3: duplicate Undo when finished.
- Shortcuts ⌘Z and ⌘N.
- Completion chips (only if measured custom-word turns prove slow).

## 4. Verified APIs

Checked against `iPhoneSimulator27.0.sdk` arm64 swiftinterfaces and UIKit headers. `UI` = SwiftUI,
`CORE` = SwiftUICore. Two probe files with the exact code shapes below typechecked clean with:
`swiftc -typecheck -target arm64-apple-ios26.0-simulator -swift-version 5`.
None of these needs `#available` on the 26.0 target.

| API | Avail. | Where |
|---|---|---|
| `UIKeyInput` (`hasText`, `insertText`, `deleteBackward`) | iOS 3.2 | UITextInput.h:28 |
| `UITextInputTraits`: `spellCheckingType`, `smartInsertDeleteType`, `inlinePredictionType`, `mathExpressionCompletionType`, `writingToolsBehavior` | 5 / 11 / 17 / 18 / 18 | UITextInputTraits.h:254, 257, 260, 262, 282 |
| `UITextAutocapitalizationType.allCharacters`, `UIReturnKeyType.done`, `UIKeyboardType.asciiCapable` | old | UITextInputTraits.h:26, 179 |
| `UIResponder.inputAssistantItem` | iOS 9 | UIResponder.h:162 |
| `UIKeyCommand.inputEscape` | iOS 7 | UIResponder.h:190 |
| `UIKeyCommand.wantsPriorityOverSystemBehavior` | iOS 15 | UIKeyCommand.h:52 |
| `UIResponder.keyboardWillShowNotification`, `.keyboardDidHideNotification`, `.keyboardWillChangeFrameNotification` (fallback) | old | UIWindow.h:132, 135, 145 |
| `View.scrollDismissesKeyboard(_:)`, `ScrollDismissesKeyboardMode.never` | iOS 16 | UI 15583, 15598 |
| `View.onKeyPress(characters:phases:action:)`, `KeyPress.characters / .modifiers`, `KeyPress.Result` | iOS 17 | UI 25194, 25201+ |
| `View.focusable(_:interactions:)`, `FocusInteractions.edit` | iOS 17 | UI 28971, 28980 |
| `View.focusEffectDisabled(_:)` | iOS 17 | UI 28974 |
| `View.defaultFocus(_:_:priority:)` | iOS 17 | UI 5465 |
| `@FocusState`, `.focused(_:)` | iOS 15 | UI |
| `@AccessibilityFocusState`, `.accessibilityFocused(_:)` | iOS 15 | UI 27386, 27443 |
| `View.keyboardShortcut(_:modifiers:)`, `View.keyboardShortcut(_ shortcut: KeyboardShortcut?)`, `KeyboardShortcut.defaultAction` | iOS 14 / 15.4 | UI 26821, 26828, 26861 |
| `KeyEquivalent.escape` | iOS 14 | UI 26882 |
| `View.sensoryFeedback(_:trigger:)` | iOS 17 | UI 2547 |
| `View.accessibilityAction(named:_:)`, `View.accessibilityActions(_:)` | iOS 14 / 16 | UI 31650, 31664 |
| `AccessibilityTraits.updatesFrequently` | iOS 13 | CORE 7869 |
| `AccessibilityNotification.Announcement` / `.LayoutChanged` | iOS 17 | Accessibility 222, 229 |
| `View.keyframeAnimator(initialValue:trigger:content:keyframes:)` | iOS 17 | CORE 2878 |
| `ContentTransition.numericText(value:)`, `.symbolEffect(.replace)` | iOS 17 | (already in use) |
| `View.safeAreaBar(edge:alignment:spacing:content:)` | iOS 26 | UI 22280 (already in use) |
| SF Symbols `keyboard`, `keyboard.chevron.compact.down`, `exclamationmark.triangle.fill` | 2019 set | CoreGlyphs name_availability |

Not used:
- `textInputSuggestions` and `textInputCompletion` are macOS-only.
- `ToolbarItemPlacement.keyboard` would put glass on glass.
- `GCKeyboard` is rejected (always-armed responder).

## 5. State machine

### 5.1 View state (SolverBoard), all new unless noted
```swift
/// Non-nil while the player types into the open row. Nothing else changes until it commits.
@State private var draft: WordDraft?
/// Why a complete draft can't be used ("Not an accepted word"); cleared by Delete.
@State private var draftProblem: String?
/// Bumped on each rejected word: error haptic and row shake.
@State private var rejects = 0
/// Tile sizing reads this; it stops following the viewport while typing or while a keyboard is up.
@State private var restViewport: CGFloat = 0
@State private var keyboardUp = false
@FocusState private var boardFocused: Bool
@AccessibilityFocusState private var rowFocused: Bool
// deleted: askWord, draftWord
```
Derived:
```swift
private var typing: Bool { draft != nil }
private var freezesSizing: Bool { typing || keyboardUp }
/// The word in the open row when the player chose it instead of the suggestion.
private var ownWord: String? { playedWord.flatMap { $0 != session.recommendation ? $0 : nil } }
private var painted: Bool { !typing && marks.contains { $0 != nil } }   // was: marks.contains
```
`playedWord`, `marks`, `selected` and `message` are **never written while typing**. They change
only in `choose(_:)` at commit.

### 5.2 Dock state precedence
`finished` > typing with a problem (`.problem(draftProblem)`) > `.typing(left:replacing:)` >
`message` problem > `waiting` > "no answer fits" > `painting` / `ready`.

```swift
private enum DockState: Equatable {
    case waiting, painting(left: Int), problem(String), ready, finished
    case typing(left: Int, replacing: Bool)
}
private var dockState: DockState {
    if session.finished { return .finished }
    if let draft {
        if let draftProblem { return .problem(draftProblem) }
        return .typing(left: draft.left, replacing: draft.isPristine)
    }
    if let message { return .problem(message) }
    guard openWord != nil else { return .waiting }
    if painted && matches.isEmpty { return .problem("No answer fits these colors") }
    let left = marks.filter { $0 == nil }.count
    return left == 0 ? .ready : .painting(left: left)
}
```
`DockKey` gains `let typing: Bool`. `private extension DockState` gains `var isTyping: Bool`.
Typing never goes through the 0.2s waiting debounce. In `.onChange(of: dockState)`, replace
`beforeWaiting = old` with `beforeWaiting = old.isTyping || old.isProblem ? .waiting : old`, so
cancelling while waiting never flashes the typing label for 0.2s.

### 5.3 States

| # | State | Open row | Dock | Keyboard |
|---|---|---|---|---|
| S1 | Idle, suggestion, unpainted | SALET in ink, typed borders, ink border on `selected` | Keys + "Paint each tile to match Wordle" + `keyboard` circle | down |
| S2 | Idle, painting / ready / problem | As today, marks shown | As today | down |
| S3 | Idle, own word (CRANE) | CRANE, marks as painted | Keys + status ("Paint each tile" when 5 left) + "Use SALET" + circle; claim prefixed "For SALET:" | down |
| T0 | Typing, empty (entered on the suggestion, or while waiting) | 5 empty tiles, caret (3pt ink) on tile 1, marks hidden | One row: "Type the word you played" + `keyboard.chevron.compact.down` circle | up |
| T1 | Typing, pristine (entered on own word CRANE) | CRANE in secondary ink on empty borders, caret on tile 1 | "Type a new word" + "Use SALET" + hide circle | up |
| T2 | Typing, partial (CR) | C R in ink with typed borders, caret on tile 3, tiles 4–5 empty | "3 more letters" (numericText; "1 more letter") + revert if `showsRevert` + hide circle | up |
| T3 | Typing, invalid (CRANX) | 5 typed tiles, no caret; row shook once | Red triangle "Not an accepted word" / "Not in Classic answers only" + hide circle | up |
| W | Waiting (no recommendation) | 5 empty tiles (not buttons) | Dimmed keys, spinner "Finding the best word…", circle live | down |
| F | Finished | no open row | "New puzzle" + undo circle; typing unreachable; ⌘K and hardware letters inert | down |

### 5.4 Transitions

| From | Event | Effect | To |
|---|---|---|---|
| S1/S2/S3/W | Circle, menu "Type a word", ⌘K | `startTyping()` | T0, or T1 if `ownWord != nil` |
| S1/S2/S3/W | Hardware letter (gated, 14.5) | `startTyping(with: letter)` | T2 |
| T0/T2 | Letter (A–Z, any case; paste/dictation filtered) | append; caret advances | T2, or commit/T3 at 5 |
| T1 | Letter | placeholder dropped, letters = [that letter] | T2 |
| T1 | Delete | letters = CRAN, pristine off | T2 (1 more letter) |
| T2 | Delete | drop last letter | T2 / T0 |
| T3 | Delete | drop last letter, `draftProblem = nil` | T2 |
| T3 | Letter | ignored (row full) | T3 |
| T2 → 5th letter, valid | `finishDraft` | `choose(w)` (marks kept, `selected` = first unpainted), `draft = nil`, announce | S2/S3 (ready if all 5 marks were painted and they fit) |
| T2 → 5th letter, invalid | `finishDraft` | `draftProblem = copy`, `rejects += 1` (haptic + shake), the speech path announces it | T3 |
| T0 / T1 | Return (Done) | `cancelTyping()` (the row keeps its word) | S* |
| T2 | Return | stay; announce "N more letters" | T2 |
| T3 | Return | `rejects += 1` | T3 |
| T* | Hide circle, Esc, ⌘K | `cancelTyping()` | S* (unchanged row, marks back) |
| T1/T2/T3 with revert | "Use SALET" | `cancelTyping(); choose(recommendation)` (marks kept) | S1/S2 |
| T* | `panel` set (any sheet, incl. tree and count line) | `cancelTyping()` | S*, sheet up |
| S*, sheet up | Circle, menu, ⌘K, 1/2/3 | none: `startTyping()` guards `panel == nil`, and the dock is `.disabled(panel != nil)` so its shortcuts are inert | S*, sheet up |
| T* | `confirmReset` true | `cancelTyping()` | alert |
| T* | `history.count` changes (toolbar Undo, tree Submit) | `clearRow()` also clears the draft | next row S1 / F |
| T* | Tab switch (`onDisappear`), external resign (`onEnded`), `becomeFirstResponder` failed twice | `cancelTyping()` | S* |
| T* | App to background and back (Wordle on the same phone) | nothing: the responder and the draft survive | T* |
| T* | Recommendation streams in (waiting → word) | headline updates; the draft is untouched | T* |

## 6. Per-file changes

### 6.1 New: `ios/WordleSolver/WordDraft.swift`
Pure value type plus the copy mapping. The app target uses a synchronized folder, so no
pbxproj edit is needed.
```swift
import Foundation

/// The word being typed into the open row: ASCII letters only, uppercase, at most five,
/// edited from the end like the row itself.
struct WordDraft: Equatable {
    /// Typed letters, uppercase.
    private(set) var letters: [Character] = []
    /// A word already in the row, shown dimmed until the first key: a letter replaces it,
    /// Delete keeps all but its last letter.
    private(set) var placeholder: [Character] = []

    init(replacing word: String? = nil) {
        placeholder = word.map { Array($0.uppercased()) } ?? []
    }

    var isPristine: Bool { !placeholder.isEmpty }
    var isComplete: Bool { letters.count == 5 }
    var left: Int { 5 - letters.count }
    var word: String { String(letters).lowercased() }
    /// The slot the next letter fills; nil once five letters are in.
    var caret: Int? { isPristine ? 0 : isComplete ? nil : letters.count }
    /// Five tile letters, "" for an empty slot.
    var slots: [String] {
        let shown = isPristine ? placeholder : letters
        return (0..<5).map { $0 < shown.count ? String(shown[$0]) : "" }
    }

    /// Appends the ASCII letters in `text` (any case) up to five; everything else is dropped,
    /// so pasted or dictated text ("Crane.") lands as CRANE. Returns whether the draft changed.
    @discardableResult mutating func insert(_ text: String) -> Bool {
        let incoming = Array(text.filter { $0.isASCII && $0.isLetter }.uppercased())
        guard !incoming.isEmpty, isPristine || !isComplete else { return false }
        if isPristine { placeholder = []; letters = [] }
        letters.append(contentsOf: incoming.prefix(5 - letters.count))
        return true
    }

    /// Removes the last letter. On a pristine word it keeps all but the last letter (CRANE → CRAN).
    @discardableResult mutating func deleteBackward() -> Bool {
        if isPristine {
            letters = Array(placeholder.dropLast())
            placeholder = []
            return true
        }
        return letters.popLast() != nil
    }
}

extension SolverSession {
    /// Why the board can't take `word`, in the player's terms; nil when it is a legal guess now.
    /// "Classic answers only" names itself when the word is real but outside that list.
    func entryProblem(_ word: String) -> String? {
        guard !finished, (try? validateGuess(word)) == nil else { return nil }
        if rules.dictionary == .answersOnly, frequency(of: word) != nil { return "Not in Classic answers only" }
        return "Not an accepted word"
    }
}
```
`frequency(of:)` keys are exactly the accepted-word list (`WordCatalog` enforces
`Set(frequencies.keys) == Set(allWords)`), so a non-nil frequency means the word is real.

### 6.2 `BoardStyle.swift`

**a) Tile placeholder.** Add `var placeholder = false` after `selected`:
- Letter foreground: `placeholder ? .secondary : (mark?.foreground ?? .primary)`.
- `border`: `if selected { .primary } else if letter.isEmpty || placeholder { Theme.tileBorder } else { Theme.tileBorderTyped }`.
- Doc comment on `selected`: "The open row's tile the paint keys color next, or, while typing, the slot the next letter fills."

**b) Tuning flag**, next to `GlassTuning`:
```swift
/// Flip to false if keeping painted colors when the row's word changes confuses more than it helps.
enum EntryTuning { static let keepsMarksOnWordChange = true }
```

**c) PaintKeys hardware shortcuts.** Add `var shortcuts = false`. In the `.glass` branch, after
`glassEffectID`, apply
`.keyboardShortcut(shortcuts ? KeyboardShortcut(KeyEquivalent(Character(String(mark.rawValue + 1))), modifiers: []) : nil)`
(1 Gray, 2 Yellow, 3 Green). The flat tree keys get none.

**d) Letter responder** (new, at the end of the file):
```swift
/// The open row's keyboard input: a bare UIKeyInput, so the system keyboard shows no caret, edit
/// menu, predictions or Writing Tools, and Delete reaches the row even when it is empty.
final class LetterInputView: UIView, UIKeyInput {
    var autocapitalizationType: UITextAutocapitalizationType = .allCharacters
    var autocorrectionType: UITextAutocorrectionType = .no
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var inlinePredictionType: UITextInlinePredictionType = .no
    var mathExpressionCompletionType: UITextMathExpressionCompletionType = .no
    var writingToolsBehavior: UIWritingToolsBehavior = .none
    var keyboardType: UIKeyboardType = .asciiCapable
    var returnKeyType: UIReturnKeyType = .done
    var textContentType: UITextContentType! = nil
    var onInsert: (String) -> Void = { _ in }
    var onDelete: () -> Void = {}
    var onEscape: () -> Void = {}
    /// Focus left without the board asking (an alert, another responder): treated as cancel.
    var onEnded: () -> Void = {}
    var resigningOnPurpose = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        // No iPadOS shortcuts bar for this responder.
        inputAssistantItem.leadingBarButtonGroups = []
        inputAssistantItem.trailingBarButtonGroups = []
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var hasText: Bool { true }   // Delete must always arrive (pristine trim, empty row)
    override var canBecomeFirstResponder: Bool { true }
    func insertText(_ text: String) { onInsert(text) }   // Return arrives as "\n"
    func deleteBackward() { onDelete() }

    override var keyCommands: [UIKeyCommand]? {
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        escape.wantsPriorityOverSystemBehavior = true
        return [escape]
    }
    @objc private func escapePressed() { onEscape() }

    @discardableResult override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned && !resigningOnPurpose { onEnded() }
        resigningOnPurpose = false
        return resigned
    }
}

struct LetterInput: UIViewRepresentable {
    var listening: Bool
    var onInsert: (String) -> Void
    var onDelete: () -> Void
    var onEscape: () -> Void
    var onEnded: () -> Void
    /// becomeFirstResponder failed twice (a menu or alert still held the key window).
    var onFailedToListen: () -> Void

    func makeUIView(context: Context) -> LetterInputView { LetterInputView(frame: .zero) }

    func updateUIView(_ view: LetterInputView, context: Context) {
        view.onInsert = onInsert
        view.onDelete = onDelete
        view.onEscape = onEscape
        view.onEnded = onEnded
        if listening, !view.isFirstResponder {
            // One runloop later: a dismissing menu still holds the key window during this update.
            DispatchQueue.main.async {
                guard view.window != nil, !view.isFirstResponder, !view.becomeFirstResponder() else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if !view.isFirstResponder && !view.becomeFirstResponder() { onFailedToListen() }
                }
            }
        } else if !listening, view.isFirstResponder {
            view.resigningOnPurpose = true
            view.resignFirstResponder()
        }
    }
}
```

### 6.3 `SolverBoard.swift`

**a) State.** As in 5.1. Delete `askWord` and `draftWord`.

**b) Sizing** (fixes the tiles collapsing to the 40pt floor when the keyboard rises):
- `tileSide`: replace both uses of `viewport` with `restViewport`.
- Column: `.frame(minHeight: sizeClass == .regular ? restViewport : 0)` (iPad keeps its centering
  and scrolls instead of re-centering mid-word).
- Geometry:
  ```swift
  .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
      viewport = $0
      if !freezesSizing { restViewport = $0 }
  }
  .onChange(of: freezesSizing) { _, frozen in if !frozen { restViewport = viewport } }
  .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
  .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in keyboardUp = false }
  ```
  `keyboardUp` holds the freeze until the keyboard has fully gone. Otherwise the two-row dock
  returning a frame before the keyboard leaves would shrink the tiles for one frame.
- `overflows` keeps the live `viewport`. The existing `.onChange(of: viewport) { scrollToFocus(proxy) }`
  already scrolls the open row's bottom to just above the dock when the keyboard rises and
  clamps back when it falls. No new scroll code.
- ScrollView: add `.scrollDismissesKeyboard(.never)`.

**c) Responder**, attached once to the ScrollView. It must not be inside the grid: Submit moves the
open row to a new `ForEach` branch and would tear the responder down.
```swift
.background {
    LetterInput(listening: typing,
                onInsert: receive, onDelete: deleteLetter, onEscape: cancelTyping,
                onEnded: { if typing { cancelTyping() } }, onFailedToListen: cancelTyping)
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
}
```

**d) Hardware start** (gate 14.5), on the column `VStack` inside the ScrollView:
```swift
.focusable(!session.finished && panel == nil, interactions: .edit)
.focused($boardFocused)
.focusEffectDisabled()
.onKeyPress(characters: .letters, phases: .down) { press in
    guard press.modifiers.isSubset(of: [.shift, .capsLock]), press.characters.count == 1,
          press.characters.unicodeScalars.allSatisfy(\.isASCII) else { return .ignored }
    startTyping(with: press.characters)
    return .handled
}
```
Add `.defaultFocus($boardFocused, true)` on the ScrollView. Only letters are claimed. Digits,
Return, Tab, arrows and space pass through to the shortcuts and to Full Keyboard Access.

**e) Grid.** The open row also renders while typing during waiting:
```swift
} else if index == session.history.count, !session.finished, typing || openWord != nil {
    openRow(number: index + 1)
}
```
`openRow(number:)` picks `typingRow(draft, number:)` when `draft != nil`, otherwise
`paintRow(word, number:)`. `paintRow` is today's `openRow` body plus one modifier on each tile
button: `.accessibilityAction(named: "Type a word") { startTyping() }`.

```swift
private func typingRow(_ draft: WordDraft) -> some View {
    let slots = draft.slots
    return tiles { c in Tile(letter: slots[c], selected: c == draft.caret, placeholder: draft.isPristine) }
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : rejects) { row, x in
            row.offset(x: x)
        } keyframes: { _ in
            CubicKeyframe(-6, duration: 0.06); CubicKeyframe(6, duration: 0.08)
            CubicKeyframe(-3, duration: 0.07); CubicKeyframe(0, duration: 0.09)
        }
        .contentShape(Rectangle())
        .onTapGesture {}   // taps keep typing; they never select or paint
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Word you played")
        .accessibilityValue(draftSpeech(draft))
        .accessibilityHint("Type on the keyboard. Delete removes the last letter.")
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityFocused($rowFocused)
        .accessibilityAction(named: "Hide keyboard") { cancelTyping() }
        .accessibilityActions {
            if showsRevert, let s = session.recommendation {
                Button("Use \(s.uppercased())") { cancelTyping(); choose(s) }
            }
        }
}

private func draftSpeech(_ d: WordDraft) -> String {
    if d.isPristine { return "\(d.slots.joined()), will be replaced. Type a new word, or delete to edit it" }
    if d.letters.isEmpty { return "Empty. 5 letters to type" }
    let spelled = d.letters.map(String.init).joined(separator: ", ")
    if let draftProblem { return "\(spelled). \(draftProblem)" }
    return "\(spelled). \(d.left) more letter\(d.left == 1 ? "" : "s")"
}
```
Marks are not drawn while typing (`Tile(mark: nil)`), and neither are their DWC symbols. Both come
back on commit or cancel.

**f) Actions** (new or changed):
```swift
private func startTyping(with text: String = "") {
    guard !session.finished else { return }
    if draft == nil {
        draft = WordDraft(replacing: ownWord)
        draftProblem = nil
        message = nil
        if voiceOver { rowFocused = true }
    }
    if !text.isEmpty { receive(text) }
}

private func receive(_ text: String) {
    guard var d = draft else { return }
    if text == "\n" { returnPressed(); return }
    guard d.insert(text) else { return }
    draft = d
    if d.isComplete { finishDraft(d.word) }
}

private func deleteLetter() {
    guard var d = draft, d.deleteBackward() else { return }
    draft = d
    draftProblem = nil
}

/// The fifth letter: a legal word commits at once, anything else stays on the row with the reason.
private func finishDraft(_ word: String) {
    if let problem = session.entryProblem(word) {
        draftProblem = problem          // dockState → .problem: spoken by the existing debounce
        rejects += 1                    // haptic + shake
        return
    }
    let left = marks.filter { $0 == nil }.count
    choose(word)
    cancelTyping()
    paintSpeech = "Using \(word.uppercased())" + (left == 5 ? ". Paint each tile" : "")
    speechTick += 1                     // merges with "Ready to submit" / a problem, as for a paint
}

/// Done accepts, never discards: nothing typed closes; a partial word stays open.
private func returnPressed() {
    guard let d = draft else { return }
    if d.isPristine || d.letters.isEmpty { cancelTyping() }
    else if draftProblem != nil { rejects += 1 }
    else { announce("\(d.left) more letter\(d.left == 1 ? "" : "s")") }
}

private func cancelTyping() {
    guard draft != nil else { return }
    draft = nil
    draftProblem = nil
    DispatchQueue.main.async { boardFocused = true }   // hardware letters keep working
}

/// One policy for every word change (typed, Possible answers, "Use SALET"): painted colors stay.
private func choose(_ word: String) {
    playedWord = word
    if !EntryTuning.keepsMarksOnWordChange { marks = Array(repeating: nil, count: 5) }
    selected = marks.firstIndex(of: nil) ?? selected
    message = nil
}
```
- `clearRow()` also sets `draft = nil; draftProblem = nil`.
- `submit()` catch becomes `message = session.entryProblem(word) ?? error.localizedDescription`.
  This covers a played word that a dictionary switch has just made illegal.
- Delete `useTypedWord()`.
- Add these cancel hooks next to the existing `onChange`s:
  - `.onChange(of: panel) { _, new in if new != nil { cancelTyping() } }`
  - `.onChange(of: confirmReset) { _, new in if new { cancelTyping() } }`
  - `.onDisappear { cancelTyping() }`

**g) Dock.**
- Keys: `if state != .finished && !typing { PaintKeys(style: .glass(dockNS), target: paintTarget, shortcuts: true, paint: paint) … }`.
  The existing `.glassEffectTransition(reduceMotion ? .identity : .materialize)` handles the exit and
  re-entry.
- Second row is unchanged in order: `primaryCapsule(state)`, `if showsRevert { revertCapsule }`,
  `otherCircle(state)`. The revert's existing `.matchedGeometry` transition still applies.
- Animation value: `DockKey(state:revert:hidden:typing:)`. Same `.smooth(0.35, extraBounce: 0.04)`;
  Reduce Motion `.easeInOut(0.2)`.
- Container label: `typing ? "Type a word" : "Paint and submit"`.
- `primaryLabel`:
  ```swift
  case .painting(let left):
      Text(left == 5 ? (showsRevert ? "Paint each tile" : "Paint each tile to match Wordle") : "Paint \(left) more")  // B-1
  case .typing(let left, let replacing):
      Text(replacing ? "Type a new word" : left == 5 ? "Type the word you played"
                     : "\(left) more letter\(left == 1 ? "" : "s")")
          .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(left)))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
  ```
  `primaryName` returns the same strings, so the accessible name equals the visible text. Typing
  states are static text: `commits` is false, so there is no hit testing and no button trait, and
  the solid-mode fill is `secondarySystemBackground`, as for status.
- Primary button: add `.keyboardShortcut(state == .ready ? .defaultAction : nil)`. Return submits
  on a hardware keyboard.
- `otherCircle(_ state: DockState)`:
  - action: `if session.finished { session.undo() } else if typing { cancelTyping() } else { startTyping() }`
  - symbol: `finished ? "arrow.uturn.backward" : typing ? "keyboard.chevron.compact.down" : "keyboard"`
    (existing `.symbolEffect(.replace)` content transition)
  - `.keyboardShortcut(state == .finished ? nil : KeyboardShortcut("k", modifiers: .command))`
  - label: `"Undo last guess"` / `"Hide keyboard"` / `"Type a word"`
  - hint: `""` / `"Keeps the word that was in the row."` / `openWord.map { "Replaces \($0.uppercased()) in the open row." } ?? ""`
  - `accessibilityInputLabels`: `["Undo"]` / `["Hide keyboard", "Cancel"]` / `["Type a word", "Keyboard"]`
- Revert capsule action is unchanged (`choose(suggested)`). While typing it is
  `{ cancelTyping(); choose(suggested) }`. Implement it as `if typing { cancelTyping() }; choose(suggested)`.

**h) Headline claim (WE-5).** In `statusLine`, after computing `claim`:
`let shownClaim = showsRevert ? "For \(session.recommendation!.uppercased()): \(claim)" : claim`.
Pass it to `claimLine`. It is guarded by `showsRevert`, which requires a non-nil recommendation.

**i) Toolbar menu.** Replace `Button("Played a different word", systemImage: "keyboard") { askWord = true }`
with `Button("Type a word", systemImage: "keyboard") { startTyping() }`. The responder's deferred
`becomeFirstResponder` and its retry cover the menu still dismissing.

**j) Feedback.** Add `.sensoryFeedback(.error, trigger: rejects)`. Keep the existing `.error` on
`message` and `.selection` on `marks`. A commit with kept marks does not change `marks`, so no
extra tick fires. There is no per-letter haptic: the system keyboard gives key feedback.

**k) Deleted from SolverBoard.swift:**
- the `.alert("Which word did you play?")` block (lines 162–168)
- `askWord`, `draftWord` and `useTypedWord()`
- the "Played a different word" strings

### 6.4 `SolverSheets.swift` (copy only)
- `AnswerList` footer: "Tap a word to play it instead." (WE-7)
- `SolverHelp`, Changing course 1:
  "Played something else? Tap the keyboard button at the bottom (or press ⌘K on a hardware
  keyboard) and type it: the letters fill the open row and the keyboard steps aside after the
  fifth. Colors you already painted stay. You can also pick the word from the
  possible answers."

### 6.5 `project.pbxproj` (app target only)
- `CURRENT_PROJECT_VERSION = 7;` → `8;` at lines 228 (Debug) and 250 (Release).
- `MARKETING_VERSION = 1.5;` → `1.6;` at lines 238 (Debug) and 260 (Release).
- Nothing else. The new Swift files are picked up by the synchronized `WordleSolver` and
  `WordleSolverTests` folders.

### 6.6 Tests: new `ios/WordleSolverTests/WordDraftTests.swift`
No model code changes, but the new typing logic is a pure type, so it gets tests (20 → 27).
```swift
import XCTest
@testable import WordleSolver

final class WordDraftTests: XCTestCase {
    func testInsertKeepsAsciiLettersUppercasedAndCapsAtFive() {
        var d = WordDraft()
        XCTAssertEqual(d.slots, ["", "", "", "", ""]); XCTAssertEqual(d.caret, 0); XCTAssertEqual(d.left, 5)
        XCTAssertTrue(d.insert("c r4a-n"))
        XCTAssertEqual(d.slots, ["C", "R", "A", "N", ""]); XCTAssertEqual(d.caret, 4)
        XCTAssertTrue(d.insert("ex"))
        XCTAssertEqual(d.word, "crane"); XCTAssertTrue(d.isComplete); XCTAssertNil(d.caret)
        XCTAssertFalse(d.insert("s"))
    }
    func testPasteAndDictationAreFiltered() {
        var d = WordDraft(); d.insert(" Crane.\n"); XCTAssertEqual(d.word, "crane")
        var e = WordDraft(); XCTAssertFalse(e.insert("é1 !")); XCTAssertEqual(e.left, 5)
    }
    func testDeleteBackward() {
        var d = WordDraft(); d.insert("crane"); XCTAssertTrue(d.deleteBackward())
        XCTAssertEqual(d.slots, ["C", "R", "A", "N", ""]); XCTAssertEqual(d.left, 1)
        var e = WordDraft(); XCTAssertFalse(e.deleteBackward())
    }
    func testPristineLetterReplacesTheWord() {
        var d = WordDraft(replacing: "crane")
        XCTAssertTrue(d.isPristine); XCTAssertEqual(d.slots.joined(), "CRANE"); XCTAssertEqual(d.caret, 0)
        d.insert("s")
        XCTAssertFalse(d.isPristine); XCTAssertEqual(d.slots, ["S", "", "", "", ""]); XCTAssertEqual(d.caret, 1)
    }
    func testPristineDeleteTrimsForAOneLetterFix() {
        var d = WordDraft(replacing: "crane"); d.deleteBackward()
        XCTAssertFalse(d.isPristine); XCTAssertEqual(d.slots.joined(), "CRAN"); XCTAssertEqual(d.caret, 4)
        d.insert("k"); XCTAssertEqual(d.word, "crank")
    }
    func testPristineIgnoresNonLetters() {
        var d = WordDraft(replacing: "crane"); XCTAssertFalse(d.insert("3 ")); XCTAssertTrue(d.isPristine)
    }
    @MainActor func testEntryProblemNamesTheList() throws {
        let session = SolverSession()
        XCTAssertNil(session.entryProblem("crane"))
        XCTAssertNil(session.entryProblem("adieu"))                       // accepted in Classic normal mode
        XCTAssertEqual(session.entryProblem("cranx"), "Not an accepted word")
        try session.configure(CandidateRules(dictionary: .answersOnly), recentWords: [])
        XCTAssertEqual(session.entryProblem("adieu"), "Not in Classic answers only")
        XCTAssertEqual(session.entryProblem("cranx"), "Not an accepted word")
        XCTAssertNil(session.entryProblem("crane"))
    }
}
```
Verified data: `adieu` is in `guesses.txt` but not `answers.txt`; `crane` is in both; `cranx` is in
neither.

Build and test (from the glass spec; xcodebuild may need to run outside the sandbox for its caches):
```
xcodebuild -project ios/WordleSolver.xcodeproj -scheme WordleSolver \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.2' test
```

## 7. Keyboard behavior

| Input | Software keyboard (typing) | Hardware keyboard |
|---|---|---|
| Letter a–z / A–Z | Appends; the fifth checks the word | Idle: ignored (gate 14.5 failed; ⌘K starts typing). Typing: appends |
| Shift / Caps Lock + letter | n/a | Same as a letter |
| ⌘ / ⌃ / ⌥ + letter | n/a | Ignored by the board (system and app shortcuts) |
| Digits, space, punctuation, emoji, other alphabets | Dropped | Idle: `1` `2` `3` paint Gray / Yellow / Green (keys visible only). Typing: dropped |
| Delete | Drops the last letter; pristine: CRANE → CRAN | Same |
| Return / Done (`returnKeyType = .done`) | Empty or pristine: close, row unchanged. Partial: stays, speaks "N more letters". Invalid: haptic + shake again | Typing: same. Idle and ready: Submit (`.defaultAction`), except during the post-commit guard |
| Esc | n/a | Typing: cancel |
| ⌘K | n/a | Idle: start typing. Typing: cancel. Finished: inert. Listed in the ⌘-hold overlay |
| Paste (edit menu) | No edit menu (no text interaction is attached) | ⌘V is not wired (no `paste(_:)`): accepted |
| Dictation / Voice Control "type crane" | `insertText` → filtered → commits at 5 | n/a |
| Scroll / swipe on the board | The keyboard stays (`.never`) | n/a |

Traits: ASCII-capable, all caps, no autocorrect, spell check, inline prediction, smart insert,
smart quotes or dashes, math completion or Writing Tools, and an empty input assistant. The
keyboard appearance follows light / dark.

All caps needs document context: a bare `UIKeyInput` left the keycaps lowercase with Shift off, so
`LetterInputView` conforms to `UITextInput` with an always-empty document and a zero-length
selection. No `UITextInteraction` is attached, so there is still no caret, edit menu, selection UI
or QuickType bar (verified on iPhone 11, iOS 26.2: capital keycaps with Shift locked; letters,
Delete on an empty row and Done all still arrive). `replace(_:withText:)` routes to the same
`onInsert`.

**Post-commit guard.** The fifth valid letter commits and the keyboard leaves, and the keyboard's
Done key and letter rows sat exactly over the returning circle, "Use SALET" and the paint keys. A
confirm tap 300–500ms after the fifth letter would reopen typing, swap the word back, or paint.
`finishDraft` sets `commitGuard`; while it is set the dock ignores hits, the paint keys drop their
`1` `2` `3` shortcuts and Submit drops `.defaultAction` (so the habitual Return cannot submit
carried-over marks unseen). It clears 0.4s after `keyboardDidHide` (0.4s after the commit when no
software keyboard was up), with a 1.5s cap.

## 8. Validation and copy

| Situation | Visible (capsule / row) | VoiceOver |
|---|---|---|
| Typing, empty | "Type the word you played" | row value "Empty. 5 letters to type" |
| Typing, pristine own word | "Type a new word"; row CRANE dimmed | "CRANE, will be replaced. Type a new word, or delete to edit it" |
| Partial | "3 more letters" / "1 more letter" (numeric countdown) | "C, R. 3 more letters" |
| Five letters, not in any list | ⚠ "Not an accepted word" (problem red) | announced once: "Not an accepted word"; value "C, R, A, N, X. Not an accepted word" |
| Five letters, real but outside Classic answers only | ⚠ "Not in Classic answers only" | same pattern |
| Commit | Row shows the word; status "Paint each tile" (with revert) / "Paint N more" / Submit | "Using CRANE. Paint each tile", or "Using CRANE. Ready to submit" |
| `submit()` with a word that a dictionary switch has just made illegal | ⚠ same two strings (via `entryProblem`) | same |
| Help / menu / circle | "Type a word" | label "Type a word", hint "Replaces SALET in the open row." |

Validation runs synchronously at the fifth letter (`validateGuess` is a Set lookup, well under
100ms). The model's own strings ("…outside the selected dictionary", "Enter a five-letter word")
are never shown for typed input. Wording is deliberately not NYT's "Not in word list".

## 9. Layout

Rules:
1. Tile size never changes mid-word. `tileSide` reads `restViewport`, which is frozen while
   `typing || keyboardUp`.
2. The board scrolls instead: the live `viewport` drives `overflows`, and `scrollToFocus` puts the
   open row's bottom just above the dock (clamped at 0, so visible rows don't move).
3. The dock rides the keyboard through the existing `.safeAreaBar(edge: .bottom)`. No
   `ignoresSafeArea(.keyboard)`, no keyboard toolbar.

The typing dock is 8 + 52 + 8 = **68pt** (today's is about 130pt). The numbers below are measured
from r4 screenshots and are estimates; re-measure them.

**iPhone SE (375×667).**
- Nav bottom 64pt. Keyboard 216pt with no QuickType bar, so the dock top is at 383pt.
- Open-row bottoms (40pt tiles) are at 253 / 299 / 345 / 391 / 437 / 483pt for guesses 1–6:
  - guesses 1–3: no scroll;
  - guess 4: scrolls 8pt;
  - guess 5: scrolls 54pt;
  - guess 6: scrolls 100pt (the headline slides under the nav bar's soft edge; the count line
    stays partly visible).
- Status capsule width:
  - with only the circle: 343 − 52 − 10 = 281pt, so "Type the word you played" fits on one line;
  - with "Use SALET": about 151pt, so "Type a new word" fits on one line;
  - "Not in Classic answers only" takes 2 lines at 0.8 or above (`lineLimit(2)` already).

**iPhone 11 (414×896).**
- Nav bottom 95pt, keyboard about 291pt, so the dock top is at about 537pt.
- Open-row bottoms (52pt tiles) are at 294 / 352 / 410 / 468 / 526 / 584pt: guesses 1–5 show
  with the headline in place; guess 6 scrolls about 47pt.

**iPad portrait (e.g. 820×1180).**
- The software keyboard (about 320–400pt) leaves a band of about 650pt.
- `minHeight` uses `restViewport`, so the centered column does not re-center. The board scrolls
  only when the open row would sit under the dock. Tiles stay at 78pt.
- Floating or split keyboard: no safe-area change; the one-row dock stays at the bottom.

**Hardware keyboard.**
- No software keyboard. The only layout change is the dock's two-row → one-row morph while typing.
- Tiles stay frozen at their rest size.

**AX sizes.** The dock is capped at `.accessibility2`. Tiles are at the 40pt floor and frozen; the
open row is auto-scrolled above the dock.
- At `.accessibility1` and up, "Use SALET" leaves the status row and takes a full-width row of its
  own above it (below the paint keys when they show). Beside the status, at 343pt, it clipped to
  "Use SAL…" and wrapped "3 more letters" to two lines (a 70pt capsule against the 52pt budget).
  The typing dock grows to 8 + 52 + 10 + 52 + 8 = 130pt with the revert, 68pt without.
- The revert label is never truncated: beside the status it is `fixedSize` with `layoutPriority(1)`,
  so the status capsule absorbs the squeeze; on its own row it may wrap to 2 lines.
- The circle stays 52pt; its glyph stops scaling at xx-Large (`.dynamicTypeSize(...xxLarge)`) so it
  keeps its inset, and the large content viewer shows it at accessibility sizes.

**Problem + revert (iPhone 11, 414pt).** With "Use SALET" and the circle beside it the status had
about 190pt, and "Not an accepted word" broke across two lines. While a typed word is rejected the
revert capsule hides (`showsRevert && draftProblem == nil`); Delete clears the problem and brings it
back, and the row's "Use SALET" custom action stays for VoiceOver and Voice Control. Idle problems
("No answer fits these colors") keep the revert.

**Landscape iPhone (enabled).** It works, but shows about one row above the keyboard. Its
compact-height layout is left for later (section 3).

## 10. Motion

| Moment | Default | Reduce Motion |
|---|---|---|
| Enter / leave typing | The keys dematerialize / rematerialize (`.materialize`); the dock reflows in one `.smooth(0.35, extraBounce: 0.04)`; the circle symbol replaces `keyboard` ↔ `keyboard.chevron.compact.down`; the system keyboard slides | `.identity` transitions, `.easeInOut(0.2)`; the symbol replace stays (not spatial) |
| Letter lands | The caret border moves to the next slot (Tile's existing `.smooth(0.15)` on `selected`); the letter appears at once | same |
| Countdown | `numericText` on "N more letters" | `.opacity` |
| Invalid word | Row shake −6 / +6 / −3 / 0pt over 0.30s + `.error` haptic | no shake; haptic only |
| Commit | The keyboard drops and the keys come back; marks reappear with no flip (they did not change) | same, cross-fades |
| Revert capsule | Existing `.matchedGeometry` out of the circle | `.identity` |

There is no blinking caret, no looping animation and no per-letter pop.

## 11. Accessibility

**VoiceOver**
- Idle open-row tiles are unchanged: "Tile 1, S", value, select / change hints. They gain one
  custom action, "Type a word".
- Entering typing sets `rowFocused = true` (only when VoiceOver is on). Focus lands on the row
  element:
  - label "Word you played", value from `draftSpeech`;
  - hint "Type on the keyboard. Delete removes the last letter.";
  - trait `.updatesFrequently`;
  - actions "Hide keyboard", plus "Use SALET" when it differs.
  - The tiles stay hidden.
- No per-letter announcement: the keyboard speaks keys, and the row value updates. If verification
  (14.4) shows VoiceOver gives no echo after insert for this `UIKeyInput`, add
  `announce(letter)` in `receive`, VoiceOver only.
- An invalid word is spoken once, through the existing `dockState` → `.problem` → `speechTick` path.
- A commit is spoken through `paintSpeech` + `speechTick`, so it merges with "Ready to submit".
- A commit, and Done with nothing typed, tear down the keyboard and the typing row, so
  `focusSelectedTile()` moves VoiceOver focus to the selected paint-row tile
  (`@AccessibilityFocusState tileFocus`, set one runloop later, VoiceOver only).
- The dock container is "Type a word" while typing. The status capsule is static text whose name
  equals its visible text. The circle is "Type a word" (hint "Replaces SALET in the open row.") /
  "Hide keyboard" / "Undo last guess".

**Voice Control**
- "Tap Type a word", "Tap Hide keyboard" and "Tap Use SALET" all work.
- Dictating "crane" commits through the filter.

**Full Keyboard Access / Switch Control**
- The board is not focusable (gate 14.5 failed): it was an invisible focus stop, and `cancelTyping()`
  pulled focus back to it from the circle the user had just pressed.
- The circle, revert and Submit stay reachable.

**Dynamic Type**
- The capsule allows 2 lines at 0.8; revert is never truncated (own row at AX1+, see section 9); the
  circle glyph stops at xx-Large; the dock is capped at AX2.
- Frozen tiles + auto-scroll keep the open row visible on the SE at AX3.

**Contrast**
- Placeholder letters are `.secondary` on the ground, 30pt bold. That is large text, about 3.5:1,
  which passes 3:1. The state is also carried by the caret border, the empty borders and the
  capsule copy.
- Problem red stays at 4.5:1 on glass. No secondary text goes on glass.

**Reduce Transparency / Increase Contrast**
- The typing status capsule uses the existing solid `secondarySystemBackground` with a separator
  rim.
- Empty borders take the Increase Contrast value.

**Differentiate Without Color**
- Marks are hidden while typing, and their symbols with them; both return on commit.
- No color carries typing state.

## 12. Docs (same change)

**DESIGN.md**
- Front-matter `components`: add
  `tile-placeholder: { textColor: "{colors.secondary-label}", rounded: "{rounded.tile}", size: "52px" }`
  (empty border).
- Overview: after "…whose open row already holds its letters", add "and takes a typed word in
  place when the player played something else".
- Components → Tile, add:
  - **Insertion point:** while typing, the 3pt ink border marks the slot the next letter fills.
    It moves left to right, is static and never blinks.
  - **Placeholder:** a word about to be replaced. Letters in secondary label on empty borders,
    until the first key.
- Components → Dock:
  - Add **Typing state:** the paint keys dematerialize, and the dock is one row: the status
    capsule ("Type the word you played", "Type a new word", "N more letters", or a problem:
    "Not an accepted word" / "Not in Classic answers only"), the revert capsule only when it
    differs from cancelling, and the circle `keyboard.chevron.compact.down` (Hide keyboard). It
    rides the system keyboard through the bottom safe-area bar. The fifth valid letter commits
    and the keys return.
  - Circle bullet becomes: "`keyboard` (Type a word) while playing, `keyboard.chevron.compact.down`
    (Hide keyboard) while typing, `arrow.uturn.backward` (Undo last guess) when finished."
  - Revert bullet: append "Switching words keeps painted colors."
- Layout: append "While typing, tile size is frozen at its resting value and the board scrolls the
  open row above the one-row dock."
- Do: "**Do** take the word in the open row with the system keyboard; validate at the fifth
  letter and keep the letters on error."
- Don't: "**Don't** draw a letter keyboard or color any key by game state; word entry uses the
  system keyboard only." and "**Don't** ask for the word in an alert, sheet or separate field."

**Other docs**
- `README.md` line 7 (stale, describes the old UI), rewrite as: "Play the suggested word in
  Wordle, then paint the same five colors with the Gray, Yellow and Green keys and tap
  **Submit**. If you played another word, tap the keyboard button (or press ⌘K on a
  hardware keyboard) and type it straight into the open row. The count of possible answers falls
  as you paint. Undo, the strategy tree and the options menu sit in the navigation bar. The
  opening book, dictionaries and exact search engine run entirely on the device."
- `PRODUCT.md` Capabilities: "custom guess" → "custom guess typed into the open row".
- `.impeccable/surfaces/ios-wordlesolver-solverboard-swift.md`:
  - STORY: "A different word is one tap" → "A different word is typed straight into the open row".
  - FIRST VIEWPORT: "beside a keyboard circle for a different word" → "beside a keyboard circle
    that turns the open row into the input".
- `.impeccable/surfaces/liquid-glass-spec.md`: under 5.6 (circle) and 5.8 (menu), add "Superseded
  by direct-typing-spec.md: the alert is gone; the circle and the menu item start typing in the
  row."

## 13. Rejected (do not build)

- Any drawn QWERTY or letter pad, and keys colored by game state. These echo the NYT keyboard and
  break the Tile Language Rule.
- A dock text field mirrored onto the tiles. Completion chips and the Lexicon sort (v1).
- An explicit "Use CRANE" confirm step.
- A hidden clear-tint `TextField` as a key router.
- Software-keyboard digits painting tiles.
- Interleaved type-and-paint with the keyboard and the full dock up, and two cursors at once.
- Deriving `openWord` / `painted` from the draft.
- A tile tap on an unpainted row opening the keyboard.
- A GCKeyboard always-armed responder.
- Done discarding a partial word.
- Entry mode lingering with the keyboard down.
- "Use SALET" shown when it equals cancel.
- `ToolbarItemGroup(.keyboard)` (glass on glass).
- Live prefix errors before five letters.
- Glass on tiles, the placeholder or the caret.

## 14. Acceptance checklist

Simulator: iOS 26.2 runtime. Save captures to `.impeccable/review/typing/` with the exact names below.
- Toggle the hardware keyboard with I/O ▸ Keyboard ▸ Connect Hardware Keyboard (⇧⌘K).
- When it is connected, show the software keyboard with ⌘K in the Simulator (Toggle Software
  Keyboard). Capture software-keyboard shots with the hardware keyboard **disconnected**.
- VoiceOver semantics: Accessibility Inspector on the simulator, plus a device spot check if one is
  available.

### 14.1 Build / code
- [ ] `MARKETING_VERSION = 1.6` and `CURRENT_PROJECT_VERSION = 8` in both app configs; nothing else
  in the pbxproj changed.
- [ ] Builds with no new warnings. 27 tests pass (20 existing + 7 in `WordDraftTests`).
  `git diff --stat` shows no change to `SolverSession.swift`, `WordCatalog.swift`, `Native/`,
  `DailyHistory.swift` or `PlayArchive.swift`.
- [ ] `grep -rn "askWord\|draftWord\|useTypedWord\|Which word did you play\|Played a different word\|Use word" ios/WordleSolver`
  returns nothing.
- [ ] No `#available`, no `GCKeyboard`, no `ToolbarItemPlacement.keyboard`, no `ignoresSafeArea(.keyboard)`.

### 14.2 Screenshots (iPhone 11 unless named)
1. [ ] `t1-11-light-start.png`: **suggestion path untouched.** It matches `r4-11-light-start`
   (same tile size, same dock), no keyboard. Tapping tile 3 selects it and tapping again paints it
   gray (tile taps unchanged).
2. [ ] `t1-11-light-suggestion-ready.png`: SALET with 5 painted and the ink Submit. It matches
   `r4-11-light-ready`; 6 taps total, keyboard never shown.
3. [ ] `t1-11-light-typing-mid.png`: circle tapped, then C R.
   - Keyboard up, ASCII layout, no QuickType bar, no caret.
   - One-row glass dock right on the keyboard: "3 more letters" + hide circle (`keyboard.chevron.compact.down`), no paint keys, no "Use SALET".
   - Row: C R in ink with typed borders, 3pt ink border on tile 3, tiles 4–5 empty borders.
   - Headline SALET, count "2,315 answers left" (no struck count).
   - Tiles still 52pt, rows 1–5 visible, tab bar hidden behind the keyboard, no gap or doubled inset under the dock.
4. [ ] `t1-11-dark-typing-mid.png`: same as 3 in dark mode. Letters white, ink border white, keyboard dark, capsule text primary on glass.
5. [ ] `t1-11-light-invalid.png`: C R A N X.
   - All five letters stay, no caret, keyboard still up.
   - Capsule has a red triangle and "Not an accepted word".
   - Error haptic, and the row shook once.
   - One Delete returns to "1 more letter" with the caret on tile 5.
6. [ ] `t1-11-light-answers-only-invalid.png`: Classic answers only, typed ADIEU → "Not in Classic answers only".
7. [ ] `t1-11-light-own-committed.png`: the fifth letter of CRANE commits.
   - Keyboard gone, keys back (materialized).
   - Second row: "Paint each tile" + "Use SALET" + `keyboard` circle, one line.
   - CRANE unpainted with tile 1 selected.
   - Claim reads "For SALET: Optimal · 3.421 avg · 5 max".
   - Tiles back at exactly 52pt (no flicker during the keyboard hide).
8. [ ] `t1-11-light-own-painting.png`: CRANE with 3 painted.
   - "Paint 2 more", count "2,315 → N answers fit ›".
   - Submit after 2 more paints sends CRANE (check the My plays row).
9. [ ] `t1-11-light-wordchange-keeps-marks.png`: paint all 5 on SALET (e.g. "No answer fits"), then circle → CRANE.
   - The five colors are on CRANE, and the count and dock re-evaluate (ready or problem).
   - Then "Use SALET" returns SALET with the same colors.
10. [ ] `t1-11-light-retype-pristine.png`: circle on committed CRANE.
    - CRANE dimmed (secondary) on empty borders, caret on tile 1.
    - "Type a new word" + "Use SALET" + hide circle.
    - Delete → CRAN in ink, "1 more letter". Return on the pristine row closes with CRANE kept.
11. [ ] `t1-11-light-waiting-typing.png`: in a position that searches (e.g. after a custom guess with All accepted words).
    - Typing during "Finding the best word…" works; commit enables the keys at once.
    - When the search finishes, "Use <word>" appears.
12. [ ] `t1-se-typing-guess1.png`: **iPhone SE, keyboard up**, guess 1, empty draft.
    - "Type the word you played" on one line.
    - Open row fully above the dock with no scroll; tiles 40pt (same as `r4-se-start`).
13. [ ] `t1-se-typing-guess5.png`: SE, guess 5, typing.
    - The open row is auto-scrolled to sit fully above the dock; tiles still 40pt.
    - After commit and keyboard down, no tile size jump.
14. [ ] `t1-se-ax3-typing.png`: SE at AX3. Dock capped, capsule ≤ 2 lines, open row visible above the dock.
15. [ ] `t1-se-rt-typing.png`: SE, Reduce Transparency. The typing capsule is a solid `secondarySystemBackground` with a separator rim; the circle is unchanged.
16. [ ] `t1-ipad-sw-typing.png`: iPad portrait, software keyboard. The column does not re-center, tiles stay 78pt, the dock is ≤ 560pt wide on the keyboard, and the open row is visible.
17. [ ] `t1-ipad-hw-idle.png`: iPad with the **hardware keyboard** connected, idle. No software keyboard, no floating shortcuts pill, no focus ring on the board.
18. [ ] `t1-ipad-hw-typing.png`: hardware C R pressed **without touching the screen** (gate 14.5).
    - One-row dock, row filling, no software keyboard.
    - Then A N E commits. 1 / 2 / 3 paint, and Return submits.
    - ⌘-hold overlay lists "Type a word ⌘K".
19. [ ] `t1-11-ax-typing-row.png`: Accessibility Inspector on the typing row. Label "Word you played", value "C, R. 3 more letters", trait Updates Frequently, actions "Hide keyboard".
20. [ ] `t1-11-ax-circle.png`: Inspector on the idle circle. Label "Type a word", hint "Replaces SALET in the open row.", input labels include "Keyboard".

**r3 captures (`review/typing/r3-*`):**
- 6 `r3-11-light-answers-only-invalid`: pass. On iPhone 11, "Not in Classic answers only" fits on one line, red, with the warning glyph.
- 12 `r3-se-typing-guess1`: pass. "Type the word you played" on one line, the open row above the dock with no scroll, 40pt tiles.
- 13 `r3-se-guess5-idle` / `r3-se-typing-guess5` / `r3-se-guess5-committed`: pass. Row 5 scrolls to sit above the dock, tiles stay 40pt, and after the commit the layout matches the idle shot (no size jump).
- 15 `r3-se-rt-typing`: pass. The capsule is a solid fill with a separator rim, and the circle is unchanged.
- Still open: 9 and 11 (not captured this round). 17–18 need a person in Simulator with I/O ▸ Keyboard ▸ Connect Hardware Keyboard. 19–20 need Accessibility Inspector or VoiceOver: XCTest shows the row label and value ("Word you played", "C, R. 3 more letters") and no element for the 1×1 input, but it does not expose traits, hints or custom actions.

### 14.3 Behavior (no screenshot)
- [ ] Cancel paths each restore the exact previous row and marks:
  - hide circle, hardware Esc, ⌘K;
  - opening Possible answers from the count line;
  - the tree button;
  - "New puzzle" from the menu;
  - toolbar Undo;
  - switching to the History tab and back. The keyboard must **not** reappear on return.
- [ ] Switching to another app mid-word and back: the keyboard and the partial draft are still there.
- [ ] The menu item "Type a word" raises the keyboard on the first try. If the responder fails
  twice, the board returns to idle (no typing state without a keyboard).
- [ ] Dragging the board while typing does not dismiss the keyboard.
- [ ] Software keyboard digits, space and emoji do nothing. Typing never paints.
- [ ] Finished puzzle: no way into typing (circle is Undo, ⌘K and hardware letters are inert).

### 14.4 VoiceOver (device if available; otherwise the Inspector plus a code review)
- [ ] Entering typing moves VoiceOver focus to "Word you played".
- [ ] Letters are echoed by the keyboard. Otherwise apply the 11 fallback.
- [ ] An invalid word is announced once.
- [ ] A commit is announced as "Using CRANE. Paint each tile", and the next paint still announces as today.
- [ ] After a commit (and Done on an empty row), VoiceOver focus is on the selected tile, and the
  focus move does not cut off "Using CRANE. Paint each tile" (device check).
- [ ] Idle tiles still offer select / change and the new "Type a word" action.

### 14.5 Hardware-start gate (decides whether 6.3d ships)
Keep the board's `.focusable`/`.onKeyPress` **only if all** of these hold on iPad (26.2) and on
iPhone with ⇧⌘K:
- the first letter starts typing with no touch;
- it never summons the software keyboard when no hardware keyboard is attached;
- no focus ring;
- touch scrolling and tile taps unaffected;
- the VoiceOver order is unchanged;
- with Full Keyboard Access on, Tab still reaches the circle and Submit.

If any fails, delete 6.3d (about 10 lines) and keep ⌘K, 1/2/3 and Return. Record which choice
shipped in DESIGN.md.

**Outcome: failed, 6.3d deleted.** The board was an invisible Full Keyboard Access stop (WCAG 2.4.7)
and `cancelTyping()` moved focus off the control just activated (2.4.3); "no focus ring" and a
visible focus indicator cannot both hold. The `.focusable` / `.focused` / `.focusEffectDisabled` /
`.onKeyPress` / `.defaultFocus` modifiers, `boardFocused` and `startTyping(with:)` are gone. ⌘K,
1/2/3, Return and Esc remain.

### 14.6 Docs
- [ ] DESIGN.md, README.md, PRODUCT.md, the surface contract and liquid-glass-spec are updated per
  section 12.

## 15. Risks and fallbacks

1. **Keyboard safe area with a UIKit responder.** The `safeAreaBar` dock must ride the keyboard,
   with no doubled tab-bar inset (glass spec risk 8). Fallback: read
   `keyboardWillChangeFrameNotification` and pad the bar by the overlap.
2. **`becomeFirstResponder` from the menu** may fail while the menu holds the key window. The
   deferral, the 0.35s retry and `onFailedToListen` cover it. If it still flakes, start typing in
   `.onChange(of: panel)`-style after the menu closes (Task.sleep 0.3s).
3. **QuickType or predictive strip appears anyway** (+44pt on the SE: guess 3 also scrolls a
   little). Acceptable; verify in screenshot 12.
4. **VoiceOver echo / focus with a bare `UIKeyInput`.** Fallback A: per-letter `announce`.
   Fallback B: make `LetterInputView` the accessibility element itself (`isAccessibilityElement = true`,
   label / value mirrored) if focus will not stay on the SwiftUI row.
5. **Hardware start via focus** (gate 14.5). Failed; the fallback (⌘K only) shipped.
6. **iPadOS shortcuts pill** despite empty groups: it adds a small inset during hardware typing
   only, so it is acceptable.
7. **Tile size flicker** on keyboard hide despite `keyboardUp`. Fallback: freeze `tileSide`
   itself in `@State` on `startTyping()` and release it on `keyboardDidHide` or after 0.5s.
8. **Auto-commit locks in a valid typo** (CRANK). It is visible on the row; the fix costs 3 taps
   with colors kept. Accepted by design.
9. **Keeping marks confuses** (WE-4 test with the owner). Set
   `EntryTuning.keepsMarksOnWordChange = false`, or keep marks only when all five are painted.
10. **Bare-key `1` `2` `3` shortcuts** may not fire without a focused responder on iPhone. They
    are optional; Return and ⌘K are the must-haves.
11. **Tab switch.** `onDisappear` plus the window removal both resign the responder. Verify no
    keyboard flash when returning to the Solver tab (14.3).
12. **Landscape iPhone** shows about one row above the keyboard. Left for the compact-height
    layout work.
