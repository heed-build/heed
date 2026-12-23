import HeedCore
import SwiftUI

/// Goals (`view.goals`): the goals in a list on the left, each with its score ring and where it stands; on the right
/// the goal under the cursor, as an overview (what it is, its numbers, the sessions and chats on it, their PRs, where
/// the work was left) or as its GOAL.md with its versions (`goal.doc`).
struct GoalsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zenLayout) private var zen

    var body: some View {
        let goals = model.goals
        ZStack(alignment: .top) {
            if let wizard = goals.wizard.current {
                GoalWizardView(wizard: wizard)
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
                // Side and narrower: the rail is a switcher over the page instead (`GoalSwitcher`), so the page keeps
                // the width.
                if zen.shape.size > .side, !zen.quiet {
                    GoalList(forceShut: geometry.size.width < GoalsLayout.shutBelow)
                        .frame(height: geometry.size.height)
                        .shotRegion(.goalsList)
                }
                // ONE content island holds the goal page (design round 2, `island-goals-1`): its header with the
                // sub-page tabs, then the page. Nested islands draw nothing inside it.
                VStack(spacing: 0) {
                    if zen.shape.size <= .side || zen.quiet { GoalSwitcher() }
                    Group {
                        if goals.pane == .unassigned {
                            UnassignedPane()
                        } else if let goal = goals.selected {
                            switch goals.pane {
                            case .overview, .unassigned: GoalRunningView(goal: goal)
                            case .doc: GoalDocPane(goal: goal).shotRegion(.goalsDoc)
                            case .personas: GoalPersonasPane(goal: goal)
                            case .evaluations: GoalEvaluationsPane(goal: goal)
                            }
                        } else {
                            // Centred in the island's box (the one empty-state pattern).
                            EmptyState(
                                title: goals.snapshot.goals.isEmpty ? "No goals yet" : "Nothing matches",
                                detail: goals.unavailable
                                    ? "goals.sqlite could not be opened, so goals are not kept. The log says why."
                                    : "A goal is long-running work that sessions, chats and PRs belong to, with a GOAL.md "
                                    + "every agent on it reads first.",
                                actions: [EmptyState.Action(
                                    "New goal",
                                    "goal.new",
                                    key: model.keyText(for: "goal.new", in: "goals")
                                )],
                                pointer: EmptyState.Action(
                                    "Goals",
                                    "tutor",
                                    arguments: ["goals"],
                                    key: model.keyText(for: "tutor", in: "goals")
                                ),
                                pointerText: "New here? The tutor shows"
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                    // The sub-page header is a strip: the page scrolls under it with the soft scroll-edge fade.
                    .headerStrip(
                        shown: goals.pane == .unassigned || (goals.selected != nil && goals.pane != .overview),
                        hairline: false
                    ) {
                        GoalPaneHeader().padding(.horizontal, CalmSpace.xl).padding(.top, CalmSpace.l)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .environment(\.insideIsland, true)
                .island()
                .frame(height: geometry.size.height, alignment: .top)
            }
        }
    }
}

// MARK: The list

/// The goals as a collapsible list rail, as Sessions' is: the filter field with `+`, the controls bar, the goals in
/// groups by state, the Unassigned row at the foot. Shut, it is the state glyphs alone, with `!` where one needs you.
private struct GoalList: View {
    @Environment(AppModel.self) private var model
    /// The window is narrow: the rail is its glyphs, whatever was chosen.
    var forceShut = false

    var body: some View {
        let goals = model.goals
        // The keys of the pane that is open: a goal's action shows only where its key acts on the goal.
        let scope = goals.scope
        let shut = forceShut || model.isRailCollapsed("goals")
        CollapsibleRail(id: "goals", title: "Goals", count: goals.snapshot.goals.count, forceShut: forceShut, actions: {
            GoalsFilterField()
            IconButton("plus", "New goal", command: "goal.new", scope: scope, style: .bordered, ax: "goals-new")
        }, content: {
            GoalsListBody()
        })
        .width(300)
        .titleless(bar: GoalsControls())
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                UnassignedRow()
                if !shut {
                    FlowLayout(spacing: 14, lineSpacing: 6) {
                        if model.binds("goal.focus", in: scope) {
                            KeyHint("goal.focus", scope: scope, label: "what is on it")
                        }
                        KeyHint("goal.doc", scope: scope, label: "GOAL.md")
                        if model.binds("goal.archive", in: scope) {
                            KeyHint(
                                "goal.archive",
                                scope: scope,
                                label: goals.selected?.status == .archived ? "bring back" : "archive"
                            )
                        }
                        if goals.selected?.status == .archived, model.binds("goal.delete", in: scope) {
                            KeyHint("goal.delete", scope: scope, label: "delete", color: Theme.fg2)
                        }
                        KeyHint("session.filter", label: "filter")
                    }
                    // The rail footer's one pattern (`RailFooter`): fg3 meta text, 16 in, at least 28 high.
                    .font(Theme.ui(CalmType.meta))
                    .padding(.horizontal, Theme.Space.xl)
                    .frame(minHeight: RailFooter.height, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Theme.Space.hairline)
                }
            }
        }
    }
}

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
        GeometryReader { geometry in
            let one = GoalsLayout.columns(pageWidth: geometry.size.width) == .one
            let side = ListScroll {
                VStack(alignment: .leading, spacing: 16) {
                    GoalProposals(goal: goal).shotRegion(.goalProposals)
                    GoalVersions(goal: goal).shotRegion(.goalVersions)
                }
            }
            Group {
                if one {
                    VStack(alignment: .leading, spacing: 16) {
                        reading(goal, goals).frame(minHeight: 260)
                        side.frame(height: 240)
                    }
                } else {
                    HStack(alignment: .top, spacing: 24) {
                        reading(goal, goals)
                            .frame(maxWidth: 760, maxHeight: .infinity, alignment: .topLeading)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        side.frame(width: 360)
                    }
                }
            }
            .padding(.horizontal, CalmSpace.m)
            .padding(.top, CalmSpace.m)
        }
    }

    /// A reading page: in a column that reads, with nothing around it.
    private func reading(_ goal: HeedGoal, _ goals: GoalsBrowser) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("GOAL.md").font(Theme.ui(CalmType.pageTitle))
                Text("v\(goal.version) · \(goal.updatedAt.formatted(.dateTime.day().month(.abbreviated)))")
                    .font(Theme.mono(12)).foregroundStyle(Theme.fg3)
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
        .padding(.leading, 8)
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
            .fieldSurface(radius: 8)
            .focused($focused)
            .onAppear { focused = true }
    }
}

/// Every version, newest first, with what changed; a click on an older one restores it (as a new version).
private struct GoalVersions: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        GoalPanel(title: "Versions", note: "\(model.goals.versions.count)") {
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
                .fieldSurface(radius: 8)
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
                .fieldSurface(radius: 8)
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
                    .fieldSurface(radius: 8)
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
                            .help("Split puts its parts on your agents; Go starts them")
                    }
                    Spacer()
                    KeyHint(keys: "<Esc>", label: "cancel")
                    ConfirmHint(keys: "<D-CR>", label: "create", blocking: notes.blocking)
                }
            }
            .padding(22)
            .frame(width: 520)
            .island(radius: 14)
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
