import Foundation
import Observation
import SwiftUI

/// One position in the strategy: the answers still possible, the turns left, and the advised guess.
@MainActor @Observable
final class StrategyNode: Identifiable {
    /// Feedback that led here, five base-3 tiles with the leftmost least significant. Nil at the root.
    let pattern: Int?
    let candidates: [String]
    let turns: Int
    let depth: Int
    var advice: Advice
    /// Built on first visit from the advised guess.
    var children: [StrategyNode]?

    init(pattern: Int?, candidates: [String], turns: Int, depth: Int, advice: Advice) {
        self.pattern = pattern
        self.candidates = candidates
        self.turns = turns
        self.depth = depth
        self.advice = advice
    }

    var solved: Bool { pattern == 242 }
    var marks: [TileMark] {
        guard let pattern else { return [] }
        return (0..<5).map { TileMark(rawValue: pattern / Int(pow(3.0, Double($0))) % 3)! }
    }
}

/// A live decision tree rooted at the board's current position.
/// One branch search runs at a time, always for the node on screen or its branches.
@MainActor @Observable
final class StrategyTree {
    private(set) var root: StrategyNode?
    @ObservationIgnored private let session: SolverSession
    @ObservationIgnored private let queue = DispatchQueue(label: "local.wordle.Solver.strategy-tree", qos: .userInitiated)
    @ObservationIgnored private var focus: StrategyNode?
    @ObservationIgnored private var running: (job: SolverSearch, node: StrategyNode)?

    init(session: SolverSession) {
        self.session = session
        sync()
    }

    deinit { running?.job.cancel() }

    /// Mirror the board's advice. A new position rebuilds the tree.
    func sync() {
        let advice = session.currentAdvice
        if let root, root.candidates == session.candidates, root.turns == session.turnsLeft {
            update(root, with: advice)
            pump()
            return
        }
        stop()
        focus = nil
        root = StrategyNode(pattern: nil, candidates: session.candidates, turns: session.turnsLeft,
                            depth: session.history.count, advice: advice)
    }

    /// The user is looking at `node`: build its branches and search for it first.
    func focus(on node: StrategyNode) {
        focus = node
        expand(node)
        pump()
    }

    /// Partition the node's answers by the feedback its guess would produce.
    func expand(_ node: StrategyNode) {
        defer { pump() }
        guard node.children == nil, let guess = node.advice.word, !node.solved, node.candidates.count > 1 else { return }
        // Keep the promised maximum so branch searches match what the board would ask.
        var turns = node.turns - 1
        if let worst = node.advice.worst { turns = min(turns, worst - 1) }
        let groups = Dictionary(grouping: node.candidates) { Int(WordleFeedback(guess, $0)) }
        node.children = groups.map { pattern, words in
            let solved = pattern == 242
            let advice = solved ? Advice(word: guess, detail: "Solved")
                : session.instantAdvice(candidates: words, turns: turns)
                ?? Advice(detail: "Waiting to search…", searching: true)
            return StrategyNode(pattern: pattern, candidates: words, turns: turns, depth: node.depth + 1, advice: advice)
        }
        .sorted { ($0.solved ? 1 : 0, $0.candidates.count, -$0.pattern!) > ($1.solved ? 1 : 0, $1.candidates.count, -$1.pattern!) }
    }

    /// A new guess or a new worst-case cap changes every branch, so rebuild them.
    private func update(_ node: StrategyNode, with advice: Advice) {
        if node.advice.word != advice.word || node.advice.worst != advice.worst { node.children = nil }
        node.advice = advice
    }

    /// Keep the running search only if it serves the focused node; otherwise start the next one.
    private func pump() {
        guard let focus else { return stop() }
        // The focused node first, then its branches smallest first, since those finish fastest.
        let wanted = ([focus] + (focus.children ?? []).reversed()).filter { $0 !== root && $0.advice.searching }
        if let running, wanted.contains(where: { $0 === running.node }) { return }
        stop()
        guard let next = wanted.first else { return }
        guard let job = session.exactSearch(candidates: next.candidates, turns: next.turns, on: queue, deliver: {
            [weak self] job, result in
            guard let self, self.running?.job === job else { return }
            self.update(next, with: result)
            if !result.searching {
                self.running = nil
                self.pump()
            }
        }) else {
            next.advice = Advice(detail: "The offline dictionary is unavailable.")
            return pump()
        }
        running = (job, next)
    }

