import Foundation

/// What you can say to a loose end.
public enum LooseEndAnswer: String, Hashable, Sendable, CaseIterable {
    case askAgent = "ask the agent"
    case openIssue = "open an issue"
    case dismiss

    public var label: String {
        switch self {
        case .askAgent: "Ask the agent"
        case .openIssue: "Open an issue"
        case .dismiss: "Dismiss"
        }
    }
}

/// The loose-ends helper's pane while you work through what is left: each one asks for an answer, the helper talks it
/// through with you, and when every one has an answer the pane offers to send what the agent should hear, and closes.
/// Pure state: the pane draws it, the app's commands change it.
public struct LooseEndsTalk: Sendable {
    public enum Stage: Hashable, Sendable {
        /// Going through them one by one.
        case talk
        /// The exact message the agent will read, with what is in it ticked.
        case review
    }

    public struct Line: Hashable, Sendable {
        public var fromYou: Bool
        public var text: String

        public init(fromYou: Bool, text: String) {
            self.fromYou = fromYou
            self.text = text
        }
    }

    public var items: [SideLooseEnd]
    public var answers: [String: LooseEndAnswer] = [:]
    public var cursor = 0
    public var stage = Stage.talk
    /// What the helper and you said: the helper's reading first, then each exchange.
    public var lines: [Line] = []
    /// In the review: the ones to ask the agent about that stay in the message. One left out stays open.
    public var included: Set<String> = []
    /// The helper is thinking, or could not be reached.
    public var working = false
    public var problem: String?

    public init(items: [SideLooseEnd]) { self.items = items }

    public var current: SideLooseEnd? { items.indices.contains(cursor) ? items[cursor] : nil }

    public func answer(of end: SideLooseEnd) -> LooseEndAnswer? { answers[end.id] }

    /// How many still wait for an answer.
    public var waiting: Int { items.count { answers[$0.id] == nil } }

    /// Every one has an answer: the pane may close.
    public var done: Bool { !items.isEmpty && waiting == 0 }

    /// The ones to ask the agent about.
    public var asks: [SideLooseEnd] { items.filter { answers[$0.id] == .askAgent } }

    /// Whether there is anything to send: closing goes through the review when there is.
    public var needsReview: Bool { !asks.isEmpty }

    public mutating func move(by step: Int) {
        guard !items.isEmpty else { return }
        cursor = min(max(cursor + step, 0), items.count - 1)
    }

    /// Answers the one under the cursor and goes on to the next that still waits (or stays on the last).
    public mutating func answer(_ answer: LooseEndAnswer) {
        guard let end = current else { return }
        answers[end.id] = answer
        advance()
    }

    /// Takes the answer back, to answer again.
    public mutating func undo() {
        guard let end = current else { return }
        answers[end.id] = nil
    }

    private mutating func advance() {
        let after = items.indices.filter { $0 > cursor && answers[items[$0].id] == nil }
        let before = items.indices.filter { $0 < cursor && answers[items[$0].id] == nil }
        if let next = after.first ?? before.first { cursor = next }
    }

    /// Done with the talk: the review when something is for the agent; nil when nothing is (the pane just closes).
    @discardableResult
    public mutating func review() -> Bool {
        guard done, needsReview else { return false }
        included = Set(asks.map(\.id))
        stage = .review
        return true
    }

    public mutating func back() { stage = .talk }

    public mutating func toggle(_ id: String) {
        guard answers[id] == .askAgent else { return }
        if included.contains(id) { included.remove(id) } else { included.insert(id) }
    }

    /// What closing does, for the answers given: the message, what is closed where, the ledger's decisions and the
    /// session's timeline line. Nothing in the review ticked leaves no message.
    public func finish(agent: String) -> LooseEndsFinish {
        LooseEndsFinish.make(items: items, answers: answers, included: included, agent: agent)
    }

    /// The message as it reads before it is sent (the review shows it).
    public func message(agent: String) -> Prompt? { finish(agent: agent).message }
}

/// The result of going through the loose ends.
public struct LooseEndsFinish: Sendable {
    public struct Closing: Sendable {
        public var end: SideLooseEnd
        public var state: LooseEndState
        public var answer: LooseEndAnswer
    }

    /// The one message to the agent's inbox; nil when none is for it.
    public var message: Prompt?
    public var closings: [Closing]
    /// Lines for the ledger's decisions.
    public var decisions: [String]
    /// The line in the session's timeline.
    public var timeline: String

    public static func make(
        items: [SideLooseEnd], answers: [String: LooseEndAnswer], included: Set<String>, agent: String
    ) -> LooseEndsFinish {
        var closings: [Closing] = []
        var decisions: [String] = []
        var asked: [SideLooseEnd] = []
        var issues = 0, dropped = 0
        for end in items {
            guard let answer = answers[end.id] else { continue }
            switch answer {
            case .askAgent:
                // One left out of the message stays as it was: not sent, so not done.
                guard included.contains(end.id) else { continue }
                asked.append(end)
                closings.append(.init(end: end, state: .tackled, answer: answer))
                decisions.append("Loose end handed to \(agent): \(end.line)")
            case .openIssue:
                issues += 1
                closings.append(.init(end: end, state: .tackled, answer: answer))
                decisions.append("Loose end moved to an issue: \(end.line)")
            case .dismiss:
                dropped += 1
                closings.append(.init(end: end, state: .dropped, answer: answer))
                decisions.append("Loose end dropped: \(end.line)")
            }
        }
        var parts: [String] = []
        if !asked.isEmpty { parts.append("\(asked.count) sent to \(agent)") }
        if issues > 0 { parts.append("\(issues) to an issue") }
        if dropped > 0 { parts.append("\(dropped) dropped") }
        let count = closings.count
        let timeline = count == 0
            ? "went through the loose ends with a helper: none settled"
            : "went through \(count) loose end\(count == 1 ? "" : "s") with a helper: " + parts.joined(separator: ", ")
        return LooseEndsFinish(
            message: asked.isEmpty ? nil : message(for: asked), closings: closings, decisions: decisions,
            timeline: timeline
        )
    }

    /// What the agent reads: the numbered loose ends it is asked to deal with. What somebody else wrote is fenced.
    static func message(for asked: [SideLooseEnd]) -> Prompt {
        var message: Prompt = "I went through what is left on this work with a helper. Please deal with "
        message += asked.count == 1 ? "this one:" : "these:"
        for (index, end) in asked.enumerated() {
            message += "\n(\(index + 1)) "
            if let said = end.said {
                message += "\(said)"
            } else {
                message += "\(owner: end.text)"
            }
            if let pull = end.pull, end.said != nil || !end.text.contains(pull) { message += " (\(owner: pull))" }
        }
        message += "\nThe rest of what was left is settled; leave it as it is."
        return message
    }
}

public extension SideLooseEnd {
    /// A line about it that holds only heed's words, safe to keep in the ledger: somebody else's text is named, not
    /// quoted.
    var line: String {
        if !text.isEmpty { return text }
        return "A review thread" + (pull.map { " on \($0)" } ?? "")
    }
}
