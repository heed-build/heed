import HeedCore
import SwiftUI

/// The running goal's right rail (`GoalRailModel`): a filter and the agents' toggles, then collapsible sections,
/// Working
/// on (animated stripes; a click opens the part on the Board), the Plan card (a segmented bar, the phase line, spend
/// and time, the GitHub sync line; hover shows the whole outline to the left), How close, Pull requests, and the dock
/// pinned at the foot. Filtering is `GoalRailModel.filtered`; the view only draws what comes out.
struct GoalRightRail: View {
    @Environment(AppModel.self) private var model
    let running: AppModel.RunningGoal

    var body: some View {
        let goals = model.goals
        let agents = Set(running.rail.agents).subtracting(goals.railOff)
        let rail = running.rail.filtered(
            query: goals.railFilter.text, agents: goals.railOff.isEmpty ? nil : agents
        )
        VStack(spacing: 10) {
            filter(running.rail)
            ListScroll {
                VStack(alignment: .leading, spacing: 14) {
                    section("working", "Working on", count: "\(rail.working.count)") { workingRows(rail) }
                    section("plan", "Plan", count: "\(running.rail.plan.done) of \(running.rail.plan.total)") {
                        PlanCard(rail: running.rail, dimmed: running.rail.dimmed(
                            query: goals.railFilter.text, agents: goals.railOff.isEmpty ? nil : agents
                        ), spend: running.spend)
                    }
                    section("close", "How close", count: closeCount) { HowClose(close: running.rail.close) }
                    section("pulls", "Pull requests", count: "\(rail.pulls.count)") { pullCards(rail) }
                }
                .padding(.bottom, 8)
            }
            GoalDock(running: running)
        }
        .frame(width: 340)
        .shotRegion(.goalRail)
    }

    private var closeCount: String {
        let close = running.rail.close
        return close.criteriaTotal == 0 ? "" : "\(close.criteriaMet) of \(close.criteriaTotal)"
    }

    // MARK: Filter

    private func filter(_ rail: GoalRailModel) -> some View {
        let goals = model.goals
        return HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 10)).foregroundStyle(Theme.fg3)
                if goals.railFilter.isEmpty, !goals.railTyping {
                    Text("Filter parts and pull requests").foregroundStyle(Theme.fg3)
                } else {
                    CaretText(input: goals.railFilter, active: goals.railTyping)
                }
                Spacer(minLength: 0)
            }
            .font(Theme.ui(12)).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 30)
            .fieldSurface(radius: 9)
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "rail.filter"))
            .axID("rail-filter")
            ForEach(rail.agents, id: \.self) { agent in
                let off = goals.railOff.contains(agent)
                AgentTile(id: agent, size: 24)
                    .opacity(off ? 0.35 : 1)
                    .contentShape(Rectangle())
                    .clickRuns(CommandInvocation(name: "rail.agent", arguments: [agent]))
                    .help(off ? "Show \(agent)'s parts" : "Hide \(agent)'s parts")
            }
        }
    }

    // MARK: Sections

    private func section(
        _ id: String, _ title: String, count: String, @ViewBuilder _ content: () -> some View
    ) -> some View {
        let folded = model.goals.railFolded.contains(id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: folded ? "chevron.right" : "chevron.down")
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.fg3).frame(width: 10)
                Text(title).font(Theme.ui(12, weight: .bold)).foregroundStyle(Theme.fg)
                Text(count).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "rail.fold", arguments: [id]))
            if !folded { content() }
        }
    }

    @ViewBuilder
    private func workingRows(_ rail: GoalRailModel) -> some View {
        if rail.working.isEmpty {
            Text("Nothing is at work.").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        }
        ForEach(rail.working) { part in
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    WorkingGlyphView(size: 10)
                    Text(part.number).font(Theme.ui(12, weight: .bold)).foregroundStyle(Theme.fg)
                    Text(part.title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(1)
                    Spacer(minLength: 4)
                    if let agent = part.agent { AgentTile(id: agent, size: 20) }
                }
                StripedBar(progress: part.progress, tint: part.agent.map(AgentLook.tint) ?? Theme.busy)
                HStack {
                    Text("\(Int(part.progress * 100))%").foregroundStyle(part.stuck ? Theme.block : Theme.fg3)
                    Spacer()
                    Text(part.stuck ? "looks stuck" : "ends in about \(SplitSchedule.text(part.hoursLeft))")
                        .foregroundStyle(part.stuck ? Theme.block : Theme.fg3)
                }
                .font(Theme.ui(10.5))
            }
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "board.pick", arguments: [part.id]))
            .help("Show it on the Board")
        }
    }

    @ViewBuilder
    private func pullCards(_ rail: GoalRailModel) -> some View {
        if rail.pulls.isEmpty {
            Text("No PRs yet: the parts open them as they go.").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        }
        ForEach(rail.pulls) { pull in
            let tint: Color = switch pull.state {
            case "green", "merged": Theme.done
            case "checks failing", "closed": Theme.err
            default: Theme.fg3
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("#\(pull.ref.number)").font(Theme.ui(12, weight: .bold)).foregroundStyle(Theme.fg)
                        Text(pull.title).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                    }
                    HStack(spacing: 6) {
                        Circle().fill(tint).frame(width: 6, height: 6)
                        Text(pull.state).foregroundStyle(tint)
                        Text("part \(pull.part)").foregroundStyle(Theme.fg3)
                    }
                    .font(Theme.ui(11))
                }
                Spacer(minLength: 4)
                if let agent = pull.agent { AgentTile(id: agent, size: 20) }
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .raisedCard(radius: 10)
            .clickRuns(CommandInvocation(name: "overlay.item", target: .pull(pull.ref)))
        }
    }
}

