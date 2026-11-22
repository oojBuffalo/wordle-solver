import SwiftUI

struct PlayArchiveView: View {
    let archive: PlayArchive

    var body: some View {
        List {
            if let notice = archive.notice {
                Section {
                    Text(notice).font(.callout).foregroundStyle(Paper.accent)
                    if archive.canRetrySave { Button("Retry save") { archive.save() } }
                }
            }
            ForEach(archive.plays) { play in
                NavigationLink {
                    PlayDetail(play: play)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(play.startedAt.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                            Spacer()
                            if play.solved, let word = play.turns.last?.guess.word {
                                Text(word.uppercased()).font(.system(.callout, design: .monospaced, weight: .bold))
                            }
                        }
                        Text("\(play.outcome) · \(play.turns.count)/6 · \(play.rules.dictionary.title)")
                            .font(.subheadline).foregroundStyle(Paper.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(Paper.surface)
            }
        }
        .overlay {
            if archive.plays.isEmpty && archive.notice == nil {
                ContentUnavailableView("No plays yet", systemImage: "square.grid.3x3",
                                       description: Text("Your first guess will start a saved play."))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Paper.background)
        .navigationTitle("Play archive")
    }
}

private struct PlayDetail: View {
    let play: ArchivedPlay

    var body: some View {
        List {
            Section {
                LabeledContent("Outcome", value: play.outcome)
                LabeledContent("First guess", value: play.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Last updated", value: play.updatedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Dictionary and filters", value: play.rules.summary)
            }
            .listRowBackground(Paper.surface)
            Section("Guesses") {
                ForEach(Array(play.turns.enumerated()), id: \.offset) { index, turn in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 5) {
                            let letters = Array(turn.guess.word.uppercased())
                            ForEach(0..<5, id: \.self) { column in
                                Tile(letter: String(letters[column]), mark: turn.guess.marks[column])
                                    .frame(maxWidth: 48, minHeight: 42)
                            }
                        }
                        Text("\(turn.playedAt.formatted(date: .omitted, time: .shortened)) · \(turn.remainingAnswers.formatted()) remaining")
                            .font(.caption).foregroundStyle(Paper.secondary)
                        if turn.rules != play.rules {
                            Text(turn.rules.summary).font(.caption).foregroundStyle(Paper.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Guess \(index + 1), \(turn.guess.word), " + turn.guess.marks.map(\.label).joined(separator: ", "))
                    .accessibilityValue("\(turn.remainingAnswers) remaining, \(turn.playedAt.formatted(date: .omitted, time: .shortened)), \(turn.rules.summary)")
                }
            }
            .listRowBackground(Paper.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Paper.background)
        .navigationTitle("Play details")
    }
}
