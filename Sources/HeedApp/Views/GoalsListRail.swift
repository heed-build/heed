import HeedCore
import SwiftUI

// The Goals list rail, as the Sessions list is built: a filter field with `+` and the fold button, one segmented
// controls bar (Group, Sort, Filter and the quiet/dense cell), then the goals in groups by state (or by repo), each
// goal a title and the one line that says where it is, parts done and its confidence. What a goal is, how groups are
// ordered and what the cells say is HeedCore's (`GoalPhase`, `GoalGlance`, `GoalsListView`); this draws it.

// MARK: The state glyphs

/// A goal's state, in the 20 pt glyph column: a pulsing amber dot when it needs you, the working glyph while it runs,
/// a dashed ring while it is planned, an amber triangle when stalled, a red cross when failed, two bars when paused, a
/// green check when done, a box when archived.
struct GoalPhaseGlyph: View {
    let phase: GoalPhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch phase {
            case .needsYou: pulse
            case .running: WorkingGlyphView(size: 12)
            case .planning:
                Circle().strokeBorder(Theme.ask, style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 2.2]))
                    .frame(width: 13, height: 13)
            case .stalled: Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.block)
            case .failed: Image(systemName: "xmark.circle").foregroundStyle(Theme.err)
            case .paused: Image(systemName: "pause").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.fg3)
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.done)
            case .archived: Image(systemName: "archivebox").foregroundStyle(Theme.fg4)
            }
        }
        .font(.system(size: 13))
        .frame(width: CGFloat(SessionListLayout.glyphColumn), height: 20)
        .accessibilityLabel(phase.title)
    }

    private var pulse: some View {
        let still = ShotMode.active || reduceMotion
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { context in
            let time = ShotMode.active ? 0.4 : context.date.timeIntervalSinceReferenceDate
            let phase = (time.truncatingRemainder(dividingBy: 1.6)) / 1.6
            ZStack {
                Circle().fill(Theme.block.opacity(0.45 * (1 - phase))).frame(
                    width: 9 + 8 * phase,
                    height: 9 + 8 * phase
                )
                Circle().fill(Theme.block).frame(width: 9, height: 9)
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// The confidence as a small ring with no number: green from 7.5, amber from 5, red under; dashed when nothing scored
/// it yet.
struct ConfidenceRing: View {
    let score: Double?
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 2)
            if let score {
                Circle().trim(from: 0, to: min(max(score / 10, 0), 1))
                    .stroke(tint(score), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
        .opacity(score == nil ? 0.5 : 1)
    }

    private func tint(_ score: Double) -> Color { score >= 7.5 ? Theme.done : score >= 5 ? Theme.block : Theme.err }
}

// MARK: The top: filter field, new goal, and the controls bar

/// The filter field in the rail's header, the one filter look: the search glyph, `Filter goals` or what is typed with
/// its caret, and "2 of 9" only while there is filter text. A click starts typing (`session.filter`, as everywhere).
struct GoalsFilterField: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let typing = model.filtering && model.view == .goals
        let text = model.filter(for: .goals)
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.fg3)
            if typing {
                CaretText(input: model.filterCaret, caret: Theme.filter).lineLimit(1)
            } else if text.isEmpty {
                Text("Filter goals").font(Theme.ui(13)).foregroundStyle(Theme.fieldPlaceholder).lineLimit(1)
            } else {
                Text(text).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            }
            Spacer(minLength: 0)
            if typing || !text.isEmpty {
                Text("\(model.goals.rows.count) of \(model.goals.snapshot.goals.count)")
                    .font(Theme.ui(12.5).monospacedDigit()).foregroundStyle(Theme.fg2).lineLimit(1).fixedSize()
            }
            if !text.isEmpty, !typing {
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                    .contentShape(Rectangle())
                    .tap { model.clearFilter(.goals) }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: FacetFilterBar.height)
        .fieldSurface(ring: typing ? Theme.filter : nil)
        .contentShape(Rectangle())
        .tap(radius: 10) { if !typing { model.perform(CommandInvocation(name: "session.filter")) } }
        .shotRegion(.filterPill)
        .axID("goals-filter")
    }
}

/// `+`: a new goal (`goal.new`).
struct GoalsNewButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.fg2)
            .frame(width: FacetFilterBar.height, height: FacetFilterBar.height)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline2))
            .contentShape(Rectangle())
            .tap(radius: 10) { model.perform(CommandInvocation(name: "goal.new")) }
            .help("New goal (\(model.keyText(for: "goal.new", in: model.goals.scope)))")
            .axID("goals-new")
    }
}

