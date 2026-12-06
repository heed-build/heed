/// The one signal in the top bar: what needs you, as two joined segments, `1 asking` (violet) then `1 blocked` (amber).
/// "Needs you" is the one noun; the reason is the modifier. An approval is a kind of blocked, so it has no segment of
/// its own, and the pill counts sessions like the Needs you group and the switcher dot do. Nothing waiting: no pill.
public struct NeedsYouPill: Equatable, Sendable {
    public enum Kind: String, Sendable { case asking, blocked }

    public struct Part: Equatable, Sendable {
        public var kind: Kind
        public var count: Int

        /// `2 asking`, `1 blocked`.
        public var text: String { "\(count) \(kind.rawValue)" }
    }

    /// Asking first, then blocked; a segment with nothing in it is left out.
    public var parts: [Part]
    /// Every blocked session waits on a permission ask and nothing is asking: a click answers them in one place.
    private let onlyApprovals: Bool

    /// `blocked` is every blocked session, `approvalSessions` those of them that wait on a permission ask, and
    /// `approvals` the number of asks.
    public init(blocked: Int, asking: Int, approvals: Int, approvalSessions: Int) {
        parts = [Part(kind: .asking, count: asking), Part(kind: .blocked, count: blocked)].filter { $0.count > 0 }
        onlyApprovals = asking == 0 && blocked > 0 && approvals > 0 && approvalSessions >= blocked
    }

    public var isEmpty: Bool { parts.isEmpty }

    /// `Needs you: 1 asking · 1 blocked`, the label a screen reader and the tooltip give; the compact form drops
    /// the words (`1 · 1`) for a narrow window.
    public func text(compact: Bool = false) -> String {
        parts.map { compact ? "\($0.count)" : $0.text }.joined(separator: " · ")
    }

    /// The pill's label with its noun.
    public var label: String { "Needs you: \(text())" }

    /// What a click runs: the approvals when that is all there is, otherwise the next session that needs you.
    public var command: String { onlyApprovals ? "approvals.open" : "session.attention" }
}
