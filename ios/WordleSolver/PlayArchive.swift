import Foundation
import Observation

struct ArchivedTurn: Codable {
    let guess: GuessRow
    let playedAt: Date
    let remainingAnswers: Int
    let rules: CandidateRules
}

struct ArchivedPlay: Identifiable, Codable {
    let id: UUID
    let startedAt: Date
    var updatedAt: Date
    var rules: CandidateRules
    var turns: [ArchivedTurn]
    var closed = false

    var solved: Bool { turns.last?.guess.marks.allSatisfy { $0 == .correct } == true }

    var outcome: String {
        if solved { return "Solved" }
        if turns.count == 6 { return "Out of turns" }
        return closed ? "Ended early" : "In progress"
    }

    fileprivate var hasValidTurns: Bool {
        (1...6).contains(turns.count) && turns.allSatisfy {
            let word = $0.guess.word.utf8
            return word.count == 5 && word.allSatisfy { (97...122).contains($0) }
                && $0.guess.marks.count == 5 && $0.remainingAnswers >= 0
        }
    }
}

@MainActor @Observable
final class PlayArchive {
    private struct Contents: Codable {
        var current: ArchivedPlay?
        var previous: [ArchivedPlay] = []
        // The exact history window lets a saved board resume after the date changes.
        var recentWords: Set<String> = []
    }

    private let file: URL
    private var contents = Contents()
    private var loadNotice: String?
    private var saveError: String?
    private var canWrite = true
    var canRetrySave: Bool { canWrite && saveError != nil }
    var notice: String? { saveError ?? loadNotice }
    var activePlay: ArchivedPlay? { contents.current }
    var hasActivePlay: Bool { activePlay != nil }
    var plays: [ArchivedPlay] { (contents.current.map { [$0] } ?? []) + contents.previous }

    init(file: URL = URL.applicationSupportDirectory.appending(path: "WordleSolver/plays.json")) {
        self.file = file
        do {
            let data = try Data(contentsOf: file)
            do {
                let decoded = try JSONDecoder().decode(Contents.self, from: data)
                let records = (decoded.current.map { [$0] } ?? []) + decoded.previous
                guard records.allSatisfy(\.hasValidTurns), Set(records.map(\.id)).count == records.count else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                contents = decoded
            } catch {
                let backup = file.deletingLastPathComponent().appending(path: "plays-unreadable-\(UUID()).json")
                try FileManager.default.moveItem(at: file, to: backup)
                loadNotice = "The previous play archive could not be read. A copy has been preserved on this device."
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // The first guess creates the archive.
        } catch {
            canWrite = false
            loadNotice = "The play archive could not be opened. Reopen the app to resume saving. \(error.localizedDescription)"
        }
    }

    func attach(to session: SolverSession) {
        if let play = contents.current {
            do {
                try session.restore(rows: play.turns.map(\.guess), rules: play.rules, recentWords: contents.recentWords)
            } catch {
                closeCurrent(at: .now)
                loadNotice = "The saved board could not be resumed. Its guesses are available in Play archive. \(error.localizedDescription)"
            }
        }
        session.onBoardChange = { [weak self] session, reset in
            self?.record(session, reset: reset)
        }
    }

    private func closeCurrent(at date: Date) {
        if var play = contents.current {
            if !play.solved && play.turns.count < 6 { play.updatedAt = date }
            play.closed = true
            contents.previous.insert(play, at: 0)
        }
        contents.current = nil
        contents.recentWords = []
    }

    private func record(_ session: SolverSession, reset: Bool) {
        let now = Date.now
        if reset {
            guard hasActivePlay else { return }
            closeCurrent(at: now)
        } else if session.history.isEmpty {
            guard hasActivePlay else { return }
            // Undoing the only row returns the board to an unplayed state.
            contents.current = nil
            contents.recentWords = []
        } else {
            var play = contents.current ?? ArchivedPlay(id: UUID(), startedAt: now, updatedAt: now,
                                                        rules: session.rules, turns: [])
            play.turns = session.history.enumerated().map { index, guess in
                if play.turns.indices.contains(index), play.turns[index].guess == guess {
                    return play.turns[index]
                }
                return ArchivedTurn(guess: guess, playedAt: now, remainingAnswers: session.candidates.count,
                                    rules: session.rules)
            }
            play.rules = session.rules
            play.updatedAt = now
            contents.current = play
            contents.recentWords = session.recentWords
        }
        save()
    }

    func save() {
        guard canWrite else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(contents).write(to: file, options: .atomic)
            saveError = nil
        } catch {
            saveError = "Your latest play data could not be saved. \(error.localizedDescription)"
        }
    }
}