/// One segmented bar: Group, Sort, Filter, and the narrow quiet or dense cell. Each cell shows its glyph and its value;
/// a click takes the next one (the same as `:goals.group` and the others); a cell not at its default is tinted.
struct GoalsControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let view = model.goals.listView
        HStack(spacing: 0) {
            cell(.group, view, symbol: "line.3.horizontal.decrease")
            divider
            cell(.sort, view, symbol: "arrow.up.arrow.down")
            divider
            cell(.show, view, symbol: "line.3.horizontal.decrease.circle")
            divider
            cell(.rows, view, symbol: view.dense ? "line.3.horizontal" : "rectangle.grid.1x2", wordless: true)
                .frame(width: SessionsControls.toggleWidth)
        }
        .padding(2)
        .frame(height: SessionsControls.height)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline2))
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
        .axID("goals-controls")
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 16)
    }

    private func cell(
        _ control: GoalsListView.Control, _ view: GoalsListView, symbol: String, wordless: Bool = false
    ) -> some View {
        let changed = view.isChanged(control)
        return HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12))
            if !wordless {
                Text(view.value(control)).font(Theme.ui(13)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(changed ? Theme.filter : Theme.fg2)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: SessionsControls.height - 4, maxHeight: SessionsControls.height - 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(changed ? Theme.filter.opacity(0.14) : .clear))
        .contentShape(Rectangle())
        .tap(radius: 8) { model.perform(CommandInvocation(name: command(control))) }
        .help("\(control.title): \(view.value(control)). A click takes the next (\(command(control)))")
        .axID("goals-\(control.rawValue)")
    }

    private func command(_ control: GoalsListView.Control) -> String {
        switch control {
        case .group: "goals.group"
        case .sort: "goals.sort"
        case .show: "goals.show"
        case .rows: "goals.rows"
        }
    }
}

// MARK: The list

/// The groups and their goals; shut, the glyph column alone with a `!` where a goal needs you.
struct GoalsListBody: View {
    @Environment(AppModel.self) private var model
    @Environment(\.railCollapsed) private var shut

    var body: some View {
        let goals = model.goals
        let view = goals.listView
        let indexes = Dictionary(goals.rows.enumerated().map { ($1.id, $0) }) { first, _ in first }
        if shut {
            VStack(spacing: 2) {
                ForEach(goals.sections.flatMap(\.entries)) { entry in
                    shutRow(entry, index: indexes[entry.id] ?? 0)
                }
                Color.clear.frame(height: 76)
            }
        } else if goals.sections.isEmpty {
            Text(goals.snapshot.goals.isEmpty ? "No goals yet" : "No goals match")
                .font(Theme.mono(12)).foregroundStyle(Theme.fg4)
                .frame(maxWidth: .infinity).padding(.vertical, 30)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(goals.sections.enumerated()), id: \.element.id) { position, section in
                    let folded = view.grouping != .none && model.isRailGroupFolded(rail: "goals", group: section.key)
                    VStack(spacing: 0) {
                        if view.grouping != .none {
                            GoalGroupHeader(section: section, folded: folded, dense: view.dense, first: position == 0)
                        } else {
                            Color.clear.frame(height: 4)
                        }
                        if !folded {
                            ForEach(section.entries) { entry in
                                GoalListRow(entry: entry, index: indexes[entry.id] ?? 0, dense: view.dense)
                            }
                        }
                    }
                }
                // Room for the foot, which is pinned over the rail's bottom.
                Color.clear.frame(height: 150)
            }
        }
    }

    private func shutRow(_ entry: GoalsListView.Entry, index: Int) -> some View {
        let goals = model.goals
        let isCursor = index == goals.cursor
        return GoalPhaseGlyph(phase: entry.glance.phase)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .heedSelected(isCursor, radius: 10)
            .heedHover(radius: 10)
            .overlay(alignment: .topTrailing) {
                if entry.glance.phase.needsAttention {
                    Text("!").font(Theme.mono(9, weight: .bold)).foregroundStyle(Theme.ink)
                        .frame(minWidth: 15, minHeight: 15)
                        .background(Capsule().fill(Theme.block))
                        .padding(.top, 3).padding(.trailing, 5)
                }
            }
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .tap(hover: false) { model.clickGoal(index) }
            .help("\(entry.goal.title): \(entry.glance.line)")
            .axID("goal-glyph-\(index + 1)")
    }
}

/// A group's header: the glyph of its state (or the repo's tile) in the glyph column, its name, how many, and the
/// fold slot (`N ›` once folded). The space above it is a margin with the hairline in it, outside the hit area.
struct GoalGroupHeader: View {
    @Environment(AppModel.self) private var model
    let section: GoalsListView.Section
    let folded: Bool
    let dense: Bool
    let first: Bool

    var body: some View {
        VStack(spacing: 0) {
            GroupGapHairline(
                gap: CGFloat(SessionListLayout.gapAbove(first: first, dense: dense)),
                hairline: SessionListLayout.hasHairline(first: first)
            )
            HStack(spacing: CGFloat(SessionListLayout.glyphGap)) {
                tile.frame(width: CGFloat(SessionListLayout.glyphColumn))
                HStack(spacing: 7) {
                    Text(section.title).font(Theme.ui(dense ? 12 : 13, weight: .semibold))
                        .foregroundStyle(dense ? Theme.fg2 : Theme.fg).lineLimit(1)
                    if !folded {
                        Text("\(section.entries.count)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    }
                }
                Spacer(minLength: 4)
                FoldSlot(folded: folded, count: section.entries.count, dense: dense)
            }
            .padding(.horizontal, CGFloat(SessionListLayout.leadingInset))
            .frame(height: CGFloat(dense ? SessionListLayout.headerHeightDense : SessionListLayout.headerHeight))
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .tap(radius: CGFloat(SessionListLayout.hoverRadius)) {
                model.perform(CommandInvocation(
                    name: "rail.toggle", arguments: [RailCollapse.groupKey(rail: "goals", group: section.key)]
                ))
            }
            .help(folded ? "Open the group" : "Fold the group")
            .axID("goals-group-\(section.key)")
        }
    }

    @ViewBuilder private var tile: some View {
        if let phase = section.phase {
            GoalPhaseGlyph(phase: phase)
        } else if let repo = section.repo {
            Text(String(repo.prefix(2))).font(Theme.mono(8, weight: .bold)).foregroundStyle(Theme.ink)
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 5).fill(RepoSwatch.color(repo)))
        } else {
            Image(systemName: "questionmark").font(.system(size: 10)).foregroundStyle(Theme.fg3)
        }
    }
}

