import SwiftUI

struct DictionaryView: View {
    let library: PuzzleLibrary
    @State private var query = ""
    @State private var alphabetical = false
    @State private var showSettings = false
    @State private var frequencyOrder: [String] = []

    var body: some View {
        let session = library.session
        let words = alphabetical ? session.browseWords : frequencyOrder
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = term.isEmpty ? words : words.filter { $0.contains(term) }
        List {
            Section {
                Button { showSettings = true } label: {
                    LabeledContent("Word list") { Text(session.rules.dictionary.title) }
                }
                Picker("Sort by", selection: $alphabetical) {
                    Text("Frequency").tag(false)
                    Text("Alphabetical").tag(true)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("These answers match your filters before any guesses. Tap the count on the board to include your colors.")
                    Text("Frequency is occurrences per million words. Coverage is the percentage of subtitle titles containing the lowercase word.")
                }
            }

            Section {
                ForEach(matches, id: \.self) { word in
                    frequencyRow(word)
                }
                if matches.isEmpty { Text("No matching words").foregroundStyle(.secondary) }
            } header: { Text("\(matches.count.formatted()) words") }
        }
        .navigationTitle("Dictionary")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { frequencySource } label: {
                    Label("Frequency source", systemImage: "info")
                }
            }
        }
        .searchable(text: $query, prompt: "Find a word")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .onChange(of: session.browseWords, initial: true) {
            sortByFrequency()
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack { CandidateSettings(library: library) }.presentationDetents([.large])
        }
    }

    private func sortByFrequency() {
        let session = library.session
        let scores: [(word: String, value: Double)] = session.browseWords.map {
            ($0, session.frequency(of: $0)?.perMillion ?? 0)
        }
        frequencyOrder = scores.sorted { first, second in
            if first.value == second.value { return first.word < second.word }
            return first.value > second.value
        }.map(\.word)
    }

    private func frequencyRow(_ word: String) -> some View {
        HStack {
            Text(word.uppercased())
                .font(.body.weight(.bold)).tracking(2)
            Spacer()
            if let metric = library.session.frequency(of: word) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(metric.perMillion.formatted()) / M").font(.subheadline.monospacedDigit())
                    Text("\(metric.titlePercent.formatted())% coverage")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(metric.perMillion.formatted()) occurrences per million, \(metric.titlePercent.formatted()) percent title coverage")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var frequencySource: some View {
        List {
            Section("SUBTLEX-US") {
                Text("Marc Brysbaert and Boris New (2009) measured English usage in film and television subtitles. This dictionary uses their counts across all capitalization variants for occurrences per million, and lowercase title counts for coverage.")
                Link("Research paper", destination: URL(string: "https://doi.org/10.3758/BRM.41.4.977")!)
                Link("Dataset and CC BY-SA notice", destination: URL(string: "https://openlexicon.fr/datasets-info/SUBTLEX-US/README-SUBTLEXus.html")!)
            }
        }
        .navigationTitle("Frequency source")
    }
}
