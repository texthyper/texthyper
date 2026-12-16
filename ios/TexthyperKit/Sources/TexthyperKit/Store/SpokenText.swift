import Foundation
import NaturalLanguage

/// A paragraph made ready for an English voice: without words in other
/// scripts, which it would spell out letter by letter, and cut into passages
/// short enough to synthesize one at a time.
public enum SpokenText {
    private static let passageLength = 200
    private static let longestSentence = 350

    /// `soon` keeps every sentence apart, so the first sound is there sooner.
    public static func passages(in paragraph: String, soon: Bool = false) -> [String] {
        let text = latinOnly(paragraph)
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return [] }
        var passages: [String] = []
        for piece in sentences(in: text).flatMap(clauses) {
            if !soon, let last = passages.last, last.count + piece.count < passageLength {
                passages[passages.count - 1] = last + " " + piece
            } else {
                passages.append(piece)
            }
        }
        return passages
    }

    /// Drops words in other scripts, and the brackets they leave empty. A
    /// single letter stays: it's a symbol, like π.
    static func latinOnly(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: #"[[\p{L}\p{M}]--\p{Latin}--\p{Inherited}]{2,}[\p{M}]*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[(\[][\s\p{P}]*[)\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #" ([,.;:!?])(?=[\s)\]]|$)"#, with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex ..< text.endIndex)
            .map { text[$0].trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// A very long sentence, cut where a reader would breathe.
    private static func clauses(of sentence: String) -> [String] {
        guard sentence.count > longestSentence else { return [sentence] }
        let middle = sentence.index(sentence.startIndex, offsetBy: sentence.count / 2)
        let breaks = [#"[;:—] ?"#, #", "#, #" "#].lazy.map { pattern in
            sentence.ranges(of: try! Regex(pattern))
                .filter { $0.lowerBound > sentence.startIndex && $0.upperBound < sentence.endIndex }
                .min { abs(sentence.distance(from: middle, to: $0.lowerBound)) < abs(sentence.distance(from: middle, to: $1.lowerBound)) }
        }
        guard let cut = breaks.compactMap(\.self).first else { return [sentence] }
        return [sentence[..<cut.upperBound], sentence[cut.upperBound...]]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .flatMap(clauses)
    }
}
