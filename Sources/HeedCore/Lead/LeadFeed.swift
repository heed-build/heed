import Foundation

/// A question the lead asked the owner, with the answers it offered and the one chosen.
public struct LeadQuestion: Hashable, Sendable {
    public var id: Int
    public var text: String
    public var options: [String]
    public var answer: String?

    public init(id: Int, text: String, options: [String], answer: String? = nil) {
        self.id = id
        self.text = text
        self.options = options
        self.answer = answer
    }
}

/// One thing on the Lead page, in order (L0 spike: bubbles, event lines, question cards, status cards).
public enum LeadItem: Hashable, Sendable {
    /// What the owner typed (or what a tap on a card said for them).
    case user(String)
    /// The lead's words, one bubble per turn.
    case agent(String)
    /// A quiet line: a tool read, a note, a respawn.
    case line(String)
    case question(LeadQuestion)
    case status(since: String, next: String)
}

/// The Lead page's items. Pure: `LeadSession` applies what happens to it, a view draws it.
public struct LeadFeed: Equatable, Sendable {
    public private(set) var items: [LeadItem] = []
    /// Whether the last item is an agent bubble still growing (the turn that wrote it is running).
    private var growing = false
    private var nextQuestion = 1

    public init() {}

    public mutating func user(_ text: String) {
        growing = false
        items.append(.user(text))
    }

    /// A chunk of the lead's message: it extends the bubble of the running turn.
    public mutating func agent(_ chunk: String) {
        guard !chunk.isEmpty else { return }
        if growing, case let .agent(text)? = items.last {
            items[items.count - 1] = .agent(text + chunk)
        } else {
            items.append(.agent(chunk))
            growing = true
        }
    }

    public mutating func line(_ text: String) {
        growing = false
        items.append(.line(text))
    }

    public mutating func status(since: String, next: String) {
        growing = false
        items.append(.status(since: since, next: next))
    }

    /// A tool call ended the bubble: what the lead says next is a new one.
    public mutating func endBubble() { growing = false }

    @discardableResult
    public mutating func ask(_ text: String, options: [String]) -> LeadQuestion {
        growing = false
        let question = LeadQuestion(id: nextQuestion, text: text, options: options)
        nextQuestion += 1
        items.append(.question(question))
        return question
    }

    /// Records the owner's answer on the card; false when there is no open question `id`.
    @discardableResult
    public mutating func answer(_ id: Int, with answer: String) -> Bool {
        for (index, item) in items.enumerated() {
            if case var .question(question) = item, question.id == id, question.answer == nil {
                question.answer = answer
                items[index] = .question(question)
                return true
            }
        }
        return false
    }

    public var openQuestions: [LeadQuestion] {
        items.compactMap { if case let .question(question) = $0, question.answer == nil { question } else { nil } }
    }

    /// The last `count` items as text, for the prompt of a respawned lead.
    /// Every question with its answer first (they are the owner's decisions, and must outlive the window), then the
    /// last `count` items.
    public func digest(last count: Int = 12) -> String {
        let decisions = items.compactMap { item -> String? in
            guard case let .question(question) = item else { return nil }
            return "- #\(question.id) \"\(question.text)\": " + (question.answer.map { "the owner answered \"\($0)\"" }
                ?? "not answered yet")
        }
        let head = decisions.isEmpty ? "" : "Questions you asked, and what the owner decided:\n"
            + decisions.joined(separator: "\n") + "\n\nThe last of the chat:\n"
        return head + items.suffix(count).map { item -> String in
            switch item {
            case let .user(text): "owner: \(text)"
            case let .agent(text): "you: \(text)"
            case let .line(text): "(\(text))"
            case let .question(question):
                "you asked #\(question.id) \"\(question.text)\" " + (question.answer.map { "-> owner answered: \($0)" }
                    ?? "-> still waiting for the owner")
            case let .status(since, next): "you reported: since \(since); next \(next)"
            }
        }.joined(separator: "\n")
    }
}
