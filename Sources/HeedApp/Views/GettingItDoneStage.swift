import HeedCore
import SwiftUI

// Stage 3, Getting it done: three sliders (how granular, max budget, autonomy), the agent distribution they make drawn
// live beside them (lanes on a time ruler), what it adds up to, an optional Track on GitHub row, and the launch bar.
// The
// numbers are HeedCore's (`GettingItDone`, `SplitDistribution`, `LaunchMoment`); every tick of a slider is a new
// distribution, with no model call.

struct GettingItDoneStage: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    /// A slider being dragged: its row and the value under the pointer, until it is let go.
    @State private var dragging: (row: GettingItDone.Row, value: Int)?

    private var sliders: GettingItDone {
        var sliders = wizard.settings
        if let dragging { sliders.set(dragging.row, to: dragging.value) }
        return sliders
    }

    var body: some View {
        let sliders = sliders
        let distribution = model.gettingDistribution(wizard.goal, settings: sliders)
        VStack(alignment: .leading, spacing: 0) {
            Text(summary(distribution)).font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                .padding(.horizontal, 12).padding(.bottom, 10)
            if let distribution {
                HStack(alignment: .top, spacing: 0) {
                    controls(sliders, distribution).frame(width: 360)
                    Theme.hairline.frame(width: 1)
                    LaneBoard(wizard: wizard, distribution: distribution)
                        .padding(.leading, 16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxHeight: .infinity)
                StatTiles(distribution: distribution, wizard: wizard, fleet: model.goals.wizard.fleet)
                LaunchBar(wizard: wizard, sliders: sliders, distribution: distribution)
                    .padding(.top, 12)
            } else {
                VStack(spacing: 12) {
                    BusyLine(goal: wizard.goal)
                    if model.goals.wizard.busy[wizard.goal] == nil {
                        Text("The plan is not split into parts yet.").font(Theme.mono(12.5)).foregroundStyle(Theme.fg3)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 6)
        .shotRegion(.wizardGo)
    }

    private func summary(_: SplitDistribution?) -> String {
        let items = wizard.plan.current?.itemsOrSteps.count ?? 0
        return "\(items) item\(items == 1 ? "" : "s") from the plan · done when: "
            + "\(wizard.criteria.criteria.count) line\(wizard.criteria.criteria.count == 1 ? "" : "s")"
    }

    // MARK: The sliders

    private func controls(_ sliders: GettingItDone, _ distribution: SplitDistribution) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            block(
                .granularity,
                sliders,
                distribution,
                left: "few, big",
                right: "many, small",
                line: GettingItDone.granularityLine(
                    notch: sliders.granularity,
                    parts: distribution.draft.active.count
                )
            )
            block(.budget, sliders, distribution, left: "$5", right: "$100", line: distribution.fitLine)
            block(
                .autonomy,
                sliders,
                distribution,
                left: "ask me everything",
                right: "hands off",
                line: sliders.autonomy.line
            )
            if let suggestion = model.leadSuggestion(wizard.goal, settings: sliders) {
                LeadLine(suggestion: suggestion, taken: sliders.lead != .default)
            }
            TrackRow(wizard: wizard, sliders: sliders, parts: distribution.draft.active.map(\.title))
            Spacer(minLength: 0)
        }
        .padding(.trailing, 16)
    }

    private func block(
        _ row: GettingItDone.Row, _ sliders: GettingItDone, _ distribution: SplitDistribution, left: String,
        right: String, line: String
    ) -> some View {
        let focused = model.goals.wizard.goRow == row
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(row.title).font(Theme.mono(13.5, weight: .bold)).foregroundStyle(Theme.fg)
                Spacer(minLength: 6)
                Text(sliders.value(row, parts: distribution.draft.active.count)).font(Theme.mono(12))
                    .foregroundStyle(Theme.fg)
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(Theme.raised))
                    .overlay(Capsule().strokeBorder(Theme.hairline2))
            }
            SliderTrack(
                position: sliders.position(row), notches: notches(row), focused: focused,
                onDrag: { fraction in dragging = (row, value(row, fraction)) },
                onEnd: { fraction in
                    let final = value(row, fraction)
                    dragging = nil
                    model.perform(CommandInvocation(name: "go.pick", arguments: [row.word, String(final)]))
                }
            )
            HStack {
                Text(left).font(Theme.mono(10.5)).foregroundStyle(Theme.fg4)
                Spacer()
                Text(right).font(Theme.mono(10.5)).foregroundStyle(Theme.fg4)
            }
            Text(line).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .contentShape(Rectangle())
        .axID("go-\(row.word)")
    }

    private func notches(_ row: GettingItDone.Row) -> Int {
        switch row {
        case .granularity: SplitGranularity.notches
        case .budget: 5
        case .autonomy: GoalAutonomy.allCases.count
        case .tracking: 2
        }
    }

    /// The value a place along the track is: a notch, or dollars on the budget's steps.
    private func value(_ row: GettingItDone.Row, _ fraction: Double) -> Int {
        let fraction = min(max(fraction, 0), 1)
        switch row {
        case .granularity: return Int((fraction * Double(SplitGranularity.notches - 1)).rounded()) + 1
        case .budget:
            let range = GettingItDone.budgetRange
            return Int(GettingItDone.snap(range.lowerBound + fraction * (range.upperBound - range.lowerBound)))
        case .autonomy: return Int((fraction * Double(GoalAutonomy.allCases.count - 1)).rounded()) + 1
        case .tracking: return fraction > 0.5 ? 1 : 0
        }
    }
}

