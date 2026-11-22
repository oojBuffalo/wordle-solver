import XCTest
@testable import WordleSolver

@MainActor
final class DailyHistoryTests: XCTestCase {
    private func files() throws -> (seed: URL, cache: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        let seed = folder.appendingPathComponent("history.csv")
        try "date,puzzle,answer,archive_alternate\n2021-06-19,0,cigar,\n".write(to: seed, atomically: true, encoding: .utf8)
        return (seed, folder.appendingPathComponent("cache.json"))
    }

    private func record(_ date: String, _ number: Int, _ word: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["print_date": date, "days_since_launch": number, "solution": word])
    }

    private var june21: Date {
        DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .current,
                       year: 2021, month: 6, day: 21, hour: 12).date!
    }

    func testPartialUpdateResumesAndValidatesTheRequestedDay() async throws {
        let paths = try files()
        var calls = [String]()
        let history = DailyHistory(seedURL: paths.seed, cacheURL: paths.cache) { day in
            calls.append(day)
            // The second response repeats yesterday's record.
            return try self.record("2021-06-20", 1, "rebut")
        }
        let complete = await history.refresh(through: june21)
        XCTAssertFalse(complete)
        XCTAssertEqual(calls, ["2021-06-20", "2021-06-21"])
        XCTAssertEqual(history.entries.map(\.answer), ["cigar", "rebut"])
        XCTAssertNotNil(history.errorMessage)

        let restored = DailyHistory(seedURL: paths.seed, cacheURL: paths.cache) { day in
            XCTAssertEqual(day, "2021-06-21")
            return try self.record(day, 2, "sissy")
        }
        XCTAssertEqual(restored.entries, history.entries)
        let caughtUp = await restored.refresh(through: june21)
        XCTAssertTrue(caughtUp)
        XCTAssertNil(restored.errorMessage)
        XCTAssertEqual(restored.entries.map(\.puzzle), [0, 1, 2])

        let offline = DailyHistory(seedURL: paths.seed, cacheURL: paths.cache) { _ in
            XCTFail("A current archive should not hit the network.")
            throw URLError(.notConnectedToInternet)
        }
        let current = await offline.refresh(through: june21)
        XCTAssertTrue(current)
        XCTAssertEqual(offline.entries, restored.entries)
    }

    func testInvalidWordsAndFailedWritesLeaveHistoryUntouched() async throws {
        let paths = try files()
        var word = "h4ck!"
        let history = DailyHistory(seedURL: paths.seed, cacheURL: paths.cache) { day in
            try self.record(day, 1, word)
        }
        let invalid = await history.refresh(through: june21)
        XCTAssertFalse(invalid)
        XCTAssertEqual(history.entries.count, 1)

        word = "rebut"
        try FileManager.default.createDirectory(at: paths.cache, withIntermediateDirectories: true)
        let writeFailed = await history.refresh(through: june21)
        XCTAssertFalse(writeFailed)
        XCTAssertEqual(history.entries.count, 1)
        XCTAssertNotNil(history.errorMessage)
    }

    func testOverlappingRefreshesCatchUpAcrossMidnight() async throws {
        let paths = try files()
        var calls = [String]()
        var resume: CheckedContinuation<Void, Never>?
        let started = expectation(description: "First request began")
        let history = DailyHistory(seedURL: paths.seed, cacheURL: paths.cache) { day in
            calls.append(day)
            if calls.count == 1 {
                await withCheckedContinuation {
                    resume = $0
                    started.fulfill()
                }
            }
            return try self.record(day, calls.count, "rebut")
        }
        let earlier = Task { await history.refresh(through: june21.addingTimeInterval(-86_400)) }
        await fulfillment(of: [started], timeout: 2)
        guard let resume else { return }
        let later = Task { await history.refresh(through: june21) }
        resume.resume()
        let firstSucceeded = await earlier.value
        let secondSucceeded = await later.value
        XCTAssertTrue(firstSucceeded && secondSucceeded)
        XCTAssertEqual(calls, ["2021-06-20", "2021-06-21"])
        XCTAssertEqual(history.entries.count, 3)
    }

    func testPuzzleDayUsesTheLocalGregorianDate() throws {
        let instant = try Date("2026-11-22T01:00:00Z", strategy: .iso8601)
        XCTAssertEqual(DailyAnswer.dayKey(instant, timeZone: TimeZone(identifier: "America/New_York")!), "2026-11-21")
        XCTAssertEqual(DailyAnswer.dayKey(instant, timeZone: TimeZone(identifier: "Asia/Tokyo")!), "2026-11-22")
        XCTAssertEqual(DailyAnswer.day(for: 1982), "2026-11-22")
    }
}
