/// The one signal in the top bar: what is waiting for you, as `1 blocked · 1 asking`. It replaces the separate blocked
/// and asking counts, the approvals pill and the "next attention" hint. Nothing waiting: no pill.
public struct NeedsYouPill: Equatable, Sendable {
    public enum Kind: String, Sendable { case blocked, asking, approvals }

    public struct Part: Equatable, Sendable {
        public var kind: Kind
        public var count: Int

        /// `1 blocked`, `2 asking`, `3 approvals`.
        public var text: String {
            switch kind {
            case .blocked: "\(count) blocked"
            case .asking: "\(count) asking"
            case .approvals: "\(count) approval\(count == 1 ? "" : "s")"
            }
        }
    }

    public var parts: [Part]

    /// `blocked` is every blocked session and `approvalSessions` those of them that wait on a permission ask, which
    /// the pill names as approvals instead of counting twice. `approvals` is the number of asks.
    public init(blocked: Int, asking: Int, approvals: Int, approvalSessions: Int) {
        let blockedOther = max(0, blocked - (approvals > 0 ? approvalSessions : 0))
        parts = [
            Part(kind: .blocked, count: blockedOther), Part(kind: .asking, count: asking),
            Part(kind: .approvals, count: approvals),
        ].filter { $0.count > 0 }
    }

    public var isEmpty: Bool { parts.isEmpty }

    /// `1 blocked · 1 asking`; the compact form drops the words (`1 · 1`) for a narrow window.
    public func text(compact: Bool = false) -> String {
        parts.map { compact ? "\($0.count)" : $0.text }.joined(separator: " · ")
    }

    /// What a click runs: the approvals when that is all there is, otherwise the next session that needs you.
    public var command: String {
        parts.allSatisfy { $0.kind == .approvals } ? "approvals.open" : "session.attention"
    }
}