/// A flat slider: a hairline track with a tick at every notch, a green fill up to the thumb, and the thumb. A click or
/// a drag anywhere on it sets the value.
private struct SliderTrack: View {
    let position: Double
    let notches: Int
    let focused: Bool
    let onDrag: (Double) -> Void
    let onEnd: (Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width - 18
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.chip).frame(height: 4).padding(.horizontal, 9)
                Capsule().fill(LinearGradient(
                    colors: [GoLook.bottom, Theme.done],
                    startPoint: .leading,
                    endPoint: .trailing
                ))
                .frame(width: max(width * position, 0) + 9, height: 4).padding(.leading, 9)
                ForEach(0 ..< notches, id: \.self) { index in
                    Rectangle().fill(Theme.fg.opacity(0.18)).frame(width: 1, height: 8)
                        .offset(x: 9 + width * Double(index) / Double(max(notches - 1, 1)))
                }
                Circle().fill(Theme.inverse).frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(
                        focused ? Theme.filter : Color.black.opacity(0.25),
                        lineWidth: focused ? 2 : 1
                    ))
                    .shadow(color: Theme.shadow(0.5), radius: 3, y: 1)
                    .offset(x: width * position)
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { onDrag(($0.location.x - 9) / max(width, 1)) }
                .onEnded { onEnd(($0.location.x - 9) / max(width, 1)) })
        }
        .frame(height: 22)
    }
}

/// The quiet line that offers a stronger lead for a complex plan.
private struct LeadLine: View {
    @Environment(AppModel.self) private var model
    let suggestion: LeadSuggestion
    let taken: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(taken ? "The lead runs on the \(suggestion.tier.title.lowercased()) tier." : suggestion.reason)
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            Text(taken ? "Undo" : "Take it").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                .clickRuns(CommandInvocation(name: "go.lead"))
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .axID("go-lead")
    }
}

// MARK: Track on GitHub

