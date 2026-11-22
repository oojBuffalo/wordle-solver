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

struct StrategyTreeScreen: View {
    let session: SolverSession
    @State private var tree: StrategyTree

    init(session: SolverSession) {
        self.session = session
        _tree = State(initialValue: StrategyTree(session: session))
    }

    var body: some View {
        Group {
            if let root = tree.root { StrategyNodeView(node: root, tree: tree, path: []) }
        }
        .onChange(of: session.currentAdvice) { tree.sync() }
    }
}

private struct StrategyNodeView: View {
    let node: StrategyNode
    let tree: StrategyTree
    /// Guesses and feedback from the board's position down to this node.
    let path: [GuessRow]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !path.isEmpty { pathRows }
                header
                branches
            }
            .padding(20)
            .frame(maxWidth: 570)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.background)
        .navigationTitle(path.isEmpty ? "Strategy tree" : "Branch")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .onAppear { tree.focus(on: node) }
        .onChange(of: node.advice) { tree.expand(node) }
    }

    private var pathRows: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(path.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 4) {
                    let letters = Array(row.word.uppercased())
                    ForEach(0..<5, id: \.self) { column in
                        Tile(letter: String(letters[column]), mark: row.marks[column]).frame(width: 44)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("If you play \(row.word), " + row.marks.map(\.label).joined(separator: ", "))
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Rectangle().fill(Paper.vermilion).frame(width: 7, height: 7)
                Text("Turn \(node.depth + 1) · \(node.candidates.count.formatted()) \(node.candidates.count == 1 ? "answer" : "answers")")
                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                    .textCase(.uppercase).tracking(1.3)
            }
            HStack(spacing: 10) {
                Text(node.advice.word?.uppercased() ?? "—")
                    .font(.system(size: 40, weight: .semibold, design: .serif)).tracking(2)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.25), value: node.advice.word)
                if node.advice.searching { ProgressView().tint(Paper.cream) }
            }
            Rectangle().fill(Paper.cream.opacity(0.25)).frame(height: 1)
            Text(node.advice.detail).font(.system(.footnote, design: .monospaced))
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 18).padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Paper.cream)
        .background(Paper.night, in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder private var branches: some View {
        if let children = node.children {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(children.count) \(children.count == 1 ? "branch" : "branches")")
                    .font(.system(.caption2, design: .monospaced, weight: .medium))
                    .textCase(.uppercase).tracking(1.05).foregroundStyle(Paper.secondary)
                    .padding(.bottom, 8)
                ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
                    BranchRow(child: child, last: index == children.count - 1) {
                        StrategyNodeView(node: child, tree: tree,
                                         path: path + [GuessRow(word: node.advice.word ?? "", marks: child.marks)])
                    }
                }
            }
        } else if node.solved || node.candidates.count == 1 {
            EmptyView()
        } else if node.turns == 0 {
            Text("No turns left for this branch.").foregroundStyle(Paper.secondary)
        } else {
            Text("Branches appear once a guess is found.").foregroundStyle(Paper.secondary)
        }
    }
}

private struct BranchRow<Destination: View>: View {
    let child: StrategyNode
    let last: Bool
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        let leaf = child.solved || child.candidates.count == 1 || child.turns == 0
        let content = HStack(spacing: 12) {
            HStack(spacing: 3) {
                ForEach(Array(child.marks.enumerated()), id: \.offset) { _, mark in
                    RoundedRectangle(cornerRadius: 2).fill(mark.color).frame(width: 14, height: 14)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(child.solved ? "Solved" : "\(child.candidates.count.formatted()) \(child.candidates.count == 1 ? "answer" : "answers")")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(subtitle).font(.caption.monospacedDigit()).foregroundStyle(Paper.secondary)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.25), value: subtitle)
            }
            Spacer(minLength: 4)
            if child.advice.searching { ProgressView().controlSize(.small) }
            Text(child.advice.word?.uppercased() ?? "")
                .font(.system(.callout, design: .monospaced, weight: .bold))
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.25), value: child.advice.word)
            if !leaf { Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Paper.secondary) }
        }
        .padding(.vertical, 9)
        .padding(.leading, 22)
        .background(alignment: .leading) { connector }
        .frame(minHeight: 48)

        Group {
            if leaf {
                content
            } else {
                NavigationLink(destination: destination) { content }.buttonStyle(Pressable())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(child.marks.map(\.label).joined(separator: ", "))
        .accessibilityValue(child.solved || leaf ? "\(child.candidates.count) \(child.candidates.count == 1 ? "answer" : "answers"). \(subtitle)" :
            "\(child.candidates.count) answers. Next guess \(child.advice.word ?? "pending"). \(child.advice.detail)")
        .accessibilityAddTraits(leaf ? [] : .isButton)
    }

    private var subtitle: String {
        if child.solved { return "Puzzle solved" }
        if child.turns == 0 { return "Out of turns" }
        if child.candidates.count == 1 { return "Play next to win" }
        return child.advice.detail
    }

    // Elbow from the trunk to this branch, echoing the suggestion card's diagram.
    private var connector: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 5, y: 0))
            path.addLine(to: CGPoint(x: 5, y: last ? size.height / 2 : size.height))
            path.move(to: CGPoint(x: 5, y: size.height / 2))
            path.addLine(to: CGPoint(x: 16, y: size.height / 2))
            context.stroke(path, with: .color(Paper.line), lineWidth: 1.5)
        }
        .frame(width: 18)
        .accessibilityHidden(true)
    }
}
