import Foundation

/// One written version of a session's ledger entry: the whole entry as it was when heed (or you) wrote it, with when
/// and why. The ledger keeps only the latest entry; the versions are what it said before.
public struct LedgerVersion: Identifiable, Codable, Hashable, Sendable {
    /// The session's id.
    public var session: String
    public var writtenAt: Date
    /// Why it was written, in words: `PR opened`, `on demand`, `renamed`, `edited`.
    public var trigger: String?
    public var entry: LedgerEntry

    public var id: String { "\(session)@\(writtenAt.timeIntervalSince1970)" }

    public init(session: String, writtenAt: Date, trigger: String?, entry: LedgerEntry) {
        self.session = session
        self.writtenAt = writtenAt
        self.trigger = trigger
        self.entry = entry
    }
}

/// What changed from one version to the next, in the parts a version is about: the title, the summary, the decisions
/// and the follow-ups.
public struct LedgerVersionChange: Hashable, Sendable {
    /// The first version has nothing before it.
    public var isFirst: Bool
    public var titleFrom: String?
    public var titleTo: String?
    public var summaryChanged: Bool
    public var decisionsAdded: [String]
    public var decisionsRemoved: [String]
    public var followUpsAdded: [String]
    public var followUpsRemoved: [String]

    public var isEmpty: Bool {
        titleTo == nil && !summaryChanged && decisionsAdded.isEmpty && decisionsRemoved.isEmpty
            && followUpsAdded.isEmpty && followUpsRemoved.isEmpty
    }

    /// The change in lines: `Title: old → new`, `Summary rewritten`, `+ Decision: …`, `− Follow-up: …`.
    public var lines: [String] {
        if isFirst { return ["First version"] }
        var lines: [String] = []
        if let from = titleFrom, let to = titleTo { lines.append("Title: \(from) → \(to)") }
        if summaryChanged { lines.append("Summary rewritten") }
        lines += decisionsAdded.map { "+ Decision: \($0)" } + decisionsRemoved.map { "− Decision: \($0)" }
        lines += followUpsAdded.map { "+ Follow-up: \($0)" } + followUpsRemoved.map { "− Follow-up: \($0)" }
        return lines.isEmpty ? ["Nothing that a version holds changed"] : lines
    }
}

/// Which writes of a ledger entry make a version, and how versions read. Pure.
public enum LedgerVersioning {
    /// The summary, decisions, follow-ups and title are what a version holds. Facts that move on their own (outcome,
    /// diff, agent time) do not make one: the entry keeps those as they are now.
    public static func sameContent(_ a: LedgerEntry, _ b: LedgerEntry) -> Bool {
        a.title == b.title && a.summary == b.summary && a.decisions == b.decisions && a.followUps == b.followUps
    }

    /// Whether writing `entry` after `latest` (the latest version, if any) adds a version: it has a summary, the last
    /// attempt did not fail, and what a version holds differs from the latest version's. A re-write with identical
    /// content adds nothing.
    public static func shouldWrite(_ entry: LedgerEntry, after latest: LedgerEntry?) -> Bool {
        guard entry.failure == nil, let summary = entry.summary, !summary.isEmpty else { return false }
        guard let latest else { return true }
        return !sameContent(entry, latest)
    }

    /// Why the version was written: `edited` for your edit, `renamed` when only the title moved, else what made heed
    /// write it.
    public static func trigger(of entry: LedgerEntry, after latest: LedgerEntry?) -> String? {
        if entry.source == .edited, latest.map({ $0.summary != entry.summary }) ?? true { return "edited" }
        if let latest, entry.title != latest.title, entry.summary == latest.summary,
           entry.decisions == latest.decisions, entry.followUps == latest.followUps { return "renamed" }
        return entry.trigger
    }

    public static func version(of entry: LedgerEntry, after latest: LedgerEntry?, at time: Date) -> LedgerVersion {
        LedgerVersion(session: entry.id, writtenAt: time, trigger: trigger(of: entry, after: latest), entry: entry)
    }

    /// What `to` changed from `from` (nil: `to` is the first version).
    public static func change(from: LedgerEntry?, to: LedgerEntry) -> LedgerVersionChange {
        guard let from else {
            return LedgerVersionChange(
                isFirst: true, titleFrom: nil, titleTo: nil, summaryChanged: false, decisionsAdded: [],
                decisionsRemoved: [], followUpsAdded: [],
                followUpsRemoved: []
            )
        }
        func added(_ new: [String], _ old: [String]) -> [String] { new.filter { !old.contains($0) } }
        return LedgerVersionChange(
            isFirst: false,
            titleFrom: from.title != to.title ? from.title : nil,
            titleTo: from.title != to.title ? to.title : nil,
            summaryChanged: from.summary != to.summary,
            decisionsAdded: added(to.decisions, from.decisions), decisionsRemoved: added(from.decisions, to.decisions),
            followUpsAdded: added(to.followUps, from.followUps), followUpsRemoved: added(from.followUps, to.followUps)
        )
    }

    /// "1 version", "3 versions".
    public static func count(_ n: Int) -> String { "\(n) version\(n == 1 ? "" : "s")" }
}
