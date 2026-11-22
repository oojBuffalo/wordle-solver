import SwiftUI

struct FeedbackEditor: View {
    let session: SolverSession
    let onSubmit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var word: String?
    @State private var input = ""
    @State private var marks: [TileMark?] = Array(repeating: nil, count: 5)
    @State private var selected = 0
    @State private var error: String?
    @Namespace private var underline
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(session: SolverSession, initialWord: String?, onSubmit: @escaping () -> Void) {
        self.session = session
        self.onSubmit = onSubmit
        _word = State(initialValue: initialWord)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let word {
                    colors(for: word)
                } else {
                    Text("Which word did you play in Wordle?")
                    TextField("Five-letter word", text: $input)
                        .font(.system(.title, design: .monospaced, weight: .medium))
                        .padding(12)
                        .background(Paper.surface, in: RoundedRectangle(cornerRadius: 5))
                        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Paper.line) }
                        .focused($editing)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .onSubmit { useCustomWord() }
                        .onChange(of: input) { _, _ in error = nil }
                    Button("Enter tile colors", action: useCustomWord).buttonStyle(PrimaryAction())
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.callout).foregroundStyle(Paper.accent)
                }
            }
            .padding(20)
            .frame(maxWidth: 530)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.background)
        .navigationTitle(word == nil ? "Custom guess" : "Tile feedback")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Cancel") { dismiss() } }
        }
        .onAppear { if word == nil { editing = true } }
        .sensoryFeedback(.selection, trigger: marks)
        .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
    }

    @ViewBuilder private func colors(for word: String) -> some View {
        let letters = word.uppercased().map(String.init)
        let matches = session.matching(word, marks: marks)
        Text("Choose each tile’s color as it appears in Wordle. Tap an earlier tile to change it.")
            .font(.body)
        HStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { index in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { selected = index }
                } label: {
                    VStack(spacing: 5) {
                        Tile(letter: letters[index], mark: marks[index], active: selected == index)
                            .frame(height: 56)
                        ZStack {
                            if selected == index {
                                Capsule().fill(Paper.accent)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                        .frame(height: 3)
                    }
                }
                .buttonStyle(Pressable())
                .accessibilityLabel("Tile \(index + 1), \(letters[index]), \(marks[index]?.label ?? "unmarked")")
                .accessibilityAddTraits(selected == index ? .isSelected : [])
            }
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Color for \(letters[selected]) · tile \(selected + 1)")
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 6) {
                ForEach(TileMark.allCases, id: \.self) { mark in
                    Button {
                        marks[selected] = mark
                        let next = (1...5).map { (selected + $0) % 5 }.first { marks[$0] == nil }
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { selected = next ?? min(selected + 1, 4) }
                        error = nil
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: mark.symbol).font(.headline).accessibilityHidden(true)
                            Text(mark.label).font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .foregroundStyle(mark.foreground)
                        .background(mark.color, in: RoundedRectangle(cornerRadius: 5))
                        .padding(3)
                        .overlay {
                            // Concentric ring: outer radius = inner radius + padding.
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Paper.ink, lineWidth: 2)
                                .opacity(marks[selected] == mark ? 1 : 0)
                        }
                    }
                    .buttonStyle(Pressable())
                    .accessibilityAddTraits(marks[selected] == mark ? .isSelected : [])
                }
            }
            .animation(.smooth(duration: 0.18), value: marks[selected])
            Button("Fill unmarked tiles with gray") {
                marks = marks.map { $0 ?? .absent }
                error = nil
            }
            .frame(minHeight: 44)
            .disabled(!marks.contains(nil))
        }
        Divider()
        NavigationLink {
            AnswerList(words: matches, title: "Matching answers", canChoose: false, session: session) { _ in EmptyView() }
        } label: {
            HStack {
                Text("Matching answers")
                Spacer()
                Text(matches.count.formatted()).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption)
            }
            .frame(minHeight: 44)
        }
        .font(.headline)
        if matches.isEmpty {
            Text("No candidate matches these colors. Check the tiles, adjust your filters, or undo a guess.")
                .font(.callout).foregroundStyle(Paper.accent)
        }
        Button("Apply feedback") {
            do {
                try session.submit(word, marks: marks)
                onSubmit()
            } catch { self.error = error.localizedDescription }
        }
        .buttonStyle(PrimaryAction())
        .disabled(marks.contains(nil) || matches.isEmpty)
    }

    private func useCustomWord() {
        let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            try session.validateGuess(cleaned)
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
                Text("Play the suggested guess in your Wordle puzzle, then choose Enter feedback. If you played a different word, choose Custom guess.")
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
                Text("Apply all five colors to get your next suggestion. Browse Possible answers to pick a word, or use the board’s menu to undo a guess or start over.")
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
