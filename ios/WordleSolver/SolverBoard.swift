import SwiftUI

private enum Panel: String, Identifiable {
    case answers, filters, help, tree
    var id: String { rawValue }

    var detents: Set<PresentationDetent> {
        switch self {
        case .answers, .help: [.medium, .large]
        case .filters, .tree: [.large]
        }
    }
}

/// What a sheet zooms out of; menu-launched sheets have none. Possible answers opens as a standard
/// sheet (spec risk 6): a zoom hides its source, and at the medium detent that blanked the count line.
private enum SheetSource: Hashable { case tree }

/// The dock's one job per moment, derived from the board.
private enum DockState: Equatable {
    case waiting, painting(left: Int), problem(String), ready, finished
    case typing(left: Int, replacing: Bool)
}

private struct DockKey: Equatable {
    let state: DockState
    let revert: Bool
    let hidden: Bool
    let typing: Bool
}

/// A player may record a dictionary word that the solver would never recommend.
private struct PinnedWord {
    let word: String
    let enteredByPlayer: Bool
}

/// The board is the interface: the next word sits in the open row and the player paints its tiles
/// with the glass dock that floats in the thumb zone.
struct SolverBoard: View {
    let library: PuzzleLibrary
    @State private var panel: Panel?
    @State private var sheetSource: SheetSource?
    @State private var confirmReset = false
    /// Pinned on the first paint, so a streaming search can't swap the word under the player's colors.
    @State private var pinned: PinnedWord?
    @State private var marks: [TileMark?] = Array(repeating: nil, count: 5)
    @State private var selected = 0
    @State private var message: String?
    /// Non-nil while the player types into the open row. Nothing else changes until it commits.
    @State private var draft: WordDraft?
    /// Why a complete draft can't be used ("Not an accepted word"); cleared by Delete.
    @State private var draftProblem: String?
    /// Bumped on each rejected word: error haptic and row shake.
    @State private var rejects = 0
    /// Visible height between the nav bar and the dock.
    @State private var viewport: CGFloat = 0
    /// Tile sizing reads this; it stops following the viewport while typing or while a keyboard is up.
    @State private var restViewport: CGFloat = 0
    @State private var keyboardUp = false
    /// Set by an auto-commit: the keyboard's Done key and letter rows sit over the returning dock, so
    /// the habitual confirm tap (or Return) right after the fifth letter must not land on a control.
    @State private var commitGuard = false
    @AccessibilityFocusState private var rowFocused: Bool
    /// VoiceOver focus for the paint row: set when typing ends, since the keyboard key and the typing
    /// row it was on are both gone and focus would otherwise land anywhere.
    @AccessibilityFocusState private var tileFocus: Int?
    /// Archive notice plus headline, measured.
    @State private var headerHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    /// The dock keeps its last state for 0.2s before showing "Finding the best word…", so a quick
    /// search after Submit doesn't flash.
    @State private var waitingShown = false
    @State private var beforeWaiting = DockState.waiting
    /// VoiceOver feedback for the last paint, spoken with the dock's new status after a short debounce.
    @State private var paintSpeech: String?
    @State private var speechTick = 0
    /// Set on the transition into ready; the next speech pass says "Ready to submit" once and clears it.
    @State private var enteredReady = false
    /// Set by Submit; cleared once the final next guess (or the result) has been announced.
    @State private var announceNext = false
    @Namespace private var sheetNS
    @Namespace private var dockNS
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize = 46.0
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// iPad gets a bigger board; iPhone keeps all six rows and the dock on one screen.
    private var tileCap: CGFloat { sizeClass == .regular ? 78 : 52 }
    private var columnWidth: CGFloat { sizeClass == .regular ? 560 : 440 }

    /// Shrinks tiles (to a 40pt floor) until the header and six rows fit the visible height.
    private var tileSide: CGFloat {
        guard restViewport > 0, headerHeight > 0 else { return tileCap }
        let fit = ((restViewport - headerHeight - 6 - 16 - 16 - 5 * 6) / 6).rounded(.down)
        return min(tileCap, max(40, fit))
    }

    private var session: SolverSession { library.session }
    private var playedWord: String? { pinned?.word }
    private var won: Bool { session.history.last?.marks.allSatisfy { $0 == .correct } == true }
    private var openWord: String? { session.finished ? nil : playedWord ?? session.recommendation }
    private var canExplore: Bool { !session.finished && session.recommendation != nil && session.candidates.count > 1 }
    private var solid: Bool { reduceTransparency || contrast == .increased || GlassTuning.solidFills }
    /// The board is taller than the visible height, so the open row may sit under the dock.
    private var overflows: Bool { viewport > 0 && contentHeight > viewport + 1 }
    private var typing: Bool { draft != nil }
    private var freezesSizing: Bool { typing || keyboardUp }
    /// The word in the open row when the player chose it instead of the suggestion.
    private var ownWord: String? { playedWord.flatMap { $0 != session.recommendation ? $0 : nil } }

