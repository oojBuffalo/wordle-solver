import Foundation
import Observation

enum TileMark: Int, CaseIterable, Codable {
    case absent, misplaced, correct
}

struct GuessRow: Codable, Hashable {
    let word: String
    let marks: [TileMark]
}

struct Advice: Equatable {
    var word: String?
    var detail: String
    var worst: Int?
    /// True while an exact search may still replace this advice.
    var searching = false
    var estimated = false

    static func optimal(_ word: String, solved: Int, count: Int, total: Int, worst: Int) -> Self {
        let average = String(format: "%.3f", Double(total) / Double(count))
        if solved < count {
            return Self(word: word, detail: "Optimal · wins \(solved)/\(count) · \(average) avg")
        }
        return Self(word: word, detail: "Optimal · \(average) avg · \(worst) max", worst: worst)
    }
}

private struct DictionaryData {
    private typealias Book = [[String]: (advice: Advice, budget: Int)]
    let catalog: WordCatalog
    private let strictBook: Book
    private let probeBook: Book

    init(bundle: Bundle) throws {
        let catalog = try WordCatalog(bundle: bundle)
        self.catalog = catalog
        strictBook = try Self.loadBook(bundle: bundle, catalog: catalog, allowProbes: false)
        probeBook = try Self.loadBook(bundle: bundle, catalog: catalog, allowProbes: true)
    }

    func bookAdvice(for words: [String], turns: Int, rules: CandidateRules) -> Advice? {
        // The unrestricted book may use any accepted word, even several guesses down the tree.
        if rules.allowProbes && rules.dictionary == .answersOnly { return nil }
        let book = rules.allowProbes ? probeBook : strictBook
        // A branch reached sooner than in the book may have a better solution with the extra turns.
        guard let entry = book[words], let worst = entry.advice.worst,
              worst <= turns, turns <= entry.budget else { return nil }
        return entry.advice
    }

    private static func loadBook(bundle: Bundle, catalog: WordCatalog, allowProbes: Bool) throws -> Book {
        let name = allowProbes ? "book" : "strict-book"
        guard let bookURL = bundle.url(forResource: name, withExtension: "txt") else {
            throw SolverError("The bundled opening strategy is missing.")
        }
        let paths = try String(contentsOf: bookURL, encoding: .utf8).split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
        // Both files use answer order, which filtering preserves for every book lookup.
        let legalWords = catalog.frequencies.keys
        guard !catalog.answers.isEmpty, paths.compactMap(\.last) == catalog.answers,
              paths.allSatisfy({ $0.allSatisfy(legalWords.contains) }) else {
            throw SolverError("The bundled opening strategy does not match the answers.")
        }
        var entries = Book()
        func visit(_ paths: [[String]], depth: Int) throws {
            guard paths.count > 1 else { return }
            guard let first = paths.first, first.indices.contains(depth) else {
                throw SolverError("The bundled opening strategy is incomplete.")
            }
            let guess = first[depth]
            let group = paths.compactMap(\.last)
            guard paths.allSatisfy({ $0.indices.contains(depth) && $0[depth] == guess }),
                  allowProbes || group.contains(guess) else {
                throw SolverError("The bundled opening strategy disagrees with the remaining answers.")
            }
            let costs = paths.map { $0.count - depth }
            let advice = Advice.optimal(guess, solved: group.count, count: group.count,
                                        total: costs.reduce(0, +), worst: costs.max()!)
            entries[group] = (advice, 6 - depth)
            let branches = Dictionary(grouping: paths) { WordleFeedback(guess, $0.last!) }
            for (pattern, branch) in branches where pattern != 242 {
                try visit(branch, depth: depth + 1)
            }
        }
        try visit(paths, depth: 0)
        return entries
    }
}

@MainActor @Observable
final class SolverSession {
    private struct Position: Hashable {
        let candidates: [String]
        let turns: Int
    }

    private static let dictionary = try? DictionaryData(bundle: .main)
    private var positions: [Position] = []
    private var advice = Advice(detail: "")
    @ObservationIgnored private var cache: [Position: Advice] = [:]
    @ObservationIgnored private var search: SolverSearch?
    @ObservationIgnored var onBoardChange: ((SolverSession, Bool) -> Void)?
    private(set) var history: [GuessRow] = []
    /// Invalidates branch searches and their UI when the board or its rules change.
    private(set) var positionID = 0
    private(set) var rules = CandidateRules()
    private(set) var recentWords: Set<String> = []

    var candidates: [String] { positions.last?.candidates ?? [] }
    var recommendation: String? { advice.word }
    var detail: String { advice.detail }
    var currentAdvice: Advice { advice }
    /// Turns the current position may still use, after any promised maximum.
    var turnsLeft: Int { positions.last?.turns ?? 0 }
    var finished: Bool { won || history.count == 6 }
    private var won: Bool { history.last?.marks.allSatisfy { $0 == .correct } == true }

