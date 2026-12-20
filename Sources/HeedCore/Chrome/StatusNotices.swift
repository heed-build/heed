import Foundation

/// How much a message matters: info goes after a few seconds, a warning after a few more, an error stays until you
/// clear it or act on it.
public enum NoticeSeverity: Int, Comparable, CaseIterable, Sendable {
    case info, warn, error

    public static func < (lhs: NoticeSeverity, rhs: NoticeSeverity) -> Bool { lhs.rawValue < rhs.rawValue }

    /// How long the status card keeps it beside the crumb; nil for an error, which stays.
    public var lifetime: TimeInterval? {
        switch self {
        case .info: 3
        case .warn: 6
        case .error: nil
        }
    }

    public var title: String {
        switch self {
        case .info: "Info"
        case .warn: "Warning"
        case .error: "Error"
        }
    }

    /// The severity of a message written as plain text, for the many places that only have words: a failure reads as
    /// an error, a thing that is missing or does not answer as a warning, the rest as info. A caller that knows says
    /// so (`NoticeLog.post(_:severity:)`) and skips this.
    public static func infer(_ text: String) -> NoticeSeverity {
        let lower = text.lowercased()
        let errors = ["could not", "couldn't", "cannot", "can't", "failed", "error", "refused", "unreadable"]
        if errors.contains(where: lower.contains) { return .error }
        let warnings = [
            "not installed", "does not answer", "did not answer", "not trusted", "problem", "unreachable",
            "won't", "no longer", "stalled", "link down",
        ]
        if warnings.contains(where: lower.contains) { return .warn }
        return .info
    }
}

/// One message the app showed: what, how much it matters, where it came from and when.
public struct StatusNotice: Identifiable, Equatable, Sendable {
    public var id: Int
    public var severity: NoticeSeverity
    /// What produced it, as one short word: `keys`, `github`, `mise`, `config`, `hooks`, `heed`.
    public var source: String
    public var text: String
    public var at: Date
    /// When it first showed in the status card, nil while a mode that owns the bar kept it waiting.
    public var shownAt: Date?
    /// Cleared from the card (by a click, a key, Clear); the log still has it.
    public var dismissed = false
    /// The failure behind it, told in full in the message log; the status card shows `text` and a Details link.
    public var diagnostic: Diagnostic?
}

/// What the message log lists.
public enum NoticeFilter: String, CaseIterable, Sendable {
    case all, errors, warnings

    public var title: String { rawValue.capitalized }

    public func includes(_ severity: NoticeSeverity) -> Bool {
        switch self {
        case .all: true
        case .errors: severity == .error
        case .warnings: severity == .warn
        }
    }

