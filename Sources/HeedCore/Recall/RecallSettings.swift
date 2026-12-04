import Foundation

/// `[recall]`: what the memory tells agents. Both are about reading: heed adds to memory itself, from the session
/// record, and no setting here lets an agent write to it.
public struct RecallSettings: Equatable, Sendable {
    /// A new session starts with a few lines from settled decisions about the components its task names
    /// (`RecallBrief`). Off: no brief.
    public var brief = true
    /// The read-only recall tools (`RecallTools`) are offered to the session: to Claude for the run
    /// (`--mcp-config`), to ACP agents in `session/new`. Off: no tools, and the brief does not name them.
    public var mcp = true
    /// The tools may also return what the user's other orgs made public (never anything private). Off: every answer
    /// comes from the session's own org.
    public var crossOrg = false
    /// A session whose change undoes a settled decision gets a call-out in the right rail (`UndoesDecision`). Each look
    /// is a decider question, so off asks nothing.
    public var undoes = true

    public init(brief: Bool = true, mcp: Bool = true, crossOrg: Bool = false, undoes: Bool = true) {
        self.undoes = undoes
        self.brief = brief
        self.mcp = mcp
        self.crossOrg = crossOrg
    }
}
