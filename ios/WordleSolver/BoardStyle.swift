import SwiftUI

/// Native system colors carry the chrome; only the tiles bring their own.
enum Theme {
    /// Increase Contrast darkens the empty-tile border so the grid stays visible.
    static let tileBorder = dynamic(0xD3D6DA, 0x3A3A3C, highContrast: (0x878A8C, 0x565758))
    static let tileBorderTyped = dynamic(0x878A8C, 0x565758)
    /// System red is about 3.5:1 on white; these reds keep problem text at 4.5:1 or better in both modes.
    static let problem = dynamic(0xC4271C, 0xFF6961)
    /// Dark mode's board gray (#3A3A3C) nearly vanishes on a list or sheet card (#1C1C1E / #2C2C2E);
    /// the light gray keeps at least 3:1 there.
    static let absentOnCard = dynamic(0x787C7E, 0x787C7E)

    static func dynamic(_ light: Int, _ dark: Int, highContrast: (Int, Int)? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            var pair = (light, dark)
            if traits.accessibilityContrast == .high, let highContrast { pair = highContrast }
            let rgb = traits.userInterfaceStyle == .dark ? pair.1 : pair.0
            return UIColor(red: CGFloat(rgb >> 16) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

extension TileMark {
    var label: String {
        switch self {
        case .absent: "Absent"
        case .misplaced: "Misplaced"
        case .correct: "Correct"
        }
    }

    var colorName: String {
        switch self {
        case .absent: "Gray"
        case .misplaced: "Yellow"
        case .correct: "Green"
        }
    }

    var symbol: String {
        switch self {
        case .absent: "minus"
        case .misplaced: "arrow.left.arrow.right"
        case .correct: "checkmark"
        }
    }

    /// Wordle's feedback language, with the green deepened so white letters keep 3:1.
    var color: Color {
        switch self {
        case .absent: Theme.dynamic(0x787C7E, 0x3A3A3C)
        case .misplaced: Theme.dynamic(0xC9B458, 0xB59F3B)
        case .correct: Theme.dynamic(0x5A9A54, 0x538D4E)
        }
    }

    /// Yellow is too light for white letters, so it carries ink instead.
    var foreground: Color { self == .misplaced ? Color(white: 0.1) : .white }

    /// The fill for this mark; cards lift the gray so it stays visible in dark mode.
    func color(onCard: Bool) -> Color { onCard && self == .absent ? Theme.absentOnCard : color }

    var next: TileMark { TileMark(rawValue: (rawValue + 1) % 3)! }
}

extension EnvironmentValues {
    /// True inside lists and sheets, where marks sit on a raised card instead of the board's ground.
    @Entry var marksOnCard = false
}

/// Shared press feedback: a quick dim plus a slight shrink, which Reduce Motion skips.
struct Pressable: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct PressedLabel<Label: View>: View {
    let label: Label
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .contentShape(Rectangle())
            .opacity(pressed ? 0.7 : 1)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(.snappy(duration: pressed ? 0.1 : 0.22), value: pressed)
    }
}

/// Glass elements press with their own interactive glass; the style adds nothing.
struct BareButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Flip to true if tinted glass misreads the tile colors on device; keys then use exact solid fills.
enum GlassTuning { static let solidFills = false }

/// Flip to false if keeping painted colors when the row's word changes confuses more than it helps.
enum EntryTuning { static let keepsMarksOnWordChange = true }

extension View {
    /// Zooms a sheet out of its source only when one was recorded; otherwise the standard presentation.
    @ViewBuilder func zoomTransition<S: Hashable>(from source: S?, in namespace: Namespace.ID) -> some View {
        if let source { navigationTransition(.zoom(sourceID: source, in: namespace)) } else { self }
    }
}

struct Tile: View {
    var letter: String
    var mark: TileMark?
    /// The open row's tile the paint keys color next, or, while typing, the slot the next letter fills.
    var selected = false
    /// A word about to be replaced by typing: secondary letters on empty borders.
    var placeholder = false
    /// The placeholder letter Delete removes (CRANE → CRAN): a dashed border marks it.
    var trims = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    @Environment(\.marksOnCard) private var onCard

    var body: some View {
        ZStack {
            Rectangle()
                .fill(mark?.color(onCard: onCard) ?? .clear)
                .overlay {
                    if mark == nil || selected {
                        Rectangle().strokeBorder(border, style: StrokeStyle(lineWidth: selected ? 3 : 2,
                                                                            dash: trims && !selected ? [4, 3] : []))
                    }
                }
            // Letters and the corner symbol scale with the tile so iPad's bigger board keeps phone
            // proportions; with the symbol shown the letter shifts up-left so they never touch at 40pt.
            GeometryReader { proxy in
                let side = proxy.size.width
                let shift = mark != nil && withoutColor ? -side * 0.06 : 0
                Text(letter)
                    .font(.system(size: side * 0.58, weight: .bold))
                    .minimumScaleFactor(0.3)
                    .lineLimit(1)
                    .foregroundStyle(placeholder ? .secondary : (mark?.foreground ?? .primary))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(x: shift, y: shift)
                if let mark, withoutColor {
                    Image(systemName: mark.symbol)
                        .font(.system(size: max(8, side * 0.22), weight: .bold))
                        .foregroundStyle(mark.foreground)
                        .padding(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .accessibilityHidden(true)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.smooth(duration: 0.15), value: selected)
        // A quarter flip lands each color, like a tile turning over; Reduce Motion cross-fades instead.
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? nil : mark) { content, angle in
            content.rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
        } keyframes: { _ in
            CubicKeyframe(70, duration: 0.09)
            CubicKeyframe(0, duration: 0.16)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : nil, value: mark)
        .accessibilityHidden(true)
    }

    private var border: Color {
        if selected { return .primary }
        if trims { return Theme.tileBorderTyped }
        return letter.isEmpty || placeholder ? Theme.tileBorder : Theme.tileBorderTyped
    }
}

/// Gray, yellow and green keys: the one way colors get painted, on the board and in the tree.
/// The board's keys are tinted glass in its dock; the tree's sit flat inside list rows.
struct PaintKeys: View {
    enum Style { case glass(Namespace.ID), flat }
    var style: Style = .flat
    var height: CGFloat = 54
    /// The tile the keys will paint ("Tile 3, L"), spoken as each key's value.
    var target: String?
    /// Bare-key 1, 2 and 3 paint gray, yellow and green on a hardware keyboard.
    var shortcuts = false
    let paint: (TileMark) -> Void
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var enabled
    @Environment(\.marksOnCard) private var onCard

    private var solid: Bool { reduceTransparency || contrast == .increased || GlassTuning.solidFills }

    var body: some View {
        HStack(spacing: style.isGlass ? 10 : 8) {
            ForEach(TileMark.allCases, id: \.self) { mark in
                key(mark)
                    .accessibilityLabel("Paint \(mark.colorName.lowercased())")
                    .accessibilityValue(target ?? "")
            }
        }
        // A third of a 320pt dock holds "Yellow" at xxxLarge title3 bold (26pt); larger sizes run it into
        // the rim. At the 0.75 floor that is still 19.5pt bold, large text for white on gray and green.
        .dynamicTypeSize(...(style.isGlass ? DynamicTypeSize.xxxLarge : .accessibility5))
    }

    @ViewBuilder private func key(_ mark: TileMark) -> some View {
        switch style {
        case .glass(let namespace):
            let shortcut = shortcuts ? KeyboardShortcut(KeyEquivalent(Character(String(mark.rawValue + 1))), modifiers: []) : nil
            // The glass sits on the Button, not inside its label: interactive glass inside a label
            // swallows the touch and the action never fires.
            let button = Button { paint(mark) } label: {
                // The inset keeps the glyphs off the capsule's curved ends; the scale floor works
                // against the inset width.
                label(mark)
                    // Narrower with the DWC glyph so "⇆ Yellow" stays on one line on a 375pt phone.
                    .padding(.horizontal, withoutColor ? 4 : 10)
                    .background { if solid { Capsule().fill(mark.color) } }
                    .opacity(enabled ? 1 : 0.45)
            }
            if solid {
                // Even untinted glass shifts the fill (Reduce Transparency's frost lifted yellow from
                // #C9B458 to #DAC153), so solid keys leave glass out of the color path: exact tile
                // fills, a separator rim, and the shared press feedback in place of interactive glass.
                button
                    .buttonStyle(Pressable())
                    .contentShape(.capsule)
                    .overlay { Capsule().strokeBorder(.separator) }
                    .glassEffect(.identity, in: .capsule)
                    .glassEffectID("key-\(mark.rawValue)", in: namespace)
                    .keyboardShortcut(shortcut)
            } else {
                button
                    .buttonStyle(BareButton())
                    .contentShape(.capsule)
                    .glassEffect(.regular.tint(mark.color).interactive(enabled), in: .capsule)
                    .glassEffectID("key-\(mark.rawValue)", in: namespace)
                    .keyboardShortcut(shortcut)
            }
        case .flat:
            Button { paint(mark) } label: {
                label(mark).background(mark.color(onCard: onCard), in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(Pressable())
            // A 44pt hit area around the 40pt key; the row's 8pt spacing leaves room for the outset.
            .contentShape(Rectangle().inset(by: -2))
        }
    }

    private func label(_ mark: TileMark) -> some View {
        Group {
            if withoutColor {
                // At large type the glyph stacks above the name instead of truncating it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { Image(systemName: mark.symbol).accessibilityHidden(true); Text(mark.colorName) }
                    VStack(spacing: 2) { Image(systemName: mark.symbol).accessibilityHidden(true); Text(mark.colorName) }
                }
            } else {
                Text(mark.colorName)
            }
        }
        // White on the gray and green fills is 3.4-4.2:1, so labels must be large text
        // (bold, at least 18.66pt) to meet WCAG 1.4.3; title3 bold is 20pt.
        .font(.title3.bold())
        .foregroundStyle(mark.foreground)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, minHeight: height)
    }
}

private extension PaintKeys.Style {
    var isGlass: Bool { if case .glass = self { true } else { false } }
}

/// Five small squares showing one feedback pattern.
struct PatternChips: View {
    let marks: [TileMark]
    var side: CGFloat = 14
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    @Environment(\.marksOnCard) private var onCard

    var body: some View {
        // Differentiate Without Color grows the chips so each can carry its mark's symbol.
        let side = withoutColor ? max(side, 20) : side
        HStack(spacing: 2) {
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                Rectangle()
                    .fill(mark.color(onCard: onCard))
                    .frame(width: side, height: side)
                    .overlay {
                        if withoutColor {
                            Image(systemName: mark.symbol)
                                .font(.system(size: side * 0.5, weight: .bold))
                                .foregroundStyle(mark.foreground)
                                .accessibilityHidden(true)
                        }
                    }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The open row's keyboard input: an always-empty UITextInput with no text interaction, so the
/// system keyboard shows capital keycaps but no caret, edit menu, predictions or Writing Tools, and
/// Delete reaches the row even when it is empty.
final class LetterInputView: UIView, UITextInput {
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
    /// The board's latest `listening`: a deferred focus attempt from an earlier update checks it, so a
    /// cancel in between never brings the keyboard back up with no draft.
    var wantsFocus = false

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

    // MARK: UITextInput, an always-empty document
    // The keyboard applies `.allCharacters` (capital keycaps) only to a responder with document
    // context. The document stays empty with a zero-length selection, and no text interaction is
    // added, so there is still no caret, edit menu or selection UI; every edit goes through onInsert.

    private let origin = EmptyTextPosition()
    weak var inputDelegate: UITextInputDelegate?
    lazy var tokenizer: UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
    var markedTextStyle: [NSAttributedString.Key: Any]?
    var markedTextRange: UITextRange? { nil }
    var selectedTextRange: UITextRange? {
        get { EmptyTextRange(origin) }
        set {}
    }
    var beginningOfDocument: UITextPosition { origin }
    var endOfDocument: UITextPosition { origin }

    func text(in range: UITextRange) -> String? { "" }
    func replace(_ range: UITextRange, withText text: String) { if !text.isEmpty { onInsert(text) } }
    func setMarkedText(_ markedText: String?, selectedRange: NSRange) {}
    func unmarkText() {}
    func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        EmptyTextRange(origin)
    }
    func position(from position: UITextPosition, offset: Int) -> UITextPosition? { offset == 0 ? origin : nil }
    func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        offset == 0 ? origin : nil
    }
    func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult { .orderedSame }
    func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int { 0 }
    func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? { origin }
    func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        EmptyTextRange(origin)
    }
    func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection {
        .leftToRight
    }
    func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}
    func firstRect(for range: UITextRange) -> CGRect { .zero }
    func caretRect(for position: UITextPosition) -> CGRect { .zero }
    func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    func closestPosition(to point: CGPoint) -> UITextPosition? { origin }
    func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? { origin }
    func characterRange(at point: CGPoint) -> UITextRange? { nil }
}

final class EmptyTextPosition: UITextPosition {}

final class EmptyTextRange: UITextRange {
    private let position: EmptyTextPosition
    init(_ position: EmptyTextPosition) { self.position = position }
    override var start: UITextPosition { position }
    override var end: UITextPosition { position }
    override var isEmpty: Bool { true }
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
        view.wantsFocus = listening
        if listening, !view.isFirstResponder {
            // One runloop later: a dismissing menu still holds the key window during this update.
            DispatchQueue.main.async {
                guard view.wantsFocus, view.window != nil, !view.isFirstResponder,
                      !view.becomeFirstResponder() else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    guard view.wantsFocus, view.window != nil, !view.isFirstResponder else { return }
                    if !view.becomeFirstResponder() { onFailedToListen() }
                }
            }
        } else if !listening, view.isFirstResponder {
            view.resigningOnPurpose = true
            view.resignFirstResponder()
        }
    }
}
