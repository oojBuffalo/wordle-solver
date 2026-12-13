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
    var exploratory: Bool {
        guard !solved, let word = advice.word else { return false }
        return !candidates.contains(word)
    }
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
    @ObservationIgnored private var positionID: Int?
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
        if let root, positionID == session.positionID {
            update(root, with: advice)
            // A replacement guess invalidates the entire path, including the focused branch.
            if root.children == nil, focus != nil { focus(on: root) } else { pump() }
            return
        }
        let wasFocused = focus != nil
        stop()
        focus = nil
        positionID = session.positionID
        let replacement = StrategyNode(pattern: nil, candidates: session.candidates, turns: session.turnsLeft,
                                       depth: session.history.count, advice: advice)
        root = replacement
        if wasFocused { focus(on: replacement) }
    }

    /// A tap during a search update must still belong to the board's current guess.
    func canSubmit(_ child: StrategyNode) -> Bool {
        positionID == session.positionID && root?.advice.word == session.recommendation &&
            root?.children?.contains(where: { $0 === child }) == true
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
        guard positionID == session.positionID, let focus else { return stop() }
        // The focused node first, then its branches smallest first, since those finish fastest.
        let wanted = ([focus] + (focus.children ?? []).reversed()).filter { $0 !== root && $0.advice.searching }
        if let running, wanted.contains(where: { $0 === running.node }) { return }
        stop()
        guard let next = wanted.first else { return }
        guard let job = session.exactSearch(candidates: next.candidates, turns: next.turns, on: queue, deliver: {
            [weak self] job, result in
            guard let self, self.running?.job === job else { return }
            guard self.positionID == self.session.positionID else { return self.stop() }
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
    /// Submits a first-level outcome to the board.
    let apply: (GuessRow) -> Void
    let onClose: () -> Void
    @State private var tree: StrategyTree
    @State private var route: [StrategyBranch] = []

    init(session: SolverSession, apply: @escaping (GuessRow) -> Void, onClose: @escaping () -> Void) {
        self.session = session
        self.apply = apply
        self.onClose = onClose
        _tree = State(initialValue: StrategyTree(session: session))
    }

    /// A provisional ancestor may be replaced while its descendants are on screen.
    /// Keep only the branches still reachable from the current root.
    private var firstInvalidBranch: Int? {
        var parent = tree.root
        for (index, branch) in route.enumerated() {
            guard parent?.children?.contains(where: { $0 === branch.node }) == true else { return index }
            parent = branch.node
        }
        return nil
    }

    var body: some View {
        NavigationStack(path: $route) {
            Group {
                if let root = tree.root {
                    StrategyNodeView(node: root, tree: tree, path: [], apply: apply, onClose: onClose)
                }
            }
            .navigationDestination(for: StrategyBranch.self) { branch in
                StrategyNodeView(node: branch.node, tree: tree, path: branch.path, apply: apply, onClose: onClose)
            }
        }
        .onChange(of: firstInvalidBranch) { _, first in
            if let first { route = Array(route.prefix(first)) }
        }
        .onChange(of: session.currentAdvice) { tree.sync() }
    }
}

private struct StrategyNodeView: View {
    let node: StrategyNode
    let tree: StrategyTree
    /// Guesses and feedback from the board's position down to this node.
    let path: [GuessRow]
    let apply: (GuessRow) -> Void
    let onClose: () -> Void
    @State private var filter: [TileMark?] = Array(repeating: nil, count: 5)
    @State private var selected = 0
    @State private var showAll = false

    private var isFiltering: Bool { filter.contains { $0 != nil } }

    var body: some View {
        List {
            if !path.isEmpty { pathSection }
            if let guess = node.advice.word, !node.solved, let children = node.children, !children.isEmpty {
                if children.count > 6 { filterSection(guess) }
                outcomeSection(guess, children: children)
            } else {
                Section {
                    HStack(spacing: 8) {
                        if node.advice.searching { ProgressView().controlSize(.small) }
                        Text(status)
                    }
                }
            }
        }
        .listSectionSpacing(.compact)
        .environment(\.marksOnCard, true)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close, action: onClose) } }
        // Same thumb zone as the board's Submit; the outcomes scroll beneath it.
        .safeAreaBar(edge: .bottom) {
            if path.count == 1, let row = path.first {
                Button {
                    if tree.canSubmit(node) { apply(row) }
                } label: {
                    Text("Submit colors for \(row.word.uppercased())")
                        .font(.headline)
                        .foregroundStyle(Color(uiColor: .systemBackground))
                }
                .buttonStyle(.glassProminent)
                .tint(.primary)
                .controlSize(.extraLarge)
                .buttonSizing(.flexible)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .onAppear { tree.focus(on: node) }
        .onChange(of: node.advice) { old, new in
            if old.word != new.word {
                filter = Array(repeating: nil, count: 5)
                selected = 0
                showAll = false
            }
            tree.expand(node)
        }
    }

    /// The guess this screen explores carries the title; the board already shows it big.
    private var title: String {
        if node.solved { return "Solved" }
        if node.turns == 0 { return "Out of guesses" }
        guard let word = node.advice.word?.uppercased() else { return "Searching…" }
        if node.exploratory { return "\(word) · Exploratory guess" }
        return path.isEmpty ? "If you play \(word)" : "Then \(word)"
    }

    private var pathSection: some View {
        Section {
            ForEach(Array(path.enumerated()), id: \.offset) { _, row in
                let letters = row.word.uppercased().map(String.init)
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { Tile(letter: letters[$0], mark: row.marks[$0]).frame(width: 40) }
                }
                // Centered like the filter tiles below it.
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.word), " + row.marks.map(\.colorName).joined(separator: ", "))
            }
        } header: { Text("If Wordle shows") }
    }

    private var status: String {
        let count = node.candidates.count
        let left = "\(count.formatted()) \(count == 1 ? "answer" : "answers")"
        if node.solved { return "The guess is the answer." }
        if node.turns == 0 { return "\(left) left with no guesses to spare." }
        if count == 1, let word = node.advice.word { return "Only \(word.uppercased()) is left. Play it to win." }
        if node.advice.searching { return "\(left) · " + (node.advice.word == nil ? "Finding the best guess…" : "Provisional, still checking") }
        return "\(left) · \(node.advice.estimated ? "Estimated" : node.advice.detail)"
    }

    /// Same grammar as the board: select a tile, paint it with the keys.
    private func filterSection(_ guess: String) -> some View {
        let letters = guess.uppercased().map(String.init)
        return Section {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { index in
                        Button {
                            if index == selected { filter[index] = filter[index]?.next ?? .absent }
                            else { selected = index }
                        } label: {
                            Tile(letter: letters[index], mark: filter[index], selected: index == selected).frame(maxWidth: 48)
                        }
                        .buttonStyle(Pressable())
                        .accessibilityLabel("\(letters[index]), tile \(index + 1)")
                        .accessibilityValue(filter[index]?.colorName ?? "Any color")
                        .accessibilityHint(index == selected ? "Double tap to change the color." : "Double tap to select.")
                        .accessibilityAddTraits(index == selected ? .isSelected : [])
                    }
                }
                PaintKeys(style: .flat, height: 40) { mark in
                    filter[selected] = mark
                    if selected < 4 { selected += 1 }
                }
            }
            .buttonStyle(.borderless)
            .padding(.vertical, 4)
        } header: {
            HStack {
                Text("Find what Wordle showed")
                Spacer()
                if isFiltering {
                    Button("Clear") {
                        filter = Array(repeating: nil, count: 5)
                        selected = 0
                    }
                    .font(.subheadline.weight(.semibold))
                    .textCase(nil)
                }
            }
        }
    }

    private func outcomeSection(_ guess: String, children: [StrategyNode]) -> some View {
        let matches = isFiltering ? children.filter { child in
            zip(filter, child.marks).allSatisfy { wanted, actual in wanted == nil || wanted == actual }
        } : children
        let visible = showAll || isFiltering ? matches[...] : matches.prefix(6)
        return Section {
            if visible.isEmpty {
                Text("No outcome has these colors. Change a tile or clear them.")
                    .foregroundStyle(.secondary)
            }
            ForEach(visible) { child in
                NavigationLink(value: StrategyBranch(node: child, path: path + [GuessRow(word: guess, marks: child.marks)])) {
                    BranchRow(child: child)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(child.marks.map(\.colorName).joined(separator: ", "))
                        .accessibilityValue(branchDescription(child))
                }
            }
            if !isFiltering, matches.count > visible.count {
                Button("Show all \(matches.count) outcomes") { showAll = true }
                    .font(.subheadline.weight(.semibold))
            }
        } header: {
            Text(isFiltering ? "\(matches.count) matching \(matches.count == 1 ? "outcome" : "outcomes")"
                             : "\(children.count) possible outcomes")
        } footer: {
            HStack(spacing: 6) {
                if node.advice.searching { ProgressView().controlSize(.mini) }
                Text(status)
            }
        }
    }

    private func branchDescription(_ child: StrategyNode) -> String {
        if child.solved { return "Puzzle solved" }
        let count = "\(child.candidates.count) possible \(child.candidates.count == 1 ? "answer" : "answers")"
        if child.turns == 0 { return "\(count). Out of guesses." }
        if let word = child.advice.word {
            let next = child.exploratory ? "Exploratory guess, \(word)" : "Then play \(word)"
            return "\(count). \(next).\(child.advice.searching ? " Provisional." : "")"
        }
        return "\(count). \(child.advice.searching ? "Next guess pending." : "Next guess unavailable.")"
    }
}

private struct BranchRow: View {
    let child: StrategyNode

    var body: some View {
        HStack(spacing: 14) {
            PatternChips(marks: child.marks, side: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .tracking(child.advice.word != nil && !child.solved && child.turns > 0 ? 1 : 0)
                if !child.solved {
                    let count = "\(child.candidates.count.formatted()) \(child.candidates.count == 1 ? "answer" : "answers")"
                    Text(child.exploratory ? "Exploratory guess · \(count)" : count)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if child.advice.searching { ProgressView().controlSize(.small) }
        }
        .padding(.vertical, 2)
    }

    private var title: String {
        if child.solved { return "Solved" }
        if child.turns == 0 { return "Out of guesses" }
        if let word = child.advice.word { return "Then \(word.uppercased())" }
        return child.advice.searching ? "Searching…" : "No guess found"
    }
}
