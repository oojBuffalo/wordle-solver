import BackgroundTasks
import OSLog
import SwiftUI

@MainActor
final class PuzzleLibrary {
    let session = SolverSession()
    let history = DailyHistory()
    let archive = PlayArchive()
    private static let rulesKey = "candidateRules"

    init() {
        archive.attach(to: session)
        if !archive.hasActivePlay,
           let data = UserDefaults.standard.data(forKey: Self.rulesKey),
           let rules = try? JSONDecoder().decode(CandidateRules.self, from: data) {
            try? session.configure(rules, recentWords: recentWords(for: rules))
        }
    }

    func recentWords(for rules: CandidateRules) -> Set<String> {
        guard rules.recent != .any else { return [] }
        return rules.recentWords(in: history.entries.map { ($0.date, $0.answer) },
                                 now: archive.activePlay?.startedAt ?? .now)
    }

    func apply(_ rules: CandidateRules) throws {
        let data = try JSONEncoder().encode(rules)
        try session.configure(rules, recentWords: recentWords(for: rules))
        UserDefaults.standard.set(data, forKey: Self.rulesKey)
    }

    func updateEmptyBoard() {
        guard session.history.isEmpty, session.rules.recent != .any else { return }
        try? session.configure(session.rules, recentWords: recentWords(for: session.rules))
    }
}

@main
struct WordleSolverApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var library = PuzzleLibrary()
    private static let refreshID = "local.wordle.Solver.daily-history"

    var body: some Scene {
        WindowGroup {
            TabView {
                SolverBoard(library: library)
                    .tabItem { Label("Solver", systemImage: "square.grid.3x3") }
                NavigationStack { DailyHistoryView(history: library.history) }
                    .tabItem { Label("History", systemImage: "calendar") }
                NavigationStack { DictionaryView(library: library) }
                    .tabItem { Label("Dictionary", systemImage: "character.book.closed") }
                NavigationStack { PlayArchiveView(archive: library.archive) }
                    .tabItem { Label("My plays", systemImage: "tray.full") }
            }
            .tint(Paper.accent)
            .task(id: phase) {
                guard phase == .active else { return }
                await refreshHistory()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                guard phase == .active else { return }
                Task { await refreshHistory() }
            }
            .onChange(of: library.history.entries.last?.date) { library.updateEmptyBoard() }
            .onChange(of: library.session.history.isEmpty) { library.updateEmptyBoard() }
        }
        .backgroundTask(.appRefresh(Self.refreshID)) { await refreshHistory() }
    }

    @MainActor private func refreshHistory() async {
        library.updateEmptyBoard()
        let complete = await library.history.refresh()
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshID)
        request.earliestBeginDate = complete
            ? Calendar.current.dateInterval(of: .day, for: .now)?.end
            : Date(timeIntervalSinceNow: 3600)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { Logger().info("Background history scheduling unavailable: \(error.localizedDescription)") }
    }
}