    private func stop() {
        guard let running else { return }
        running.job.cancel()
        running.node.advice.detail = running.node.advice.word == nil ? "Waiting to search…" : "Provisional · search paused"
        self.running = nil
    }
}

// MARK: - Views

private struct StrategyBranch: Hashable {
    let node: StrategyNode
    let path: [GuessRow]

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.node === rhs.node }

    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(node)) }
}

struct StrategyTreeScreen: View {
    let session: SolverSession
    let onClose: () -> Void
    @State private var tree: StrategyTree

    init(session: SolverSession, onClose: @escaping () -> Void) {
        self.session = session
        self.onClose = onClose
        _tree = State(initialValue: StrategyTree(session: session))
    }

    var body: some View {
        Group {
            if let root = tree.root {
                StrategyNodeView(node: root, tree: tree, path: [], onClose: onClose)
            }
        }
        .navigationDestination(for: StrategyBranch.self) { branch in
            StrategyNodeView(node: branch.node, tree: tree, path: branch.path, onClose: onClose)
        }
        .navigationDestination(for: GuessRow.self) { row in
            FeedbackEditor(session: session, initialWord: row.word, initialMarks: row.marks, onSubmit: onClose)
        }
        .onChange(of: session.currentAdvice) { tree.sync() }
    }
}

private struct StrategyNodeView: View {
    let node: StrategyNode
    let tree: StrategyTree
    /// Guesses and feedback from the board's position down to this node.
    let path: [GuessRow]
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter: [TileMark?] = Array(repeating: nil, count: 5)
    @State private var showAll = false

    private var isFiltering: Bool { filter.contains { $0 != nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !path.isEmpty { pathRows }
                header
                if path.count == 1, let row = path.first {
                    NavigationLink(value: row) {
                        Label("Use these colors on my board", systemImage: "square.grid.3x3")
                    }
                    .buttonStyle(PrimaryAction())
                }
                if let guess = node.advice.word, let children = node.children {
                    outcomeList(for: guess, children: children)
                }
            }
            .padding(20)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.background)
        .navigationTitle("Strategy tree")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose) } }
        .onAppear { tree.focus(on: node) }
        .onChange(of: node.advice) { old, new in
            if old.word != new.word {
                filter = Array(repeating: nil, count: 5)
                showAll = false
            }
            tree.expand(node)
        }
    }

    private var pathRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("If your tiles look like this")
                .font(.subheadline.weight(.semibold))
            ForEach(Array(path.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 5) {
                    let letters = row.word.uppercased().map(String.init)
                    ForEach(0..<5, id: \.self) { column in
                        Tile(letter: letters[column], mark: row.marks[column])
                            .frame(maxWidth: 42)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.word), " + row.marks.map(\.label).joined(separator: ", "))
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(node.solved ? "Puzzle solved" : node.turns == 0 ? "Out of turns" :
                    path.isEmpty ? "Explore this guess" :
                    node.candidates.count == 1 ? "Only possible answer" : "Try next")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Paper.vermilion)
            if let word = node.advice.word {
                Text(word.uppercased())
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            if !node.solved {
                Text("\(node.candidates.count.formatted()) possible \(node.candidates.count == 1 ? "answer" : "answers")")
                    .font(.callout.weight(.semibold))
            }
            if node.advice.searching {
                ProgressView(node.advice.word == nil ? "Finding the next guess…" : "Checking this guess…")
                    .tint(Paper.cream)
                    .font(.callout)
            } else if !node.solved, node.turns > 0, node.candidates.count > 1 {
                Text(node.advice.detail)
                    .font(.footnote)
                    .foregroundStyle(Paper.cream.opacity(0.85))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Paper.cream)
        .background(Paper.night, in: RoundedRectangle(cornerRadius: 16))
    }

    private func outcomeList(for guess: String, children: [StrategyNode]) -> some View {
        let matches = isFiltering ? children.filter { child in
            zip(filter, child.marks).allSatisfy { wanted, actual in wanted == nil || wanted == actual }
        } : children
        let visible = showAll || isFiltering ? matches[...] : matches.prefix(4)
        let headingLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Find your tile colors")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Tap a letter to match its color, or browse the outcomes below.")
                    .font(.callout)
                    .foregroundStyle(Paper.secondary)
            }
            HStack(spacing: 6) {
                ForEach(Array(guess.uppercased().enumerated()), id: \.offset) { index, letter in
                    Menu {
                        Button("Any color", systemImage: "circle.dashed") { filter[index] = nil }
                        ForEach(TileMark.allCases, id: \.self) { mark in
                            Button(mark.colorName, systemImage: mark.symbol) { filter[index] = mark }
                        }
                    } label: {
                        Tile(letter: String(letter), mark: filter[index], active: filter[index] != nil)
                            .frame(maxWidth: 52)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("\(String(letter)), tile \(index + 1)")
                    .accessibilityValue(filter[index]?.colorName ?? "Any color")
                }
            }
            headingLayout {
                Text(isFiltering ? "\(matches.count) matching \(matches.count == 1 ? "outcome" : "outcomes")" :
                        showAll || children.count <= 4 ? "Tile outcomes" : "Common outcomes")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                if isFiltering {
                    Button("Clear") { filter = Array(repeating: nil, count: 5) }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .accessibilityLabel("Clear tile colors")
                }
            }

            if visible.isEmpty {
                Text("No outcomes match these colors. Change a tile or clear the colors.")
                    .font(.callout)
                    .foregroundStyle(Paper.secondary)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(visible) { child in
                        let branch = StrategyBranch(node: child, path: path + [GuessRow(word: guess, marks: child.marks)])
                        NavigationLink(value: branch) {
                            BranchRow(child: child, last: child === visible.last)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(child.marks.map(\.colorName).joined(separator: ", "))
                                .accessibilityValue(branchDescription(child))
                        }
                        .buttonStyle(Pressable())
                    }
                }
            }

            if !isFiltering, children.count > visible.count {
                Button {
                    showAll = true
                } label: {
                    Label("Show all \(children.count) outcomes", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Paper.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Paper.line) }
                }
                .buttonStyle(Pressable())
            }
        }
    }

    private func branchDescription(_ child: StrategyNode) -> String {
        if child.solved { return "Puzzle solved" }
        let count = "\(child.candidates.count) possible \(child.candidates.count == 1 ? "answer" : "answers")"
        if child.turns == 0 { return "\(count). Out of turns." }
        if let word = child.advice.word {
            return "\(count). Try \(word).\(child.advice.searching ? " Provisional guess." : "")"
        }
        return "\(count). \(child.advice.searching ? "Next guess pending." : "Next guess unavailable.")"
    }
}

