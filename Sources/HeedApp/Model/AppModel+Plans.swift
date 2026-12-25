import AppKit
import Foundation
import HeedCore

/// Agent plans: what a session's agent said it would do, read from its hooks (`PlanCapture`), kept in heed.sqlite and
/// drawn in the plan pane. The reducing is `PlanReducer`; this is the glue to the session, the store and the layout.
extension AppModel {
    var currentPlan: AgentPlan? { currentSession.flatMap { agentPlans[$0.id] } }

    /// The plan pane is open in this session's layout.
    var planShown: Bool { currentLayout?.showsPlan ?? false }

    /// Hidden, with a plan that changed since you last looked: the dot on the terminal's header.
    var planChangedWhileHidden: Bool {
        guard let plan = currentPlan else { return false }
        return PlanPaneRules.showsChangedMarker(
            currentLayout?.planState,
            planUpdatedAt: plan.updatedAt,
            shown: planShown
        )
    }

    /// The fake world's plans (`HEED_FIXTURE_PLANS=1`, and the plan shot).
    /// `HEED_FIXTURE_PLAN_KIND=long|long-done|long-progress` swaps in a nine step plan with headings and code, for
    /// shots.
    func seedFixturePlans() {
        agentPlans = Fixtures.agentPlans(now: Clock.now)
        let kind = ProcessInfo.processInfo.environment["HEED_FIXTURE_PLAN_KIND"]
        guard let kind, kind.hasPrefix("long") else { return }
        let done = kind == "long-done" ? Int.max : kind == "long-progress" ? 4 : 0
        for id in agentPlans.keys {
            agentPlans[id] = Fixtures.longPlan(session: id, done: done, now: Clock.now)
        }
    }

    // MARK: Reading what the agent said

    /// A plan from a session's hooks. Always on, local only; an agent with no capture never sends one.
    func receivePlan(_ report: PlanReport, session: Session, agent: String?) {
        let id = session.id
        let before = agentPlans[id]
        if let shape = report.shape, loggedPlanShapes.insert("\(report.source) \(shape)").inserted {
            // The first payload of each shape: what the agent really sends, for the debug log (never its values).
            RunLog.info("plan: \(report.source) payload shape \(shape)")
        }
        guard let change = PlanReducer.apply(
            report, to: before, session: id, org: session.repos.first?.org, agent: agent ?? session.agent,
            part: before?.part, now: Clock.now
        ) else { return }
        var plan = change.plan
        // The session may be waiting on you right now (an ExitPlanMode plan arrives as it asks).
        let asking = [.asking, .blocked].contains(session.state.state)
        var events = change.events
        if asking, let needing = PlanReducer.needing(plan, asking: true, now: Clock.now) {
            plan = needing.plan
            events += needing.events
        }
        store(plan, events: events)
        reconcilePlanPane(id, appeared: before == nil)
    }

    /// The session asks or is blocked, or stopped doing either: the hand moves with it.
    func planNeeds(session id: String, state: AgentState) {
        guard let plan = agentPlans[id],
              let change = PlanReducer.needing(plan, asking: state == .asking || state == .blocked, now: Clock.now)
        else { return }
        store(change.plan, events: change.events)
    }

    /// A PR or issue the session made belongs to the step it is on.
    func planLink(_ link: PlanLink, session id: String) {
        guard let plan = agentPlans[id],
              let change = PlanReducer.linking(link, in: plan, now: Clock.now) else { return }
        store(change.plan, events: change.events)
    }

    /// The session closed: its plan ends with what became of the work, and leaves the screen.
    func planSessionClosed(_ id: String, outcome: String) {
        guard let plan = agentPlans[id], let change = PlanReducer.ending(plan, outcome: outcome, now: Clock.now) else {
            agentPlans[id] = nil
            return
        }
        persistPlan(change.plan, events: [])
        agentPlans[id] = nil
    }

    private func store(_ plan: AgentPlan, events: [PlanEvent]) {
        agentPlans[plan.session] = plan
        persistPlan(plan, events: events)
    }

    private func persistPlan(_ plan: AgentPlan, events: [PlanEvent]) {
        guard !isFixture, let log = eventLog else { return }
        Task.detached(priority: .utility) { await log.savePlan(plan, events: events) }
    }

    /// At launch: the plans of the sessions that are open, and what is past `keep_days` goes.
    func loadPlans(log: EventLog?, sessionIDs: [String]) async {
        guard !isFixture, let log else { return }
        let keepDays = config.local.keepDays
        let open = Set(sessionIDs)
        let kept = await Task.detached(priority: .utility) { () -> [AgentPlan] in
            await log.prunePlans(now: Date(), keepDays: keepDays)
            return await ((try? log.plans()) ?? []).filter { open.contains($0.session) && $0.endedAt == nil }
        }.value
        for plan in kept {
            agentPlans[plan.session] = plan
        }
        // A plan pane without its plan (its steps went, or the session's plan ended) is taken out of the layout.
        for id in layouts.keys where layouts[id]?.showsPlan == true && agentPlans[id] == nil {
            reconcilePlanPane(id, appeared: false)
        }
    }

    // MARK: The pane

    /// `pane.plan`: opens the plan to the right of the terminal, or closes it when it is open. The choice is the
    /// session's and is kept, so a plan changing never opens what you closed.
    func togglePlan() {
        guard let session = currentSession, var layout = layouts[session.id] else { return }
        if layout.showsPlan {
            guard layout.hidePlan(at: Clock.now) else { return }
        } else {
            guard agentPlans[session.id] != nil else {
                flash = "no plan for this session"
                return
            }
            let here = layout.tabs.indices.contains(layout.activeTab)
                && layout.tabs[layout.activeTab].tree.panes.contains { $0.role == .agent }
            guard let index = here ? layout.activeTab : layout.agentTab,
                  layout.showPlan(inTab: index, focus: true, at: Clock.now)
            else { return }
            layout.activeTab = index
        }
        commit(.layoutChanged(session: session.id, layout))
    }

    /// The pane follows the plan: gone with it, and opened by itself once, when a plan first appears and you never
    /// chose (`PlanPaneRules`). Focus stays where it was.
    func reconcilePlanPane(_ id: String, appeared: Bool) {
        guard var layout = layouts[id] else { return }
        if agentPlans[id] == nil {
            if layout.dropPlanPane() { commit(.layoutChanged(session: id, layout)) }
            return
        }
        guard appeared, PlanPaneRules.opensWhenPlanAppears(layout.planState, size: planSizeClass),
              let tab = layout.agentTab, layout.showPlan(inTab: tab, focus: false, at: Clock.now)
        else { return }
        commit(.layoutChanged(session: id, layout))
    }

    /// The window's rung on the size ladder; nil in fixtures and shots, which draw wide.
    private var planSizeClass: SizeClass? { isFixture || ShotMode.active ? nil : zen.shape.size }

    /// Typing goes to a terminal: from the plan pane, to the session's own.
    func leavePlanForTerminal() {
        guard let tab = currentTab, tab.planPane?.id == tab.focused,
              let target = tab.tree.panes.first(where: { $0.role == .agent }) ?? tab.tree.panes
              .first(where: { $0.role != .plan })
        else { return }
        focusPane(target.id)
    }
}