    public var next: NoticeFilter {
        let all = NoticeFilter.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

/// Every transient message the app shows, newest last, bounded. The status card shows the newest beside the crumb
/// for its lifetime and keeps the counts; the message log lists them all. Pure: the app passes the clock and whether
/// a mode that owns the bar (HINT, COMMAND, the `/` line) is on.
public struct NoticeLog: Equatable, Sendable {
    /// The most messages kept; the oldest go first.
    public static let capacity = 200

    public private(set) var notices: [StatusNotice] = []
    private var nextID = 1
    /// Every message up to this id has been seen in the log.
    public private(set) var readThrough = 0

    public init() {}

    /// Adds a message and returns it. The same words from the same source as the newest message are that message
    /// again (its time moves up, it shows again), so a loop that says one thing does not fill the log.
    @discardableResult
    public mutating func post(
        _ text: String, severity: NoticeSeverity? = nil, source: String? = nil, diagnostic: Diagnostic? = nil,
        at now: Date = Date()
    ) -> StatusNotice {
        let severity = severity ?? NoticeSeverity.infer(text)
        let source = source ?? NoticeSource.infer(text)
        if var last = notices.last, last.text == text, last.source == source, last.severity == severity {
            last.at = now
            last.diagnostic = diagnostic
            last.shownAt = nil
            last.dismissed = false
            notices[notices.count - 1] = last
            // Said again: unread again.
            readThrough = min(readThrough, last.id - 1)
            return last
        }
        let notice = StatusNotice(
            id: nextID, severity: severity, source: source, text: text, at: now, diagnostic: diagnostic
        )
        nextID += 1
        notices.append(notice)
        if notices.count > Self.capacity { notices.removeFirst(notices.count - Self.capacity) }
        return notice
    }

    /// A failure: its summary on the card (with Details), the whole entry in the log. An error unless said otherwise.
    @discardableResult
    public mutating func post(
        _ diagnostic: Diagnostic, severity: NoticeSeverity = .error, source: String, at now: Date = Date()
    ) -> StatusNotice {
        post(diagnostic.summary, severity: severity, source: source, diagnostic: diagnostic, at: now)
    }

    /// A notice by its id.
    public func notice(_ id: Int) -> StatusNotice? { notices.first { $0.id == id } }

    /// The newest failure still in the log, for Details on the card.
    public var newestDiagnostic: StatusNotice? { notices.last { $0.diagnostic != nil } }

    /// The newest message, when it is still on the card: not dismissed, shown and not yet past its lifetime (an older
    /// one never comes back when a newer one goes). nil while
    /// `blocked` (another mode owns the bar) or when none is left.
    public func current(now: Date, blocked: Bool) -> StatusNotice? {
        guard !blocked, let last = notices.last, last.shownAt != nil, Self.onCard(last, now: now) else { return nil }
        return last
    }

    /// A message that waits for the bar starts its lifetime the moment the bar is free: call this after a post and
    /// when a mode that owned the bar ends.
    public mutating func arm(now: Date) {
        for index in notices.indices where notices[index].shownAt == nil && !notices[index].dismissed {
            notices[index].shownAt = now
        }
    }

    /// When the card's message goes, for the timer that redraws it; nil when it stays or nothing shows.
    public func expiry(now: Date, blocked: Bool) -> Date? {
        guard let shown = current(now: now, blocked: blocked), let life = shown.severity.lifetime,
              let start = shown.shownAt else { return nil }
        return start.addingTimeInterval(life)
    }

    /// Takes the card's message off it. Errors stay unless `errors`; the log keeps everything.
    public mutating func dismiss(errors: Bool, now _: Date) {
        for index in notices.indices where !notices[index].dismissed && (errors || notices[index].severity != .error) {
            notices[index].dismissed = true
        }
    }

    /// Empties the log and the card.
    public mutating func clear() {
        notices.removeAll()
        readThrough = nextID - 1
    }

    /// The log was opened: everything in it is seen.
    public mutating func markRead() { readThrough = nextID - 1 }

    /// The worst severity among the messages not yet seen in the log: the colour of the history glyph's dot. nil when
    /// everything has been seen, and no dot.
    public var unreadSeverity: NoticeSeverity? {
        notices.filter { $0.id > readThrough }.map(\.severity).max()
    }

    public var unreadCount: Int { notices.count { $0.id > readThrough } }

    public func count(_ severity: NoticeSeverity) -> Int { notices.count { $0.severity == severity } }

    /// The errors and the warnings the card keeps as counts on the right; info has none.
    public var errorCount: Int { count(.error) }
    public var warningCount: Int { count(.warn) }

    /// The log, newest first, as `filter` keeps it.
    public func listed(_ filter: NoticeFilter) -> [StatusNotice] {
        notices.reversed().filter { filter.includes($0.severity) }
    }

    /// The tab's count: `All 5`, `Errors 1`, `Warnings 2`.
    public func tabCount(_ filter: NoticeFilter) -> Int { notices.count { filter.includes($0.severity) } }

    /// What Copy all puts on the pasteboard: one message per line, oldest first.
    public func copyText(_ filter: NoticeFilter = .all, now: Date = Date()) -> String {
        notices.filter { filter.includes($0.severity) }.map {
            "\($0.severity.title.lowercased()) · \($0.source) · \(NoticeAge.text(from: $0.at, to: now)) · \($0.text)"
        }.joined(separator: "\n")
    }

    private static func onCard(_ notice: StatusNotice, now: Date) -> Bool {
        guard !notice.dismissed else { return false }
        guard let life = notice.severity.lifetime, let start = notice.shownAt else { return true }
        return now < start.addingTimeInterval(life)
    }
}

/// The word for where a message came from.
public enum NoticeSource {
    /// A leading `word:` names the source (`hooks: …`, `Settings: …`); a host (`@mac`) is `hosts`; a key that is not
    /// bound is `keys`; the rest is heed's.
    public static func infer(_ text: String) -> String {
        if text.hasSuffix("is not bound") { return "keys" }
        if let colon = text.firstIndex(of: ":") {
            let head = text[..<colon]
            if head.count <= 14, !head.contains(" "), !head.isEmpty, !head.hasPrefix("@") {
                return head.lowercased()
            }
        }
        if text.contains("@") { return "hosts" }
        return "heed"
    }
}

/// An age as the log writes it: `now`, `42 s`, `2 m`, `1 h`, `3 d`.
public enum NoticeAge {
    public static func text(from then: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(then)))
        if seconds < 5 { return "now" }
        if seconds < 60 { return "\(seconds) s" }
        if seconds < 3600 { return "\(seconds / 60) m" }
        if seconds < 86400 { return "\(seconds / 3600) h" }
        return "\(seconds / 86400) d"
    }
}