private struct BranchRow: View {
    let child: StrategyNode
    let last: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return HStack(spacing: 10) {
            layout {
                feedback.fixedSize()
                summary
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(Paper.secondary)
        }
        .padding(11)
        .frame(minHeight: 57)
        .background(Paper.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Paper.line) }
        .padding(.vertical, 4)
        .padding(.leading, 22)
        .background(alignment: .leading) { connector }
    }

    private var feedback: some View {
        HStack(spacing: 3) {
            ForEach(Array(child.marks.enumerated()), id: \.offset) { _, mark in
                Image(systemName: mark.symbol)
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 15, height: 16)
                    .foregroundStyle(mark.foreground)
                    .background(mark.color, in: RoundedRectangle(cornerRadius: 3))
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            if child.solved {
                Text("Puzzle solved").font(.headline)
            } else {
                if let word = child.advice.word {
                    Text("Try \(word.uppercased())").font(.headline)
                } else if child.turns == 0 {
                    Text("Out of turns").font(.headline)
                } else {
                    Text(child.advice.searching ? "Next guess pending" : "Next guess unavailable")
                        .font(.subheadline.weight(.semibold))
                }
                Text("\(child.candidates.count.formatted()) possible \(child.candidates.count == 1 ? "answer" : "answers")\(child.advice.word != nil && child.advice.searching ? " · provisional" : "")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Paper.secondary)
            }
        }
    }

    private var connector: some View {
        Canvas { context, size in
            let trunk = size.width / 4
            var path = Path()
            path.move(to: CGPoint(x: trunk, y: 0))
            path.addLine(to: CGPoint(x: trunk, y: last ? size.height / 2 : size.height))
            path.move(to: CGPoint(x: trunk, y: size.height / 2))
            path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(path, with: .color(Paper.line), lineWidth: 1.5)
        }
        .frame(width: 22)
        .accessibilityHidden(true)
    }
}
