import Foundation

/// How much another heed (or a phone) may do on this Mac: a slider from watching to approving anything. It is set per
/// peer on the Mac that owns the sessions (`[peers.<name>] level`), and only there.
public enum PeerLevel: Int, Comparable, CaseIterable, Codable, Sendable {
    /// See sessions and their asks; change nothing.
    case watch = 0
    /// Also approve the calls the agent says only read or search.
    case approveReads
    /// Also approve edits, moves and deletes.
    case approveEdits
    /// Also approve anything else the agent asks for: commands, fetches, tools of any kind.
    case approveAll

    public static func < (a: PeerLevel, b: PeerLevel) -> Bool { a.rawValue < b.rawValue }

    /// The word `config.toml` uses.
    public var word: String {
        switch self {
        case .watch: "watch"
        case .approveReads: "approve-reads"
        case .approveEdits: "approve-edits"
        case .approveAll: "approve-all"
        }
    }

    /// The level a config word names; nil for a word that is none of them.
    public init?(word: String) {
        guard let level = Self.allCases.first(where: { $0.word == word.lowercased() }) else { return nil }
        self = level
    }

    /// Whether a peer at this level may answer an ask that needs `need`.
    public func allows(_ need: PeerNeed) -> Bool { self >= need.level }
}

/// What it takes to answer one permission ask: the least level that may approve it.
public enum PeerNeed: Int, Comparable, Sendable {
    case read = 1, edit, all

    public static func < (a: PeerNeed, b: PeerNeed) -> Bool { a.rawValue < b.rawValue }

    /// The slider position a peer needs to answer.
    public var level: PeerLevel {
        switch self {
        case .read: .approveReads
        case .edit: .approveEdits
        case .all: .approveAll
        }
    }
}

public extension PermissionAsk {
    /// What a peer needs to answer this ask, from what the agent says it is, never from the command's text: an ACP
    /// agent's own tool kind, or for a Claude Code or Codex hook the tool's name. Anything that is not clearly a
    /// read or an edit needs the top of the slider, and so does a shell command or a fetch whatever they claim.
    var peerNeed: PeerNeed {
        if let kind { return PeerNeed.of(kind: kind) }
        return PeerNeed.of(tool: tool)
    }

    /// Whether a peer can answer this ask at all: a screen ask is a blocked session heed only knows from its state,
    /// and is answered in its pane.
    var peerAnswerable: Bool { channel != .screen }
}

public extension PeerNeed {
    /// An ACP agent's tool kind. `think` touches nothing, so it reads; a command, a fetch, a mode switch and any
    /// kind the agent leaves as `other` need everything.
    static func of(kind: ACPToolKind) -> PeerNeed {
        switch kind {
        case .read, .search, .think: .read
        case .edit, .delete, .move: .edit
        case .execute, .fetch, .switchMode, .other: .all
        }
    }

    /// A hook's tool name: the file tools Claude Code and Codex share. A name this table does not know, such as `Bash`,
    /// `WebFetch`, `Task` or any `mcp__` tool, needs everything.
    static func of(tool: String) -> PeerNeed {
        switch tool {
        case "Read", "Glob", "Grep", "LS", "NotebookRead": .read
        case "Edit", "MultiEdit", "Write", "NotebookEdit", "apply_patch": .edit
        default: .all
        }
    }
}
