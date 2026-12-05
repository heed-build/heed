import Foundation

/// What the inspector says about a session beyond its own facts: what it is about, what was decided around it, what was
/// left open, and which other sessions work on the same files.
public enum SessionContext {
    /// A few lines on what the session is about: its ledger summary while that is newer than its last activity, else
    /// the start of what its agent said last. Nil when there is neither.
    public static func summary(of session: Session, entry: LedgerEntry?) -> String? {
        if let entry, let summary = entry.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty,
           (entry.summarizedAt ?? .distantPast) >= session.lastActivity.addingTimeInterval(-3600)
        {
            return clip(summary)
        }
        guard let last = session.lastMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !last.isEmpty
        else { return entry?.summary.map(clip) }
        let said = clip(last)
        return said.isEmpty ? entry?.summary.map(clip) : said
    }

    /// At most three sentences, at most 280 characters, one paragraph, from plain prose: no markdown marks, no bullets,
    /// no table rows, and it starts where a sentence starts. A text that opens with an ellipsis is a tail of something
    /// longer, so what comes before its first sentence end is a fragment and goes.
    static func clip(_ text: String) -> String {
        var lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        var inFence = false
        lines = lines.filter { line in
            if line.hasPrefix("```") { inFence.toggle(); return false }
            return !inFence && !line.isEmpty && !line.hasPrefix("#") && !line.hasPrefix("|") && !line.hasPrefix(">")
                && !isRule(line)
        }
        let prose = lines.filter { !isBullet($0) }
        // Only bullets: say them as sentences rather than say nothing.
        var flat = (prose.isEmpty ? lines.map(stripBullet) : prose).map(plain).filter { !$0.isEmpty }
            .joined(separator: " ")
        if flat.hasPrefix("…") || flat.hasPrefix("...") {
            flat = String(flat.drop { $0 == "…" || $0 == "." || $0 == " " })
            guard let end = boundaries(in: flat).first else { return "" }
            flat = String(flat[end...]).trimmingCharacters(in: .whitespaces)
        }
        var sentences: [String] = []
        var from = flat.startIndex
        for end in boundaries(in: flat) {
            let sentence = flat[from ..< end].trimmingCharacters(in: .whitespaces)
            if !sentence.isEmpty { sentences.append(sentence) }
            from = end
            if sentences.count == 3 { break }
        }
        if sentences.count < 3 {
            let rest = flat[from...].trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { sentences.append(rest) }
        }
        let joined = sentences.joined(separator: " ")
        return joined.count > 280 ? String(joined.prefix(279)) + "…" : joined
    }