/// Track on GitHub: off by default. On, it names the tracker repo, whether each part gets a sub-issue, and what it will
/// publish. Turning it on is the one confirmation.
private struct TrackRow: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    let sliders: GettingItDone
    let parts: [String]

    var body: some View {
        let tracking = sliders.tracking
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Track on GitHub").font(Theme.mono(13.5, weight: .bold)).foregroundStyle(Theme.fg)
                Spacer(minLength: 6)
                Text(tracking.on ? "will publish on launch" : "optional").font(Theme.mono(11.5))
                    .foregroundStyle(Theme.fg3)
                Switch(on: tracking.on)
                    .clickRuns(CommandInvocation(name: "go.pick", arguments: ["tracking", tracking.on ? "0" : "1"]))
            }
            if tracking.on {
                repoField(tracking)
                HStack(spacing: 8) {
                    Text("sub-issues").font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
                    ForEach(GoalTracking.SubIssues.allCases, id: \.self) { choice in
                        Text(choice.title).font(Theme.mono(11.5))
                            .foregroundStyle(tracking.subIssues == choice ? Theme.ink : Theme.fg2)
                            .padding(.horizontal, 9).frame(height: 22)
                            .background(Capsule().fill(tracking.subIssues == choice ? Theme.inverse : Theme.raised))
                            .clickRuns(tracking.subIssues == choice ? nil : CommandInvocation(name: "go.sub"))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(
                        Array(tracking.previewLines(parts: parts, meta: wizard.plan.current?.title ?? "").enumerated()),
                        id: \.offset
                    ) { _, line in
                        Text(line).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, 14)
        .axID("go-tracking")
    }

    @ViewBuilder private func repoField(_ tracking: GoalTracking) -> some View {
        let typing = model.goals.wizard.typing.flatMap { $0.kind == .tracker ? $0 : nil }
        HStack(spacing: 8) {
            Image(systemName: "number").font(.system(size: 11)).foregroundStyle(Theme.fg3)
            if let typing {
                Text(typing.text).font(Theme.mono(12)).foregroundStyle(Theme.fg)
                Rectangle().fill(Theme.done).frame(width: 7, height: 14)
            } else {
                Text(tracking.repo ?? "org/name").font(Theme.mono(12))
                    .foregroundStyle(tracking.repo == nil ? Theme.fieldPlaceholder : Theme.fg)
            }
            Spacer(minLength: 0)
            KeyCap(text: model.wizardKey("go.tracker"))
        }
        .padding(.horizontal, 10).frame(height: 30)
        .fieldSurface(radius: 8, ring: typing == nil ? nil : Theme.done)
        .contentShape(Rectangle())
        .clickRuns(CommandInvocation(name: "go.tracker"))
        if let repo = tracking.repo, let check = model.goals.checks[repo] {
            Text(check.line).font(Theme.mono(11)).foregroundStyle(check.ok ? Theme.done : Theme.err)
        } else if let problem = tracking.problem {
            Text(problem).font(Theme.mono(11)).foregroundStyle(Theme.block)
        }
    }
}

/// A switch: a pill with a knob, green when on.
private struct Switch: View {
    let on: Bool

    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? GoLook.top : Theme.raised2).frame(width: 40, height: 22)
                .overlay(Capsule().strokeBorder(Theme.hairline2))
            Circle().fill(Theme.inverse).frame(width: 16, height: 16).padding(.horizontal, 3)
        }
        .animation(.easeOut(duration: 0.12), value: on)
        .accessibilityLabel(on ? "on" : "off")
    }
}

// MARK: Who does what

