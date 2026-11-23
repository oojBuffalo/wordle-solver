import SwiftUI

private enum Panel: String, Identifiable {
    case answers, filters, help, tree
    var id: String { rawValue }
}

/// The board is the interface: the next word sits in the open row and the player paints its tiles in place.
struct SolverBoard: View {
    let library: PuzzleLibrary
    @State private var panel: Panel?
    @State private var confirmReset = false
    /// Pinned on the first paint, so a streaming search can't swap the word under the player's colors.
    @State private var playedWord: String?
    @State private var marks: [TileMark?] = Array(repeating: nil, count: 5)
    @State private var selected = 0
    @State private var message: String?
    @State private var askWord = false
    @State private var draftWord = ""
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize = 46.0
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// iPad gets a bigger board; iPhone keeps all six rows and the paint keys on one screen.
    private var tileCap: CGFloat { sizeClass == .regular ? 78 : 52 }

    private var session: SolverSession { library.session }
    private var won: Bool { session.history.last?.marks.allSatisfy { $0 == .correct } == true }
    private var openWord: String? { session.finished ? nil : playedWord ?? session.recommendation }
    private var canExplore: Bool { !session.finished && session.recommendation != nil && session.candidates.count > 1 }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 18) {
                        if let notice = library.archive.notice {
                            Label(notice, systemImage: "exclamationmark.circle")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        headline
                        grid
                        if session.finished { finishedActions } else { painter }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                    .frame(maxWidth: sizeClass == .regular ? 560 : 440)
                    .frame(maxWidth: .infinity)
                    // iPad centers the column instead of pinning it under the bar.
                    .frame(minHeight: sizeClass == .regular ? proxy.size.height : 0)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .sheet(item: $panel) { destination in
            NavigationStack {
                switch destination {
                case .answers:
                    AnswerList(words: session.candidates, title: "Possible answers", session: session,
                               onChoose: session.finished ? nil : { word in
                        choose(word)
                        panel = nil
                    })
                case .filters:
                    CandidateSettings(library: library)
                case .help:
                    SolverHelp()
                case .tree:
                    StrategyTreeScreen(session: session, apply: { row in
                        panel = nil
                        do { try session.submit(row.word, marks: row.marks.map(Optional.some)) }
                        catch { message = error.localizedDescription }
                    }, onClose: { panel = nil })
                }
            }
            .tint(.primary)
            .presentationDragIndicator(.visible)
        }
        .alert("Start a new puzzle?", isPresented: $confirmReset) {
            Button("New puzzle", role: .destructive) { session.reset() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This puzzle stays in My plays.") }
        .alert("Which word did you play?", isPresented: $askWord) {
            TextField("Five letters", text: $draftWord)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Use word") { useTypedWord() }
            Button("Cancel", role: .cancel) { draftWord = "" }
        }
        .onChange(of: session.history.count) { clearRow() }
        .sensoryFeedback(.selection, trigger: marks)
        .sensoryFeedback(trigger: session.history.count) { old, new in
            new < old ? .selection : won ? .success : .impact(weight: .light)
        }
        .sensoryFeedback(.error, trigger: message) { _, new in new != nil }
    }

    private var title: String {
        if won { return "Solved in \(session.history.count)" }
        if session.finished { return "Out of guesses" }
        return "Guess \(session.history.count + 1) of 6"
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Undo last guess", systemImage: "arrow.uturn.backward") { session.undo() }
                .disabled(session.history.isEmpty)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Strategy tree", systemImage: "point.3.connected.trianglepath.dotted") { panel = .tree }
                .disabled(!canExplore)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Possible answers", systemImage: "list.bullet") { panel = .answers }
                if !session.finished {
                    Button("Played a different word", systemImage: "character.cursor.ibeam") { askWord = true }
                }
                Button("Dictionary & filters", systemImage: "slider.horizontal.3") { panel = .filters }
                Button("How to use", systemImage: "questionmark.circle") { panel = .help }
                if !session.history.isEmpty {
                    Section {
                        Button("New puzzle", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
                    }
                }
            } label: {
                Label("Solver options", systemImage: "ellipsis.circle")
            }
        }
    }

    // MARK: Headline

    private var headline: some View {
        VStack(spacing: 6) {
            if session.finished {
                Text(won ? session.history.last?.word.uppercased() ?? "" : "Out of guesses")
                    .font(.system(size: headlineSize, weight: .heavy))
                    .tracking(won ? headlineSize * 0.08 : 0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(won ? "Solved in \(session.history.count) of 6"
                         : "Six guesses used. Undo to fix a row, or start over.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if let word = session.recommendation {
                Text(word.uppercased())
                    .font(.system(size: headlineSize, weight: .heavy))
                    .tracking(headlineSize * 0.08)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.interpolate)
                    .animation(.smooth(duration: 0.3), value: word)
                    .accessibilityLabel("Next guess, \(word)")
                    .accessibilityAddTraits(.isHeader)
                statusLine
            } else {
                if session.currentAdvice.searching {
                    ProgressView().controlSize(.large).frame(height: headlineSize * 1.2)
                }
                Text(session.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// The signature move: while tiles are painted, the headline count falls live.
    private var statusLine: some View {
        let advice = session.currentAdvice
        let count = session.candidates.count
        let painting = marks.contains { $0 != nil } && !matches.isEmpty
        let shown = painting ? matches.count : count
        let claim = advice.searching ? "Provisional, still checking" : advice.estimated ? "Estimated" : advice.detail
        return VStack(spacing: 4) {
            Button { panel = .answers } label: {
                HStack(spacing: 6) {
                    if painting {
                        Text(count.formatted()).strikethrough().foregroundStyle(.secondary)
                        Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    }
                    Text(shown.formatted())
                        .fontWeight(.bold)
                        .contentTransition(.numericText(value: Double(shown)))
                    Text(painting ? (shown == 1 ? "answer fits" : "answers fit") : (count == 1 ? "answer left" : "answers left"))
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                }
                .font(.headline.monospacedDigit())
                .frame(minHeight: 34)
                .animation(.snappy(duration: 0.25), value: shown)
            }
            .buttonStyle(Pressable())
            .accessibilityLabel(painting ? "\(shown) of \(count) answers fit these colors" : "\(count) answers left")
            .accessibilityHint("Shows the possible answers")
            HStack(spacing: 6) {
                if advice.searching { ProgressView().controlSize(.mini) }
                Text(claim)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Grid

    private var grid: some View {
        VStack(spacing: 6) {
            ForEach(0..<6, id: \.self) { index in
                if index < session.history.count {
                    playedRow(session.history[index], number: index + 1)
                } else if index == session.history.count, let word = openWord {
                    openRow(word, number: index + 1)
                } else {
                    tiles { _ in Tile(letter: "") }
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: 5 * tileCap + 4 * 6)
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

    private func openRow(_ word: String, number: Int) -> some View {
        let letters = word.uppercased().map(String.init)
        return tiles { column in
            Button { tap(column) } label: {
                Tile(letter: letters[column], mark: marks[column], selected: column == selected)
            }
            .buttonStyle(Pressable())
            .accessibilityLabel("Tile \(column + 1), \(letters[column])")
            .accessibilityValue(marks[column]?.colorName ?? "No color")
            .accessibilityHint(column == selected ? "Double tap to change the color." : "Double tap to select.")
            .accessibilityAddTraits(column == selected ? .isSelected : [])
        }
    }

    // MARK: Painting

    private var painter: some View {
        VStack(spacing: 16) {
            PaintKeys(paint: paint)
            .disabled(openWord == nil)

            countLine

            Button("Submit") { submit() }
                .buttonStyle(PrimaryAction())
                .disabled(openWord == nil || marks.contains(nil) || matches.isEmpty)

            HStack(spacing: 18) {
                Button("Played a different word") { askWord = true }
                if let played = playedWord, let suggested = session.recommendation, played != suggested {
                    Button("Use \(suggested.uppercased())") { choose(suggested) }
                }
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
        }
    }

    private var matches: [String] {
        guard let word = openWord else { return [] }
        return session.matching(word, marks: marks)
    }

    /// Guidance before painting and problems after; the live count itself lives in the headline.
    private var countLine: some View {
        Group {
            if let message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.problem)
            } else if marks.allSatisfy({ $0 == nil }) {
                Text(openWord == nil ? "Waiting for a suggestion, or enter the word you played."
                                     : "Paint each tile to match Wordle, left to right.")
                    .foregroundStyle(.secondary)
            } else if matches.isEmpty {
                Label("No answer fits these colors", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.problem)
            } else if marks.contains(nil) {
                Text("\(marks.filter { $0 == nil }.count) more to paint")
                    .foregroundStyle(.secondary)
            } else {
                Text("Matches Wordle? Submit for your next word.")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .frame(minHeight: 22)
    }

    private var finishedActions: some View {
        VStack(spacing: 10) {
            Button("New puzzle") { session.reset() }
                .buttonStyle(PrimaryAction())
            Button("Undo last guess") { session.undo() }
                .buttonStyle(SecondaryAction())
        }
    }

    // MARK: Actions

    private func tap(_ column: Int) {
        if column == selected, let mark = marks[column] {
            setMark(mark.next, at: column, advance: false)
        } else {
            selected = column
        }
    }

    private func paint(_ mark: TileMark) { setMark(mark, at: selected, advance: true) }

    private func setMark(_ mark: TileMark, at column: Int, advance: Bool) {
        playedWord = playedWord ?? session.recommendation
        marks[column] = mark
        message = nil
        guard advance else { return }
        if let next = (1..<5).map({ (column + $0) % 5 }).first(where: { marks[$0] == nil }) {
            selected = next
        } else if column < 4 {
            selected = column + 1
        }
    }

    private func submit() {
        guard let word = openWord else { return }
        do { try session.submit(word, marks: marks) }
        catch { message = error.localizedDescription }
    }

    private func useTypedWord() {
        let cleaned = draftWord.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        draftWord = ""
        do {
            try session.validateGuess(cleaned)
            choose(cleaned)
        } catch { message = error.localizedDescription }
    }

    private func choose(_ word: String) {
        playedWord = word
        marks = Array(repeating: nil, count: 5)
        selected = 0
        message = nil
    }

    private func clearRow() {
        playedWord = nil
        marks = Array(repeating: nil, count: 5)
        selected = 0
        message = nil
    }
}
