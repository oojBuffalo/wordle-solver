import XCTest
@testable import WordleSolver

final class SolverSearchTests: XCTestCase {
    func testCancellingAPreviewStopsTheProof() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "guesses", ofType: "txt"))
        let search = SolverSearch()
        var updates = 0
        try search.run(guessesPath: path, candidates: ["apple", "crane"], turns: 2) { _, solved, _, _ in
            XCTAssertEqual(solved, -1)
            updates += 1
            search.cancel()
        }
        XCTAssertEqual(updates, 1)
    }

    func testDuplicateLettersAndMalformedWords() {
        XCTAssertEqual(WordleFeedback("allee", "apple"), 167) // Green, yellow, gray, gray, green.
        XCTAssertEqual(WordleFeedback("a", "apple"), -1)
        XCTAssertEqual(WordleFeedback(nil, "apple"), -1)
    }
}
