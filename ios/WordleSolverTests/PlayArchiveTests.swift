import XCTest
@testable import WordleSolver

@MainActor
final class PlayArchiveTests: XCTestCase {
    private func archiveURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appending(path: "plays.json")
    }

    func testRestoreEditAndArchiveBothCompletedAndAbandonedBoards() throws {
        let file = try archiveURL()
        let archive = PlayArchive(file: file)
        let original = SolverSession()
        archive.attach(to: original)
        try original.submit("salet", marks: [.absent, .misplaced, .absent, .absent, .absent])
        let first = try XCTUnwrap(archive.activePlay)
        XCTAssertEqual(first.turns.first?.remainingAnswers, original.candidates.count)
        XCTAssertEqual(first.outcome, "In progress")

        let reopened = PlayArchive(file: file)
        let session = SolverSession()
        reopened.attach(to: session)
        XCTAssertEqual(session.history, original.history)
        XCTAssertEqual(reopened.plays.map(\.id), [first.id])
        XCTAssertEqual(session.recommendation, original.recommendation)
        try session.submit("aback", marks: Array(repeating: .correct, count: 5))
        XCTAssertEqual(reopened.activePlay?.outcome, "Solved")
        session.undo()
        XCTAssertEqual(reopened.activePlay?.outcome, "In progress")
        XCTAssertEqual(reopened.activePlay?.turns.first?.playedAt, first.turns.first?.playedAt)
        session.reset()
        XCTAssertNil(reopened.activePlay)
        XCTAssertEqual(reopened.plays.first?.outcome, "Ended early")
        try session.submit("apple", marks: Array(repeating: .correct, count: 5))
        let secondID = try XCTUnwrap(reopened.activePlay?.id)
        session.reset()
        session.reset()
        let saved = PlayArchive(file: file)
        XCTAssertEqual(saved.plays.map(\.id), [secondID, first.id])
        XCTAssertEqual(saved.plays.map(\.outcome), ["Solved", "Ended early"])
        XCTAssertEqual(saved.plays[1].turns.map(\.guess), first.turns.map(\.guess))
        XCTAssertNil(saved.notice)
    }

    func testUndoToEmptyAndRejectInvalidGuessWithoutCreatingRecord() throws {
        let file = try archiveURL()
        let archive = PlayArchive(file: file)
        let session = SolverSession()
        archive.attach(to: session)
        XCTAssertThrowsError(try session.submit("zzzzz", marks: Array(repeating: .correct, count: 5)))
        try session.submit("apple", marks: Array(repeating: .correct, count: 5))
        session.undo()
        XCTAssertTrue(archive.plays.isEmpty)
        XCTAssertTrue(PlayArchive(file: file).plays.isEmpty)
    }

    func testResumeWithOriginalDictionaryAndHistoryWindow() throws {
        let file = try archiveURL()
        let archive = PlayArchive(file: file)
        let session = SolverSession()
        archive.attach(to: session)
        let rules = CandidateRules(dictionary: .answersOnly, recent: .only, interval: 1, unit: .weeks)
        let recentWords: Set<String> = ["cargo", "cigar", "carry", "apple"]
        let originalRules = session.rules
        try session.submit("crane", marks: [.correct, .misplaced, .misplaced, .absent, .absent])
        let originalCount = session.candidates.count
        try session.configure(rules, recentWords: recentWords)
        let reopened = PlayArchive(file: file)
        let nextSession = SolverSession()
        reopened.attach(to: nextSession)
        XCTAssertEqual(nextSession.rules, rules)
        XCTAssertEqual(nextSession.recentWords, recentWords)
        XCTAssertEqual(reopened.activePlay?.turns.first?.rules, originalRules)
        XCTAssertEqual(reopened.activePlay?.turns.first?.remainingAnswers, originalCount)
        XCTAssertEqual(nextSession.candidates, session.candidates)
        XCTAssertEqual(Set(nextSession.candidates), ["cargo", "cigar", "carry"])
        nextSession.undo()
        XCTAssertEqual(Set(nextSession.candidates), recentWords)
    }

    func testChangingSuggestionPolicyKeepsTheSavedHistoryWindow() throws {
        let file = try archiveURL()
        let archive = PlayArchive(file: file)
        let game = SolverSession()
        archive.attach(to: game)
        let recent: Set<String> = ["apple", "ample"]
        var rules = CandidateRules(recent: .only, interval: 1, allowProbes: true)
        try game.configure(rules, recentWords: recent)
        try game.submit("allee", marks: [.correct, .misplaced, .absent, .absent, .correct])

        let library = PuzzleLibrary(archive: PlayArchive(file: file))
        XCTAssertTrue(library.session.rules.allowProbes)
        rules.allowProbes = false
        XCTAssertEqual(library.recentWords(for: rules), recent)
        try library.session.configure(rules, recentWords: library.recentWords(for: rules))
        XCTAssertEqual(Set(library.session.candidates), recent)
        XCTAssertEqual(library.session.history, game.history)
        XCTAssertEqual(PlayArchive(file: file).activePlay?.rules, rules)
    }

    func testCorruptFileIsPreservedWhenNewGameIsSaved() throws {
        let file = try archiveURL()
        let invalid = Data("damaged data".utf8)
        try invalid.write(to: file)
        let archive = PlayArchive(file: file)
        XCTAssertNotNil(archive.notice)
        let session = SolverSession()
        archive.attach(to: session)
        try session.submit("apple", marks: Array(repeating: .correct, count: 5))
        let files = try FileManager.default.contentsOfDirectory(at: file.deletingLastPathComponent(), includingPropertiesForKeys: nil)
        let backup = try XCTUnwrap(files.first { $0.lastPathComponent.hasPrefix("plays-unreadable-") })
        XCTAssertEqual(try Data(contentsOf: backup), invalid)
        XCTAssertEqual(PlayArchive(file: file).activePlay?.outcome, "Solved")
    }
}
