import SwiftUI

struct CandidateSettings: View {
    let library: PuzzleLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CandidateRules
    @State private var interval: String
    @State private var minimum: String
    @State private var maximum: String
    @State private var error: String?

    init(library: PuzzleLibrary) {
        self.library = library
        let rules = library.session.rules
        _draft = State(initialValue: rules)
        _interval = State(initialValue: String(rules.interval))
        _minimum = State(initialValue: rules.minimumFrequency?.formatted(.number.grouping(.never)) ?? "")
        _maximum = State(initialValue: rules.maximumFrequency?.formatted(.number.grouping(.never)) ?? "")
    }

    private var parsedRules: CandidateRules? {
        var rules = draft
        if rules.recent != .any {
            guard let number = Int(interval), number > 0 else { return nil }
            rules.interval = number
        }
        func bound(_ text: String) -> Double? {
            try? Double(text, format: .number.grouping(.never), lenient: false)
        }
        rules.minimumFrequency = bound(minimum)
        rules.maximumFrequency = bound(maximum)
        guard minimum.isEmpty || rules.minimumFrequency != nil,
              maximum.isEmpty || rules.maximumFrequency != nil,
              (try? rules.validate()) != nil else { return nil }
        return rules
    }

    var body: some View {
        Form {
            Section {
                Picker("Word list", selection: $draft.dictionary) {
                    ForEach(WordDictionary.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
            } header: { Text("Dictionary") } footer: {
                Text(dictionaryExplanation)
            }

            Section {
                Toggle("Allow exploratory guesses", isOn: $draft.allowProbes)
            } header: { Text("Suggestions") } footer: {
                Text(draft.allowProbes
                     ? "The solver can suggest words that break earlier clues or fall outside your filters to test letters."
                     : "Every suggestion matches all submitted colors and your answer filters. You can still enter a different word you played.")
            }

            Section {
                Picker("Previous answers", selection: $draft.recent) {
                    Text("Any word").tag(RecentUse.any)
                    Text("Only used words").tag(RecentUse.only)
                    Text("Exclude used words").tag(RecentUse.exclude)
                }
                if draft.recent != .any {
                    HStack {
                        Text("Look back")
                        Spacer()
                        TextField("Count", text: $interval)
                            .multilineTextAlignment(.trailing).keyboardType(.numberPad)
                            .frame(maxWidth: 76).accessibilityLabel("Lookback count")
                        Picker("Unit", selection: $draft.unit) {
                            ForEach(LookbackUnit.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        .labelsHidden().fixedSize()
                    }
                }
            } header: { Text("Wordle history") } footer: {
                if draft.recent != .any {
                    let date = library.archive.activePlay?.startedAt ?? .now
                    let cutoff = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
                    Text("The window ends on \(DailyAnswer.dayKey(cutoff)), the day before this puzzle.")
                    if (library.history.entries.last?.date ?? "") < DailyAnswer.dayKey(cutoff) {
                        Text("History is incomplete for this window. Refresh the History tab for full coverage.")
                            .foregroundStyle(Theme.problem)
                    }
                }
            }

            Section {
                frequencyInput("Minimum", text: $minimum)
                frequencyInput("Maximum", text: $maximum)
            } header: { Text("Occurrences per million words") } footer: {
                Text("Bounds are inclusive. Leave either field empty for no limit. Zero includes words unseen in the subtitle corpus.")
            }

            Section {
                if let rules = parsedRules {
                    let count = library.session.candidateCount(for: rules, recentWords: library.recentWords(for: rules))
                    LabeledContent("Matching candidates", value: count.formatted())
                } else {
                    Text("Enter a positive lookback and a valid frequency range.").foregroundStyle(Theme.problem)
                }
                if let error {
                    Text(error).foregroundStyle(Theme.problem)
                }
                Button("Clear candidate filters") {
                    draft.recent = .any
                    draft.interval = 30
                    interval = "30"
                    draft.unit = .days
                    minimum = ""
                    maximum = ""
                    error = nil
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Candidate filters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply", role: .confirm) {
                    guard let rules = parsedRules else { return }
                    do {
                        try library.apply(rules)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
                .disabled(parsedRules == nil)
            }
        }
    }

    private func frequencyInput(_ label: String, text: Binding<String>) -> some View {
        HStack {
            Text(label)
            TextField("No limit", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel("\(label) occurrences per million")
        }
    }

    private var dictionaryExplanation: String {
        switch draft.dictionary {
        case .classic: "2,315 possible answers. You can enter any of the 12,972 accepted words."
        case .answersOnly: "Choose guesses and answers from the 2,315 classic solution words."
        case .allWords: "Every one of the 12,972 accepted guesses can also be an answer."
        }
    }
}