/// The distribution as lanes: the lead's spine on top (brief, re-plan, done), a lane per agent with its parts as blocks
/// as wide as their time, on a time ruler. Hover a part to see what it waits on and what it needs; click one to see who
/// could do it and put it on another agent.
private struct LaneBoard: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    let distribution: SplitDistribution
    @State private var hover: String?

    private static let headerWidth = 150.0

    private var metrics: SplitBoardLayout.Metrics {
        var metrics = SplitBoardLayout.Metrics()
        metrics.header = Self.headerWidth
        metrics.top = 26
        metrics.leadHeight = 34
        metrics.rowHeight = 52
        metrics.blockHeight = 40
        return metrics
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Who does what").font(Theme.mono(13.5, weight: .bold)).foregroundStyle(Theme.fg)
                Spacer(minLength: 8)
                Text("hover a part to see what it needs · click to open it").font(Theme.mono(11))
                    .foregroundStyle(Theme.fg4)
                HStack(spacing: 4) {
                    Image(systemName: "diamond.fill").font(.system(size: 7))
                    Text("longest chain").font(Theme.mono(11))
                }
                .foregroundStyle(Theme.block)
            }
            .padding(.top, 14)
            GeometryReader { geometry in
                board(width: geometry.size.width)
            }
            .frame(height: boardHeight)
            Theme.hairline.frame(height: 1)
            PartDetail(wizard: wizard, distribution: distribution)
            Spacer(minLength: 0)
        }
        .shotRegion(.splitBoard)
    }

    private var boardHeight: CGFloat {
        CGFloat(metrics.top + metrics.leadHeight + metrics.rowHeight * Double(max(distribution.agents.count, 1)) + 6)
    }

    private func layout(width: Double) -> SplitBoardLayout {
        var layout = SplitBoardLayout.make(
            schedule: distribution.schedule, rows: distribution.agents.map(\.id), width: width, metrics: metrics
        )
        layout.connect(distribution.draft.active, chain: distribution.schedule.chain)
        return layout
    }

    private func board(width: Double) -> some View {
        let layout = layout(width: width)
        let launch = model.goals.wizard.launching
        let selected = model.goals.wizard.goPart
        let focus = hover ?? selected
        let related = focus.map { related(to: $0) } ?? []
        return ZStack(alignment: .topLeading) {
            ruler(layout)
            spine(layout)
            ForEach(Array(distribution.agents.enumerated()), id: \.element.id) { index, agent in
                lane(layout, index, agent, lit: lit(index, launch))
            }
            links(layout, focus: focus)
            ForEach(distribution.draft.active) { part in
                if let rect = layout.blocks[part.id] {
                    block(part, rect, dim: focus != nil && !related.contains(part.id), launch: launch)
                }
            }
            if let hover, let part = distribution.draft.part(hover), let rect = layout.blocks[hover] {
                tooltip(part, rect, layout)
            }
        }
        .frame(width: width, height: boardHeight, alignment: .topLeading)
    }

    /// Whether the lane's tile has lit up yet in the launch moment.
    private func lit(_ index: Int, _ launch: WizardBrowser.Launch?) -> Bool {
        guard let launch else { return false }
        return Clock.now.timeIntervalSince(launch.at) >= LaunchMoment.lights(index)
    }

    private func related(to id: String) -> Set<String> {
        var set: Set<String> = [id]
        if let part = distribution.draft.part(id) { set.formUnion(part.task.after) }
        for part in distribution.draft.active where part.task.after.contains(id) {
            set.insert(part.id)
        }
        return set
    }

    // MARK: Drawing

    private func ruler(_ layout: SplitBoardLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(layout.ticks.enumerated()), id: \.offset) { _, tick in
                Text(SplitBoardLayout.tickText(tick)).font(Theme.mono(10)).foregroundStyle(Theme.fg4).fixedSize()
                    .offset(x: layout.x(tick) - (tick == 0 ? 0 : 8), y: 2)
            }
            ForEach(0 ..< distribution.agents.count, id: \.self) { index in
                Rectangle().fill(Theme.hairline).frame(width: layout.width, height: 1).offset(y: layout.rowY(index))
            }
        }
    }

    private func spine(_ layout: SplitBoardLayout) -> some View {
        ZStack(alignment: .topLeading) {
            Text("Lead").font(Theme.mono(12)).foregroundStyle(Theme.fg2).offset(x: 6, y: layout.leadY - 8)
            ForEach(Array(layout.moves.enumerated()), id: \.offset) { _, placed in
                let end = placed.move.kind == .done
                Text(symbol(placed.move.kind) +
                    (placed.move.kind == .start ? " brief" : placed.move
                        .kind == .replan ? " re-plan" : end ? " done" : ""))
                    .font(Theme.mono(10.5)).foregroundStyle(Theme.fg3).fixedSize()
                    .help(placed.move.label)
                    .offset(x: end ? placed.x - 46 : placed.x, y: layout.leadY - 8)
            }
        }
    }

    private func symbol(_ kind: SplitSchedule.LeadMove.Kind) -> String {
        switch kind {
        case .start: "▸"
        case .check: "·"
        case .ask: "?"
        case .replan: "⇄"
        case .done: "★"
        }
    }

    private func lane(_ layout: SplitBoardLayout, _ index: Int, _ agent: FleetAgent, lit: Bool) -> some View {
        HStack(spacing: 9) {
            AgentTile(id: agent.id, size: 22, selected: lit)
            Text(agent.name).font(Theme.mono(12.5)).foregroundStyle(lit ? Theme.fg : Theme.fg2).lineLimit(1)
        }
        .frame(width: Self.headerWidth - 8, alignment: .leading)
        .offset(x: 6, y: layout.rowY(index) + (layout.metrics.rowHeight - 22) / 2)
        .help(laneHelp(agent))
    }

    private func laneHelp(_ agent: FleetAgent) -> String {
        let mine = distribution.draft.active.filter { $0.agent == agent.id }
        let hours = mine.reduce(0.0) { $0 + (distribution.schedule.slots[$1.id]?.hours ?? 0) }
        let extra = mine.reduce(0.0) { $0 + (SplitAssign.extra($1, on: agent) ?? 0) }
        return "\(agent.name): \(mine.count) parts, about \(SplitSchedule.text(hours)) · \(agent.plan.title)"
            + (extra > 0 ? " · about $\(Int(extra.rounded(.up))) extra" : "")
    }

    private func links(_ layout: SplitBoardLayout, focus: String?) -> some View {
        Canvas { context, _ in
            for connector in layout.connectors {
                let on = focus != nil && (connector.from == focus || connector.to == focus)
                let color: Color = on ? Theme.fg : connector.onChain ? Theme.block.opacity(0.7) : Theme.fg.opacity(0.16)
                context.stroke(
                    SplitBoardView<EmptyView>.path(connector.points), with: .color(color),
                    style: StrokeStyle(lineWidth: on || connector.onChain ? 1.6 : 1, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .allowsHitTesting(false)
    }

    private func block(
        _ part: SplitPart,
        _ rect: SplitBoardLayout.Rect,
        dim: Bool,
        launch: WizardBrowser.Launch?
    ) -> some View {
        let tint = AgentLook.tint(part.agent ?? "")
        let onChain = distribution.schedule.chain.contains(part.id)
        let number = distribution.draft.number(of: part.id) ?? 0
        let selected = model.goals.wizard.goPart == part.id
        let first = (distribution.schedule.slots[part.id]?.start ?? 1) < 0.3
        let started = launch != nil && first
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("\(number)").font(Theme.mono(11, weight: .semibold)).foregroundStyle(Theme.fg)
                if onChain { Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundStyle(Theme.block) }
                if part.pinned { Image(systemName: "pin.fill").font(.system(size: 7)).foregroundStyle(Theme.fg3) }
            }
            Text(part.title).font(Theme.mono(10.5)).foregroundStyle(Theme.fg2).lineLimit(1).truncationMode(.tail)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(LinearGradient(
                colors: [tint.opacity(started ? 0.36 : 0.22), tint.opacity(started ? 0.22 : 0.10)],
                startPoint: .top,
                endPoint: .bottom
            )))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(
            selected ? Theme.fg : onChain ? Theme.block.opacity(0.75) : Theme.fg.opacity(0.16),
            lineWidth: selected ? 1.5 : 1
        ))
        .opacity(dim ? 0.35 : 1)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hover = part.id } else if hover == part.id { hover = nil }
        }
        .tap(radius: 6, hover: false) {
            model.goals.wizard.goPart = selected ? nil : part.id
        }
        .offset(x: rect.x, y: rect.y)
        .shotRegion(.splitPart, item: part.id)
        .axID("go-part-\(number)")
    }

    private func tooltip(_ part: SplitPart, _ rect: SplitBoardLayout.Rect, _ layout: SplitBoardLayout) -> some View {
        let slot = distribution.schedule.slots[part.id]
        let numbers = Dictionary(distribution.draft.parts.enumerated().map { ($1.id, $0 + 1) }) { first, _ in first }
        let waits = part.task.after.compactMap { numbers[$0].map(String.init) }
        let agent = distribution.agents.first { $0.id == part.agent }
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(numbers[part.id] ?? 0) · \(part.title)").font(Theme.mono(12, weight: .semibold))
                .foregroundStyle(Theme.fg)
            row("agent", agent?.name ?? "")
            row(
                "time",
                "about \(SplitSchedule.text(slot?.hours ?? part.hours)), from hour \(Int((slot?.start ?? 0).rounded()))"
            )
            row("waits on", waits.isEmpty ? "nothing, can start now" : waits.joined(separator: ", "))
            if let done = part.task.doneWhen.first { row("done when", done) }
            if distribution.schedule.chain.contains(part.id) {
                Text("on the longest chain").font(Theme.mono(11)).foregroundStyle(Theme.block)
            }
        }
        .padding(11)
        .frame(width: 270, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline2))
        .shadow(color: Theme.shadow(0.4), radius: 12, y: 4)
        .offset(x: min(max(rect.x, 0), max(layout.width - 280, 0)), y: rect.y + rect.height + 6)
        .allowsHitTesting(false)
        .zIndex(10)
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name).font(Theme.mono(10.5)).foregroundStyle(Theme.fg3).frame(width: 62, alignment: .leading)
            Text(value).font(Theme.mono(10.5)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The part picked on the board: who could do it, best fit first; a click puts it on that agent, and it stays there.
private struct PartDetail: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    let distribution: SplitDistribution

    var body: some View {
        if let id = model.goals.wizard.goPart, let part = distribution.draft.part(id) {
            let number = distribution.draft.number(of: id) ?? 0
            let pinned = model.goals.wizard.pins[id] != nil
            let ranked = SplitAssign.candidates(
                for: part, fleet: model.goals.wizard.fleet, records: model.goals.wizard.records,
                draft: distribution.draft
            ).prefix(max(distribution.agentCount, 2))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text("\(number) · \(part.title)").font(Theme.mono(12.5, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                    Text("about " + SplitSchedule.text(distribution.schedule.slots[id]?.hours ?? part.hours)
                        + (pinned ? " · pinned" : "")).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
                    Spacer(minLength: 0)
                    if pinned {
                        Text("unpin").font(Theme.mono(11.5)).foregroundStyle(Theme.filter)
                            .clickRuns(CommandInvocation(name: "go.unpin"))
                    }
                }
                ForEach(Array(ranked), id: \.id) { candidate in
                    HStack(spacing: 10) {
                        AgentTile(id: candidate.agent.id, size: 20)
                        Text(candidate.agent.name).font(Theme.mono(12)).foregroundStyle(Theme.fg).frame(
                            width: 110,
                            alignment: .leading
                        )
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.chip)
                                Capsule().fill(AgentLook.tint(candidate.agent.id))
                                    .frame(width: geometry.size.width * candidate.fit)
                            }
                        }
                        .frame(width: 90, height: 4)
                        Text("\(candidate.score)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).frame(width: 26)
                        Text(candidate.note ?? candidate.agent.plan.title).font(Theme.mono(11))
                            .foregroundStyle(Theme.fg3).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(candidate.agent.id == part.agent ? Theme.raised : .clear))
                    .contentShape(Rectangle())
                    .tap(radius: 8) {
                        model.perform(CommandInvocation(name: "go.pin", arguments: [candidate.agent.id]))
                    }
                }
            }
            .padding(.top, 4)
            .axID("go-part-detail")
        } else {
            Text("Nothing selected. Hover a part to see what it waits on; click one to see who could do it.")
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).padding(.top, 4)
        }
    }
}

