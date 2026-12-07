import Foundation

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
