import Foundation

/// The word being typed into the open row: ASCII letters only, uppercase, at most five,
/// edited from the end like the row itself.
struct WordDraft: Equatable {
    /// Typed letters, uppercase.
    private(set) var letters: [Character] = []
    /// A word already in the row, shown dimmed until the first key: a letter replaces it,
    /// Delete keeps all but its last letter.
    private(set) var placeholder: [Character] = []

    init(replacing word: String? = nil) {
        placeholder = word.map { Array($0.uppercased()) } ?? []
    }

    var isPristine: Bool { !placeholder.isEmpty }
    var isComplete: Bool { letters.count == 5 }
    var left: Int { 5 - letters.count }
    var word: String { String(letters).lowercased() }
    /// The slot the next letter fills; nil once five letters are in.
    var caret: Int? { isPristine ? 0 : isComplete ? nil : letters.count }
    /// Five tile letters, "" for an empty slot.
    var slots: [String] {
        let shown = isPristine ? placeholder : letters
        return (0..<5).map { $0 < shown.count ? String(shown[$0]) : "" }
    }

    /// Appends the ASCII letters in `text` (any case) up to five; everything else is dropped,
    /// so pasted or dictated text ("Crane.") lands as CRANE. Returns whether the draft changed.
    @discardableResult mutating func insert(_ text: String) -> Bool {
        let incoming = Array(text.filter { $0.isASCII && $0.isLetter }.uppercased())
        guard !incoming.isEmpty, isPristine || !isComplete else { return false }
        if isPristine { placeholder = []; letters = [] }
        letters.append(contentsOf: incoming.prefix(5 - letters.count))
        return true
    }

    /// Removes the last letter. On a pristine word it keeps all but the last letter (CRANE → CRAN).
    @discardableResult mutating func deleteBackward() -> Bool {
        if isPristine {
            letters = Array(placeholder.dropLast())
            placeholder = []
            return true
        }
        return letters.popLast() != nil
    }
}

extension SolverSession {
    /// Why the board can't take `word`, in the player's terms; nil when it is a legal guess now.
    /// "Classic answers only" names itself when the word is real but outside that list.
    func entryProblem(_ word: String) -> String? {
        guard !finished, (try? validateGuess(word)) == nil else { return nil }
        if rules.dictionary == .answersOnly, frequency(of: word) != nil { return "Not in Classic answers only" }
        return "Not an accepted word"
    }
}