    var dictionaryWords: [String] {
        guard let catalog = Self.dictionary?.catalog else { return [] }
        return rules.dictionary == .answersOnly ? catalog.answers : catalog.allWords
    }

    /// Dictionary browsing follows the filters, independently of guesses in this puzzle.
    var browseWords: [String] { positions.first?.candidates ?? [] }

    func frequency(of word: String) -> WordFrequency? { Self.dictionary?.catalog.frequencies[word.lowercased()] }

    init() { reset() }
    deinit { search?.cancel() }

    func reset() {
        history = []
        let words = Self.dictionary?.catalog.candidates(for: rules, recentWords: recentWords) ?? []
        positions = [Position(candidates: words, turns: 6)]
        recommend()
        onBoardChange?(self, true)
    }

    func undo() {
        guard !history.isEmpty else { return }
        history.removeLast()
        positions.removeLast()
        recommend()
        onBoardChange?(self, false)
    }

    func validateGuess(_ word: String) throws {
        guard !won else { throw SolverError("Puzzle solved. Undo or start a new puzzle.") }
        guard history.count < 6 else { throw SolverError("Six guesses used. Undo or start a new puzzle.") }
        try validateWord(word, dictionary: rules.dictionary)
    }

    private func validateWord(_ word: String, dictionary: WordDictionary) throws {
        guard let catalog = Self.dictionary?.catalog else { throw SolverError("The offline dictionary is unavailable.") }
        guard word.count == 5, word.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            throw SolverError("Enter a five-letter word.")
        }
        guard catalog.allows(word.lowercased(), in: dictionary) else {
            throw SolverError("\(word.uppercased()) is outside the selected dictionary.")
        }
    }

    func matching(_ word: String, marks: [TileMark?]) -> [String] {
        let guess = word.lowercased()
        guard marks.count == 5, Self.dictionary?.catalog.allows(guess, in: rules.dictionary) == true else { return [] }
        return matches(guess, marks: marks, among: candidates)
    }

    private func matches(_ guess: String, marks: [TileMark?], among words: [String]) -> [String] {
        guard marks.contains(where: { $0 != nil }) else { return words }
        return words.filter { answer in
            var pattern = Int(WordleFeedback(guess, answer))
            for mark in marks {
                if let mark, mark.rawValue != pattern % 3 { return false }
                pattern /= 3
            }
            return true
        }
    }

    func submit(_ word: String, marks: [TileMark?]) throws {
        try validateGuess(word)
        let guess = word.lowercased()
        let complete = marks.compactMap { $0 }
        guard marks.count == 5, complete.count == 5 else { throw SolverError("Choose a color for all five tiles.") }
        let filtered = matches(guess, marks: marks, among: candidates)
        guard !filtered.isEmpty else { throw SolverError("No remaining answer matches. Check the colors or filters.") }
        var turns = 6 - history.count - 1
        if guess == advice.word, let worst = advice.worst {
            // Keep the displayed maximum when an equally optimal continuation breaks a tie.
            turns = min(turns, worst - 1)
        }
        history.append(GuessRow(word: guess, marks: complete))
        positions.append(Position(candidates: filtered, turns: turns))
        recommend()
        onBoardChange?(self, false)
    }

    func candidateCount(for rules: CandidateRules, recentWords: Set<String>) -> Int {
        (try? replay(history, rules: rules, recentWords: recentWords).last?.candidates.count) ?? 0
    }

    func configure(_ rules: CandidateRules, recentWords: Set<String>) throws {
        let recent = rules.recent == .any ? [] : recentWords
        guard rules != self.rules || recent != self.recentWords else { return }
        try restore(rows: history, rules: rules, recentWords: recent)
        onBoardChange?(self, false)
    }

    func restore(rows: [GuessRow], rules: CandidateRules, recentWords: Set<String>) throws {
        let newPositions = try replay(rows, rules: rules, recentWords: recentWords)
        if self.rules.dictionary != rules.dictionary || self.rules.allowProbes != rules.allowProbes {
            cache.removeAll()
        }
        self.rules = rules
        self.recentWords = rules.recent == .any ? [] : recentWords
        history = rows
        positions = newPositions
        recommend()
    }

    private func replay(_ rows: [GuessRow], rules: CandidateRules, recentWords: Set<String>) throws -> [Position] {
        try rules.validate()
        guard let data = Self.dictionary else { throw SolverError("The offline dictionary is unavailable.") }
        guard rows.count <= 6 else { throw SolverError("A puzzle can have at most six guesses.") }
        var words = data.catalog.candidates(for: rules, recentWords: recentWords)
        var result = [Position(candidates: words, turns: 6)]
        var turns = 6
        for (index, row) in rows.enumerated() {
            try validateWord(row.word, dictionary: rules.dictionary)
            guard row.word == row.word.lowercased(), row.marks.count == 5,
                  index == rows.count - 1 || !row.marks.allSatisfy({ $0 == .correct }) else {
                throw SolverError("The saved board contains an invalid row.")
            }
            // Reapply the opening book's promised deadline when restoring a played board.
            var remaining = 6 - index - 1
            if let known = data.bookAdvice(for: words, turns: turns, rules: rules),
               known.word == row.word, let worst = known.worst {
                remaining = min(remaining, worst - 1)
            }
            words = matches(row.word, marks: row.marks.map(Optional.some), among: words)
            guard !words.isEmpty else {
                throw SolverError("These settings exclude all answers matching your recorded guesses.")
            }
            turns = remaining
            result.append(Position(candidates: words, turns: turns))
        }
        return result
    }

    private func recommend() {
        positionID += 1
        search?.cancel()
        search = nil
        guard let position = positions.last else { return }
        if won {
            advice = Advice(detail: "Solved in \(history.count)/6")
        } else if position.turns == 0 {
            advice = Advice(detail: "Six guesses used")
        } else if let instant = instantAdvice(candidates: position.candidates, turns: position.turns) {
            advice = instant
        } else {
            advice = Advice(detail: "Searching for an optimal guess…", searching: true)
            search = exactSearch(candidates: position.candidates, turns: position.turns,
                                 on: .global(qos: .userInitiated)) { [weak self] job, result in
                guard let self, self.search === job else { return }
                self.advice = result
                if !result.searching { self.search = nil }
            }
        }
    }

    /// Advice that needs no exact search, or nil when one is required.
    func instantAdvice(candidates words: [String], turns: Int) -> Advice? {
        guard let dictionary = Self.dictionary else { return Advice(detail: "The offline dictionary is unavailable.") }
        if turns == 0 {
            return Advice(detail: "Out of turns")
        } else if words.isEmpty {
            return Advice(detail: "No candidates. Adjust the dictionary or filters.")
        } else if words.count == 1 {
            return .optimal(words[0], solved: 1, count: 1, total: 1, worst: 1)
        } else if turns == 1 {
            return .optimal(words[0], solved: 1, count: words.count, total: words.count, worst: 1)
        } else if let known = dictionary.bookAdvice(for: words, turns: turns, rules: rules) {
            return known
        } else if let previous = cache[Position(candidates: words, turns: turns)] {
            return previous
        } else if words.count > 128 && (rules.dictionary != .classic || rules.filtersCandidates) {
            // shortcut: use sampled partitions on large custom boards, resume exact search at 128 candidates.
            return Advice(word: sampledGuess(from: words), detail: "Estimated · sampled feedback groups", estimated: true)
        }
        return nil
    }

    /// Runs an exact search on `queue`. `deliver` receives provisional advice (searching == true),
    /// then final or error advice, on the main actor. Cancelled jobs deliver nothing further.
    func exactSearch(candidates: [String], turns: Int, on queue: DispatchQueue,
                     deliver: @escaping @MainActor (SolverSearch, Advice) -> Void) -> SolverSearch? {
        guard let catalog = Self.dictionary?.catalog else { return nil }
        let path = rules.allowProbes ? (rules.dictionary == .answersOnly ? catalog.answersPath : catalog.guessesPath) : nil
        let position = Position(candidates: candidates, turns: turns)
        let boardID = positionID
        let job = SolverSearch()
        queue.async { [weak self] in
            do {
                try job.run(guessesPath: path, candidates: candidates, turns: turns) { word, solved, total, worst in
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.positionID == boardID else { return }
                        if solved < 0 {
                            deliver(job, Advice(word: word, detail: "Provisional · exact search in progress", searching: true))
                        } else {
                            let result = Advice.optimal(word, solved: solved, count: candidates.count,
                                                        total: total, worst: worst)
                            self.cache[position] = result
                            deliver(job, result)
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    guard self?.positionID == boardID else { return }
                    deliver(job, Advice(detail: "Search unavailable. \(error.localizedDescription)"))
                }
            }
        }
        return job
    }

    private func sampledGuess(from words: [String]) -> String {
        func sample(_ limit: Int) -> [String] {
            let count = min(limit, words.count)
            return (0..<count).map { words[$0 * words.count / count] }
        }
        let answers = sample(128)
        var best = words[0]
        var smallest = Int.max
        for guess in sample(32) {
            var buckets = Array(repeating: 0, count: 243)
            for answer in answers {
                buckets[Int(WordleFeedback(guess, answer))] += 1
            }
            let score = buckets.reduce(0) { $0 + $1 * $1 }
            if score < smallest {
                best = guess
                smallest = score
            }
        }
        return best
    }
}
