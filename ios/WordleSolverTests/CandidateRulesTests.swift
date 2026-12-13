import XCTest
@testable import WordleSolver

@MainActor
final class CandidateRulesTests: XCTestCase {
    func testRecencyUsesLocalPastCalendarUnitsAndKeepsRepeatedWords() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let now = try Date.ISO8601FormatStyle().parse("2024-04-01T05:45:00Z") // March 31 locally.
        let records = [("2024-02-28", "older"), ("2024-02-29", "leaps"), ("2024-03-23", "third"),
                       ("2024-03-24", "weeks"), ("2024-03-30", "again"), ("2024-03-31", "again"),
                       ("2024-03-31", "today"), ("2024-04-01", "later")]
        var rules = CandidateRules(recent: .only, interval: 1)
        XCTAssertEqual(rules.recentWords(in: records, now: now, calendar: calendar), ["again"])
        rules.unit = .weeks
        XCTAssertEqual(rules.recentWords(in: records, now: now, calendar: calendar), ["weeks", "again"])
        rules.unit = .months
        XCTAssertEqual(rules.recentWords(in: records, now: now, calendar: calendar), ["leaps", "third", "weeks", "again"])
        rules.interval = Int.max
        XCTAssertEqual(rules.recentWords(in: records, now: now, calendar: calendar), ["older", "leaps", "third", "weeks", "again"])
    }

    func testCombinedFiltersHaveInclusiveBoundsAndDoNotChangeLegalWords() throws {
        let game = SolverSession()
        XCTAssertEqual(game.frequency(of: "APPLE")?.perMillion, 23.67)
        XCTAssertEqual(game.frequency(of: "apple")?.titlePercent, 6.68)
        var rules = CandidateRules(dictionary: .allWords, recent: .only, minimumFrequency: 0, maximumFrequency: 23.67)
        let recent: Set<String> = ["apple", "cigar", "salet", "crane", "zzzzz"]
        try game.configure(rules, recentWords: recent)
        XCTAssertEqual(game.candidates, ["apple", "cigar", "salet"])
        XCTAssertEqual(game.browseWords, game.candidates)
        XCTAssertEqual(game.dictionaryWords.count, 12_972)
        XCTAssertNoThrow(try game.validateGuess("crane"))
        XCTAssertThrowsError(try game.validateGuess("zzzzz"))
        rules.minimumFrequency = 23.67
        XCTAssertEqual(game.candidateCount(for: rules, recentWords: recent), 1)
        try game.configure(rules, recentWords: recent)
        XCTAssertEqual(game.recommendation, "apple")
        XCTAssertEqual(game.browseWords, ["apple"])
        rules.recent = .exclude
        try game.configure(rules, recentWords: recent)
        XCTAssertFalse(game.candidates.contains("apple"))
        rules.recent = .only
        try game.configure(rules, recentWords: [])
        XCTAssertEqual(game.candidates, [])
        XCTAssertNil(game.recommendation)
        XCTAssertThrowsError(try game.configure(CandidateRules(minimumFrequency: 10, maximumFrequency: 1), recentWords: []))
        XCTAssertThrowsError(try game.configure(CandidateRules(minimumFrequency: .nan), recentWords: []))
    }

    func testChangingFrequencyWithRepeatedLettersKeepsThePlayedGuess() throws {
        let game = SolverSession()
        try game.submit("allee", marks: [.correct, .misplaced, .absent, .absent, .correct])
        XCTAssertEqual(game.candidates.count, 7)
        try game.configure(CandidateRules(minimumFrequency: 20), recentWords: [])
        XCTAssertEqual(game.history.map(\.word), ["allee"])
        XCTAssertEqual(game.candidates, ["apple"])
        XCTAssertEqual(game.recommendation, "apple")
        XCTAssertTrue(game.browseWords.contains("apple"))
        XCTAssertFalse(game.browseWords.contains("agile"))
        game.undo()
        XCTAssertEqual(game.candidates, game.browseWords)
        XCTAssertTrue(game.candidates.contains(try XCTUnwrap(game.recommendation)))
    }

    func testDictionaryChangesPreserveRowsAndConstrainSearch() async throws {
        let game = SolverSession()
        try game.configure(CandidateRules(dictionary: .answersOnly), recentWords: [])
        XCTAssertEqual(game.dictionaryWords.count, 2_315)
        XCTAssertTrue(game.dictionaryWords.contains(try XCTUnwrap(game.recommendation)))
        XCTAssertEqual(game.recommendation, "plate")
        XCTAssertTrue(game.detail.hasPrefix("Optimal"))
        XCTAssertThrowsError(try game.validateGuess("salet"))
        XCTAssertEqual(game.matching("salet", marks: Array(repeating: nil, count: 5)), [])

        let slim = CandidateRules(dictionary: .answersOnly, recent: .only)
        let recent: Set<String> = ["cigar", "cacao", "crane", "tight", "might", "fight"]
        try game.configure(slim, recentWords: recent)
        let deadline = ContinuousClock.now + .seconds(5)
        while !game.detail.hasPrefix("Optimal") && ContinuousClock.now < deadline {
            if let preview = game.recommendation { XCTAssertTrue(game.candidates.contains(preview)) }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(game.detail.hasPrefix("Optimal"), game.detail)
        XCTAssertTrue(game.candidates.contains(try XCTUnwrap(game.recommendation)))
        try game.configure(CandidateRules(dictionary: .allWords), recentWords: [])
        XCTAssertEqual(game.candidates.count, 12_972)
        XCTAssertTrue(game.candidates.contains(try XCTUnwrap(game.recommendation)))
        try game.submit("salet", marks: [.absent, .misplaced, .absent, .absent, .absent])
        XCTAssertEqual(game.browseWords.count, 12_972)
        let original = game.history
        XCTAssertThrowsError(try game.configure(slim, recentWords: recent))
        XCTAssertEqual(game.rules.dictionary, .allWords)
        XCTAssertEqual(game.history, original)
        let compatible = CandidateRules(dictionary: .classic)
        try game.configure(compatible, recentWords: [])
        XCTAssertEqual(game.history, original)
        XCTAssertEqual(game.browseWords.count, 2_315)
        let resumed = SolverSession()
        try resumed.restore(rows: game.history, rules: game.rules, recentWords: game.recentWords)
        XCTAssertEqual(resumed.recommendation, game.recommendation)
        XCTAssertEqual(resumed.candidates, game.candidates)
        resumed.undo()
        XCTAssertEqual(resumed.candidates.count, 2_315)
    }
}
