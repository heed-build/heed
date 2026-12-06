import Foundation

/// A question the lead asked, with the answers it offered. `id` is its steering row's number: the row is the source
/// of truth, so Needs you, the header chip and this card agree (`LeadFeed.reconcile`).
public struct LeadQuestion: Hashable, Sendable, Codable {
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

/// A change the lead proposed, with heed's numbers, waiting on the owner's chips.
public struct LeadProposal: Hashable, Sendable, Codable, Identifiable {
    public enum State: String, Hashable, Sendable, Codable {
        case pending, confirmed, dismissed, failed
    }

    public var id: Int
    public var change: LeadChange
    public var why: String
    public var preview: ImpactPreview
    public var state: State
    /// Why it did not apply, when it failed.
    public var note: String?

    public init(
        id: Int, change: LeadChange, why: String, preview: ImpactPreview, state: State = .pending, note: String? = nil
    ) {
        self.id = id
        self.change = change
        self.why = why
        self.preview = preview
        self.state = state
        self.note = note
    }
}

/// One thing on the Lead page, in order.
public enum LeadItem: Hashable, Sendable, Codable {
    /// What the owner typed.
    case user(String)
    /// The lead's words, one bubble per turn.
    case agent(String)
    /// A quiet line: what was read, a note, a worker started, a respawn.
    case line(String)
    case question(LeadQuestion)
    /// A status card: the lead's words and heed's deltas.
    case status(since: String, next: String, deltas: [String])
    case proposal(LeadProposal)
    /// A permission a worker asked, on the owner's approvals (`ApprovalQueue` is the source of truth).
    case approval(id: String, text: String, state: String)
}

/// The Lead page's items. Pure: `LeadSession` applies what happens to it, a view draws it, `LeadFeedStore` keeps it.
public struct LeadFeed: Equatable, Sendable, Codable {
    public private(set) var items: [LeadItem] = []
    /// The newest steering row shown as an event line: rows are never shown twice.
    public private(set) var eventHigh: Int64 = 0
    /// The last pulse a status card showed: the next report is judged against it.
    public private(set) var lastPulse: LeadPulse?
    /// Whether the last item is an agent bubble still growing (the turn that wrote it is running).
    private var growing = false
    /// Whether the last item is a "read N files" line still growing.
    private var reads = 0
    private var nextProposal = 1

    public init() {}

    private enum CodingKeys: String, CodingKey { case items, eventHigh, lastPulse, nextProposal }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        items = try values.decode([LeadItem].self, forKey: .items)
        eventHigh = try values.decodeIfPresent(Int64.self, forKey: .eventHigh) ?? 0
        lastPulse = try values.decodeIfPresent(LeadPulse.self, forKey: .lastPulse)
        nextProposal = try values.decodeIfPresent(Int.self, forKey: .nextProposal) ?? 1
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(items, forKey: .items)
        try values.encode(eventHigh, forKey: .eventHigh)
        try values.encodeIfPresent(lastPulse, forKey: .lastPulse)
        try values.encode(nextProposal, forKey: .nextProposal)
    }

    private mutating func append(_ item: LeadItem) {
        growing = false
        reads = 0
        items.append(item)
    }

    public mutating func user(_ text: String) { append(.user(text)) }

    /// A chunk of the lead's message: it extends the bubble of the running turn.
    public mutating func agent(_ chunk: String) {
        guard !chunk.isEmpty else { return }
        if growing, case let .agent(text)? = items.last {
            items[items.count - 1] = .agent(text + chunk)
        } else {
            append(.agent(chunk))
            growing = true
        }
    }

    public mutating func line(_ text: String) { append(.line(text)) }

    /// An ordinary read or search the lead made: they collapse into one quiet "read 3 files" line.
    public mutating func read() {
        if reads > 0, case .line? = items.last {
            reads += 1
            items[items.count - 1] = .line("read \(reads) files")
        } else {
            append(.line("read 1 file"))
            reads = 1
        }
    }

    /// A tool call ended the bubble: what the lead says next is a new one.
    public mutating func endBubble() { growing = false }

    /// A status card, unless it changes nothing: the numbers decide, not the lead. Returns whether it was shown.
    @discardableResult
    public mutating func report(since: String, next: String, pulse: LeadPulse?) -> Bool {
        var deltas: [String] = []
        if let pulse {
            deltas = LeadPulse.deltas(from: lastPulse, to: pulse)
            guard !deltas.isEmpty else { return false }
            lastPulse = pulse
        }
        append(.status(since: since, next: next, deltas: deltas))
        return true
    }

