import Foundation

// What Browse's reads share: when they are written, why they are not, and why one failed.

/// `[browse] reads`: when a read is written.
public enum AttentionSummaryMode: String, CaseIterable, Hashable, Sendable {
    /// Ahead of time for the rows in view (within the daily cap), and on open for the rest.
    case ahead
    /// Only when you open a thread in the reader.
    case open
    /// None.
    case off
}

/// When you have seen a thread up to, counting what you wrote yourself.
public enum ThreadSeen {
    /// Whether the viewer wrote it.
    public static func isMine(_ comment: ThreadComment, viewer: String?) -> Bool {
        guard let viewer, !viewer.isEmpty, let login = comment.author?.login else { return false }
        return login.lowercased() == viewer.lowercased()
    }

    /// When you last looked at the thread in the reader, or when you last commented in it if that is later: writing
    /// a comment means you saw the thread up to it, so neither your own comments nor what came before them are new.
    public static func effective(_ seenAt: Date?, comments: [ThreadComment], viewer: String?) -> Date? {
        let mine = comments.filter { isMine($0, viewer: viewer) }.map(\.createdAt).max()
        switch (seenAt, mine) {
        case let (seen?, mine?): return max(seen, mine)
        case let (seen, mine): return seen ?? mine
        }
    }
}

public enum CatchUp {
    /// `claude haiku`.
    public static func writer(agent: String?, model: String?) -> String? {
        let parts = [agent, model].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// Why a summary could not be written, from the runner's error: what the card says, and when to try again.
public struct SummaryFailure: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case rateLimited, loggedOut, budget, timeout, noAgent, thread, failed
    }

    public var kind: Kind
    /// `claude rate limited until 14:10`.
    public var text: String
    /// When it may work again, when known (a rate limit's reset, the daily cap's next day).
    public var until: Date?
    public var at: Date
    /// The item's `updatedAt` when it failed: a newer update tries again.
    public var forUpdate: Date

    public init(kind: Kind, text: String, until: Date? = nil, at: Date, forUpdate: Date) {
        self.kind = kind
        self.text = text
        self.until = until
        self.at = at
        self.forUpdate = forUpdate
    }

    /// From what a summary's attempt threw; nil for model calls being off (that is the off state, not a failure).
    public static func of(
        _ error: Error, at now: Date, forUpdate: Date, calendar: Calendar = .current
    ) -> SummaryFailure? {
        guard let error = error as? LLMError else {
            return SummaryFailure(
                kind: .thread, text: "could not load the thread: \(short("\(error)"))", at: now, forUpdate: forUpdate
            )
        }
        switch error {
        case .disabled:
            return nil
        case let .overBudget(until, reasons):
            let reason = reasons.first.map(spoken) ?? "the daily cap is reached"
            return SummaryFailure(
                kind: .budget, text: "\(reason), until \(AgentUsage.clock(until))", until: until, at: now,
                forUpdate: forUpdate
            )
        case let .noAgent(reasons), let .failed(reasons):
            let kinds = reasons.map(kind(of:))
            // The most telling reason leads: a rate limit, a login, the cap, a timeout, then anything else.
            let order: [Kind] = [.rateLimited, .loggedOut, .budget, .timeout]
            let fallback: Kind = error == .failed(reasons: reasons) ? .failed : .noAgent
            let lead = order.first(where: kinds.contains) ?? fallback
            let index = kinds.firstIndex(of: lead) ?? 0
            let reason = reasons.indices.contains(index) ? spoken(reasons[index]) : "no agent to call"
            return SummaryFailure(
                kind: lead, text: short(reason),
                until: lead == .rateLimited ? clockTime(in: reason, after: now, calendar: calendar) : nil,
                at: now, forUpdate: forUpdate
            )
        case let .unparseable(agent, _):
            return SummaryFailure(
                kind: .failed,
                text: "\(agent) answered with nothing usable",
                at: now,
                forUpdate: forUpdate
            )
        }
    }

    static func kind(of reason: String) -> Kind {
        let text = reason.lowercased()
        if text.contains("rate limit") || text.contains("usage limit") { return .rateLimited }
        if text.contains("not logged in") || text.contains("logged out") || text.contains("login") { return .loggedOut }
        if text.contains("daily cap") { return .budget }
        if text.contains("timed out") { return .timeout }
        if text.contains("not found") || text.contains(": off") || text.contains("no such agent") { return .noAgent }
        return .failed
    }

    /// `claude: rate limited until 14:10` as a line says it: `claude rate limited until 14:10`.
    static func spoken(_ reason: String) -> String {
        guard let colon = reason.range(of: ": ") else { return reason }
        return reason.replacingCharacters(in: colon, with: " ")
    }

    static func short(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return line.count > 120 ? String(line.prefix(119)) + "…" : line
    }

