import XCTest
@testable import WordleSolver

@MainActor
final class SolverSessionTests: XCTestCase {
    private func marks(_ pattern: String) -> [TileMark?] {
        pattern.map { $0.wholeNumberValue.flatMap(TileMark.init(rawValue:)) }
    }

    private func marks(_ code: Int32) -> [TileMark?] {
        var pattern = Int(code)
        return (0..<5).map { _ in
            defer { pattern /= 3 }
            return TileMark(rawValue: pattern % 3)
        }
    }

    private func waitForProof(_ session: SolverSession) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !session.detail.hasPrefix("Optimal") && ContinuousClock.now < deadline {
            if !session.rules.allowProbes, let preview = session.recommendation {
                XCTAssertTrue(session.candidates.contains(preview), preview)
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(session.detail.hasPrefix("Optimal"), session.detail)
    }

    func testAdviceRespectsKnownLettersAfterBookAndCustomGuesses() async throws {
        let session = SolverSession()
        try session.submit("salet", marks: marks("00020"))
        XCTAssertEqual(session.turnsLeft, 5)
        try await waitForProof(session)
        XCTAssertTrue(session.candidates.contains(try XCTUnwrap(session.recommendation)))

        for dictionary in [WordDictionary.classic, .answersOnly] {
            session.reset()
            try session.configure(CandidateRules(dictionary: dictionary), recentWords: [])
            try session.submit("crane", marks: marks("10201"))
            XCTAssertEqual(session.candidates, ["beach", "exact", "leach", "peach", "teach"])
            try await waitForProof(session)
            XCTAssertTrue(session.candidates.contains(try XCTUnwrap(session.recommendation)))
        }
    }

    func testBothOpeningBooksThroughSolveAndUndo() throws {
        let session = SolverSession()
        XCTAssertEqual(session.candidates.count, 2_315)
        XCTAssertEqual(session.recommendation, "plate")
        XCTAssertEqual(session.detail, "Optimal · 3.554 avg · 6 max")

        var solved = [Int: Int]()
        func play() throws {
            let guess = try XCTUnwrap(session.recommendation)
            if !session.rules.allowProbes {
                XCTAssertTrue(session.candidates.contains(guess), "\(guess) after \(session.history)")
            }
            let branches = Dictionary(grouping: session.candidates) { WordleFeedback(guess, $0) }
            for (pattern, group) in branches {
                try session.submit(guess.uppercased(), marks: marks(pattern))
                XCTAssertEqual(session.candidates, group)
                if pattern == 242 {
                    XCTAssertTrue(session.finished)
                    XCTAssertNil(session.recommendation)
                    solved[session.history.count, default: 0] += 1
                } else {
                    try play()
                }
                session.undo()
            }
        }
        try play()
        XCTAssertEqual(solved, [1: 1, 2: 130, 3: 992, 4: 996, 5: 170, 6: 26])
        XCTAssertEqual(session.recommendation, "plate")
        XCTAssertTrue(session.history.isEmpty)

        try session.configure(CandidateRules(allowProbes: true), recentWords: [])
        XCTAssertEqual(session.recommendation, "salet")
        XCTAssertEqual(session.detail, "Optimal · 3.421 avg · 5 max")
        solved.removeAll()
        try play()
        XCTAssertEqual(solved, [2: 78, 3: 1_225, 4: 971, 5: 41])
        XCTAssertEqual(session.recommendation, "salet")
        XCTAssertTrue(session.history.isEmpty)
    }

    func testRepeatedLettersAndSwitchingSuggestionRulesMidGame() async throws {
        let session = SolverSession()
        try session.configure(CandidateRules(allowProbes: true), recentWords: [])
        try session.submit("allee", marks: marks("21002"))
        XCTAssertEqual(session.candidates, ["agile", "aisle", "amble", "ample", "angle", "ankle", "apple"])
        try await waitForProof(session)
        XCTAssertFalse(session.candidates.contains(try XCTUnwrap(session.recommendation)))
        try session.configure(CandidateRules(), recentWords: [])
        try await waitForProof(session)
        let guess = try XCTUnwrap(session.recommendation)
        XCTAssertTrue(session.candidates.contains(guess))
        XCTAssertEqual(WordleFeedback("allee", guess), WordleFeedback("allee", "apple"))
        try session.submit("apple", marks: marks("22222"))
        session.undo()
        XCTAssertEqual(session.recommendation, guess)
        session.undo()
        try session.submit("sweet", marks: marks("20120"))
        XCTAssertEqual(session.candidates, ["scree", "semen", "seven", "sever", "spree"])
        try await waitForProof(session)
        XCTAssertTrue(session.candidates.contains(try XCTUnwrap(session.recommendation)))
    }

    func testRestoringLegacyRowsAndSwitchingAwayFromProbesDropsTheOldDeadline() async throws {
        let oldRules = Data(#"{"dictionary":"classic","recent":"any","interval":30,"unit":"days"}"#.utf8)
        let rules = try JSONDecoder().decode(CandidateRules.self, from: oldRules)
        XCTAssertFalse(rules.allowProbes)
        let session = SolverSession()
        try session.configure(CandidateRules(allowProbes: true), recentWords: [])
        try session.submit("salet", marks: marks("00020"))
        XCTAssertEqual(session.recommendation, "rownd")
        XCTAssertEqual(session.turnsLeft, 4)
        try session.restore(rows: session.history, rules: rules, recentWords: [])
        XCTAssertEqual(session.turnsLeft, 5)
        try await waitForProof(session)
        XCTAssertTrue(session.candidates.contains(try XCTUnwrap(session.recommendation)))
        XCTAssertEqual(session.currentAdvice.worst, 5)
    }

    func testFilteredPositionWithExtraTurnsGetsANewProof() async throws {
        let session = SolverSession()
        // The book reaches this set with four turns. An extra turn saves one guess in total.
        try session.submit("plate", marks: marks("00001"))
        try session.submit("drier", marks: marks("00022"))
        let words = session.candidates
        XCTAssertEqual(words.count, 29)
        XCTAssertEqual(session.recommendation, "newer")
        session.reset()
        try session.configure(CandidateRules(recent: .only), recentWords: Set(words))
        try await waitForProof(session)
        XCTAssertEqual(session.candidates, words)
        XCTAssertEqual(session.recommendation, "sewer")
        XCTAssertTrue(session.detail.contains("2.759 avg"), session.detail)
    }

    func testPolicyChangeWhileSearchIsRunningCannotPublishOrCacheOldAdvice() async throws {
        let session = SolverSession()
        try session.configure(CandidateRules(allowProbes: true), recentWords: [])
        try session.submit("crane", marks: marks("10201"))
        XCTAssertTrue(session.currentAdvice.searching)
        try session.configure(CandidateRules(), recentWords: [])
        try await waitForProof(session)
        let guess = try XCTUnwrap(session.recommendation)
        XCTAssertTrue(session.candidates.contains(guess))
        XCTAssertEqual(session.instantAdvice(candidates: session.candidates, turns: session.turnsLeft)?.word, guess)
    }

    func testMatchingAndInvalidFeedback() throws {
        let session = SolverSession()
        XCTAssertTrue(session.matching("allee", marks: marks("21??2")).contains("apple"))
        XCTAssertTrue(session.matching("allee", marks: marks("21002")).contains("apple"))
        XCTAssertFalse(session.matching("allee", marks: marks("21102")).contains("apple"))
        XCTAssertThrowsError(try session.validateGuess("naïve"))
        XCTAssertThrowsError(try session.validateGuess("zzzzz"))
        XCTAssertThrowsError(try session.submit("salet", marks: marks("2222?")))
        XCTAssertThrowsError(try session.submit("salet", marks: marks("22222")))
        XCTAssertTrue(session.history.isEmpty)
        XCTAssertEqual(session.candidates.count, 2_315)
    }

    func testExactSearchAndLastTurn() async throws {
        let session = SolverSession()
        try session.submit("crane", marks: marks("21100"))
        XCTAssertEqual(session.candidates.count, 8)
        try await waitForProof(session)
        XCTAssertTrue(session.detail.contains("2.000 avg"), session.detail)

        session.reset()
        for _ in 0..<5 { try session.submit("crane", marks: marks("11110")) }
        XCTAssertEqual(session.candidates, ["acorn", "ranch"])
        try await waitForProof(session)
        XCTAssertTrue(session.detail.contains("wins 1/2"), session.detail)
        let guess = try XCTUnwrap(session.recommendation)
        let other = try XCTUnwrap(session.candidates.first { $0 != guess })
        try session.submit(guess, marks: marks(WordleFeedback(guess, other)))
        XCTAssertTrue(session.finished)
        XCTAssertEqual(session.detail, "Six guesses used")
        XCTAssertThrowsError(try session.submit(other, marks: marks("22222")))
        session.undo()
        XCTAssertTrue(session.detail.contains("wins 1/2"))
    }

    func testResetDiscardsPendingSearch() async throws {
        let session = SolverSession()
        try session.submit("crane", marks: marks("21100"))
        session.reset()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(session.recommendation, "plate")
        XCTAssertEqual(session.detail, "Optimal · 3.554 avg · 6 max")
    }
}