    /// A question the app recorded as steering row `row`.
    public mutating func ask(row: Int, _ text: String, options: [String]) {
        guard !items.contains(where: { if case let .question(q) = $0 { q.id == row } else { false } }) else { return }
        append(.question(LeadQuestion(id: row, text: text, options: options)))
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

    /// Brings the cards in line with the steering rows (an answer given in Needs you shows here too). Returns the
    /// questions answered since, so the lead can be told.
    @discardableResult
    public mutating func reconcile(answers: [Int: String]) -> [LeadQuestion] {
        var told: [LeadQuestion] = []
        for (index, item) in items.enumerated() {
            if case var .question(question) = item, question.answer == nil, let answer = answers[question.id] {
                question.answer = answer
                items[index] = .question(question)
                told.append(question)
            }
        }
        return told
    }

    /// Event lines from the steering log (`LeadEvents`), each row once.
    public mutating func events(_ lines: [(row: Int64, text: String)]) {
        for entry in lines where entry.row > eventHigh {
            append(.line(entry.text))
            eventHigh = max(eventHigh, entry.row)
        }
    }

    /// Marks the newest row seen without showing it (rows from before the page opened).
    public mutating func skipEvents(through row: Int64) { eventHigh = max(eventHigh, row) }

    // MARK: Proposals

    /// A proposal waiting for the owner, with heed's preview. Returns its id.
    @discardableResult
    public mutating func propose(_ change: LeadChange, why: String, preview: ImpactPreview) -> Int {
        let id = nextProposal
        nextProposal += 1
        append(.proposal(LeadProposal(id: id, change: change, why: why, preview: preview)))
        return id
    }

    public func proposal(_ id: Int) -> LeadProposal? {
        for case let .proposal(proposal) in items where proposal.id == id {
            return proposal
        }
        return nil
    }

    @discardableResult
    public mutating func settle(_ id: Int, _ state: LeadProposal.State, note: String? = nil) -> Bool {
        for (index, item) in items.enumerated() {
            if case var .proposal(proposal) = item, proposal.id == id, proposal.state == .pending {
                proposal.state = state
                proposal.note = note
                items[index] = .proposal(proposal)
                return true
            }
        }
        return false
    }

    // MARK: Approvals

    public mutating func approval(id: String, text: String, state: String = "waiting") {
        for (index, item) in items.enumerated() {
            if case let .approval(known, _, _) = item, known == id {
                items[index] = .approval(id: id, text: text, state: state)
                return
            }
        }
        append(.approval(id: id, text: text, state: state))
    }

    public var openQuestions: [LeadQuestion] {
        items.compactMap { if case let .question(question) = $0, question.answer == nil { question } else { nil } }
    }

    public var pendingProposals: [LeadProposal] {
        items.compactMap { if case let .proposal(proposal) = $0, proposal.state == .pending { proposal } else { nil } }
    }

    /// Every question with its answer first (they are the owner's decisions, and must outlive the window), then the
    /// last `count` items.
    public func digest(last count: Int = 12) -> String {
        let decisions = items.compactMap { item -> String? in
            switch item {
            case let .question(question):
                return "- #\(question.id) \"\(question.text)\": "
                    + (question.answer.map { "the owner answered \"\($0)\"" } ?? "not answered yet")
            case let .proposal(proposal) where proposal.state != .pending:
                return "- proposal \"\(proposal.change.line)\": the owner \(proposal.state.rawValue)"
            default:
                return nil
            }
        }
        let head = decisions.isEmpty ? "" : "What you asked and proposed, and what the owner decided:\n"
            + decisions.joined(separator: "\n") + "\n\nThe last of the chat:\n"
        return head + items.suffix(count).map { item -> String in
            switch item {
            case let .user(text): "owner: \(text)"
            case let .agent(text): "you: \(text)"
            case let .line(text): "(\(text))"
            case let .question(question):
                "you asked #\(question.id) \"\(question.text)\" " + (question.answer.map { "-> owner answered: \($0)" }
                    ?? "-> still waiting for the owner")
            case let .status(since, next, _): "you reported: since \(since); next \(next)"
            case let .proposal(proposal): "you proposed \"\(proposal.change.line)\" (\(proposal.state.rawValue))"
            case let .approval(_, text, state): "(\(text): \(state))"
            }
        }.joined(separator: "\n")
    }
}

/// A feed kept on disk per swarm, so the page opens at once and survives a restart.
public struct LeadFeedStore: Sendable {
    public var url: URL

    public init(url: URL) { self.url = url }

    public func load() -> LeadFeed? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LeadFeed.self, from: data)
    }

    public func save(_ feed: LeadFeed) {
        guard let data = try? JSONEncoder().encode(feed) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
    }
}
