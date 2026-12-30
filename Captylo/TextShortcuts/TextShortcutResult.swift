import Foundation

/// Turns the AI's answer into the text that replaces the selection, or refuses it. Pure rules.
enum TextShortcutResult: Equatable, Sendable {
    case replace(String)
    /// The answer is the selection as it was.
    case unchanged
    /// "Oczyść tekst" got another text back (an answer to the message, a rewrite).
    case tooDifferent

    static func judge(original: String, answer: String, onlyFixesMistakes: Bool) -> TextShortcutResult {
        var text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if onlyFixesMistakes {
            text = plainCharacters(of: text, like: original)
            guard similarity(original, text) >= minimumSimilarity(for: original) else { return .tooDifferent }
        }
        let edges = edges(of: original)
        let result = edges.leading + text + edges.trailing
        return result == original ? .unchanged : .replace(result)
    }

    /// The whitespace around the selection (a selected line ends with a newline, Word selects a
    /// word with its space); models trim it.
    static func edges(of text: String) -> (leading: String, trailing: String) {
        let leading = String(text.prefix(while: \.isWhitespace))
        guard leading.count < text.count else { return (leading, "") }
        return (leading, String(text.reversed().prefix(while: \.isWhitespace).reversed()))
    }

    /// Typographic characters some models put in on their own: no-break spaces and long dashes
    /// go back to what the author types, unless the original has them.
    static func plainCharacters(of text: String, like original: String) -> String {
        var result = text
        for (typographic, plain) in [("\u{00A0}", " "), ("\u{202F}", " "), ("\u{2013}", "-"), ("\u{2014}", "-")]
        where !original.contains(typographic) {
            result = result.replacingOccurrences(of: typographic, with: plain)
        }
        return result
    }

    // MARK: Similarity

    /// One fixed letter changes a big part of a short word, so short selections get more room.
    static func minimumSimilarity(for original: String) -> Double {
        letters(of: original).count < 20 ? 0.35 : 0.6
    }

    /// 0...1: the share of letter pairs the two texts have in common (Dice), ignoring case,
    /// diacritics, spaces and punctuation, which are what a cleanup changes. Fixed texts score
    /// above 0.85, an answer to the message near 0.
    static func similarity(_ first: String, _ second: String) -> Double {
        let a = letters(of: first), b = letters(of: second)
        if a == b { return 1 }
        let pairsA = pairs(a), pairsB = pairs(b)
        let total = pairsA.values.reduce(0, +) + pairsB.values.reduce(0, +)
        guard total > 0 else { return 0 }
        let common = pairsA.reduce(0) { $0 + min($1.value, pairsB[$1.key] ?? 0) }
        return Double(2 * common) / Double(total)
    }

    private static func letters(of text: String) -> [Character] {
        // "ł" has no decomposed form, so the folding leaves it as it is.
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
            .filter { $0.isLetter || $0.isNumber }
            .map { $0 }
    }

    private static func pairs(_ letters: [Character]) -> [String: Int] {
        zip(letters, letters.dropFirst()).reduce(into: [:]) { counts, pair in
            counts[String([pair.0, pair.1]), default: 0] += 1
        }
    }
}
