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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var panel: Panel?
    @State private var confirmReset = false
    @ScaledMetric(relativeTo: .title2) private var guessSize = 54.0

    private var session: SolverSession { library.session }
    private var won: Bool { session.history.last?.marks.allSatisfy { $0 == .correct } == true }
    private var canExplore: Bool {
        !session.finished && session.recommendation != nil && session.candidates.count > 1
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                masthead
                if let notice = library.archive.notice {
                    Label(notice, systemImage: "exclamationmark.circle").font(.callout)
                }
                suggestion
                board
                answersButton
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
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
                    StrategyTreeScreen(session: session) { panel = nil }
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
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Wordle Solver")
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(session.rules.dictionary.title + (session.rules.filtersCandidates ? " · Filters on" : ""))
                    .font(.subheadline)
                    .foregroundStyle(Paper.secondary)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Menu {
                Button("Dictionary & filters", systemImage: "slider.horizontal.3") { panel = .filters }
                Button("How to use", systemImage: "questionmark.circle") { panel = .help }
                if !session.history.isEmpty {
                    Section {
                        Button("Undo last guess", systemImage: "arrow.uturn.backward") { session.undo() }
                        Button("New puzzle", systemImage: "arrow.counterclockwise", role: .destructive) { confirmReset = true }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 23))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Solver options")
        }
    }

    private var suggestion: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(won ? "Puzzle solved" : session.finished ? "Out of turns" :
                        session.history.isEmpty ? "Start with" : "Try next")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Paper.vermilion)
                if let word = won ? session.history.last?.word : session.recommendation {
                    Text(word.uppercased())
                        .font(.system(size: guessSize, weight: .semibold, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                }
                if session.recommendation == nil {
                    if session.currentAdvice.searching {
                        ProgressView(session.detail).tint(Paper.cream)
                    } else {
                        Text(session.detail).font(.callout)
                    }
                } else {
                    Text("Play it in Wordle, then enter the tile colors here.")
                        .font(.callout)
                        .foregroundStyle(Paper.cream.opacity(0.85))
                    if session.currentAdvice.searching {
                        ProgressView("Checking this guess…").tint(Paper.cream).font(.footnote)
                    } else if session.currentAdvice.estimated {
                        Text("Estimated suggestion").font(.footnote)
                            .foregroundStyle(Paper.cream.opacity(0.85))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if session.finished {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { newPuzzleButton; undoButton }
                    VStack(alignment: .leading, spacing: 4) { newPuzzleButton; undoButton }
                }
            } else {
                if let word = session.recommendation {
                    Button { panel = .feedback(word) } label: {
                        Label("Enter tile colors", systemImage: "arrow.right")
                            .labelStyle(TrailingIcon())
                    }
                    .buttonStyle(PrimaryAction())
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        customGuessButton.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        if canExplore { strategyButton.fixedSize(horizontal: true, vertical: false) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        customGuessButton
                        if canExplore { strategyButton }
                    }
                }
            }
        }
        .padding(18)
        .foregroundStyle(Paper.cream)
        .background(Paper.night, in: RoundedRectangle(cornerRadius: 18))
    }

    private var customGuessButton: some View {
        Button { panel = .feedback(nil) } label: {
            Label("Different word", systemImage: "pencil")
                .frame(minHeight: 44, alignment: .leading)
        }
        .font(.subheadline.weight(.medium))
        .buttonStyle(Pressable())
    }

    private var strategyButton: some View {
        Button { panel = .tree } label: {
            Label("Strategy tree", systemImage: "point.3.connected.trianglepath.dotted")
                .frame(minHeight: 44, alignment: .leading)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Paper.vermilion)
        .buttonStyle(Pressable())
    }

    private var newPuzzleButton: some View {
        Button("New puzzle", systemImage: "arrow.counterclockwise") { confirmReset = true }
            .buttonStyle(PrimaryAction())
    }

    private var undoButton: some View {
        Button("Undo last guess") { session.undo() }
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .buttonStyle(Pressable())
    }

    private var board: some View {
        let headerLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        return VStack(alignment: .leading, spacing: 10) {
            headerLayout {
                Text("Your guesses")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(session.history.count) of 6 used")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Paper.secondary)
            }
            VStack(spacing: 5) {
                ForEach(0..<(session.history.count + (session.finished ? 0 : 1)), id: \.self) { index in
                    let row = index < session.history.count ? session.history[index] : nil
                    let active = index == session.history.count && !session.finished
                    let letters = row?.word.uppercased().map(String.init) ?? Array(repeating: "", count: 5)
                    let tiles = HStack(spacing: 5) {
                        ForEach(0..<5, id: \.self) { column in
                            Tile(letter: letters[column], mark: row?.marks[column],
                                 active: active, revealDelay: Double(column) * 0.06)
                                .frame(maxWidth: 47)
                        }
                    }
                    if active {
                        Button { panel = .feedback(nil) } label: {
                            tiles
                                .frame(minHeight: 44)
                                .overlay(alignment: .trailing) {
                                    Image(systemName: "pencil.circle.fill")
                                        .font(.system(size: 22))
                                        .foregroundStyle(Paper.accent)
                                        .background(Paper.surface, in: Circle())
                                        .offset(x: 10)
                                        .accessibilityHidden(true)
                                }
                        }
                        .buttonStyle(Pressable())
                        .accessibilityLabel("Guess \(index + 1), enter another word")
                    } else if let row {
                        tiles
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Guess \(index + 1), \(row.word), " + row.marks.map(\.label).joined(separator: ", "))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .background(Paper.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Paper.line) }
        }
    }

    private var answersButton: some View {
        Button { panel = .answers } label: {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
                : AnyLayout(HStackLayout(spacing: 8))
            HStack(spacing: 12) {
                layout {
                    Text("Possible answers")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(session.candidates.count.formatted())
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Paper.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Paper.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .background(Paper.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Paper.line) }
        }
        .buttonStyle(Pressable())
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.title
            Spacer(minLength: 8)
            configuration.icon.imageScale(.small)
        }
    }
}
