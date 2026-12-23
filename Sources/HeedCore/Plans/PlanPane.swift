import Foundation

/// What you chose about a session's plan pane, kept with its layout. Nothing chosen (nil) lets the pane open itself
/// once, when the plan first appears and there is room; a choice is kept, and a plan changing never undoes it.
public struct PlanPaneState: Codable, Hashable, Sendable {
    public enum Choice: String, Codable, Hashable, Sendable { case shown, hidden }

    public var choice: Choice?
    /// When the plan was last in view: when it was shown or hidden. A plan changed since, while hidden, wears a dot.
    public var seenAt: Date?

    public init(choice: Choice? = nil, seenAt: Date? = nil) {
        self.choice = choice
        self.seenAt = seenAt
    }
}

public enum PlanPaneRules {
    /// The window width from which the plan opens by itself (the Medium rung: 760 and up). Narrower, it waits to be
    /// asked for.
    public static let opensFromWidth = 760.0

    /// The share of the room the terminal keeps when the plan opens beside it.
    public static let terminalShare = 0.62

    /// Whether the pane opens by itself when a plan first appears: only when you never chose, and the window is
    /// medium or wider (an unknown width, as in fixtures, counts as wide).
    public static func opensWhenPlanAppears(_ state: PlanPaneState?, windowWidth: Double?) -> Bool {
        guard state?.choice == nil else { return false }
        return (windowWidth ?? .infinity) >= opensFromWidth
    }

    /// Hidden, with a plan that changed since you last looked: the dot.
    public static func showsChangedMarker(_ state: PlanPaneState?, planUpdatedAt: Date?, shown: Bool) -> Bool {
        guard !shown, let planUpdatedAt else { return false }
        guard let seen = state?.seenAt else { return state?.choice == .hidden }
        return planUpdatedAt > seen
    }
}

public extension PaneTab {
    var planPane: PaneSpec? { tree.panes.first { $0.role == .plan } }
}

public extension SessionLayout {
    /// The tab holding the plan pane, if any.
    var planTab: Int? { tabs.firstIndex { $0.planPane != nil } }

    var showsPlan: Bool { planTab != nil }

    /// Opens the plan to the right of the session's terminal (its agent pane, else the tab's focused one) in the tab
    /// at `index`. `focus` moves focus to it, as a split does. False when it is already open or the tab is not there.
    @discardableResult
    mutating func showPlan(inTab index: Int, focus: Bool, at now: Date) -> Bool {
        guard tabs.indices.contains(index), !showsPlan else { return false }
        var tab = tabs[index]
        let anchor = tab.tree.panes.first { $0.role == .agent } ?? tab.tree.panes.first { $0.id == tab.focused }
        guard let anchor else { return false }
        let plan = PaneSpec(role: .plan, title: "plan", directory: anchor.directory, location: anchor.location)
        tab.tree = tab.tree.splitting(anchor.id, axis: .horizontal, with: plan, ratio: PlanPaneRules.terminalShare)
        if focus { tab.focused = plan.id }
        tab.zoomed = false
        tabs[index] = tab
        planState = PlanPaneState(choice: .shown, seenAt: now)
        return true
    }

    /// Closes the plan and remembers that you did. Focus goes to the terminal when it was on the plan.
    @discardableResult
    mutating func hidePlan(at now: Date) -> Bool {
        guard let index = planTab, let pane = tabs[index].planPane else { return false }
        var tab = tabs[index]
        let wasFocused = tab.focused == pane.id
        guard let rest = tab.tree.removing(pane.id) else { return false }
        tab.tree = rest
        if wasFocused { tab.focused = rest.panes.first { $0.role == .agent }?.id ?? rest.panes[0].id }
        tab.zoomed = false
        tabs[index] = tab
        planState = PlanPaneState(choice: .hidden, seenAt: now)
        return true
    }

    /// Takes the plan pane out because there is no plan to show, leaving what you chose as it was.
    @discardableResult
    mutating func dropPlanPane() -> Bool {
        guard let index = planTab, let pane = tabs[index].planPane, let rest = tabs[index].tree.removing(pane.id)
        else { return false }
        var tab = tabs[index]
        if tab.focused == pane.id { tab.focused = rest.panes.first { $0.role == .agent }?.id ?? rest.panes[0].id }
        tab.tree = rest
        tabs[index] = tab
        return true
    }

    /// The tab that holds the session's terminal: where the plan goes.
    var agentTab: Int? { tabs.firstIndex { $0.tree.panes.contains { $0.role == .agent } } }
}
