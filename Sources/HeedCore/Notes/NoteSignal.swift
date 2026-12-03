import Foundation

/// One thing you did that may be part of a pattern. Only your own actions are signals: what you answered, what you
/// said in a review, what you typed to an agent. Text other people wrote is never one, and the detector drops any
/// signal whose author is not you, so a note cannot be made from a stranger's words.
public struct NoteSignal: Hashable, Sendable {
    public enum Kind: String, Sendable, Codable {
        /// The same answer to the same kind of question an agent asked.
        case answer
        /// A convention you state in your own reviews.
        case review
        /// A prompt you type again and again.
        case prompt
    }

    public enum Author: Sendable { case you, other }

    public var kind: Kind
    public var author: Author
    public var repo: String
    public var session: String
    public var at: Date
    /// For an answer: the question as asked. Otherwise your words.
    public var subject: String
    /// For an answer: what you answered.
    public var answer: String

    public init(
        kind: Kind, author: Author, repo: String, session: String, at: Date, subject: String, answer: String = ""
    ) {
        self.kind = kind
        self.author = author
        self.repo = repo
        self.session = session
        self.at = at
        self.subject = subject
        self.answer = answer
    }

    /// Your answer to a question an agent asked.
    public static func answered(
        _ question: String, with answer: String, repo: String, session: String, at: Date
    ) -> NoteSignal {
        NoteSignal(
            kind: .answer, author: .you, repo: repo, session: session, at: at, subject: question, answer: answer
        )
    }

    /// A comment you wrote in a review of someone's pull request.
    public static func reviewed(_ comment: String, repo: String, session: String, at: Date) -> NoteSignal {
        NoteSignal(kind: .review, author: .you, repo: repo, session: session, at: at, subject: comment)
    }

    /// A prompt you typed to an agent.
    public static func prompted(_ prompt: String, repo: String, session: String, at: Date) -> NoteSignal {
        NoteSignal(kind: .prompt, author: .you, repo: repo, session: session, at: at, subject: prompt)
    }
}

/// How signals are compared: by the words that carry meaning, so a retyped prompt or a re-worded comment matches.
enum NoteWords {
    static let stop: Set<String> = [
        "a", "an", "the", "and", "or", "but", "to", "of", "in", "on", "for", "with", "is", "are", "be", "it", "this",
        "that", "these", "those", "do", "does", "did", "we", "you", "i", "me", "my", "our", "your", "please", "can",
        "could", "should", "would", "will", "so", "as", "at", "by", "from", "if", "then", "there", "here", "just",
        "also", "not", "no", "yes", "too", "have", "has", "had", "was", "were", "been", "let", "lets", "now", "what",
        "which", "how", "why", "when", "any", "all", "some", "up", "out", "over",
    ]

    /// Lowercase words of letters and digits, without filler, lightly stemmed, deduplicated and sorted.
    static func tokens(_ text: String) -> [String] {
        var seen: Set<String> = []
        for raw in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            var word = String(raw)
            guard word.count > 1, !stop.contains(word) else { continue }
            if word.count > 4, word.hasSuffix("ing") { word.removeLast(3) } else if word.count > 3, word.hasSuffix("s"),
                                                                                    !word.hasSuffix("ss")
            {
                word.removeLast()
            }
            seen.insert(word)
        }
        return seen.sorted()
    }

    static func similarity(_ lhs: [String], _ rhs: [String]) -> Double {
        let (a, b) = (Set(lhs), Set(rhs))
        let union = a.union(b).count
        return union == 0 ? 0 : Double(a.intersection(b).count) / Double(union)
    }

    /// An answer compared exactly, but not by case, spacing or end punctuation.
    static func normalised(_ answer: String) -> String {
        answer.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!, "))
    }

    /// One line, capped, with no control characters: what a note says.
    static func line(_ text: String, limit: Int = 200) -> String {
        let flat = text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : Character($0) }
        let joined = String(flat).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return joined.count > limit ? String(joined.prefix(limit - 1)) + "…" : joined
    }
}
