import Foundation
import Observation

struct DailyAnswer: Codable, Equatable, Identifiable {
    let date: String
    let puzzle: Int
    let answer: String
    let alternate: String?
    var id: String { date }

    static func dayKey(_ date: Date, timeZone: TimeZone = .current) -> String {
        var style = Date.ISO8601FormatStyle().year().month().day()
        style.timeZone = timeZone
        return date.formatted(style)
    }

    // Puzzle zero is June 19, 2021. UTC arithmetic here represents civil dates across DST.
    private static let launch = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .gmt,
                                               year: 2021, month: 6, day: 19).date!

    static func day(for number: Int) -> String {
        dayKey(launch.addingTimeInterval(Double(number) * 86_400), timeZone: .gmt)
    }

    func isValid(for number: Int) -> Bool {
        func word(_ value: String) -> Bool {
            value.utf8.count == 5 && value.utf8.allSatisfy { (97...122).contains($0) }
        }
        return puzzle == number && date == Self.day(for: number) && word(answer) && alternate.map(word) != false
    }
}

@MainActor @Observable
final class DailyHistory {
    private(set) var entries = [DailyAnswer]()
    private(set) var errorMessage: String?
    var isRefreshing: Bool { update != nil }
    private let cacheURL: URL
    private let load: (String) async throws -> Data
    private var seedCount = 0
    private var update: Task<Bool, Never>?

    convenience init() {
        let directory = URL.applicationSupportDirectory
        self.init(seedURL: Bundle.main.url(forResource: "history", withExtension: "csv"),
                  cacheURL: directory.appendingPathComponent("daily-answers.json"), load: Self.download)
    }

    init(seedURL: URL?, cacheURL: URL, load: @escaping (String) async throws -> Data) {
        self.cacheURL = cacheURL
        self.load = load
        do {
            guard let seedURL else { throw CocoaError(.fileNoSuchFile) }
            let csv = try String(contentsOf: seedURL, encoding: .utf8)
            let rows = try csv.split(whereSeparator: \.isNewline).dropFirst().enumerated().map { index, line in
                let fields = line.split(separator: ",", omittingEmptySubsequences: false)
                guard fields.count == 4, let number = Int(fields[1]) else { throw CocoaError(.fileReadCorruptFile) }
                let row = DailyAnswer(date: String(fields[0]), puzzle: number, answer: String(fields[2]),
                                      alternate: fields[3].isEmpty ? nil : String(fields[3]))
                guard row.isValid(for: index) else { throw CocoaError(.fileReadCorruptFile) }
                return row
            }
            guard !rows.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            entries = rows
            seedCount = rows.count
            if FileManager.default.fileExists(atPath: cacheURL.path) {
                let cached = try JSONDecoder().decode([DailyAnswer].self, from: Data(contentsOf: cacheURL))
                // New app versions can ship dates that were previously downloaded.
                for row in cached where row.puzzle >= seedCount {
                    guard row.isValid(for: entries.count) else { throw CocoaError(.fileReadCorruptFile) }
                    entries.append(row)
                }
            }
        } catch {
            errorMessage = "Could not load the answer history. " + error.localizedDescription
        }
    }

    @discardableResult
    func refresh(through today: Date = .now) async -> Bool {
        guard seedCount > 0 else { return false }
        let targetDay = DailyAnswer.dayKey(today)
        while let last = entries.last, last.date < targetDay {
            let job: Task<Bool, Never>
            if let update {
                job = update
            } else {
                job = Task {
                    defer { update = nil }
                    return await catchUp(through: targetDay)
                }
                update = job
            }
            let succeeded = await withTaskCancellationHandler {
                await job.value
            } onCancel: {
                job.cancel()
            }
            guard succeeded else { return false }
        }
        return true
    }

    private func catchUp(through targetDay: String) async -> Bool {
        errorMessage = nil
        var pending = [DailyAnswer]()
        var next = entries.count
        var day = DailyAnswer.day(for: next)
        do {
            while day <= targetDay {
                try Task.checkCancellation()
                let data = try await load(day)
                let record = try JSONDecoder().decode(PublishedPuzzle.self, from: data)
                let row = DailyAnswer(date: record.print_date, puzzle: record.days_since_launch,
                                      answer: record.solution, alternate: nil)
                guard row.isValid(for: next) else { throw CocoaError(.fileReadCorruptFile) }
                pending.append(row)
                next += 1
                day = DailyAnswer.day(for: next)
            }
        } catch {
            if !Task.isCancelled {
                errorMessage = "Could not update \(day). " + error.localizedDescription
            }
        }
        if !pending.isEmpty {
            do {
                let data = try JSONEncoder().encode(Array(entries.dropFirst(seedCount)) + pending)
                try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try data.write(to: cacheURL, options: .atomic)
                entries.append(contentsOf: pending)
            } catch {
                errorMessage = "Could not save the answer history. " + error.localizedDescription
                return false
            }
        }
        return day > targetDay
    }

    private struct PublishedPuzzle: Decodable {
        let print_date: String
        let days_since_launch: Int
        let solution: String
    }

    private static func download(_ day: String) async throws -> Data {
        let url = URL(string: "https://www.nytimes.com/svc/wordle/v2/\(day).json")!
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
