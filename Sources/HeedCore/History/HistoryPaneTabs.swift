/// Insights' views, as the tab strip above them shows them: each with the command (and so the key) that opens it, and
/// a count of what is in it. Every Insights view keeps the same capitals for the others, so the strip reads the same
/// wherever you are.
public enum HistoryPaneTabs {
    public struct Tab: Hashable, Sendable, Identifiable {
        /// The view's name (`AppView`'s raw value): `history`, `ledger`, `dashboard`, `mindmap`, `standup`,
        /// `telemetry`, `audit`, `log` (Calls: the call log).
        public var pane: String
        public var title: String
        public var command: String
        /// An SF Symbol, for the rail's row.
        public var glyph: String
        public var count: Int
        public var id: String { pane }
    }

    public struct Counts: Hashable, Sendable {
        /// Sessions that ended.
        public var sessions = 0
        /// Pieces of work in the ledger.
        public var ledger = 0
        /// Follow-ups still open in the Mindmap shown.
        public var open = 0
        /// Outward actions Audit recorded in the last 7 days.
        public var audit = 0

        public init(sessions: Int = 0, ledger: Int = 0, open: Int = 0, audit: Int = 0) {
            self.sessions = sessions
            self.ledger = ledger
            self.open = open
            self.audit = audit
        }
    }

    /// The area's name, in the title bar and the menus.
    public static let area = "Insights"

    /// The view `gh` (`view.insights`) opens.
    public static let home = "dashboard"

    /// The panes, and the commands every Insights view binds to the same keys.
    public static let panes: [(pane: String, title: String, command: String, glyph: String)] = [
        ("dashboard", "Dashboard", "history.dashboard", "square.grid.2x2"),
        ("history", "History", "history.list", "clock"),
        ("ledger", "Ledger", "history.ledger", "text.alignleft"),
        ("mindmap", "Mindmap", "history.mindmap", "arrow.triangle.branch"),
        ("standup", "Standup", "history.standup", "person.2"),
        ("telemetry", "OpenTelemetry", "history.telemetry", "waveform.path.ecg"),
        ("audit", "Audit", "history.audit", "checkmark.shield"),
        ("log", "Calls", "history.calls", "arrow.up.arrow.down"),
    ]

    /// Whether the view named `view` (`AppView`'s raw value) is one of Insights' panes, so Insights' tab is lit.
    public static func contains(_ view: String) -> Bool { panes.contains { $0.pane == view } }

    public static func tabs(counts: Counts = Counts()) -> [Tab] {
        panes.map { pane in
            let count = switch pane.pane {
            case "history": counts.sessions
            case "ledger": counts.ledger
            case "mindmap": counts.open
            case "audit": counts.audit
            default: 0
            }
            return Tab(pane: pane.pane, title: pane.title, command: pane.command, glyph: pane.glyph, count: count)
        }
    }
}
