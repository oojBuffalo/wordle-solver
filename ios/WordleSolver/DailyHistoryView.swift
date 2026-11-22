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
                                    .font(.system(.body, design: .monospaced, weight: .semibold))
                                if let alternate = row.alternate {
                                    Text("Also recorded as \(alternate.uppercased())").font(.caption)
                                }
                            }
                            Text(row.date).font(.caption).foregroundStyle(Paper.secondary)
                        }
                        Spacer()
                        Text("#\(row.puzzle.formatted(.number.grouping(.never)))")
                            .font(.system(.caption, design: .monospaced)).foregroundStyle(Paper.secondary)
                    }
                    .listRowBackground(Paper.surface)
                }
            }
        }
        .tint(Paper.accent)
        .scrollContentBackground(.hidden)
        .background(Paper.background)
        .navigationTitle("Wordle history")
        .searchable(text: $query, prompt: "Word, date or puzzle number")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .refreshable { await history.refresh() }
    }
}
