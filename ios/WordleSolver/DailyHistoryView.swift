import SwiftUI

struct DailyHistoryView: View {
    let history: DailyHistory
    @State private var query = ""
    @State private var revealedDay: String?

    var body: some View {
        let today = DailyAnswer.dayKey(.now)
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let visible = history.entries.reversed().filter { row in
            row.date <= today && (term.isEmpty || row.date.contains(term) || "#\(row.puzzle)" == term ||
                String(row.puzzle) == term || ((row.date < today || revealedDay == today) &&
                    (row.answer.contains(term) || row.alternate?.contains(term) == true)))
        }
        List {
            if history.isRefreshing {
                HStack { ProgressView(); Text("Updating daily answers…") }
            } else if let message = history.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message).font(.callout)
                    Button("Retry update") { Task { await history.refresh() } }
                }
            }
            if visible.isEmpty {
                ContentUnavailableView("No matching answers", systemImage: "calendar")
            } else {
                ForEach(visible) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            if row.date == today && revealedDay != today {
                                Button("Reveal today’s answer") { revealedDay = today }
                            } else {
                                Text(row.answer.uppercased())
                                    .font(.body.weight(.bold)).tracking(2)
                                if let alternate = row.alternate {
                                    Text("Also recorded as \(alternate.uppercased())").font(.caption)
                                }
                            }
                            Text(Self.readable(row.date)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("#\(row.puzzle.formatted(.number.grouping(.never)))")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tint(.primary)
        .navigationTitle("Wordle history")
        .searchable(text: $query, prompt: "Word, date or puzzle number")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .refreshable { await history.refresh() }
    }

    /// "2026-11-21" reads as "Sat, Nov 21, 2026"; the stored key stays ISO for search.
    private static func readable(_ key: String) -> String {
        guard let date = try? Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().parse(key) else { return key }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt).weekday(.abbreviated))
    }
}
