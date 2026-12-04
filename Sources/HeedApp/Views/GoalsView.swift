import HeedCore
import SwiftUI

/// Goals (`view.goals`): the goals in a list on the left, each with its score ring and where it stands; on the right
/// the goal under the cursor, as an overview (what it is, its numbers, the sessions and chats on it, their PRs, where
/// the work was left) or as its GOAL.md with its versions (`goal.doc`).
struct GoalsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let goals = model.goals
        ZStack(alignment: .top) {
            if let wizard = goals.wizard.current {
                GoalWizardView(wizard: wizard).section()
            } else {
                list
            }
            if let goal = goals.wizard.tldr {
                Theme.scrim.opacity(0.55).ignoresSafeArea()
                    // hover-exempt: backdrop: a click away dismisses
                    .onTapGesture { model.perform(CommandInvocation(name: "goal.tldr")) }
                WizardTLDRView(goal: goal).padding(.horizontal, 32).padding(.top, 60)
            }
        }
    }

    /// The goals and the goal under the cursor, as Goals is outside the wizard.
    private var list: some View {
        let goals = model.goals
        return GeometryReader { geometry in
            HStack(spacing: Theme.gap) {
                GoalList()
                    .frame(width: geometry.size.width < 1000 ? 260 : 320)
                    .frame(height: geometry.size.height)
                    .section()
                    .shotRegion(.goalsList)
                // The board is columns, each its own section on the canvas; every other pane is one section.
                let onBoard = goals.pane == .board && goals.selected != nil
                VStack(spacing: onBoard ? Theme.gap : 0) {
                    if goals.pane == .unassigned || goals.selected != nil {
                        if onBoard {
                            GoalPaneBar().section().shotRegion(.goalPaneBar)
                        } else {
                            GoalPaneBar().shotRegion(.goalPaneBar)
                        }
                    }
                    Group {
                        if goals.pane == .unassigned {
                            UnassignedPane()
                        } else if let goal = goals.selected {
                            switch goals.pane {
                            case .overview, .unassigned:
                                if let page = model.goalPage(goal.id) {
                                    GoalBoardPage(goal: goal, page: page).shotRegion(.goalPage)
                                } else {
                                    GoalOverviewPane(goal: goal).shotRegion(.goalsOverview)
                                }
                            case .doc: GoalDocPane(goal: goal).shotRegion(.goalsDoc)
                            case .board: GoalBoardPane(goal: goal).shotRegion(.goalsBoard)
                            case .reviewers: GoalReviewersPane(goal: goal)
                            case .personas: GoalPersonasPane(goal: goal)
                            case .evaluations: GoalEvaluationsPane(goal: goal)
                            case .plan: GoalPlanPane(goal: goal)
                            case .agents: GoalAgentsPane(goal: goal)
                            case .map: GoalMapPane(goal: goal)
                            }
                        } else {
                            EmptyState(
                                title: goals.snapshot.goals.isEmpty ? "No goals yet" : "Nothing matches",
                                detail: goals.unavailable
                                    ? "goals.sqlite could not be opened, so goals are not kept. The log says why."
                                    : "A goal is long-running work that sessions, chats and PRs belong to, with a GOAL.md "
                                    + "every agent on it reads first.",
                                actions: [EmptyState.Action("New goal", "goal.new")],
                                pointer: EmptyState.Action("Goals", "tutor", arguments: ["goals"]),
                                pointerText: "New here? The tutor shows"
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                }
                .modifier(PaneSection(onBoard: onBoard))
                .frame(maxWidth: .infinity)
                .frame(height: geometry.size.height, alignment: .top)
            }
        }
    }
}

/// Every pane but the board is one rounded section; the board's columns are sections themselves.
private struct PaneSection: ViewModifier {
    let onBoard: Bool

    func body(content: Content) -> some View {
        if onBoard { content } else { content.section() }
    }
}

// MARK: The list

private struct GoalList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let goals = model.goals
        // The keys of the pane that is open: a goal's action shows only where its key acts on the goal.
        let scope = goals.scope
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                SectionHeader(title: "Goals · \(goals.snapshot.goals.count)")
                Spacer(minLength: 8)
                FilterPill(view: .goals)
                if model.binds("goal.new", in: scope) { KeyHint("goal.new", scope: scope, label: "new") }
            }
            .padding(.horizontal, 18)
            .frame(height: 44)
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            ListScroll {
                VStack(spacing: 0) {
                    ForEach(Array(goals.rows.enumerated()), id: \.element.id) { index, goal in
                        GoalRow(
                            goal: goal, links: goals.snapshot.links(of: goal.id),
                            swarm: goals.snapshot.activeSwarm(of: goal.id), progress: goals.progress(of: goal),
                            next: goals.shownGuide(of: goal)?.next, page: model.pageRow(goal),
                            isCursor: index == goals.cursor,
                            focused: goals.focus == .goals && goals.pane != .unassigned
                        )
                        .hint(goals.focus == .goals ? model.hintLabel(for: .row(.goals, index)) : nil)
                        .contentShape(Rectangle())
                        .tap { model.clickGoal(index) }
                        .simultaneousGesture(TapGesture(count: 2).onEnded { model.clickGoal(index, open: true) })
                        .rightClickMenu {
                            guard model.clicksReachLists else { return false }
                            model.clickGoal(index)
                            return true
                        } _: { model.goalMenu(index) }
                    }
                }
            }
            Spacer(minLength: 0)
            Theme.line.frame(height: 1)
            UnassignedRow()
            Theme.line.frame(height: 1)
            FlowLayout(spacing: 14, lineSpacing: 6) {
                if model.binds("goal.focus", in: scope) {
                    KeyHint("goal.focus", scope: scope, label: "what is on it")
                }
                KeyHint("goal.doc", scope: scope, label: "GOAL.md")
                KeyHint("goal.reviewers", scope: scope, label: "reviewers")
                if model.binds("goal.archive", in: scope) { KeyHint("goal.archive", scope: scope, label: "archive") }
                KeyHint("session.filter", label: "filter")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct GoalRow: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal
    let links: [GoalLink]
    let swarm: GoalSwarm?
    /// How far it is, and its next step while its card shows.
    let progress: GoalProgress
    let next: GoalGuide.Step?
    /// A goal with a page (it went through Go): its row reads as the page does.
    let page: AppModel.PageRow?
    let isCursor: Bool
    let focused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ScoreRing(score: goal.score)
                .help(goal.score == nil ? "No score yet" : progress.confidence?.basis ?? "")
            VStack(alignment: .leading, spacing: 3) {
                Text(goal.title)
                    .font(Theme.ui(13, weight: .semibold))
                    .foregroundStyle(goal.status == .archived ? Theme.fg3 : Theme.fg)
                    .lineLimit(1)
                Text(page?.subline ?? subline).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                Text(page?.progress ?? progress.line).font(Theme.mono(11)).foregroundStyle(Theme.fg2).lineLimit(1)
                if let page {
                    if let next = page.next {
                        // The page's one next step: `i` answers it there.
                        HStack(spacing: 6) {
                            Text("next").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                            KeyCap(text: model.keyText(for: "page.answer", in: "goalpage"))
                            Text(next.title.replacingOccurrences(of: "Your next step: ", with: ""))
                                .font(Theme.ui(11.5)).foregroundStyle(Theme.block).lineLimit(1)
                        }
                        .padding(.top, 1)
                    }
                } else if let next {
                    // Not a button: the row's key acts on the goal under the cursor, which may be another.
                    HStack(spacing: 6) {
                        Text("next").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                        KeyCap(text: model.goalKeyText(next.command))
                        Text(next.step.title.lowercased()).font(Theme.ui(11.5)).foregroundStyle(Theme.block)
                            .lineLimit(1)
                    }
                    .padding(.top, 1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isCursor ? (focused ? Theme.bg3 : Theme.bg2) : .clear)
        .overlay(alignment: .leading) { if isCursor, focused { Theme.block.frame(width: 2) } }
    }

    private var subline: String {
        let sessions = links.count { $0.kind == .session }
        let chats = links.count { $0.kind == .chat }
        var parts: [String] = []
        if goal.status != .active { parts.append(goal.status.rawValue) }
        parts.append(sessions == 1 ? "1 session" : "\(sessions) sessions")
        if chats > 0 { parts.append(chats == 1 ? "1 chat" : "\(chats) chats") }
        if let swarm {
            parts.append("swarm \(swarm.status == .planning && swarm.isApproved ? "approved" : swarm.status.rawValue)")
        }
        parts.append("v\(goal.version)")
        return parts.joined(separator: " · ")
    }
}

// MARK: Overview

private struct GoalOverviewPane: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        let overview = model.goalOverview(goal)
        let doc = model.goals.snapshot.docs[goal.id]
        let goals = model.goals
        ListScroll {
            VStack(alignment: .leading, spacing: 18) {
                GoalHeader(goal: goal, statement: doc?.goal ?? "")
                if let guide = goals.shownGuide(of: goal) { GoalGuideCard(guide: guide).shotRegion(.goalGuide) }
                // The score, the criteria and the items are What is left's, once; one quiet line counts the rest.
                Text([
                    overview.sessions == 1 ? "1 session" : "\(overview.sessions) sessions",
                    overview.pulls.isEmpty ? "no PRs yet" : "\(overview.merged) of \(overview.pulls.count) PRs merged",
                ].joined(separator: " · "))
                    .font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                    .padding(.top, -8)
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        GoalLeftPanel(goal: goal).shotRegion(.goalLeft)
                        GoalMatrix(goal: goal).shotRegion(.goalMatrix)
                        OnTheGoal(rows: overview.rows)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        // A goal fed by sources (or with one proposed) shows them first: they are its work.
                        let sourced = !goals.snapshot.sources(of: goal.id).sources.isEmpty
                            || goals.snapshot.sources(of: goal.id).proposal != nil
                        if sourced { GoalSourcesPanel(goal: goal).shotRegion(.goalSources) }
                        HowHappy(goal: goal).shotRegion(.goalHappy)
                        GoalSwarmPanel(goal: goal).shotRegion(.goalSwarm)
                        GoalMirrorPanel(goal: goal).shotRegion(.goalMirror)
                        Panel(title: "Resulting PRs", note: overview.pulls.isEmpty ? "" : "\(overview.pulls.count)") {
                            if overview.pulls.isEmpty {
                                Quiet("None yet: PRs the goal's sessions open show here.")
                            }
                            ForEach(overview.pulls) { pull in
                                HStack(spacing: 8) {
                                    Text("#" + String(pull.ref.number)).font(Theme.mono(11.5))
                                        .foregroundStyle(Theme.fg3)
                                    Text(pull.title ?? pull.ref.repo.name).font(Theme.ui(12.5)).lineLimit(1)
                                    Spacer(minLength: 6)
                                    PullWord(state: pull.state)
                                }
                                .clickRuns(CommandInvocation(name: "overlay.item", target: .pull(pull.ref)))
                            }
                        }
                        NeedsYou(goal: goal, rows: overview.rows, questions: doc?.openQuestions ?? [])
                        Panel(title: "Last time", note: overview.lastTime.map { Clock.relative($0.at) } ?? "") {
                            if let last = overview.lastTime {
                                Text(last.title).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
                                Text(last.summary).font(Theme.ui(12.5)).foregroundStyle(Theme.fg)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Quiet("Where the work was left shows here once the ledger has a summary of one of "
                                    + "the goal's sessions.")
                            }
                        }
                        // Not fed by sources: where to add one, last.
                        if !sourced { GoalSourcesPanel(goal: goal).shotRegion(.goalSources) }
                    }
                    .frame(width: 340)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

/// The goal's title, version and statement, and the goal's keys.
struct GoalHeader: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal
    let statement: String

    var body: some View {
        let scope = model.goals.scope
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(goal.title).font(Theme.ui(24, weight: .semibold)).lineLimit(1)
                Text("v\(goal.version)").font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                    .help("GOAL.md, version \(goal.version)")
                if goal.status != .active { PullWord(state: goal.status.rawValue) }
                if model.tldrBadge(goal.id) != nil { TLDRChip(goal: goal.id) }
                Spacer(minLength: 12)
                if model.binds("goal.sharpen", in: scope) {
                    KeyHint("goal.sharpen", scope: scope, label: "sharpen", color: Theme.fg2)
                }
                if model.binds("goal.edit", in: scope) {
                    KeyHint("goal.edit", scope: scope, label: "edit", color: Theme.fg2)
                }
                if model.binds("goal.archive", in: scope) {
                    KeyHint(
                        "goal.archive", scope: scope, label: goal.status == .archived ? "bring back" : "archive",
                        color: Theme.fg2
                    )
                }
            }
            if !statement.isEmpty {
                Text(statement).font(Theme.ui(13.5)).foregroundStyle(Theme.fg2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The sessions and chats on the goal, newest first: ⇥ moves the cursor here, ↩ goes to one.
private struct OnTheGoal: View {
    @Environment(AppModel.self) private var model
    let rows: [GoalOverview.Row]

    var body: some View {
        let goals = model.goals
        Panel(title: "On this goal", note: "\(rows.count)") {
            if rows.isEmpty {
                Quiet("Nothing yet. On a session, 'g… :goal.attach puts it here, or right-click it.")
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    let isCursor = goals.focus == .links && index == goals.linkCursor
                    HStack(spacing: 10) {
                        if let state = row.state { StateGlyph(state: state) } else {
                            Circle().strokeBorder(Theme.line, lineWidth: 1.5).frame(width: 12, height: 12)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title).font(Theme.ui(13, weight: .medium)).lineLimit(1)
                            Text([row.place, row.link.kind == .chat ? "chat" : nil, row.open ? nil : "closed"]
                                .compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                                .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        if isCursor {
                            KeyHint("goal.open", scope: "goals", label: row.open ? "go there" : "closed")
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 44)
                    .background(isCursor ? Theme.bg3 : .clear)
                    .overlay(alignment: .leading) { if isCursor { Theme.block.frame(width: 2) } }
                    .hint(goals.focus == .links ? model.hintLabel(for: .row(.goals, index)) : nil)
                    .contentShape(Rectangle())
                    .tap { model.clickGoalLink(index) }
                    .simultaneousGesture(TapGesture(count: 2).onEnded { model.clickGoalLink(index, open: true) })
                    .rightClickMenu {
                        guard model.clicksReachLists else { return false }
                        model.clickGoalLink(index)
                        return true
                    } _: { model.goalLinkMenu(index) }
                }
            }
        }
    }
}

/// A state in words: merged, open, closed, done, archived.
struct PullWord: View {
    let state: String

    var body: some View {
        Text(state)
            .font(Theme.mono(11))
            .foregroundStyle(state == "merged" || state == "done" ? Theme.done : Theme.fg2)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
            .fixedSize()
    }
}

struct Quiet: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: GOAL.md

private struct GoalDocPane: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        let goals = model.goals
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text("GOAL.md").font(Theme.ui(16, weight: .semibold))
                    Text("v\(goal.version) · \(goal.updatedAt.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(Theme.mono(11)).foregroundStyle(Theme.fg2)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
                    Spacer(minLength: 12)
                    if goals.draft != nil {
                        KeyHint(keys: "<Esc>", label: "save", color: Theme.fg2)
                        Text("Cancel").font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                            .tap { model.endGoalEditing() }
                    } else {
                        KeyHint("goal.edit", scope: goals.scope, label: "edit", color: Theme.fg2)
                        KeyHint("goal.doc", scope: goals.scope, label: "overview", color: Theme.fg2)
                    }
                }
                if goals.draft != nil {
                    GoalEditor()
                } else if let doc = goals.snapshot.docs[goal.id] {
                    ListScroll { RenderedGoal(doc: doc).frame(maxWidth: .infinity, alignment: .leading) }
                }
                Text(Paths.tilde(goals.files.doc(goal.id).path))
                    .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.head)
                    .help("Agents on this goal are told to read this file first")
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
            VStack(alignment: .leading, spacing: 16) {
                GoalProposals(goal: goal).shotRegion(.goalProposals)
                GoalVersions(goal: goal).shotRegion(.goalVersions)
            }
            .frame(width: 360)
        }
        .padding(20)
    }
}

/// The doc as sections, the way the file reads.
private struct RenderedGoal: View {
    let doc: GoalDoc

    var body: some View {
        let gaps = GoalDocGaps.of(doc)
        VStack(alignment: .leading, spacing: 16) {
            section("Goal") {
                if gaps.contains(.noStatement) {
                    Unfinished(gap: .noStatement)
                } else {
                    Text(doc.goal).font(Theme.ui(14)).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    if gaps.contains(.thinStatement) { Unfinished(gap: .thinStatement) }
                }
            }
            section("Not the goal") {
                if gaps.contains(.noNotTheGoal) { Unfinished(gap: .noNotTheGoal) } else { bullets(doc.notTheGoal) }
            }
            section("Done when") {
                if gaps.contains(.noDoneWhen) { Unfinished(gap: .noDoneWhen) }
                ForEach(Array(doc.doneWhen.enumerated()), id: \.offset) { index, criterion in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: criterion.met ? "checkmark.square" : "square")
                            .foregroundStyle(criterion.met ? Theme.done : Theme.fg3)
                        Text(criterion.text).font(Theme.ui(13)).fixedSize(horizontal: false, vertical: true)
                        if let evidence = criterion.evidence {
                            Text(evidence).font(Theme.mono(11)).foregroundStyle(Theme.block)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.block.opacity(0.12)))
                        } else if !criterion.met, gaps.contains(.vagueCriterion(index)) {
                            Text(GoalDocGaps.prompt(.vagueCriterion(index))).font(Theme.mono(11))
                                .foregroundStyle(Theme.block).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            section("Open questions") { bullets(doc.openQuestions) }
            section("Decisions") {
                if doc.decisions.isEmpty { empty }
                ForEach(Array(doc.decisions.enumerated()), id: \.offset) { _, decision in
                    (Text("· " + decision.text).foregroundStyle(Theme.fg)
                        + Text(decision.source.map { "  (\($0))" } ?? "").foregroundStyle(Theme.fg3))
                        .font(Theme.ui(13)).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(doc.extras, id: \.heading) { extra in
                section(extra.heading) {
                    Text(extra.body).font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var empty: some View { Text("None yet.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3) }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionHeader(title: title)
            content()
        }
    }

    @ViewBuilder private func bullets(_ items: [String]) -> some View {
        if items.isEmpty { empty }
        ForEach(items, id: \.self) { item in
            Text("· " + item).font(Theme.ui(13)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Where a section of GOAL.md is missing or thin: the question it should answer, in a dashed box, so an unfinished
/// goal looks unfinished; w asks a model to sharpen it, e edits it.
private struct Unfinished: View {
    let gap: GoalDocGaps.Gap

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(GoalDocGaps.prompt(gap)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            KeyHint("goal.sharpen", scope: "goaldoc", label: "sharpen")
            KeyHint("goal.edit", scope: "goaldoc", label: "write it")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.fg3.opacity(0.6), style: StrokeStyle(
            lineWidth: 1, dash: [4, 3]
        )))
    }
}

/// GOAL.md as text, edited in place: ⎋ or ⌘S saves it as a new version.
private struct GoalEditor: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        TextEditor(text: Binding(get: { model.goals.draft ?? "" }, set: { model.goals.draft = $0 }))
            .font(Theme.mono(12.5))
            .scrollContentBackground(.hidden)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
            .focused($focused)
            .onAppear { focused = true }
    }
}

/// Every version, newest first, with what changed; a click on an older one restores it (as a new version).
private struct GoalVersions: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        Panel(title: "Versions", note: "\(model.goals.versions.count)") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(model.goals.versions.enumerated()), id: \.element.id) { index, version in
                    let versions = model.goals.versions
                    let previous = versions.indices.contains(index + 1) ? versions[index + 1].text : nil
                    let undo = model.goals.snapshot.edits.first {
                        $0.goal == goal.id && $0.version == version.number && $0.state == .applied && $0.kind == .record
                    }
                    HStack(spacing: 8) {
                        Text("v\(version.number)").font(Theme.mono(11.5))
                            .foregroundStyle(version.number == goal.version ? Theme.block : Theme.fg3)
                        Text(Clock.relative(version.at)).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                        Text(version.note).font(Theme.ui(12)).foregroundStyle(Theme.fg).lineLimit(1)
                        Spacer(minLength: 6)
                        if version.number == goal.version, undo != nil {
                            KeyHint("goal.undo", scope: "goaldoc", label: "undo")
                        } else if version.number != goal.version {
                            Text("restore").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                                .clickRuns(CommandInvocation(name: "goal.restore", arguments: ["\(version.number)"]))
                        }
                    }
                    VersionDiff(lines: GoalVersionDiff.of(old: previous, new: version.text))
                }
            }
        }
    }
}

// MARK: New goal

/// The new goal dialog: a title and what the goal is. ⌘↩ makes it; ⎋ leaves it.
struct GoalFormView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var field: Field?

    enum Field { case title, statement, tracker }

    var body: some View {
        let form = model.goals.form
        let notes = form?.notes ?? []
        let tried = form?.tried == true
        ZStack {
            Theme.scrim.opacity(0.45)
            VStack(alignment: .leading, spacing: 14) {
                Text("New goal").font(Theme.ui(16, weight: .semibold))
                if let id = form?.session, let session = model.sessions.first(where: { $0.id == id }) {
                    Text("From \(session.title), which goes on it")
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                SectionHeader(title: "Title")
                // Screenshots draw no AppKit views: the fields' text instead.
                Group {
                    if ShotMode.active {
                        Text(form?.title ?? "").frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField("What the goal is called", text: binding(\.title)).textFieldStyle(.plain)
                    }
                }
                .font(Theme.ui(14))
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                .focused($field, equals: .title)
                FieldNoteView(note: notes.note(for: "title", tried: tried))
                SectionHeader(title: "The goal")
                Group {
                    if ShotMode.active {
                        Text(form?.statement ?? "").padding(5).frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity,
                            alignment: .topLeading
                        )
                    } else {
                        TextEditor(text: binding(\.statement)).scrollContentBackground(.hidden)
                    }
                }
                .font(Theme.ui(13))
                .padding(6)
                .frame(height: 110)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                .focused($field, equals: .statement)
                Text("GOAL.md starts from these, with empty sections for what is not the goal, when it is done, "
                    + "open questions and decisions.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                SectionHeader(title: "Tracker on GitHub")
                HStack(spacing: 12) {
                    Group {
                        if ShotMode.active {
                            Text(form?.tracker.isEmpty == false ? form?.tracker ?? "" : "org/name")
                                .foregroundStyle(form?.tracker.isEmpty == false ? Theme.fg : Theme.fg3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            TextField("org/name: where colleagues follow along", text: binding(\.tracker))
                                .textFieldStyle(.plain)
                        }
                    }
                    .font(Theme.mono(12.5))
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                    .focused($field, equals: .tracker)
                    let mirror = form?.mirror == true
                    HStack(spacing: 6) {
                        Image(systemName: mirror ? "checkmark.square.fill" : "square")
                            .foregroundStyle(mirror ? Theme.block : Theme.fg3)
                        Text("mirror it").font(Theme.ui(12.5))
                    }
                    .clickable()
                    .tap { model.goals.form?.mirror.toggle() }
                    .help(
                        "Make its issues on GitHub now, and keep them up to date (\(model.keyText(for: "goal.mirror", in: "goals")) on the goal does it later)"
                    )
                }
                FieldNoteView(note: notes.note(for: "tracker", tried: tried))
                Text("A meta issue and a sub-issue per item, in a repo of their own; heed checks it can write there "
                    + "first. Mirroring publishes, so it is off unless ticked.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 18) {
                    if form?.wizard == true {
                        // A goal with lanes is a swarm: the wizard splits it across agents, and Go starts them.
                        Text("then the wizard: plan, panel, done, split, go")
                            .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                            .help("Split puts its parts on your agents; Go starts them as a swarm")
                    }
                    Spacer()
                    KeyHint(keys: "<Esc>", label: "cancel")
                    ConfirmHint(keys: "<D-CR>", label: "create", blocking: notes.blocking)
                }
            }
            .padding(22)
            .frame(width: 520)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
            .shotRegion(.goalForm)
        }
        .onAppear { field = .title }
    }

    private func binding(_ path: WritableKeyPath<GoalsBrowser.Form, String>) -> Binding<String> {
        Binding(
            get: { model.goals.form?[keyPath: path] ?? "" },
            set: { model.goals.form?[keyPath: path] = $0 }
        )
    }
}
