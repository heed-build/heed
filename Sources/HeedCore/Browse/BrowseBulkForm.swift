import Foundation

/// The step a bulk action is on: typing what to write, choosing how to close, the confirm step that lists every
/// write, the run, and the report. Pure state over the picked items; the app writes through `BrowseBulk.run` when
/// the form says `.run`, and keeps the report here when it lands.
public struct BrowseBulkForm: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case label, comment }

    public enum Stage: Equatable, Sendable {
        case typing(Kind)
        case closeReason
        case confirm(BrowsePlan)
        /// More than `BrowseBulk.eachCap` sessions: asks first.
        case confirmEach
        /// More than `BrowseOpen.confirmAbove` pages to open on GitHub: asks first.
        case confirmOpen
        case running
        case report(BrowseReport)
    }

    public enum Action: Equatable, Sendable {
        case none, changed, close
        case run(BrowsePlan)
        case startEach
        case openAll
    }

    public private(set) var stage: Stage
    public private(set) var text = ""
    public private(set) var reason = BrowseBulkAction.CloseReason.completed
    /// Why the step cannot go on (an empty label, no login): said on the card.
    public private(set) var problem: String?
    public let items: [BrowseItem]
    public let viewer: String?

    public init(typing kind: Kind, items: [BrowseItem], viewer: String?) {
        stage = .typing(kind)
        self.items = items
        self.viewer = viewer
    }

    public init(closing items: [BrowseItem], viewer: String?) {
        stage = .closeReason
        self.items = items
        self.viewer = viewer
    }

    public init(assigning items: [BrowseItem], viewer: String?) {
        self.items = items
        self.viewer = viewer
        stage = .confirm(BrowseBulk.plan(.assignMe(viewer), items: items))
    }

    public init(each items: [BrowseItem], viewer: String?) {
        self.items = items
        self.viewer = viewer
        stage = .confirmEach
    }

    public init(opening items: [BrowseItem], viewer: String?) {
        self.items = items
        self.viewer = viewer
        stage = .confirmOpen
    }

    /// How many sessions `confirmEach` would start: one per repo of the picks.
    public var sessionCount: Int { BrowseBulk.byRepo(items).count }

    public mutating func started() { stage = .running }

    /// The writes ended: their report replaces the step that ran them. Not when the step was closed (esc) or another
    /// form opened since: that one is not this report's.
    public mutating func finished(_ report: BrowseReport) {
        guard stage == .running else { return }
        stage = .report(report)
    }

    /// Pasted text is typed into the step only while it takes text (`.typing`): at every other step a paste would be
    /// replayed as keys (a pasted `y` confirming, a `c` closing as completed). Its first line, at most 600 characters.
    /// Returns whether the form changed.
    public mutating func paste(_ pasted: String) -> Bool {
        guard case .typing = stage else { return false }
        let line = String(pasted.split(separator: "\n", omittingEmptySubsequences: true).first?.prefix(600) ?? "")
        guard !line.isEmpty else { return false }
        text += line
        problem = nil
        return true
    }

    /// The words typed so far, split into label names at commas.
    public var labels: [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    public mutating func handle(_ stroke: KeyStroke) -> Action {
        switch stage {
        case let .typing(kind):
            if stroke == .escape { return .close }
            if stroke == KeyStroke("CR") {
                let plan = BrowseBulk.plan(kind == .label ? .label(labels) : .comment(text), items: items)
                if let blocked = plan.blocked {
                    problem = blocked
                    return .changed
                }
                problem = nil
                stage = .confirm(plan)
                return .changed
            }
            if stroke == KeyStroke("BS") {
                guard !text.isEmpty else { return .none }
                text.removeLast()
            } else if stroke == KeyStroke("Space") {
                text += " "
            } else if stroke.key.count == 1, stroke.modifiers.isEmpty {
                text += stroke.key
            } else { return .none }
            problem = nil
            return .changed
        case .closeReason:
            switch stroke {
            case .escape: return .close
            case KeyStroke("1"), KeyStroke("c"): reason = .completed
            case KeyStroke("2"), KeyStroke("n"): reason = .notPlanned
            case KeyStroke("j"), KeyStroke("Down"), KeyStroke("k"), KeyStroke("Up"), KeyStroke("Tab"):
                reason = reason == .completed ? .notPlanned : .completed
                return .changed
            case KeyStroke("CR"):
                stage = .confirm(BrowseBulk.plan(.close(reason), items: items))
                return .changed
            default: return .none
            }
            stage = .confirm(BrowseBulk.plan(.close(reason), items: items))
            return .changed
        case let .confirm(plan):
            if stroke == .escape || stroke == KeyStroke("n") || stroke == KeyStroke("q") { return .close }
            guard stroke == KeyStroke("CR") || stroke == KeyStroke("y") else { return .none }
            if plan.writes.isEmpty {
                problem = "nothing would change"
                return .changed
            }
            stage = .running
            return .run(plan)
        case .confirmEach:
            if stroke == .escape || stroke == KeyStroke("n") || stroke == KeyStroke("q") { return .close }
            return stroke == KeyStroke("CR") || stroke == KeyStroke("y") ? .startEach : .none
        case .confirmOpen:
            if stroke == .escape || stroke == KeyStroke("n") || stroke == KeyStroke("q") { return .close }
            return stroke == KeyStroke("CR") || stroke == KeyStroke("y") ? .openAll : .none
        case .running:
            // The writes already sent cannot be taken back, but the panel is never a trap: esc leaves it, and the
            // report still says what was done.
            return stroke == .escape ? .close : .none
        case .report:
            return stroke == .escape || stroke == KeyStroke("CR") || stroke == KeyStroke("q") ? .close : .none
        }
    }
}