    private var boardNavigation: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        header
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                        grid
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                    .frame(maxWidth: columnWidth)
                    .frame(maxWidth: .infinity)
                    // iPad centers the column between the bars instead of pinning it under the nav bar.
                    .frame(minHeight: sizeClass == .regular ? restViewport : 0)
                    // No hardware-letter start (direct-typing-spec 14.5 failed): a focusable board was an
                    // invisible Full Keyboard Access stop that took focus back after every cancel. ⌘K types.
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.never)
                // Attached once, outside the grid: Submit moves the open row and would tear it down.
                .background {
                    LetterInput(listening: typing,
                                onInsert: receive, onDelete: deleteLetter, onEscape: cancelTyping,
                                onEnded: { if typing { cancelTyping() } }, onFailedToListen: cancelTyping)
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // Large type scrolls the board under the nav title; a hard edge keeps the title legible.
                // iOS 26.2 still draws the soft edge under this nav bar (verified at AX5 with the branch
                // taken), so `clearsTopEdge` below fades each line out before it reaches the title.
                .scrollEdgeEffectStyle(dynamicTypeSize.isAccessibilitySize ? .hard : .automatic, for: .top)
                // `.automatic` is a hard cut under the dock on iPadOS; soft fades rows under the glass as on iPhone.
                .scrollEdgeEffectStyle(.soft, for: .bottom)
                // Measured inside the dock's bar: the scroll view's frame already stops at the nav bar and
                // the dock (their insets lie outside it), so its height is the visible band. Subtracting
                // the insets again under-measured it and dropped the tiles to the 40pt floor.
                // Tiles keep their resting size while typing; the board scrolls instead.
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    viewport = $0
                    if !freezesSizing { restViewport = $0 }
                }
                .onChange(of: freezesSizing) { _, frozen in if !frozen { restViewport = viewport } }
                // Held until the keyboard has fully gone, so the returning dock can't shrink the tiles.
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                    keyboardUp = true
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                    keyboardUp = false
                }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, new in
                    contentHeight = new
                }
                .safeAreaBar(edge: .bottom, spacing: 0) { dock }
                .onChange(of: session.history.count) { scrollToFocus(proxy) }
                .onAppear { scrollToFocus(proxy) }
                // Geometry is still 0 on appear, and large type grows the header while painting:
                // re-align once the board is measured and whenever the header or visible band changes.
                .onChange(of: overflows) { _, now in if now { scrollToFocus(proxy) } }
                .onChange(of: headerHeight) { scrollToFocus(proxy) }
                .onChange(of: viewport) { scrollToFocus(proxy) }
            }
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
    }

    @ViewBuilder private func panelContent(_ destination: Panel) -> some View {
        switch destination {
        case .answers:
            NavigationStack {
                AnswerList(words: painted ? matches : session.candidates, title: "Possible answers",
                           session: session, fitsColors: painted, onChoose: session.finished ? nil : selectAnswer)
            }
        case .filters:
            NavigationStack { CandidateSettings(library: library) }
        case .help:
            NavigationStack { SolverHelp() }
        case .tree:
            StrategyTreeScreen(session: session, apply: submitBranch, onClose: { panel = nil })
                .id(session.positionID)
        }
    }

    private func selectAnswer(_ word: String) {
        choose(word)
        panel = nil
    }

    private func submitBranch(_ row: GuessRow) {
        panel = nil
        do { try session.submit(row.word, marks: row.marks.map(Optional.some)) }
        catch { message = error.localizedDescription }
    }

    private var presentedBoard: some View {
        boardNavigation
        .sheet(item: $panel, onDismiss: { sheetSource = nil }) { destination in
            panelContent(destination)
                .zoomTransition(from: sheetSource, in: sheetNS)
                .presentationDetents(destination.detents)
                .presentationDragIndicator(.visible)
        }
        .alert("Start a new puzzle?", isPresented: $confirmReset) {
            Button("New puzzle", role: .destructive) { session.reset() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This puzzle stays in My plays.") }
        // Any sheet, alert or tab switch cancels typing; nothing was changed, so nothing is lost.
        .onChange(of: panel) { _, new in if new != nil { cancelTyping() } }
        .onChange(of: confirmReset) { _, new in if new { cancelTyping() } }
        .onDisappear { cancelTyping() }
    }

    private func updateDock(from old: DockState, to new: DockState) {
        if new == .waiting { beforeWaiting = old.isTyping || old.isProblem ? .waiting : old }
        if new == .ready { enteredReady = true }
        // Entering ready or a problem is spoken with the paint feedback.
        if new == .ready || new.isProblem { speechTick += 1 }
    }

    private var observedBoard: some View {
        presentedBoard
        .onChange(of: session.history) { old, new in
            clearRow()
            announceNext = new.count > old.count
            announceNextGuess()
        }
        .onChange(of: session.positionID) {
            // The same history can now use a different dictionary, filter or guess policy.
            // Never transfer a rejected word's colors to its replacement.
            guard let pinned else { return }
            if session.entryProblem(pinned.word) != nil {
                clearRow()
            } else if !pinned.enteredByPlayer && !session.rules.allowProbes && !session.candidates.contains(pinned.word) {
                // The user may already have played this word. Keep its feedback as a manual entry.
                self.pinned = painted ? PinnedWord(word: pinned.word, enteredByPlayer: true) : nil
            }
        }
        .onChange(of: session.recommendation) { announceNextGuess() }
        // A provisional word can stand while the search finishes; announce once it is final.
        .onChange(of: session.currentAdvice.searching) { announceNextGuess() }
        .onChange(of: dockState) { old, new in updateDock(from: old, to: new) }
    }

    var body: some View {
        observedBoard
        .task(id: speechTick) {
            guard speechTick > 0 else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let ready = enteredReady && dockState == .ready ? "Ready to submit" : nil
            let spoken = [paintSpeech, ready, statusSpeech(afterPaint: paintSpeech != nil)].compactMap { $0 }
            paintSpeech = nil
            enteredReady = false
            if !spoken.isEmpty { announce(spoken.joined(separator: ". ")) }
        }
        // Released 0.4s after the keyboard has gone (or after the commit when none was up); 1.5s cap.
        .task(id: commitGuard ? (keyboardUp ? 2 : 1) : 0) {
            guard commitGuard else { return }
            try? await Task.sleep(for: .milliseconds(keyboardUp ? 1500 : 400))
            if !Task.isCancelled { commitGuard = false }
        }
        .task(id: dockState == .waiting) {
            waitingShown = false
            guard dockState == .waiting else { return }
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { waitingShown = true }
        }
        .sensoryFeedback(.selection, trigger: marks)
        .sensoryFeedback(trigger: session.history.count) { old, new in
            new < old ? .selection : won ? .success : .impact(weight: .light)
        }
        .sensoryFeedback(.error, trigger: message) { _, new in new != nil }
        .sensoryFeedback(.error, trigger: rejects)
    }

    private func open(_ destination: Panel, from source: SheetSource? = nil) {
        sheetSource = source
        panel = destination
    }

    private var title: String {
        if won { return "Solved in \(session.history.count)" }
        if session.finished { return "Out of guesses" }
        return "Guess \(session.history.count + 1) of 6"
    }

    /// The bounds behind every count: the active word list, and whether filters narrow it.
    private var subtitle: String {
        let rules = session.rules
        let filtered = rules.recent != .any || rules.minimumFrequency != nil || rules.maximumFrequency != nil
        return rules.dictionary.title + (filtered ? " · Filtered" : "")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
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
            Menu {
                Button("Possible answers", systemImage: "list.bullet") { open(.answers) }
                if !session.finished {
                    Button("Type a word", systemImage: "keyboard") { startTyping() }
                }
                Button("Dictionary & filters", systemImage: "slider.horizontal.3") { open(.filters) }
                Button("How to use", systemImage: "questionmark.circle") { open(.help) }
                if !session.history.isEmpty {
                    Section {
                        Button("New puzzle", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
                    }
                }
            } label: {
                Label("Solver options", systemImage: "ellipsis")
            }
        }
    }

    // MARK: Headline

    private var header: some View {
        VStack(spacing: 16) {
            if let notice = library.archive.notice {
                Label(notice, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .clearsTopEdge()
            }
            headline
        }
    }

    private var headline: some View {
        VStack(spacing: 6) {
            if session.finished {
                Text(won ? session.history.last?.word.uppercased() ?? "" : "Out of guesses")
                    .font(.system(size: headlineSize, weight: .heavy))
                    .tracking(won ? headlineSize * 0.08 : 0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .clearsTopEdge()
                Text(won ? "Solved in \(session.history.count) of 6"
                         : "Six guesses used. Undo to fix a row, or start over.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .clearsTopEdge()
            } else if let word = openWord {
                Text(word.uppercased())
                    .font(.system(size: headlineSize, weight: .heavy))
                    .tracking(headlineSize * 0.08)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(reduceMotion ? .opacity : .interpolate)
                    .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.3), value: word)
                    .accessibilityLabel(pinned == nil ? guessLabel(word) : "Your guess, \(word)")
                    .accessibilityAddTraits(.isHeader)
                    .clearsTopEdge()
                statusLine(for: word)
            } else {
                if session.currentAdvice.searching {
                    ProgressView().controlSize(.large).frame(height: headlineSize * 1.2)
                }
                Text(session.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .clearsTopEdge()
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// The signature move: while tiles are painted, the headline count falls live.
    private func statusLine(for word: String) -> some View {
        let advice = session.currentAdvice
        let count = session.candidates.count
        let painting = painted
        let shown = painting ? matches.count : count
        // Nothing fits: the line agrees with the dock ("0 answers fit") and opens nothing.
        let none = painting && shown == 0
        let claim = advice.searching ? "Provisional, still checking" : advice.estimated ? "Estimated" : advice.detail
        let searching = pinned == nil && advice.searching
        let exploratory = pinned?.enteredByPlayer != true && !session.candidates.contains(word)
        let shownClaim = pinned == nil
            ? (exploratory ? "Exploratory guess · \(claim)" : claim)
            : (exploratory ? "Your exploratory guess" : "Your guess")
        let noun = painting ? (shown == 1 ? "answer fits" : "answers fit") : (count == 1 ? "answer left" : "answers left")
        return VStack(spacing: 4) {
            Button { open(.answers) } label: {
                countLabel(old: painting ? count : nil, shown: shown, noun: noun, chevron: !none)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(none ? Theme.problem : Color.primary)
                    .frame(minHeight: 34)
                    .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.25), value: shown)
                    // One element: the button's label below, never the separate text runs.
                    .accessibilityElement(children: .ignore)
            }
            .buttonStyle(Pressable())
            .disabled(none)
            // A 44pt hit area without growing the 34pt line the tile fit is budgeted around.
            .contentShape(Rectangle().inset(by: -5))
            .accessibilityLabel(painting ? "\(shown) of \(count) \(noun) these colors" : "\(count) \(noun)")
            .accessibilityHint(none ? "" : "Shows the possible answers")
            .accessibilityRemoveTraits(none ? .isButton : [])
            // Tall at accessibility sizes, and typing scrolls its top edge under the bar: it stays shown
            // (and tappable) until half of it is under the bar, instead of leaving a blank band.
            .clearsTopEdge(threshold: 0.5)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { claimLine(shownClaim, searching: searching) }
                VStack(spacing: 2) { claimLine(shownClaim, searching: searching) }
            }
            .clearsTopEdge()
        }
    }

    /// Falls back from one line to stacked layouts at large type; a numeral or noun never wraps.
    /// Accessibility sizes keep the struck old count only when the whole line fits (the label says "N of M").
    @ViewBuilder private func countLabel(old: Int?, shown: Int, noun: String, chevron: Bool) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { oldCount(old); newCount(shown); nounText(noun, chevron: chevron) }
            if let old, !large {
                VStack(spacing: 2) {
                    HStack(spacing: 6) { oldCount(old) }
                    HStack(spacing: 6) { newCount(shown); nounText(noun, chevron: chevron) }
                }
            }
            HStack(spacing: 6) { newCount(shown); nounText(noun, chevron: chevron) }
            VStack(spacing: 2) { newCount(shown); nounText(noun, chevron: chevron, scales: true) }
        }
    }

    @ViewBuilder private func oldCount(_ old: Int?) -> some View {
        if let old {
            Text(old.formatted()).strikethrough().foregroundStyle(.secondary)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
        }
    }

    private func newCount(_ shown: Int) -> some View {
        Text(shown.formatted())
            .fontWeight(.bold)
            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(shown)))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    /// The last-resort layout shrinks the noun instead of letting it overflow the column.
    private func nounText(_ noun: String, chevron: Bool, scales: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(noun)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(scales ? 0.5 : 1)
                .fixedSize(horizontal: !scales, vertical: false)
            if chevron { Image(systemName: "chevron.right").font(.caption.weight(.bold)) }
        }
    }

    @ViewBuilder private func claimLine(_ claim: String, searching: Bool) -> some View {
        if searching { ProgressView().controlSize(.mini) }
        Text(claim)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    // MARK: Grid

    private var grid: some View {
        VStack(spacing: 6) {
            ForEach(0..<6, id: \.self) { index in
                Group {
                    if index < session.history.count {
                        playedRow(session.history[index], number: index + 1)
                    } else if index == session.history.count, !session.finished, typing || openWord != nil {
                        openRow(number: index + 1)
                    } else {
                        tiles { _ in Tile(letter: "") }
                            .accessibilityHidden(true)
                    }
                }
                .id(index)
                .clearsTopEdge()
            }
        }
        .frame(maxWidth: 5 * tileSide + 4 * 6)
    }

    /// The open row while playing, the last row once finished.
    private var focusRow: Int {
        session.finished ? max(session.history.count - 1, 0) : min(session.history.count, 5)
    }

    /// Keeps the open row clear of the dock, only when the board is taller than the screen.
    private func scrollToFocus(_ proxy: ScrollViewProxy) {
        guard overflows else { return }
        if reduceMotion { proxy.scrollTo(focusRow, anchor: .bottom) }
        else { withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(focusRow, anchor: .bottom) } }
    }

    private func tiles(@ViewBuilder _ tile: @escaping (Int) -> some View) -> some View {
        HStack(spacing: 6) { ForEach(0..<5, id: \.self) { tile($0) } }
    }

    private func playedRow(_ row: GuessRow, number: Int) -> some View {
        let letters = row.word.uppercased().map(String.init)
        return tiles { Tile(letter: letters[$0], mark: row.marks[$0]) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Guess \(number), \(row.word), " + row.marks.map(\.colorName).joined(separator: ", "))
    }

    @ViewBuilder private func openRow(number: Int) -> some View {
        if let draft { typingRow(draft) } else if let word = openWord { paintRow(word, number: number) }
    }

    private func paintRow(_ word: String, number: Int) -> some View {
        let letters = word.uppercased().map(String.init)
        return tiles { column in
            Button { tap(column) } label: {
                Tile(letter: letters[column], mark: marks[column], selected: column == selected)
            }
            .buttonStyle(Pressable())
            // Keeps a 44pt hit area when tiles shrink to 40.
            .contentShape(Rectangle().inset(by: -2))
            .accessibilityLabel("Tile \(column + 1), \(letters[column])")
            .accessibilityValue(marks[column]?.colorName ?? "No color")
            .accessibilityHint(column == selected ? "Double tap to change the color." : "Double tap to select.")
            .accessibilityAddTraits(column == selected ? .isSelected : [])
            .accessibilityAction(named: "Type a word") { startTyping() }
            .accessibilityFocused($tileFocus, equals: column)
        }
    }

    /// The open row as the input: the 3pt ink border is the insertion point; marks stay hidden.
    private func typingRow(_ draft: WordDraft) -> some View {
        let slots = draft.slots
        let trimmed = draft.isPristine ? slots.lastIndex { !$0.isEmpty } : nil
        return tiles { c in
            Tile(letter: slots[c], selected: c == draft.caret, placeholder: draft.isPristine, trims: c == trimmed)
        }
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
            .accessibilityAction(.escape) { cancelTyping() }
            .accessibilityActions {
                if showsRevert, let s = session.recommendation {
                    Button(useLabel(s)) { cancelTyping(); choose(s, enteredByPlayer: false) }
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

    // MARK: Dock

    private var matches: [String] {
        guard let word = openWord else { return [] }
        return session.matching(word, marks: marks)
    }

    private var painted: Bool { !typing && marks.contains { $0 != nil } }

    private var dockState: DockState {
        if session.finished { return .finished }
        if let draft {
            if let draftProblem { return .problem(draftProblem) }
            return .typing(left: draft.left, replacing: draft.isPristine)
        }
        if let message { return .problem(message) }
        guard openWord != nil else {
            return session.currentAdvice.searching ? .waiting : .problem(session.detail)
        }
        if painted && matches.isEmpty { return .problem("No answer fits these colors") }
        let left = marks.filter { $0 == nil }.count
        return left == 0 ? .ready : .painting(left: left)
    }

    /// What the dock shows: entering the waiting state holds the previous state for the debounce.
    private var shownState: DockState {
        dockState == .waiting && !waitingShown ? beforeWaiting : dockState
    }

    private var showsRevert: Bool {
        !session.finished && playedWord != nil && session.recommendation != nil && playedWord != session.recommendation
    }

    /// The dock's revert capsule steps aside while a typed word is rejected, so the problem text keeps
    /// one line; Delete brings it back, and the row's "Use PLATE" action stays.
    private var dockRevert: String? { showsRevert && draftProblem == nil ? session.recommendation : nil }

    /// At accessibility sizes "Use PLATE" takes its own row above the status, so the word it restores
    /// is never truncated and the status keeps the width.
    private var stacksRevert: Bool { dynamicTypeSize.isAccessibilitySize }

    /// The glass layer: paint keys over one capsule that reads out the turn and becomes Submit.
    private var dock: some View {
        let state = shownState
        let revert = dockRevert
        return GlassEffectContainer(spacing: 8) {
            VStack(spacing: 10) {
                if state != .finished && !typing {
                    PaintKeys(style: .glass(dockNS), target: paintTarget, shortcuts: !commitGuard, paint: paint)
                        .disabled(openWord == nil)
                        .glassEffectTransition(reduceMotion ? .identity : .materialize)
                }
                if stacksRevert, let revert { revertCapsule(revert) }
                HStack(spacing: 10) {
                    primaryCapsule(state)
                    if !stacksRevert, let revert { revertCapsule(revert) }
                    otherCircle(state)
                }
            }
        }
        // A tap meant for the keyboard's Done key just after the fifth letter lands nowhere.
        .allowsHitTesting(!commitGuard)
        // Under a sheet the dock is only transparent; disabling it also drops its ⌘K and 1/2/3 shortcuts.
        .disabled(panel != nil)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: columnWidth)
        // A medium-detent sheet is glass too: the tinted keys would bleed through it as colored blurs.
        .opacity(panel == nil ? 1 : 0)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35, extraBounce: 0.04),
                   value: DockKey(state: state, revert: revert != nil, hidden: panel != nil, typing: typing))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(typing ? "Type a word" : "Paint and submit")
    }

    private func primaryCapsule(_ state: DockState) -> some View {
        let commits = state == .ready || state == .finished
        let button = Button {
            switch dockState {
            case .ready: submit()
            case .finished: session.reset()
            default: break
            }
        } label: {
            primaryLabel(state)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background {
                    if solid {
                        // A concrete UIColor: `Color.primary` here resolves as a label style and renders #CCCCCC.
                        Capsule().fill(Color(uiColor: commits ? .label : .secondarySystemBackground))
                    }
                }
        }
        // Return submits on a hardware keyboard, but not the habitual Return after a typed fifth letter.
        .keyboardShortcut(state == .ready && !commitGuard ? .defaultAction : nil)
        return Group {
            if solid {
                // As with the solid paint keys, any glass lifts the fill (#000000 sampled as #131313), so
                // solid mode leaves glass out of the color path: exact fill, separator rim, shared press.
                button
                    .buttonStyle(Pressable())
                    .contentShape(.capsule)
                    .overlay { Capsule().strokeBorder(.separator) }
                    .glassEffect(.identity, in: .capsule)
            } else {
                button
                    .buttonStyle(BareButton())
                    .contentShape(.capsule)
                    .glassEffect(commits ? .regular.tint(.primary).interactive() : .regular, in: .capsule)
            }
        }
        .glassEffectID("primary", in: dockNS)
        // Not `.disabled`: that adds VoiceOver's "dimmed" and dims the glass, but this is status text,
        // not an unavailable control. The action is a no-op outside ready and finished.
        .allowsHitTesting(commits)
        // Not-ready states are status text, never a disabled "Submit": the name always equals the visible text.
        .accessibilityRemoveTraits(commits ? [] : .isButton)
        .accessibilityLabel(primaryName(state))
        .accessibilityValue(state == .ready ? readyPattern : "")
        .accessibilityHint(state.isPainting ? "Submit appears here when all five tiles are painted." : "")
        .accessibilityInputLabels(state == .ready ? ["Submit"] : [])
    }

    @ViewBuilder private func primaryLabel(_ state: DockState) -> some View {
        switch state {
        case .waiting:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Finding the best word…")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
        case .painting(let left):
            Text(paintingName(left))
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(left)))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
        case .typing(let left, let replacing):
            // The Delete trim gets named wherever it fits; beside "Use PLATE" the dashed tile carries it.
            ViewThatFits(in: .horizontal) {
                if replacing { Text("Type a new word, or \(Image(systemName: "delete.left")) to edit").lineLimit(1) }
                Text(typingName(left: left, replacing: replacing))
            }
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(left)))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
        case .problem(let text):
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.problem)
        case .ready, .finished:
            // Pinned: vibrancy can't be trusted on a .primary tint.
            Text(state == .ready ? "Submit" : "New puzzle")
                .font(.headline)
                .foregroundStyle(Color(uiColor: .systemBackground))
        }
    }

    private func primaryName(_ state: DockState) -> String {
        switch state {
        case .waiting: "Finding the best word"
        case .painting(let left): paintingName(left)
        case .typing(_, true): "Type a new word, or Delete to edit"
        case .typing(let left, let replacing): typingName(left: left, replacing: replacing)
        case .problem(let text): text
        case .ready: "Submit"
        case .finished: "New puzzle"
        }
    }

    /// The short form beside "Use PLATE" keeps the status on one line.
    private func paintingName(_ left: Int) -> String {
        left == 5 ? (showsRevert ? "Paint each tile" : "Paint each tile to match Wordle") : "Paint \(left) more"
    }

    private func typingName(left: Int, replacing: Bool) -> String {
        replacing ? "Type a new word" : left == 5 ? "Type the word you played"
                  : "\(left) more letter\(left == 1 ? "" : "s")"
    }

    /// "Tile 3, L": the open-row tile the next key press paints.
    private var paintTarget: String? {
        guard let word = openWord else { return nil }
        return "Tile \(selected + 1), \(Array(word.uppercased())[selected])"
    }

    private var readyPattern: String {
        "\(openWord?.uppercased() ?? ""): " + marks.compactMap { $0?.colorName }.joined(separator: ", ")
    }

    /// Replaces the old inline "Use PLATE" link; grows out of the circle beside it.
    private func revertCapsule(_ suggested: String) -> some View {
        Button {
            if typing { cancelTyping() }
            choose(suggested, enteredByPlayer: false)
        } label: {
            // Never truncated: beside the status it keeps its full width (the status gives way); on its
            // own accessibility-size row it spans the dock.
            VStack(spacing: 0) {
                Text("Use \(suggested.uppercased())").font(.subheadline.weight(.semibold))
                if !session.candidates.contains(suggested) {
                    Text("Exploratory").font(.caption2)
                }
            }
                .foregroundStyle(.primary)
                .lineLimit(stacksRevert ? 2 : 1)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: !stacksRevert, vertical: true)
                .padding(.horizontal, 16)
                .frame(maxWidth: stacksRevert ? .infinity : nil, minHeight: 52)
        }
        .buttonStyle(BareButton())
        .contentShape(.capsule)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("revert", in: dockNS)
        .glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)
        .accessibilityLabel(useLabel(suggested))
        .layoutPriority(1)
    }

    private func otherCircle(_ state: DockState) -> some View {
        let finished = state == .finished
        let glyph = finished ? "arrow.uturn.backward" : typing ? "keyboard.chevron.compact.down" : "keyboard"
        let name = finished ? "Undo last guess" : typing ? "Hide keyboard" : "Type a word"
        return Button {
            if session.finished { session.undo() } else if typing { cancelTyping() } else { startTyping() }
        } label: {
            Image(systemName: glyph)
                .font(.title3.weight(.semibold))
                // The circle is a fixed 52pt, so the glyph stops growing at xx-Large and keeps its inset;
                // at accessibility sizes a long press shows it in the large content viewer instead.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(.primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 52, height: 52)
        }
        .buttonStyle(BareButton())
        .contentShape(.circle)
        .glassEffect(.regular.interactive(), in: .circle)
        .glassEffectID("other", in: dockNS)
        .accessibilityShowsLargeContentViewer { Label(name, systemImage: glyph) }
        .keyboardShortcut(finished ? nil : KeyboardShortcut("k", modifiers: .command))
        .accessibilityLabel(name)
        .accessibilityHint(finished ? "" : typing ? "Keeps the word that was in the row."
                           : openWord.map { "Replaces \($0.uppercased()) in the open row." } ?? "")
        .accessibilityInputLabels(finished ? ["Undo"] : typing ? ["Hide keyboard", "Cancel"] : ["Type a word", "Keyboard"])
    }

    // MARK: Actions

    /// Tapping the selected tile cycles its color (unpainted starts at gray), so tiles can paint without the keys.
    private func tap(_ column: Int) {
        if column == selected {
            setMark(marks[column]?.next ?? .absent, at: column, advance: false)
        } else {
            selected = column
        }
    }

    private func paint(_ mark: TileMark) { setMark(mark, at: selected, advance: true) }

    private func setMark(_ mark: TileMark, at column: Int, advance: Bool) {
        guard let word = openWord else { return }
        if pinned == nil { pinned = PinnedWord(word: word, enteredByPlayer: false) }
        marks[column] = mark
        message = nil
        paintSpeech = "Tile \(column + 1), \(Array(word.uppercased())[column]), \(mark.colorName.lowercased())"
        speechTick += 1
        guard advance else { return }
        if let next = (1..<5).map({ (column + $0) % 5 }).first(where: { marks[$0] == nil }) {
            selected = next
        } else if column < 4 {
            selected = column + 1
        }
    }

    /// The dock's status as VoiceOver hears it; the painting count only follows a paint.
    /// "Ready to submit" is not here: it is spoken only on entering ready (see `enteredReady`).
    private func statusSpeech(afterPaint: Bool) -> String? {
        switch dockState {
        case .problem(let text): text
        case .painting(let left) where afterPaint && left < 5:
            "Tile \(selected + 1) selected. \(left) more to paint"
        default: nil
        }
    }

    private func guessLabel(_ word: String) -> String {
        session.candidates.contains(word) ? "Next guess, \(word)" : "Exploratory guess, \(word)"
    }

    private func useLabel(_ word: String) -> String {
        let action = "Use \(word.uppercased())"
        return session.candidates.contains(word) ? action : "\(action) as an exploratory guess"
    }

    /// After Submit, speaks the next guess once it arrives (or the result when the puzzle ends).
    private func announceNextGuess() {
        guard announceNext else { return }
        guard pinned == nil else { announceNext = false; return }
        if session.finished {
            announceNext = false
            announce(won ? "Solved in \(session.history.count)" : "Out of guesses")
        } else if let word = session.recommendation, !session.currentAdvice.searching {
            announceNext = false
            let count = session.candidates.count
            announce("\(guessLabel(word)). \(count.formatted()) \(count == 1 ? "answer" : "answers") left")
        }
    }

    private func announce(_ text: String) {
        guard voiceOver else { return }
        AccessibilityNotification.Announcement(text).post()
    }

    private func submit() {
        guard let word = openWord else { return }
        do { try session.submit(word, marks: marks) }
        catch { message = session.entryProblem(word) ?? error.localizedDescription }
    }

    // MARK: Typing

    private func startTyping() {
        guard !session.finished, draft == nil, panel == nil else { return }
        draft = WordDraft(replacing: ownWord)
        draftProblem = nil
        message = nil
        // Deferred one runloop, as for focusSelectedTile: the typing row does not exist until the draft renders.
        if voiceOver { DispatchQueue.main.async { rowFocused = true } }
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
        commitGuard = true                  // set before the keyboard starts to leave
        choose(word)
        cancelTyping()
        focusSelectedTile()
        paintSpeech = "Using \(word.uppercased())" + (left == 5 ? ". Paint each tile" : "")
        speechTick += 1                     // merges with "Ready to submit" / a problem, as for a paint
    }

    /// Done accepts, never discards: nothing typed closes; a partial word stays open.
    private func returnPressed() {
        guard let d = draft else { return }
        if d.isPristine || d.letters.isEmpty { cancelTyping(); focusSelectedTile() }
        else if let draftProblem { rejects += 1; announce(draftProblem) }   // the shake is gone under Reduce Motion
        else { announce("\(d.left) more letter\(d.left == 1 ? "" : "s")") }
    }

    private func cancelTyping() {
        guard draft != nil else { return }
        let hadFocus = rowFocused
        draft = nil
        draftProblem = nil
        // The focused row is torn down: hand VoiceOver focus to the paint row instead of dropping it.
        if hadFocus { focusSelectedTile() }
    }

    /// Done or the fifth letter tears down the keyboard and swaps the typing row for the paint row, so
    /// VoiceOver focus moves to the tile the next paint lands on. Deferred one runloop: the paint row
    /// does not exist until the cleared draft has rendered.
    private func focusSelectedTile() {
        guard voiceOver else { return }
        DispatchQueue.main.async { tileFocus = selected }
    }

    /// One policy for every word change (typed, Possible answers, "Use PLATE"): painted colors stay.
    private func choose(_ word: String, enteredByPlayer: Bool = true) {
        pinned = PinnedWord(word: word, enteredByPlayer: enteredByPlayer)
        if !EntryTuning.keepsMarksOnWordChange { marks = Array(repeating: nil, count: 5) }
        selected = marks.firstIndex(of: nil) ?? selected
        message = nil
    }

    private func clearRow() {
        cancelTyping()
        pinned = nil
        marks = Array(repeating: nil, count: 5)
        selected = 0
        message = nil
        paintSpeech = nil
    }
}

/// At accessibility sizes the soft top edge lets scrolled lines ghost through the nav title, and
/// `.hard` is not drawn under this bar: each line fades out as it starts to slide under the bar instead.
/// Visibility is state, not a visual effect, so a faded line also stops taking taps and VoiceOver
/// focus: a hidden count button was a blank band that opened Possible answers and dropped the draft.
private struct ClearsTopEdge: ViewModifier {
    /// The share of the line that must be on screen for it to show.
    let threshold: Double
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var visible = true

    func body(content: Content) -> some View {
        let hidden = dynamicTypeSize.isAccessibilitySize && !visible
        content
            .animation(.easeOut(duration: 0.15)) { $0.opacity(hidden ? 0 : 1) }
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            .onScrollVisibilityChange(threshold: threshold) { visible = $0 }
    }
}

private extension View {
    func clearsTopEdge(threshold: Double = 0.9) -> some View { modifier(ClearsTopEdge(threshold: threshold)) }
}

private extension DockState {
    var isPainting: Bool { if case .painting = self { true } else { false } }
    var isProblem: Bool { if case .problem = self { true } else { false } }
    var isTyping: Bool { if case .typing = self { true } else { false } }
}
