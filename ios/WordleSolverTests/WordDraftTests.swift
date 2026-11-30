import XCTest
@testable import WordleSolver

final class WordDraftTests: XCTestCase {
    func testInsertKeepsAsciiLettersUppercasedAndCapsAtFive() {
        var d = WordDraft()
        XCTAssertEqual(d.slots, ["", "", "", "", ""]); XCTAssertEqual(d.caret, 0); XCTAssertEqual(d.left, 5)
        XCTAssertTrue(d.insert("c r4a-n"))
        XCTAssertEqual(d.slots, ["C", "R", "A", "N", ""]); XCTAssertEqual(d.caret, 4)
        XCTAssertTrue(d.insert("ex"))
        XCTAssertEqual(d.word, "crane"); XCTAssertTrue(d.isComplete); XCTAssertNil(d.caret)
        XCTAssertFalse(d.insert("s"))
    }

    func testPasteAndDictationAreFiltered() {
        var d = WordDraft(); d.insert(" Crane.\n"); XCTAssertEqual(d.word, "crane")
        var e = WordDraft(); XCTAssertFalse(e.insert("é1 !")); XCTAssertEqual(e.left, 5)
    }

    func testDeleteBackward() {
        var d = WordDraft(); d.insert("crane"); XCTAssertTrue(d.deleteBackward())
        XCTAssertEqual(d.slots, ["C", "R", "A", "N", ""]); XCTAssertEqual(d.left, 1)
        var e = WordDraft(); XCTAssertFalse(e.deleteBackward())
    }

    func testPristineLetterReplacesTheWord() {
        var d = WordDraft(replacing: "crane")
        XCTAssertTrue(d.isPristine); XCTAssertEqual(d.slots.joined(), "CRANE"); XCTAssertEqual(d.caret, 0)
        d.insert("s")
        XCTAssertFalse(d.isPristine); XCTAssertEqual(d.slots, ["S", "", "", "", ""]); XCTAssertEqual(d.caret, 1)
    }

    func testPristineDeleteTrimsForAOneLetterFix() {
        var d = WordDraft(replacing: "crane"); d.deleteBackward()
        XCTAssertFalse(d.isPristine); XCTAssertEqual(d.slots.joined(), "CRAN"); XCTAssertEqual(d.caret, 4)
        d.insert("k"); XCTAssertEqual(d.word, "crank")
    }

    func testPristineIgnoresNonLetters() {
        var d = WordDraft(replacing: "crane"); XCTAssertFalse(d.insert("3 ")); XCTAssertTrue(d.isPristine)
    }

    @MainActor func testEntryProblemNamesTheList() throws {
        let session = SolverSession()
        XCTAssertNil(session.entryProblem("crane"))
        XCTAssertNil(session.entryProblem("adieu"))                       // accepted in Classic normal mode
        XCTAssertEqual(session.entryProblem("cranx"), "Not an accepted word")
        try session.configure(CandidateRules(dictionary: .answersOnly), recentWords: [])
        XCTAssertEqual(session.entryProblem("adieu"), "Not in Classic answers only")
        XCTAssertEqual(session.entryProblem("cranx"), "Not an accepted word")
        XCTAssertNil(session.entryProblem("crane"))
    }
}
