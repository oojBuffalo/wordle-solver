import XCTest
@testable import WordleSolver

final class SolverSearchTests: XCTestCase {
    func testEveryPreviewAndContinuationUsesOnlyRemainingAnswers() throws {
        let words = ["eight", "fight", "light", "night", "right", "sight", "blind", "sober"]
        var previews = 0
        var finals = 0
        try SolverSearch().run(guessesPath: nil, candidates: words, turns: 3) { word, solved, total, worst in
            XCTAssertTrue(words.contains(word))
            if solved < 0 {
                previews += 1
            } else {
                // Allowing BLIND as an off-branch probe would falsely promise all eight wins.
                XCTAssertEqual(solved, 7)
                XCTAssertEqual(total, 17)
                XCTAssertEqual(worst, 0)
                finals += 1
            }
        }
        XCTAssertGreaterThan(previews, 0)
        XCTAssertEqual(finals, 1)
    }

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