    /// The `HH:MM` in `text` as the next such time after `now`.
    static func clockTime(in text: String, after now: Date, calendar: Calendar) -> Date? {
        guard let match = text.range(of: #"\b([01]?\d|2[0-3]):[0-5]\d\b"#, options: .regularExpression) else {
            return nil
        }
        let parts = text[match].split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2,
              let today = calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: now)
        else { return nil }
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today)
    }

    /// Whether a summary may be tried again on its own (↻ always may): the item changed since, or the time the
    /// failure named passed, or, when it named none, `backoff` since it failed.
    public func mayRetry(updatedAt: Date, now: Date, backoff: TimeInterval) -> Bool {
        if updatedAt > forUpdate { return true }
        if let until { return now >= until }
        return now >= at.addingTimeInterval(backoff)
    }
}

/// A summary being written: since when, and which agent and model took the call once it started.
public struct SummaryRun: Hashable, Sendable {
    public var startedAt: Date
    public var agent: String?
    public var model: String?
    /// In the ahead queue, not started yet.
    public var queued: Bool

    public init(startedAt: Date, agent: String? = nil, model: String? = nil, queued: Bool = false) {
        self.startedAt = startedAt
        self.agent = agent
        self.model = model
        self.queued = queued
    }
}

/// Why a read or a summary is not being written.
public enum SummaryOff: Hashable, Sendable {
    /// `[llm] enabled = false`.
    case modelCalls
    /// `[browse] reads = "off"`.
    case summaries

    /// `model calls are off`.
    public var text: String {
        switch self {
        case .modelCalls: "model calls are off"
        case .summaries: "summaries are off"
        }
    }

    /// What Turn on runs: Settings on the page that turns it on.
    public var command: String {
        switch self {
        case .modelCalls: "settings.open model-calls"
        case .summaries: "settings.open github"
        }
    }
}

/// When a summary is due, and the ahead queue.
public enum SummaryQueue {
    /// Calls the ahead queue may make today: what the agents that can take calls have left of `[llm] daily_calls`
    /// (none for one past its dollar cap), less `reserve` kept for everything else, and never more than `perRun`.
    public static func budget(
        settings: LLMSettings, spent: [String: (calls: Int, dollars: Double)], agents: [String], reserve: Int = 10,
        perRun: Int = 25
    ) -> Int {
        guard settings.enabled else { return 0 }
        let usable = agents.filter { settings.isEnabled($0) && (settings.only == nil || settings.only == $0) }
        var left = 0
        for agent in usable {
            let used = spent[agent] ?? (0, 0)
            if settings.dailyDollars > 0, used.dollars >= settings.dailyDollars { continue }
            left += settings.dailyCalls > 0 ? max(0, settings.dailyCalls - used.calls) : perRun + reserve
        }
        return min(perRun, max(0, left - reserve))
    }
}

/// The ahead queue at work: how many it set out to write and how many are done, for the list's footer.
public struct SummaryProgress: Hashable, Sendable {
    public var total: Int
    public var done: Int

    public init(total: Int, done: Int = 0) {
        self.total = total
        self.done = done
    }

    /// `summarizing 2 of 5`.
    public var text: String { "summarizing \(min(done + 1, total)) of \(total)" }
}

public extension CatchUp {
    /// `3 s ago`, `2 min ago`.
    static func age(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "\(seconds) s ago" }
        if seconds < 3600 { return "\(seconds / 60) min ago" }
        if seconds < 86400 { return "\(seconds / 3600) h ago" }
        return "\(seconds / 86400) d ago"
    }
}

/// GitHub's rendered HTML as plain text, for the model: block ends become line breaks, list items `- `, tags go,
/// entities are decoded.
public enum ThreadText {
    public static func plain(_ html: String) -> String {
        var text = html
        let breaks = [
            #"<br\s*/?>"#, #"</p>"#, #"</div>"#, #"</li>"#, #"</pre>"#, #"</h[1-6]>"#, #"</tr>"#, #"</blockquote>"#,
            #"</ul>"#, #"</ol>"#, #"</table>"#,
        ]
        for pattern in breaks {
            text = text.replacingOccurrences(of: pattern, with: "\n", options: [.regularExpression, .caseInsensitive])
        }
        text = text.replacingOccurrences(
            of: #"<li\b[^>]*>"#,
            with: "- ",
            options: [.regularExpression, .caseInsensitive]
        )
        text = text.replacingOccurrences(of: #"</t[dh]>"#, with: " | ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let entities = [
            "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#x27;": "'", "&apos;": "'", "&nbsp;": " ",
        ]
        for (entity, character) in entities {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var result: [String] = []
        for line in lines where !(line.isEmpty && (result.last?.isEmpty ?? true)) {
            result.append(line)
        }
        return result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