// MARK: Working on

/// A progress bar of diagonal stripes in the agent's colour that drift while the part works (still in shots and under
/// reduced motion).
struct StripedBar: View {
    let progress: Double
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = ShotMode.active || reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 20, paused: still)) { context in
            let phase = still ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 10
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line.opacity(0.7))
                    Canvas { canvas, size in
                        var x = -size.height * 2 + phase
                        while x < size.width {
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: size.height))
                            path.addLine(to: CGPoint(x: x + size.height, y: 0))
                            path.addLine(to: CGPoint(x: x + size.height + 5, y: 0))
                            path.addLine(to: CGPoint(x: x + 5, y: size.height))
                            canvas.fill(path, with: .color(Theme.fg.opacity(0.22)))
                            x += 10
                        }
                    }
                    .frame(width: geometry.size.width * progress)
                    .background(tint.opacity(0.85))
                    .clipShape(Capsule())
                }
            }
        }
        .frame(height: 5)
    }
}

// MARK: Plan card

/// The plan as a card: parts by state in one bar, the phase line, hours left and the sync line. Hover opens the whole
/// outline to the left of the rail, the parts a filter hides dimmed.
private struct PlanCard: View {
    @Environment(AppModel.self) private var model
    let rail: GoalRailModel
    let dimmed: Set<String>
    let spend: String?
    @State private var hovering = false

    var body: some View {
        let plan = rail.plan
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text("\(plan.total) parts").font(Theme.ui(12, weight: .bold)).foregroundStyle(Theme.fg)
                Text("\(plan.phases.count) phases · \(rail.agents.count) agents")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            }
            SegmentedBar(parts: plan.parts)
            Text(plan.phaseLine).font(Theme.ui(11)).foregroundStyle(Theme.done).lineLimit(1)
            Theme.hairline2.frame(height: 1)
            HStack {
                Text(plan.hoursLeft >= 1 / 12 ? "about \(SplitSchedule.text(plan.hoursLeft)) left" : "nothing left")
                    .foregroundStyle(Theme.fg3)
                Spacer()
                if let spend { Text(spend).foregroundStyle(Theme.fg3) }
            }
            .font(Theme.ui(11))
            if let sync = rail.sync {
                Theme.hairline2.frame(height: 1)
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9)).foregroundStyle(Theme.fg3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sync.text).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                        if let alert = sync.alert { Text(alert).foregroundStyle(Theme.block) }
                    }
                }
                .font(Theme.ui(10.5))
                .clickRuns(CommandInvocation(name: "goal.mirror.open"))
            }
        }
        // Flat: the plan is content, not a control, so a hairline under it and spacing stand for the card.
        .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .overlay(alignment: .topLeading) {
            if hovering || model.goals.outlineShown {
                PlanOutline(rail: rail, dimmed: dimmed)
                    .frame(width: 360)
                    .offset(x: -372, y: -20)
                    .shotRegion(.goalOutline)
                    .allowsHitTesting(false)
                    .zIndex(20)
            }
        }
        .zIndex(hovering ? 20 : 0)
    }
}