// MARK: What it adds up to

/// The four numbers, flat, with a rule between: time, spend, agents, pull requests.
private struct StatTiles: View {
    let distribution: SplitDistribution
    let wizard: GoalWizard
    let fleet: [FleetAgent]

    var body: some View {
        let repos = Set(distribution.draft.active.compactMap(\.repo)).count
        HStack(alignment: .top, spacing: 0) {
            tile(
                "Time",
                value: "about " + SplitSchedule.text(distribution.hours),
                note: distribution.agentCount > 1 ? "one agent: " + SplitSchedule
                    .text(distribution.schedule.alone) : "one agent",
                fraction: distribution.schedule.alone > 0 ? distribution.hours / distribution.schedule.alone : 1,
                tint: Theme.done
            )
            divider
            tile(
                "Spend",
                value: "$\(Int(distribution.spend.rounded(.up)))",
                note: "of $\(Int(distribution.budget))",
                fraction: distribution.budget > 0 ? distribution.spend / distribution.budget : 0,
                tint: Theme.block
            )
            divider
            VStack(alignment: .leading, spacing: 7) {
                Text("Agents").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(distribution.agents.count)").font(Theme.mono(20, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                    Text("of \(max(fleet.count, distribution.agents.count)) available").font(Theme.mono(11.5))
                        .foregroundStyle(Theme.fg3)
                }
                HStack(spacing: 6) {
                    ForEach(fleet) { agent in
                        AgentTile(id: agent.id, size: 22)
                            .opacity(distribution.agents.contains { $0.id == agent.id } ? 1 : 0.28)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
            divider
            tile(
                "Pull requests",
                value: "\(distribution.draft.active.count)",
                note: "in \(max(repos, 1)) repo\(repos == 1 ? "" : "s")",
                fraction: 1,
                tint: Theme.busy
            )
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        .axID("go-stats")
    }

    private var divider: some View { Theme.hairline.frame(width: 1, height: 58) }

    private func tile(_ title: String, value: String, note: String, fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(Theme.mono(20, weight: .semibold)).foregroundStyle(Theme.fg)
                Text(note).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.chip)
                    Capsule().fill(tint).frame(width: geometry.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
    }
}

// MARK: The launch bar

/// The one boxed thing: what is about to happen in a line, what it is checked by, and the deep-green button. Pressed,
/// the
/// button says what is happening while the lanes' agents light up one by one, then the goal's page opens.
private struct LaunchBar: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    let sliders: GettingItDone
    let distribution: SplitDistribution

    var body: some View {
        let launch = model.goals.wizard.launching
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(distribution.draft.active.count) parts on \(distribution.agents.count) agent"
                    +
                    "\(distribution.agents.count == 1 ? "" : "s"), about \(SplitSchedule.text(distribution.hours)), up to $\(Int(sliders.budget))")
                    .font(Theme.mono(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Text(sliders.autonomy.line).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).lineLimit(2)
                HStack(spacing: 12) {
                    ForEach(GettingItDone.launchChecks(
                        plan: wizard.plan.current != nil, doneWhenLines: wizard.criteria.criteria.count,
                        fits: distribution.fits
                    ), id: \.self) { check in
                        Text("✓ " + check).font(Theme.mono(11)).foregroundStyle(Theme.done)
                    }
                    ForEach(sliders.autonomy.checks, id: \.self) { check in
                        Text("· " + check).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                    }
                    if sliders.tracking.on, let repo = sliders.tracking.repo {
                        Text("✓ GitHub: \(repo)").font(Theme.mono(11)).foregroundStyle(Theme.done)
                    }
                }
                .lineLimit(1)
            }
            Spacer(minLength: 12)
            button(launch)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .raisedCard(radius: 14, accent: Theme.done)
        .shotRegion(.goWhatHappens)
        .axID("go-launch-bar")
    }

    private func button(_ launch: WizardBrowser.Launch?) -> some View {
        let steps = launch.map { LaunchMoment.steps(agents: $0.agents, tracking: $0.tracking) } ?? []
        return TimelineView(.animation(minimumInterval: 0.1, paused: launch == nil || ShotMode.active)) { _ in
            let elapsed = launch.map { Clock.now.timeIntervalSince($0.at) } ?? 0
            HStack(spacing: 10) {
                WorkingGlyphView(size: 13)
                Text(launch == nil ? "Get it done" : LaunchMoment.line(steps, at: elapsed) ?? "Briefing the agents")
                    .font(Theme.mono(15, weight: .semibold)).lineLimit(1)
                if launch == nil { KeyCap(text: model.wizardKey("go.start")) }
            }
            .foregroundStyle(GoLook.onGreen)
            .padding(.horizontal, 28)
            .frame(minWidth: 220, minHeight: 50)
            .background(GoLook.fill(radius: 12))
            .shadow(color: GoLook.top.opacity(launch == nil ? 0.25 : 0.5), radius: launch == nil ? 8 : 14)
        }
        .fixedSize()
        .clickRuns(launch == nil ? CommandInvocation(name: "go.start") : nil)
        .axID("go-start")
    }
}
