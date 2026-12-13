import XCTest
@testable import WordleSolver

@MainActor
final class StrategyTreeTests: XCTestCase {
    func testChangingPolicyRebuildsTheTreeAndRejectsStaleOutcomes() throws {
        let session = SolverSession()
        try session.configure(CandidateRules(allowProbes: true), recentWords: [])
        let tree = StrategyTree(session: session)
        let oldRoot = try XCTUnwrap(tree.root)
        tree.focus(on: oldRoot)
        let oldChild = try XCTUnwrap(oldRoot.children?.first)
        XCTAssertTrue(oldRoot.exploratory)
        XCTAssertTrue(tree.canSubmit(oldChild))

        try session.configure(CandidateRules(), recentWords: [])
        XCTAssertFalse(tree.canSubmit(oldChild))
        tree.sync()
        let root = try XCTUnwrap(tree.root)
        XCTAssertFalse(root === oldRoot)
        XCTAssertFalse(tree.canSubmit(oldChild))
        XCTAssertEqual(oldRoot.candidates, root.candidates)
        XCTAssertEqual(root.advice.word, "plate")
        XCTAssertFalse(root.exploratory)
        let children = try XCTUnwrap(root.children)
        XCTAssertEqual(children.map(\.candidates.count).reduce(0, +), 2_315)
        for child in children {
            XCTAssertTrue(tree.canSubmit(child))
            XCTAssertTrue(child.candidates.contains(try XCTUnwrap(child.advice.word)))
            XCTAssertFalse(child.exploratory)
            for answer in child.candidates { XCTAssertEqual(Int(WordleFeedback("plate", answer)), child.pattern) }
        }
    }

    func testBookTreePartitionsEveryAnswerWithinThePromisedMaximum() throws {
        let session = SolverSession()
        try session.configure(CandidateRules(allowProbes: true), recentWords: [])
        let tree = StrategyTree(session: session)
        let root = try XCTUnwrap(tree.root)
        XCTAssertEqual(root.advice.word, "salet")
        tree.expand(root)
        let children = try XCTUnwrap(root.children)

        XCTAssertEqual(children.map(\.candidates.count).reduce(0, +), 2_315)
        XCTAssertEqual(children.count, 148)
        XCTAssertEqual(children.map(\.candidates.count), children.map(\.candidates.count).sorted(by: >))
        for child in children {
            // The book promises 5 max from SALET, so every branch must finish within 4 more.
            XCTAssertEqual(child.turns, 4)
            XCTAssertFalse(child.advice.searching, "Book branches need no search")
            XCTAssertLessThanOrEqual(try XCTUnwrap(child.advice.worst), 4)
            let pattern = try XCTUnwrap(child.pattern)
            for answer in child.candidates { XCTAssertEqual(Int(WordleFeedback("salet", answer)), pattern) }
            var code = pattern
            for mark in child.marks {
                XCTAssertEqual(mark.rawValue, code % 3)
                code /= 3
            }
        }
    }

    func testBranchSearchesDeliverOptimalAdviceLive() async throws {
        let session = SolverSession()
        try session.configure(CandidateRules(dictionary: .allWords), recentWords: [])
        let tree = StrategyTree(session: session)
        let root = try XCTUnwrap(tree.root)
        XCTAssertTrue(root.advice.detail.hasPrefix("Estimated"), root.advice.detail)
        tree.focus(on: root)
        let small = try XCTUnwrap(root.children?.first { $0.candidates.count > 2 && $0.candidates.count < 20 })

        let deadline = ContinuousClock.now + .seconds(20)
        while small.advice.searching && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(small.advice.detail.hasPrefix("Optimal"), small.advice.detail)
        XCTAssertTrue(small.candidates.contains(try XCTUnwrap(small.advice.word)))
        // A finished branch is cached, so the board would reuse it instantly.
        XCTAssertEqual(session.instantAdvice(candidates: small.candidates, turns: small.turns), small.advice)
    }

    func testFocusedBranchIsSearchedBeforeItsSiblings() async throws {
        let session = SolverSession()
        try session.configure(CandidateRules(dictionary: .allWords), recentWords: [])
        let tree = StrategyTree(session: session)
        let root = try XCTUnwrap(tree.root)
        tree.focus(on: root)
        let children = try XCTUnwrap(root.children)
        // The largest branch that still needs an exact search sits at the back of the root's queue.
        let target = try XCTUnwrap(children.first { $0.advice.searching && $0.candidates.count <= 128 })
        tree.focus(on: target)

        let deadline = ContinuousClock.now + .seconds(30)
        while target.advice.searching && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(target.advice.detail.hasPrefix("Optimal"), target.advice.detail)
        // Sibling searches were paused rather than left running behind the focused branch.
        XCTAssertTrue(children.contains { $0 !== target && $0.advice.searching })
    }
}
