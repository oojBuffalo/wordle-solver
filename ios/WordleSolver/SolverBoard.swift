import SwiftUI

private enum Panel: Identifiable {
    case feedback(String?), answers, filters, help, tree
    var id: String {
        switch self {
        case .feedback(let word): "feedback-" + (word ?? "")
        case .answers: "answers"
        case .filters: "filters"
        case .help: "help"
        case .tree: "tree"
        }
    }
}

struct SolverBoard: View {
    let library: PuzzleLibrary
    private var session: SolverSession { library.session }
    @State private var panel: Panel?
    @State private var confirmReset = false
    @State private var branches: [Int] = []
    // Square tiles follow the row width, capped so all six rows fit on large screens.
    @ScaledMetric(relativeTo: .title2) private var tileSide = 60.0

    private var turn: Int { min(session.history.count + 1, 6) }
    private var won: Bool { session.history.last?.marks.allSatisfy { $0 == .correct } == true }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 19) {
                    masthead
                    if let notice = library.archive.notice {
                        Label(notice, systemImage: "exclamationmark.circle").font(.callout)
                    }
                    Button { panel = .tree } label: { suggestion }
                        .buttonStyle(Pressable())
                        .disabled(!canExplore)
                        .accessibilityRemoveTraits(canExplore ? [] : .isButton)
                    board
                    answersButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 5)
                .padding(.bottom, 14)
                .frame(maxWidth: 570)
                .frame(maxWidth: .infinity)
            }
            actions
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: 570)
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.background.ignoresSafeArea())
        .tint(Paper.accent)
        .sensoryFeedback(trigger: session.history.count) { old, new in
            new < old ? .selection : won ? .success : .impact(weight: .light)
        }
        .sheet(item: $panel) { destination in
            NavigationStack {
                switch destination {
                case .feedback(let word):
                    FeedbackEditor(session: session, initialWord: word) { panel = nil }
                case .answers:
                    AnswerList(words: session.candidates, title: "Possible answers", canChoose: !session.finished, session: session) { word in
                        FeedbackEditor(session: session, initialWord: word) { panel = nil }
                    }
                case .filters:
                    CandidateSettings(library: library)
                case .help:
                    SolverHelp()
                case .tree:
                    StrategyTreeScreen(session: session)
                }
            }
            .tint(Paper.accent)
            .presentationDragIndicator(.visible)
        }
        .alert("Start a new puzzle?", isPresented: $confirmReset) {
            Button("Start over", role: .destructive) { session.reset() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your current puzzle will stay in My plays.") }
    }

    private var masthead: some View {
        VStack(spacing: 5) {
            HStack(spacing: 9) {
                Image(systemName: "square.grid.2x2.fill")
                    .foregroundStyle(Paper.accent)
                    .font(.system(size: 23, weight: .bold))
                    .accessibilityHidden(true)
                (Text("Wordle ").bold() + Text("Solver").italic())
                    .font(.system(.largeTitle, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !session.history.isEmpty {
                    Menu {
                        Button("Undo last guess", systemImage: "arrow.uturn.backward") { session.undo() }
                        Button("New puzzle", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Puzzle actions")
                }
                Button { panel = .help } label: {
                    Image(systemName: "questionmark.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("How to use the solver")
            }
            .font(.title3)
            .buttonStyle(Pressable())
            Rectangle().fill(Paper.ink).frame(height: 1.5)
            Button { panel = .filters } label: {
                HStack {
                    Text(session.rules.dictionary.title)
                    Spacer()
                    Label(session.rules.filtersCandidates ? "Filtered" : "Filters", systemImage: "slider.horizontal.3")
                        .foregroundStyle(Paper.accent)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressable())
            .accessibilityLabel("Dictionary and candidate filters, \(session.rules.dictionary.title)")
            .font(.system(.caption2, design: .monospaced, weight: .medium))
            .textCase(.uppercase)
            .tracking(1.05)
            .foregroundStyle(Paper.secondary)
            .frame(minHeight: 44)
        }
    }

    private var suggestion: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Rectangle().fill(Paper.vermilion).frame(width: 7, height: 7)
                Text(won ? "Puzzle solved" : session.finished ? "Out of turns" :
                        session.history.isEmpty ? "Suggested opener" : "Suggested guess")
                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(1.3)
            }
            HStack(spacing: 10) {
                Text((won ? session.history.last?.word : session.recommendation)?.uppercased() ?? "—")
                    .font(.system(size: 46, weight: .semibold, design: .serif))
                    .tracking(2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.25), value: won ? session.history.last?.word : session.recommendation)
                Spacer(minLength: 0)
                StrategyDiagram(branches: won ? [] : branches).frame(maxWidth: 110).frame(height: 58)
            }
            Rectangle().fill(Paper.cream.opacity(0.25)).frame(height: 1)
            HStack(alignment: .firstTextBaseline) {
                Text(session.detail)
                    .font(.system(.footnote, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if canExplore {
                    Label("Tree", systemImage: "chevron.right")
                        .labelStyle(TrailingIcon())
                        .font(.system(.footnote, design: .monospaced, weight: .semibold))
                        .foregroundStyle(Paper.vermilion)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(canExplore ? "Opens the strategy tree" : "")
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .foregroundStyle(Paper.cream)
        .background(Paper.night, in: RoundedRectangle(cornerRadius: 8))
        .task(id: "\(session.recommendation ?? "")-\(session.candidates.count)") {
            branches = session.recommendation.map(session.branchSizes) ?? []
        }
    }

    private var canExplore: Bool { !session.finished && session.recommendation != nil && session.candidates.count > 1 }

    private var board: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Guess board").font(.system(.title2, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("TURN \(min(session.history.count + (session.finished ? 0 : 1), 6)) OF 6")
                    .font(.system(.caption2, design: .monospaced, weight: .medium))
                    .tracking(0.7).foregroundStyle(Paper.secondary)
            }
            .padding(.bottom, 5)
            ForEach(0..<6, id: \.self) { index in
                let row = index < session.history.count ? session.history[index] : nil
                let active = index == turn - 1 && !session.finished
                let letters = Array(row?.word.uppercased() ?? "")
                let tiles = HStack(spacing: 6) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(.caption2, design: .monospaced, weight: active ? .bold : .regular))
                        .foregroundStyle(active ? Paper.accent : Paper.secondary)
                        .frame(width: 23, alignment: .leading)
                    ForEach(0..<5, id: \.self) { column in
                        Tile(letter: letters.isEmpty ? "" : String(letters[column]),
                             mark: row?.marks[column], active: active,
                             revealDelay: Double(column) * 0.06)
                            .frame(maxWidth: tileSide)
                    }
                }
                if active {
                    Button { panel = .feedback(nil) } label: { tiles }
                        .buttonStyle(Pressable())
                        .accessibilityLabel("Guess \(index + 1), enter a custom word")
                } else {
                    tiles.accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.map { "Guess \(index + 1), \($0.word), " + $0.marks.map(\.label).joined(separator: ", ") }
                                            ?? "Guess \(index + 1), empty")
                }
            }
        }
    }

    private var answersButton: some View {
        Button { panel = .answers } label: {
            HStack(spacing: 10) {
                Image(systemName: "text.magnifyingglass").foregroundStyle(Paper.secondary)
                Text("Possible answers").font(.headline)
                Spacer()
                Text(session.candidates.count.formatted())
                    .font(.system(.subheadline, design: .monospaced, weight: .semibold))
                    .contentTransition(.numericText(value: Double(session.candidates.count)))
                    .animation(.smooth(duration: 0.3), value: session.candidates.count)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 47)
            .background(Paper.surface, in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Paper.line) }
        }
        .buttonStyle(Pressable())
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                if session.finished { confirmReset = true }
                else if let guess = session.recommendation { panel = .feedback(guess) }
            } label: {
                HStack {
                    Text(session.finished ? "New puzzle" : "Enter feedback")
                    Spacer(minLength: 6)
                    Image(systemName: session.finished ? "arrow.counterclockwise" : "arrow.right")
                }
            }
            .buttonStyle(PrimaryAction())
            .disabled(!session.finished && session.recommendation == nil)
            Button {
                if session.finished { session.undo() } else { panel = .feedback(nil) }
            } label: {
                Text(session.finished ? "Undo" : "Custom guess")
            }
            .buttonStyle(SecondaryAction())
        }
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.title; configuration.icon.imageScale(.small) }
    }
}
