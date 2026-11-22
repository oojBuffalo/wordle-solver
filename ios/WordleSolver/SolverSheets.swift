import SwiftUI

struct FeedbackEditor: View {
    let session: SolverSession
    let initialWord: String?
    private let wasPrefilled: Bool
    let onSubmit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var editing: Bool
    @State private var word: String?
    @State private var input = ""
    @State private var lastCustomWord: String?
    @State private var marks: [TileMark?]
    @State private var selected = 0
    @State private var error: String?

    init(session: SolverSession, initialWord: String?, initialMarks: [TileMark]? = nil,
         onSubmit: @escaping () -> Void) {
        self.session = session
        self.initialWord = initialWord
        self.wasPrefilled = initialMarks != nil
        self.onSubmit = onSubmit
        _word = State(initialValue: initialWord)
        _marks = State(initialValue: initialMarks?.map(Optional.some) ?? Array(repeating: nil, count: 5))
    }

    var body: some View {
        Group {
            if let word {
                let matches = session.matching(word, marks: marks)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        colors(for: word)
                        if matches.isEmpty {
                            Label("No answer matches these colors. Check the tiles and try again.", systemImage: "exclamationmark.circle")
                                .font(.callout)
                                .foregroundStyle(Paper.accent)
                        } else if !marks.contains(nil) {
                            matchPreview(matches)
                        }
                        errorMessage
                    }
                    .padding(20)
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Button("Save guess") {
                        do {
                            try session.submit(word, marks: marks)
                            onSubmit()
                        } catch { self.error = error.localizedDescription }
                    }
                    .buttonStyle(PrimaryAction())
                    .disabled(marks.contains(nil) || matches.isEmpty)
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Paper.background)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Which word did you play?")
                            .font(.system(.title2, design: .serif, weight: .semibold))
                            .accessibilityAddTraits(.isHeader)
                        TextField("Five-letter word", text: $input)
                            .font(.system(.title2, design: .monospaced, weight: .medium))
                            .padding(12)
                            .background(Paper.surface, in: RoundedRectangle(cornerRadius: 10))
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Paper.line) }
                            .focused($editing)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .onSubmit { useCustomWord() }
                            .onChange(of: input) { error = nil }
                            .onAppear { editing = true }
                        errorMessage
                        Button("Continue", action: useCustomWord).buttonStyle(PrimaryAction())
                    }
                    .padding(20)
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.background)
        .navigationTitle(word == nil ? "Custom guess" : "Tile colors")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Cancel") { dismiss() } }
        }
        .sensoryFeedback(.selection, trigger: marks)
        .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
    }

    private func colors(for word: String) -> some View {
        let letters = word.uppercased().map(String.init)
        let complete = !marks.contains(nil)

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(wasPrefilled ? "Check your tile colors" : "Match your Wordle tiles")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(complete ? "Tap any tile to change its color." : "Pick a color and the selection moves to the next tile.")
                    .font(.callout)
                    .foregroundStyle(Paper.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { index in
                        Button {
                            selectTile(index)
                        } label: {
                            VStack(spacing: 5) {
                                Tile(letter: letters[index], mark: marks[index], active: selected == index)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 3)
                                            .strokeBorder(Paper.ink, lineWidth: selected == index ? 2 : 0)
                                    }
                                Capsule()
                                    .fill(selected == index ? Paper.accent : .clear)
                                    .frame(width: 14, height: 3)
                            }
                            .frame(maxWidth: 62)
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(Pressable())
                        .accessibilityLabel("Tile \(index + 1), \(letters[index])")
                        .accessibilityValue(marks[index]?.colorName ?? "No color")
                        .accessibilityAddTraits(selected == index ? .isSelected : [])
                    }
                }
                Text("Color for \(letters[selected]), tile \(selected + 1) of 5")
                    .font(.subheadline.weight(.semibold))

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        ForEach(TileMark.allCases, id: \.self) { markButton($0) }
                    }
                    VStack(spacing: 8) {
                        ForEach(TileMark.allCases, id: \.self) { markButton($0) }
                    }
                }

                if !complete {
                    Button(marks.allSatisfy { $0 == nil } ? "Set all gray" : "Fill the rest gray") {
                        marks = marks.map { $0 ?? .absent }
                        error = nil
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Paper.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Paper.line) }

            if initialWord == nil {
                Button("Change word", systemImage: "pencil") {
                    self.word = nil
                    error = nil
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
        }
    }

    private var errorMessage: some View {
        Group {
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(Paper.accent)
            }
        }
    }

    private func markButton(_ mark: TileMark) -> some View {
        Button {
            marks[selected] = mark
            if let next = (1..<5).map({ (selected + $0) % 5 }).first(where: { marks[$0] == nil }) {
                selectTile(next)
            } else if selected < 4 {
                selectTile(selected + 1)
            }
            error = nil
        } label: {
            Label(mark.colorName, systemImage: mark.symbol)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(mark.foreground)
                .background(mark.color, in: RoundedRectangle(cornerRadius: 8))
                .padding(2)
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Paper.ink, lineWidth: marks[selected] == mark ? 2 : 0)
                }
        }
        .buttonStyle(Pressable())
        .accessibilityLabel("\(mark.colorName), \(mark.label)")
        .accessibilityAddTraits(marks[selected] == mark ? .isSelected : [])
    }

    private func matchPreview(_ matches: [String]) -> some View {
        NavigationLink {
            AnswerList(words: matches, title: "Matching answers", canChoose: false, session: session) { _ in EmptyView() }
        } label: {
            HStack(spacing: 8) {
                Text("\(matches.count.formatted()) \(matches.count == 1 ? "possible answer" : "possible answers") after this guess")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(Pressable())
    }

    private func selectTile(_ index: Int) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { selected = index }
    }

    private func useCustomWord() {
        let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            try session.validateGuess(cleaned)
            if lastCustomWord != cleaned {
                marks = Array(repeating: nil, count: 5)
                selected = 0
            }
            lastCustomWord = cleaned
            editing = false
            error = nil
            word = cleaned
        } catch { self.error = error.localizedDescription }
    }
}