/// The plan's parts as one bar of segments: done first, then landed, working, waiting, stalled.
struct SegmentedBar: View {
    let parts: [GoalRailModel.Part]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(parts) { part in
                let tint: Color = switch part.state {
                case .done: Theme.done
                case .pr, .green, .merged: Theme.done.opacity(0.55)
                case .working: Theme.busy
                case .stalled: Theme.block
                default: Theme.line
                }
                RoundedRectangle(cornerRadius: 2).fill(tint).frame(height: 7)
                    .overlay {
                        if part
                            .state ==
                            .working
                        {
                            Hatching(color: Theme.fg.opacity(0.35)).clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                    }
            }
        }
    }
}

/// The hover outline: phases, their parts with state, agent, what each waits for and its time; the parts a filter hides
/// are dimmed, not removed.
private struct PlanOutline: View {
    let rail: GoalRailModel
    let dimmed: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rail.plan.phases) { phase in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(phase.name).font(Theme.ui(12, weight: .bold)).foregroundStyle(Theme.fg)
                        Text("\(phase.done)/\(phase.total)").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                    }
                    ForEach(rail.plan.parts.filter { $0.phase == phase.name }) { part in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(part.number).font(Theme.ui(11.5, weight: .bold)).foregroundStyle(Theme.fg)
                                .frame(width: 22, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(part.title).font(Theme.ui(12)).foregroundStyle(Theme.fg).lineLimit(1)
                                Text([
                                    PartWords.state(part),
                                    part.agent,
                                    PartWords.waits(part),
                                    PartWords.eta(minutes: part.estimate),
                                ]
                                .compactMap(\.self).joined(separator: " · "))
                                    .font(Theme.ui(10.5)).foregroundStyle(Theme.fg3).lineLimit(1)
                            }
                        }
                        .opacity(dimmed.contains(part.id) ? 0.35 : 1)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline2))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

// MARK: How close

/// A ring for the confidence, a bar per lens against its bar, and the done-when lines with their evidence.
private struct HowClose: View {
    let close: GoalRailModel.Close

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ScoreRing(score: close.score?.value, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(close
                        .criteriaTotal == 0 ? "No done-when lines yet" :
                        "\(close.criteriaMet) of \(close.criteriaTotal) done-when met")
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg)
                    Text("\(close.lenses.count { $0.met }) of \(close.lenses.count) bars at their bar")
                        .font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                }
            }
            ForEach(close.lenses, id: \.lens) { lens in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(lens.lens.title).foregroundStyle(Theme.fg2)
                        Spacer()
                        Text((lens.score.map(GoalBarTable.number) ?? "–") + " / " + GoalBarTable.number(lens.bar))
                            .foregroundStyle(lens.met ? Theme.done : Theme.fg3)
                    }
                    .font(Theme.ui(11))
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.line.opacity(0.7))
                            Capsule().fill(lens.met ? Theme.done : Theme.busy)
                                .frame(width: geometry.size.width * lens.progress)
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
    }
}

// MARK: The dock

/// The plum dock at the rail's foot: Add a task, Change pace, GOAL.md and Pause or Resume; its tab carries the goal and
/// its state.
struct GoalDock: View {
    @Environment(AppModel.self) private var model
    let running: AppModel.RunningGoal

    var body: some View {
        let paused = running.phase == .paused
        let finished = running.phase == .done || running.phase == .failed
        ActionsDock(
            tab: DockTab(
                text: "\(running.dockName) · \(running.phase.title)",
                mark: running.phase == .running ? .working : running.phase.needsAttention ? .lit(.block) : .none
            ),
            actions: finished ? [
                DockAction("GOAL.md", glyph: "doc.text", command: "goal.doc", scope: "goallead"),
            ] : [
                DockAction("Add a task", glyph: "plus", command: "swarm.task.add", scope: "goallead"),
                DockAction("Change pace", glyph: "speedometer", command: "lead.pace", scope: "goallead"),
                DockAction("GOAL.md", glyph: "doc.text", command: "goal.doc", scope: "goallead"),
                DockAction(
                    paused ? "Resume" : "Pause", glyph: paused ? "play.fill" : "pause.fill", command: "swarm.pause",
                    scope: "goallead"
                ),
            ],
            under: { _ in EmptyView() }
        )
    }
}
