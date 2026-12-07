import Foundation

/// How the lead's status updates read in the chat: as a card with heed's four numbers (the default), or as a paragraph
/// of prose, the same numbers and the same words in a sentence. A choice of yours about the page, kept per Mac.
public enum LeadUpdateStyle: String, Hashable, Sendable, Codable, CaseIterable {
    case card
    case prose

    public var title: String { rawValue }

    /// The other one.
    public var other: LeadUpdateStyle { self == .card ? .prose : .card }

    /// Read from a stored word; anything else is the default.
    public init(word: String?) {
        self = word.flatMap(Self.init(rawValue:)) ?? .card
    }
}

public extension LeadPulse {
    /// The update as a paragraph: `Update at 4h 35m: 3 of 8 parts done, 2 of 4 bars met, about 14 h left, $7 spent.`
    /// then what the lead said happened since and what comes next. The numbers are heed's (this value), the rest the
    /// lead's. `elapsed`: hours the goal has run; nil leaves the time off.
    func prose(since: String, next: String, elapsed: Double? = nil) -> String {
        var counts = ["\(done) of \(total) parts done"]
        if barsTotal > 0 { counts.append("\(barsMet) of \(barsTotal) bars met") }
        if let finishHours { counts.append("about \(SplitSchedule.text(finishHours)) left") }
        counts.append("\(AgentUsage.dollars(spend)) spent")
        let head = elapsed.map { "Update at \(SplitSchedule.text($0)): " } ?? "Update: "
        return ([head + counts.joined(separator: ", ") + "."] + [since, next].filter { !$0.isEmpty })
            .joined(separator: " ")
    }
}