struct AnswerList<Destination: View>: View {
    let words: [String]
    let title: String
    let canChoose: Bool
    let session: SolverSession
    @ViewBuilder let destination: (String) -> Destination
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = term.isEmpty ? words : words.filter { $0.contains(term) }
        List {
            Section {
                ForEach(matches, id: \.self) { word in
                    if canChoose {
                        NavigationLink { destination(word) } label: { wordLabel(word) }
                    } else {
                        wordLabel(word)
                    }
                }
                .listRowBackground(Paper.surface)
            } header: {
                Text("\(matches.count.formatted()) \(matches.count == 1 ? "word" : "words")")
            }
        }
        .overlay {
            if matches.isEmpty {
                ContentUnavailableView("No matching words", systemImage: "magnifyingglass")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Paper.background)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Filter words")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle(title)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }

    private func wordLabel(_ word: String) -> some View {
        HStack {
            Text(word.uppercased()).font(.system(.body, design: .monospaced, weight: .semibold))
                .tracking(1.0).foregroundStyle(Paper.ink)
            Spacer()
            if let frequency = session.frequency(of: word) {
                Text("\(frequency.perMillion.formatted()) / M")
                    .font(.caption.monospacedDigit()).foregroundStyle(Paper.secondary)
                    .accessibilityLabel("\(frequency.perMillion.formatted()) occurrences per million")
            }
        }
    }
}

struct SolverHelp: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Play alongside Wordle").font(.system(.title2, design: .serif, weight: .semibold))
                Text("Play the suggested guess in your Wordle puzzle, then choose Enter tile colors. If you played a different word, choose Different word.")
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(TileMark.allCases, id: \.self) { mark in
                        HStack(spacing: 12) {
                            Image(systemName: mark.symbol).font(.caption.bold())
                                .frame(width: 30, height: 30).foregroundStyle(mark.foreground)
                                .background(mark.color, in: RoundedRectangle(cornerRadius: 3))
                            Text(mark == .correct ? "Green · correct position" :
                                    mark == .misplaced ? "Yellow · different position" : "Gray · no remaining match")
                        }
                    }
                }
                Text("Match all five colors and save the guess to get your next suggestion. Browse Possible answers to pick a word, or use the board’s menu to undo a guess or start over.")
                Divider()
                Text("Reading the strategy").font(.system(.title2, design: .serif, weight: .semibold))
                Text("The solver treats the remaining candidates as equally likely. Its exact search maximizes your chance of solving in six turns, then minimizes the average guesses used. Average and maximum both count from the suggested guess.")
                Text("Optimal means the strategy is proven. A provisional guess is ready to play while the exact search continues. Larger dictionaries may use a heuristic suggestion.")
            }
            .padding(20)
            .frame(maxWidth: 530)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.background)
        .navigationTitle("How to use")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}
