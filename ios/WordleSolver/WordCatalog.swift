import Foundation

enum WordDictionary: String, Codable, CaseIterable {
    case classic, answersOnly, allWords

    var title: String {
        switch self {
        case .classic: "Classic"
        case .answersOnly: "Classic answers only"
        case .allWords: "All accepted words"
        }
    }
}

enum RecentUse: String, Codable, CaseIterable { case any, only, exclude }
enum LookbackUnit: String, Codable, CaseIterable {
    case days, weeks, months

    var component: Calendar.Component {
        switch self {
        case .days: .day
        case .weeks: .weekOfYear
        case .months: .month
        }
    }
}

struct CandidateRules: Codable, Equatable {
    var dictionary: WordDictionary = .classic
    var recent: RecentUse = .any
    var interval = 30
    var unit: LookbackUnit = .days
    var minimumFrequency: Double?
    var maximumFrequency: Double?
    var allowProbes = false

    var filtersCandidates: Bool { recent != .any || minimumFrequency != nil || maximumFrequency != nil }

    var summary: String {
        var parts = [dictionary.title]
        if allowProbes { parts.append("Exploratory guesses") }
        if recent != .any {
            let period = interval == 1 ? String(unit.rawValue.dropLast()) : unit.rawValue
            parts.append("\(recent == .only ? "Used" : "Unused") in previous \(interval) \(period)")
        }
        if let minimumFrequency { parts.append("At least \(minimumFrequency.formatted()) per million") }
        if let maximumFrequency { parts.append("At most \(maximumFrequency.formatted()) per million") }
        return parts.joined(separator: " · ")
    }

    func validate() throws {
        if recent != .any && interval < 1 { throw SolverError("Choose a positive history interval.") }
        for bound in [minimumFrequency, maximumFrequency].compactMap({ $0 }) {
            guard bound.isFinite && bound >= 0 else { throw SolverError("Frequency must be a nonnegative number.") }
        }
        if let minimumFrequency, let maximumFrequency, minimumFrequency > maximumFrequency {
            throw SolverError("Minimum frequency must be less than or equal to maximum frequency.")
        }
    }

    func recentWords(in records: [(date: String, answer: String)], now: Date = .now,
                     calendar localCalendar: Calendar = .current) -> Set<String> {
        guard recent != .any, interval > 0 else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = localCalendar.timeZone
        let format = Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()
        let end = calendar.startOfDay(for: now)
        let today = format.format(end)
        guard let oldest = records.map(\.date).min(), let first = try? format.parse(oldest) else { return [] }
        let distance = calendar.dateComponents([unit.component], from: first, to: end).value(for: unit.component) ?? 0
        let start = interval > distance ? oldest :
            calendar.date(byAdding: unit.component, value: -interval, to: end).map(format.format) ?? oldest
        return Set(records.lazy.filter { $0.date >= start && $0.date < today }.map(\.answer))
    }
}

extension CandidateRules {
    // Older archives have no suggestion preference. Keep the recorded rows and apply the new default.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        dictionary = try values.decode(WordDictionary.self, forKey: .dictionary)
        recent = try values.decode(RecentUse.self, forKey: .recent)
        interval = try values.decode(Int.self, forKey: .interval)
        unit = try values.decode(LookbackUnit.self, forKey: .unit)
        minimumFrequency = try values.decodeIfPresent(Double.self, forKey: .minimumFrequency)
        maximumFrequency = try values.decodeIfPresent(Double.self, forKey: .maximumFrequency)
        allowProbes = try values.decodeIfPresent(Bool.self, forKey: .allowProbes) ?? false
    }
}

struct WordFrequency {
    let perMillion: Double
    let titlePercent: Double
}

struct SolverError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct WordCatalog {
    let answers: [String]
    let allWords: [String]
    let guessesPath: String
    let answersPath: String
    let frequencies: [String: WordFrequency]
    private let answerSet: Set<String>

    init(bundle: Bundle) throws {
        func url(_ file: String, _ ext: String) throws -> URL {
            guard let url = bundle.url(forResource: file, withExtension: ext) else {
                throw SolverError("The bundled \(file) file is missing.")
            }
            return url
        }
        func words(in url: URL) throws -> [String] {
            try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isWhitespace).map(String.init)
        }
        let guessesURL = try url("guesses", "txt")
        let answersURL = try url("answers", "txt")
        guessesPath = guessesURL.path
        answersPath = answersURL.path
        allWords = try words(in: guessesURL)
        answers = try words(in: answersURL)
        answerSet = Set(answers)

        let csv = try String(contentsOf: url("word_frequencies", "csv"), encoding: .utf8)
        let lines = csv.split(whereSeparator: \.isNewline)
        guard lines.first == "word,occurrences_per_million,lowercase_title_pct" else {
            throw SolverError("The word frequency file has an unknown format.")
        }
        var frequencies = [String: WordFrequency]()
        for line in lines.dropFirst() {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count == 3, let perMillion = Double(fields[1]), let titlePercent = Double(fields[2]),
                  perMillion.isFinite, perMillion >= 0, (0...100).contains(titlePercent),
                  frequencies.updateValue(WordFrequency(perMillion: perMillion, titlePercent: titlePercent),
                                          forKey: String(fields[0])) == nil else {
                throw SolverError("The word frequency file contains an invalid row.")
            }
        }
        guard frequencies.count == allWords.count, answerSet.count == answers.count,
              Set(frequencies.keys) == Set(allWords), answerSet.isSubset(of: frequencies.keys),
              allWords.allSatisfy({ $0.utf8.count == 5 && $0.utf8.allSatisfy { (97...122).contains($0) } }) else {
            throw SolverError("The word frequencies do not match the dictionary.")
        }
        self.frequencies = frequencies
    }

    func allows(_ word: String, in dictionary: WordDictionary) -> Bool {
        dictionary == .answersOnly ? answerSet.contains(word) : frequencies[word] != nil
    }

    func candidates(for rules: CandidateRules, recentWords: Set<String>) -> [String] {
        let words = rules.dictionary == .allWords ? allWords : answers
        guard rules.filtersCandidates else { return words }
        return words.filter { word in
            if rules.recent == .only && !recentWords.contains(word) { return false }
            if rules.recent == .exclude && recentWords.contains(word) { return false }
            let frequency = frequencies[word]!.perMillion
            if let minimum = rules.minimumFrequency, frequency < minimum { return false }
            if let maximum = rules.maximumFrequency, frequency > maximum { return false }
            return true
        }
    }
}