    /// The index just past each sentence end: `.`, `!` or `?` followed by a space or the end ("v1.2" and "e.g." in the
    /// middle of a word do not end one).
    private static func boundaries(in text: String) -> [String.Index] {
        var result: [String.Index] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            if ".!?".contains(text[index]), next == text.endIndex || text[next] == " " { result.append(next) }
            index = next
        }
        return result
    }

    private static func isRule(_ line: String) -> Bool {
        line.count >= 3 && line.allSatisfy { "-*_= ".contains($0) }
    }

    private static func isBullet(_ line: String) -> Bool { stripBullet(line) != line }

    private static func stripBullet(_ line: String) -> String {
        for mark in ["- ", "* ", "• ", "+ "] where line.hasPrefix(mark) {
            return String(line.dropFirst(mark.count)).trimmingCharacters(in: .whitespaces)
        }
        if let dot = line.firstIndex(where: { $0 == "." || $0 == ")" }), dot != line.startIndex,
           line[..<dot].allSatisfy(\.isNumber), line[line.index(after: dot)...].hasPrefix(" ")
        {
            return String(line[line.index(after: dot)...]).trimmingCharacters(in: .whitespaces)
        }
        return line
    }

    /// Inline markdown said plainly: links keep their text; emphasis and code marks go.
    private static func plain(_ line: String) -> String {
        var text = line
        text = text.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(\*\*|__)(.+?)\1"#, with: "$2", options: .regularExpression)
        text = text.replacingOccurrences(
            of: #"(?<![\w*])\*(?!\s)([^*]+?)\*(?![\w*])"#,
            with: "$1",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: "`", with: "")
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The decisions that stand where the session's work is placed: its campaign's (and what rose to it), else its own
    /// work node's. Pinned first.
    public static func decisions(for session: Session, in tree: MindmapTree) -> [MindNode.Decision] {
        guard let work = tree.work(for: session.id) else { return [] }
        let campaign = tree.path(to: work.id).last { $0.kind == .campaign }
        let decided = tree.decisions(of: campaign?.id ?? work.id).shown.filter { $0.supersededBy == nil }
        return decided.filter(\.pinned) + decided.filter { !$0.pinned }
    }

    /// What is left open around the session's work, with the node each item lives on (to mark it done there): its own
    /// first, then the rest of its campaign's.
    public static func looseEnds(for session: Session, in tree: MindmapTree) -> [(
        node: String,
        item: MindNode.OpenItem
    )] {
        guard let work = tree.work(for: session.id) else { return [] }
        let campaign = tree.path(to: work.id).last { $0.kind == .campaign }
        let own = work.stillOpen.map { (work.id, $0) }
        guard let campaign else { return own }
        let others = ([campaign] + tree.descendants(of: campaign.id)).filter { $0.id != work.id }
            .flatMap { node in node.stillOpen.map { (node.id, $0) } }
        return own + others
    }

    /// One prompt that hands the agent loose ends to tackle.
    public static func tackle(_ items: [MindNode.OpenItem]) -> String {
        let lines = items.enumerated().map { "\($0.offset + 1)) \($0.element.text) (\($0.element.kind.rawValue))" }
        return "Loose ends heed found around this work. Tackle them, or say why one should stay open: "
            + lines.joined(separator: " ")
    }

    /// Other open sessions whose worktrees change the same files as this one's (in the same repo), with those files.
    public static func overlaps(
        of session: Session, sessions: [Session], worktrees: [Worktree]
    ) -> [(session: Session, files: [String])] {
        func changed(_ owner: Session) -> [Repo: Set<String>] {
            var files: [Repo: Set<String>] = [:]
            for worktree in worktrees where owner.owns(worktree) {
                files[worktree.repo, default: []].formUnion(worktree.status?.paths ?? [])
            }
            return files
        }
        let mine = changed(session)
        guard !mine.values.allSatisfy(\.isEmpty) else { return [] }
        return sessions.compactMap { other in
            guard other.id != session.id, !other.isChat else { return nil }
            let shared = changed(other).flatMap { repo, files in files.intersection(mine[repo] ?? []) }.sorted()
            return shared.isEmpty ? nil : (other, shared)
        }
    }
}

/// What the inspector's Summary panel shows: the structured summary (what first, why, the components it affects, how
/// behind a toggle), or an old entry's summary until it is rewritten, with the stepper over the ledger's versions.
public struct SummaryPanel: Equatable, Sendable {
    public var what: String?
    public var why: String?
    public var how: String?
    public var affects: [String]
    /// The repos the affected components are in: `ingest`, `ingest and docs-internal-workflows`.
    public var inRepos: String?
    /// What shows when there is no `what`: an old entry's summary, or the agent's last words.
    public var legacy: String?
    /// The version shown, from 0, and how many there are; the stepper shows from two.
    public var index: Int?
    public var count: Int
    /// `v3 · PR merged`.
    public var versionLabel: String?

    public var isStructured: Bool { what?.isEmpty == false }
    public var hasOlder: Bool { (index ?? 0) > 0 }
    public var hasNewer: Bool { index.map { $0 < count - 1 } ?? false }
    public var showsStepper: Bool { count > 1 }

    /// The panel for `session`. `versions` are the ledger's, oldest first; `shown` the one stepped to (nil: the latest,
    /// which is the entry as it is now).
    public static func of(
        session: Session, entry: LedgerEntry?, versions: [LedgerVersion] = [], shown: Int? = nil
    ) -> SummaryPanel {
        let last = versions.count - 1
        let at = versions.isEmpty ? nil : min(max(shown ?? last, 0), last)
        let older = at.map { $0 < last } ?? false
        let source = older ? versions[at!].entry : entry
        var panel = SummaryPanel(affects: [], count: versions.count)
        panel.index = at
        if let at {
            panel.versionLabel = "v\(at + 1) · " + (versions[at].trigger ?? "written")
        }
        guard let source else {
            panel.legacy = SessionContext.summary(of: session, entry: nil)
            return panel
        }
        func text(_ value: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
        panel.what = text(source.what)
        panel.why = text(source.why)
        panel.how = text(source.how)
        panel.affects = source.affects ?? []
        if !panel.affects.isEmpty {
            let names = source.repos.map { String($0.split(separator: "/").last ?? "") }.filter { !$0.isEmpty }
            if !names.isEmpty {
                panel.inRepos = names.count > 1
                    ? names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1] : names[0]
            }
        }
        if panel.what == nil {
            panel.legacy = older ? text(source.summary).map(SessionContext.clip)
                : SessionContext.summary(of: session, entry: entry)
        }
        return panel
    }
}
