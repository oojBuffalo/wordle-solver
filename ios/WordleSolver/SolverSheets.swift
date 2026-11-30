import SwiftUI

struct AnswerList: View {
    let words: [String]
    let title: String
    let session: SolverSession
    /// True when `words` are the answers that fit the board's painted colors, so the header
    /// repeats the count line that opened the list.
    var fitsColors = false
    /// Picking a word plays it on the board; nil makes the list read-only.
    var onChoose: ((String) -> Void)?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = term.isEmpty ? words : words.filter { $0.contains(term) }
        List {
            Section {
                ForEach(matches, id: \.self) { word in
                    if let onChoose {
                        Button { onChoose(word) } label: { wordLabel(word) }
                            .accessibilityHint("Plays this word on the board")
                    } else {
                        wordLabel(word)
                    }
                }
                // Rows are opaque content on the glass sheet, so nothing behind the sheet shows through.
                .listRowBackground(Color(uiColor: .secondarySystemGroupedBackground))
            } header: {
                if fitsColors && term.isEmpty {
                    Text("\(matches.count.formatted()) \(matches.count == 1 ? "answer fits" : "answers fit") these colors")
                } else {
                    Text("\(matches.count.formatted()) \(matches.count == 1 ? "word" : "words")")
                }
            } footer: {
                if onChoose != nil, !matches.isEmpty {
                    Text("Tap a word to play it instead.")
                }
            }
        }
        .overlay {
            if matches.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Filter words")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
    }

    private func wordLabel(_ word: String) -> some View {
        HStack {
            Text(word.uppercased())
                .font(.body.weight(.bold))
                .tracking(2)
                .foregroundStyle(.primary)
            Spacer()
            if let frequency = session.frequency(of: word) {
                Text("\(frequency.perMillion.formatted()) per million")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SolverHelp: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Text("Play the word at the top in Wordle. Then paint the same five colors with the Gray, Yellow and Green keys at the bottom: the next tile is selected for you. Tap a tile to select it, and tap it again to change its color.")
                Text("The wide button under the keys counts the tiles left to paint and turns into Submit when the row is complete. The count under the word shows how many answers still fit.")
            } header: { Text("Each turn") }

            Section {
                ForEach(TileMark.allCases, id: \.self) { mark in
                    Label {
                        Text(mark == .correct ? "Green: right letter, right spot" :
                                mark == .misplaced ? "Yellow: in the word, wrong spot" : "Gray: not in the word")
                    } icon: {
                        Image(systemName: mark.symbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(mark.foreground)
                            .frame(width: 28, height: 28)
                            .background(mark.color(onCard: true))
                    }
                }
            } header: { Text("Colors") }

            Section {
                Text("Played something else? Tap the keyboard button at the bottom (or press ⌘K on a hardware keyboard) and type it: the letters fill the open row and the keyboard steps aside after the fifth. Colors you already painted stay. You can also pick the word from the possible answers.")
                Text("Undo removes the last submitted row. The options menu starts a new puzzle; finished puzzles stay in My plays.")
            } header: { Text("Changing course") }

            Section {
                Text("The solver treats every remaining answer as equally likely. It maximizes the chance of solving within six guesses, then minimizes the average number of guesses.")
                Text("Optimal means the strategy is proven. Provisional means a playable word while the exact search keeps checking. Estimated means a quick heuristic for very large word lists.")
            } header: { Text("How sure the solver is") }
        }
        .navigationTitle("How to use")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
    }
}
