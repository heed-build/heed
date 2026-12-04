import Foundation

/// `heed memory`, from a heed session's shell: what heed's Mindmap keeps about the work this session continues, from
/// that session's own org (or personal) Mindmap and never another.
///
/// - `show`: the session's campaign: what it is for, its synopsis, the decisions that stand, what is open, its PRs.
/// - `search <words>`: what the recall index and this Mindmap hold that mentions every word, from this org only;
///   `--all-orgs` adds the other orgs' public-origin facts and nothing else of theirs.
/// - `note <text>`: a decision proposed on the session's campaign (its source is this session); it is told to
///   sessions once you keep it in the Mindmap.
public enum MemoryCommandLine {
    public static let verbs = ["show", "search", "note", "stats"]

    public static let usage = """
    usage: heed memory show                what heed keeps about the work this session continues
           heed memory search <words>      what heed remembers that mentions all of the words (--all-orgs: and what
                                           other orgs made public)
           heed memory note <decision>     propose a decision on this session's campaign, for the user to keep
           heed memory stats               how the start brief did: cards given, cards used, extra lookups
    Run it from a heed session's shell: it reads that session's own Mindmap (its org's, or personal).
    """

    public struct UsageError: Error, CustomStringConvertible {
        public var description: String
    }

    public static func request(_ arguments: [String], environment: [String: String]) throws -> ControlRequest {
        let words = Array(arguments.dropFirst())
        guard let verb = words.first, verbs.contains(verb) else { throw UsageError(description: usage) }
        guard let session = environment[HeedEnvironment.sessionID], !session.isEmpty else {
            throw UsageError(description: "heed memory: run it from a heed session's shell (no HEED_SESSION_ID)")
        }
        if verb != "show", verb != "stats", words.count < 2 { throw UsageError(description: usage) }
        let pane = environment[HeedEnvironment.pane].flatMap { $0.isEmpty ? nil : $0 }
        let token = environment[HeedEnvironment.token].flatMap { $0.isEmpty ? nil : $0 }
        return ControlRequest(method: .memory, session: session, arguments: words, pane: pane, token: token)
    }
}

/// What `heed memory` answers, worked out from one Mindmap.
public enum MemoryQuery {
    public static let maxResults = 20

    /// The campaign in full, as lines.
    public static func show(_ id: String, in tree: MindmapTree, ledger: [String: LedgerEntry], instance: String)
        -> String
    {
        guard let node = MemoryBrief.anchor(of: id, in: tree) else { return "nothing kept for this work yet" }
        var lines = ["\(node.title) (\(MindmapInstance.title(instance)), \(node.kind.rawValue))"]
        if let intent = node.intent { lines.append("For: \(intent)") }
        if let synopsis = node.synopsis { lines += ["", synopsis] }
        let decided = tree.decisions(of: node.id).shown + tree.descendants(of: node.id).flatMap(\.decisions)
        var seen: Set<String> = []
        let decisions = decided.filter { seen.insert($0.text.lowercased()).inserted }
        if !decisions.isEmpty {
            lines += ["", "Decisions:"] + decisions.map { decision in
                "- " + decision.text + (decision.supersededBy.map { " (superseded by: \($0))" } ?? "")
                    + " [" + (ledger[decision.source]?.title ?? decision.source) + "]"
            }
        }
        let open = tree.stillOpen(under: node.id)
        if !open.isEmpty {
            lines += ["", "Still open:"] + open.map { "- \($0.text) [\(ledger[$0.source]?.title ?? $0.source)]" }
        }
        let work = tree.entries(under: node.id).compactMap { ledger[$0] }.sorted { $0.updatedAt > $1.updatedAt }
        if !work.isEmpty {
            lines += ["", "Work:"] + work.map { entry in
                "- \(entry.title) (\(entry.outcome))" + (entry.pulls.isEmpty ? ""
                    : " " + entry.pulls.map { "\($0.repo.slug)#\($0.number)" }.joined(separator: " "))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Campaigns, decisions and open follow-ups that mention every word, newest first.
    public static func search(_ text: String, in tree: MindmapTree, ledger _: [String: LedgerEntry]) -> String {
        let lines = searchLines(text, in: tree)
        guard !lines.isEmpty else { return "nothing in this Mindmap mentions \(text)" }
        return lines.joined(separator: "\n")
    }

    /// The lines `search` prints, at most `maxResults`; none when nothing matches.
    public static func searchLines(_ text: String, in tree: MindmapTree) -> [String] {
        let words = text.lowercased().split(separator: " ").map(String.init)
        func matches(_ value: String) -> Bool {
            let lower = value.lowercased()
            return words.allSatisfy { lower.contains($0) }
        }
        var lines: [String] = []
        let nodes = tree.nodes.values.sorted { $0.updatedAt > $1.updatedAt }
        for node in nodes where node.kind != .work && (matches(node.title) || matches(node.synopsis ?? "")) {
            lines.append("\(node.kind.rawValue): \(node.title)")
        }
        for node in nodes {
            let place = node.kind == .work ? (MemoryBrief.anchor(of: node.id, in: tree)?.title ?? node.title) : node
                .title
            for decision in node.decisions where matches(decision.text) {
                lines.append("decision: \(decision.text)" + (decision.supersededBy == nil ? "" : " (superseded)")
                    + " [\(place)]")
            }
            for item in node.stillOpen where matches(item.text) {
                lines.append("open: \(item.text) [\(place)]")
            }
        }
        return Array(lines.prefix(maxResults))
    }

    /// `note`: the decision proposed on the campaign, its source the session. It is told to no session until the
    /// user keeps it in heed's Mindmap (`MindmapTree.acceptProposals`).
    public static func note(_ text: String, on id: String, session: String, in tree: inout MindmapTree, now: Date)
        -> String
    {
        guard var node = MemoryBrief.anchor(of: id, in: tree) else { return "nothing kept for this work yet" }
        guard !node.decisions.contains(where: { $0.text == text }) else { return "already kept on \(node.title)" }
        guard !node.proposals.contains(where: { $0.text == text }) else {
            return "already proposed on \(node.title): it waits for the user to keep it in heed's Mindmap"
        }
        node.proposals.append(MindNode.Decision(text: text, source: session))
        node.updatedAt = now
        tree.upsert(node)
        return "proposed on \(node.title): it joins the decisions once the user keeps it in heed's Mindmap"
    }
}