/// A goal: its state glyph, the title over the short line that says where it is, parts done and the confidence ring.
/// Dense draws the title alone on one line. Hovering opens the glance beside the list, never over it.
struct GoalListRow: View {
    @Environment(AppModel.self) private var model
    let entry: GoalsListView.Entry
    let index: Int
    let dense: Bool
    @State private var glance = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        let goals = model.goals
        let isCursor = index == goals.cursor
        let focused = goals.focus == .goals && goals.pane != .unassigned
        let facts = entry.glance
        HStack(spacing: CGFloat(SessionListLayout.glyphGap) + 6) {
            GoalPhaseGlyph(phase: facts.phase)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.goal.title)
                    .font(Theme.mono(12.5)).foregroundStyle(entry.goal.status == .archived ? Theme.fg3 : Theme.fg)
                    .lineLimit(1)
                if !dense, !stateLine.isEmpty {
                    Text(stateLine).font(Theme.mono(11))
                        .foregroundStyle(facts.phase == .failed ? Theme.err : facts.phase.needsAttention ? Theme
                            .block : Theme.fg3)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if facts.total > 0 {
                Text("\(facts.done)/\(facts.total)").font(Theme.mono(11)).foregroundStyle(Theme.fg2)
            }
            ConfidenceRing(score: facts.confidence)
        }
        .padding(.horizontal, CGFloat(SessionListLayout.leadingInset))
        .frame(height: CGFloat(goals.listView.rowHeight))
        .heedSelected(isCursor, radius: 12)
        .heedHover(radius: 12)
        .padding(.horizontal, 6)
        .hint(goals.focus == .goals ? model.hintLabel(for: .row(.goals, index)) : nil)
        .contentShape(Rectangle())
        .tap(hover: false) { model.clickGoal(index) }
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.clickGoal(index, open: true) })
        .rightClickMenu {
            guard model.clicksReachLists else { return false }
            model.clickGoal(index)
            return true
        } _: { model.goalMenu(index) }
        .onHover { inside in
            pending?.cancel()
            if inside {
                pending = Task {
                    try? await Task.sleep(for: .milliseconds(320))
                    if !Task.isCancelled { glance = true }
                }
            } else {
                glance = false
            }
        }
        .popover(isPresented: $glance, arrowEdge: .trailing) { GoalGlanceCard(entry: entry) }
        .axID("goal-row-\(index + 1)")
    }

    /// The one line under the title. Grouped by state the group header already says which, so the line gives only why
    /// (`a question`, `quiet 74 min`); otherwise it starts with the state.
    private var stateLine: String {
        let facts = entry.glance
        let byState = model.goals.listView.grouping == .status
        switch facts.phase {
        case .planning, .archived: return byState ? facts.line : facts.phase.title
        case .running, .paused:
            let why = facts.total > 0 || facts.phase == .paused ? facts.line : ""
            return byState ? why : [facts.phase.title, why].filter { !$0.isEmpty }.joined(separator: " · ")
        default: return byState ? facts.line : facts.phase.title + " · " + facts.line
        }
    }
}

/// The glance: the goal, where it is and why, its parts as a bar, what waits for you, and where and when.
struct GoalGlanceCard: View {
    let entry: GoalsListView.Entry

    var body: some View {
        let facts = entry.glance
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                GoalPhaseGlyph(phase: facts.phase)
                Text(entry.goal.title).font(Theme.mono(13, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(2)
                Spacer(minLength: 6)
                ConfidenceRing(score: facts.confidence, size: 22)
            }
            Text(facts.phase.title + " · " + facts.line).font(Theme.mono(11.5))
                .foregroundStyle(facts.phase.needsAttention ? Theme.block : Theme.fg2)
            if facts.total > 0 {
                HStack(spacing: 3) {
                    ForEach(0 ..< facts.total, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(index < facts.done ? Theme.done : Theme.fg.opacity(0.1))
                            .frame(height: 7)
                    }
                }
                Text("\(facts.done) of \(facts.total) parts done").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            }
            Text([entry.repo, "last activity " + Clock.relative(entry.goal.updatedAt)]
                .compactMap(\.self).joined(separator: " · "))
                .font(Theme.mono(11)).foregroundStyle(Theme.fg4)
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
    }
}
