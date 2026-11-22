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
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(session.detail.hasPrefix("Optimal"), session.detail)
    }

    func testOpeningBookThroughSolveAndUndo() throws {
        let session = SolverSession()
        XCTAssertEqual(session.candidates.count, 2_315)
        XCTAssertEqual(session.recommendation, "salet")
        XCTAssertEqual(session.detail, "Optimal · 3.421 avg · 5 max")

        var solved = [Int: Int]()
        func play() throws {
            let guess = try XCTUnwrap(session.recommendation)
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
        XCTAssertEqual(solved, [2: 78, 3: 1_225, 4: 971, 5: 41])
        XCTAssertEqual(session.recommendation, "salet")
        XCTAssertTrue(session.history.isEmpty)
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
        XCTAssertEqual(session.recommendation, "salet")
        XCTAssertEqual(session.detail, "Optimal · 3.421 avg · 5 max")
    }
}
