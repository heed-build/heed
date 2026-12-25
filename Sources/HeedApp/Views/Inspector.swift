import HeedCore
import SwiftUI

/// The right column: the session's worktree, its PRs, and the agent's hook events. Below 1180 the same cards are drawn
/// one at a time in a flyout from the strip, or stacked in the drawer (`NarrowRailViews`): one set of card views, not
/// a copy of them.
struct Inspector: View {
    enum Presentation: Equatable {
        /// The 320 pt column of the full rail.
        case column
        /// One card in the narrow rail's flyout.
        case flyout(RailStripItem.Kind)
        /// Every card stacked, for the bottom drawer.
        case drawer
    }

    @Environment(AppModel.self) private var model
    @Environment(\.railContext) private var railContext
    var presentation = Presentation.column

    var body: some View {
        switch presentation {
        case .column:
            GeometryReader { proxy in
                content(height: proxy.size.height)
            }
            .frame(width: 320)
        case let .flyout(kind):
            flyout(kind).environment(\.insideIsland, true)
        case .drawer:
            drawer.environment(\.insideIsland, true)
        }
    }

    // MARK: The narrow rail

    /// One card of the rail, as the strip's flyout holds it: the cards are the column's own, drawn flat on the glass.
    @ViewBuilder private func flyout(_ kind: RailStripItem.Kind) -> some View {
        if let session = model.currentSession, session.chat == nil {
            let links = model.links(of: session)
            let pulls = links.filter { if case .pull = $0 { true } else { false } }
            let issues = links.filter { if case .issue = $0 { true } else { false } }
            VStack(alignment: .leading, spacing: Theme.gap) {
                switch kind {
                case .summary:
                    RailSummaryFull(session: session)
                    crumb(session)
                case .pulls:
                    sessionCards(session)
                    pullsBlock(pulls, issues: issues, session: session)
                case .issues:
                    if issues.isEmpty {
                        Text("No issue is linked to this session.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    } else {
                        issuesSection(issues, session: session)
                    }
                case .ports: RailPortsList()
                case .looseEnds: RailLooseEndsList(session: session)
                case .diff, .opinion, .tackle, .park: EmptyView()
                }
            }
        }
    }

    /// The cards that sit above the PRs: where the work came from, what it undoes, the notes it added.
    @ViewBuilder private func sessionCards(_ session: Session) -> some View {
        if let origin = session.origin { ExternalOriginNote(origin: origin) }
        if let flag = model.undoesCard(for: session.id) {
            UndoesCard(flag: flag, opened: model.undoes.opened.contains(session.id))
        }
        if let card = model.notesCard(for: session) {
            NotesAddedCard(card: card)
        }
    }

    /// The drawer: what asks you, the cards, the PRs grouped (a few rows each, the rest folded), the issues, the ports
    /// and
    /// the loose ends, the Summary, and the dock's actions under them. From 560 pt two columns (what needs you and what
    /// the
    /// session is, then the PRs and what hangs off them); under it one column, the PRs before the Summary.
    @ViewBuilder private var drawer: some View {
        if let session = model.currentSession, session.chat == nil {
            let links = model.links(of: session)
            let pulls = links.filter { if case .pull = $0 { true } else { false } }
            let issues = links.filter { if case .issue = $0 { true } else { false } }
            let two = railContext.windowWidth >= 560
            VStack(alignment: .leading, spacing: 0) {
                ListScroll {
                    VStack(alignment: .leading, spacing: Theme.gap + 4) {
                        if model.github.status.isOffline { GitHubErrorCard() }
                        if two {
                            HStack(alignment: .top, spacing: 16) {
                                VStack(alignment: .leading, spacing: Theme.gap + 4) {
                                    DrawerNeedsYou()
                                    drawerSummary(session)
                                    sessionCards(session)
                                }
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                                VStack(alignment: .leading, spacing: Theme.gap + 4) {
                                    drawerRight(pulls, issues: issues, session: session)
                                }
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        } else {
                            DrawerNeedsYou()
                            sessionCards(session)
                            drawerRight(pulls, issues: issues, session: session)
                            drawerSummary(session)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 6)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                DrawerDockRow(session: session)
            }
        }
    }

    private func drawerSummary(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Summary").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
            RailSummaryView(session: session)
            crumb(session)
        }
        .padding(.horizontal, 8)
    }

    /// The PRs, the issues, the ports and the loose ends.
    @ViewBuilder private func drawerRight(
        _ pulls: [SessionLink],
        issues: [SessionLink],
        session: Session
    ) -> some View {
        drawerPulls(pulls, session: session)
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: 6) { issuesSection(issues, session: session) }
                .shotRegion(.inspectorIssues)
        }
        drawerList("Ports", count: model.railPorts.count) { RailPortsList() }
        drawerList("Loose ends", count: (model.sideHelper.looseEnds[session.id] ?? []).count) {
            RailLooseEndsList(session: session)
        }
    }

    /// The most PRs a group shows in the drawer before the rest fold into one line.
    private static let drawerPullRows = 3

    /// The PRs as the drawer shows them: the open ones most urgent first, three rows at most, then `+N more` for the
    /// rest
    /// and what is merged, which opens the popout with all of them.
    @ViewBuilder private func drawerPulls(_ pulls: [SessionLink], session: Session) -> some View {
        let triage = pullTriage(pulls)
        VStack(alignment: .leading, spacing: Theme.gap) {
            HStack(spacing: 8) {
                Text("Pull requests").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                if !pulls.isEmpty, !triage.summary.isEmpty {
                    Text(triage.summary).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 8)
            if pulls.isEmpty {
                emptyLinks(session).padding(.horizontal, 8)
            } else {
                ForEach(Array(triage.open.prefix(Self.drawerPullRows).enumerated()), id: \.offset) { _, item in
                    linkRow(.pull(item.ref), session: session)
                }
                let more = triage.open.count - Self.drawerPullRows
                let rest = [more > 0 ? "\(more) more" : nil, triage.mergedLabel].compactMap(\.self)
                if !rest.isEmpty {
                    foldRow("+" + rest.joined(separator: " · "), open: false) {
                        model.perform(CommandInvocation(name: "rail.pulls"))
                    }
                }
            }
        }
        .shotRegion(.inspectorPR)
    }

    /// A drawer section: its name and count, then the list; nothing at all when it is empty.
    @ViewBuilder private func drawerList(_ title: String, count: Int, @ViewBuilder _ list: () -> some View)
        -> some View
    {
        if count > 0 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(title).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                    Text("\(count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                list()
            }
            .padding(.horizontal, 8)
        }
    }

    /// A session: what it is, its PRs, issues and runs scroll; the anchored parts under them keep small caps of their
    /// own, so a long list never pushes them out of sight.
    @ViewBuilder private func content(height _: CGFloat) -> some View {
        if let session = model.currentSession, session.chat == nil {
            islands(session)
        } else {
            VStack(alignment: .leading, spacing: Theme.gap) {
                if let session = model.currentSession, let chat = session.chat { chatSections(session, chat) }
                Spacer(minLength: 0)
            }
        }
    }

    /// A session's rail as islands on the canvas: the Summary card, then the PR header, the cards and the merged
    /// fold as plain rows between them, the issues and the dock, each its own card with a gap between.
    private func islands(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            RailSummaryCard(session: session) { crumb(session) }
            ListScroll {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    if let origin = session.origin { ExternalOriginNote(origin: origin) }
                    if let flag = model.undoesCard(for: session.id) {
                        UndoesCard(flag: flag, opened: model.undoes.opened.contains(session.id))
                    }
                    if let card = model.notesCard(for: session) {
                        NotesAddedCard(card: card)
                    }
                    let links = model.links(of: session)
                    let pulls = links.filter { if case .pull = $0 { true } else { false } }
                    let issues = links.filter { if case .issue = $0 { true } else { false } }
                    pullsBlock(pulls, issues: issues, session: session)
                    if !issues.isEmpty {
                        island(inset: 8) { issuesSection(issues, session: session) }
                            .shotRegion(.inspectorIssues)
                    }
                    learned(session)
                    if !session.notes.isEmpty { notesIsland(session) }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            SessionsDock(session: session)
        }
    }

    /// Notes on its diff before it has a PR: the diff's header sends them.
    private func notesIsland(_ session: Session) -> some View {
        island {
            HStack {
                SectionHeader(title: "Your notes")
                Spacer()
                let queued = session.notes.count { $0.status == .queued }
                if queued > 0 {
                    Text("\(queued) queued").font(Theme.mono(11)).foregroundStyle(Theme.block)
                }
                KeyCap(text: model.keyText(for: "overlay.diff"))
            }
            ForEach(session.notes.suffix(4)) { note in
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.noteLocation ?? "").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                        .lineLimit(1).truncationMode(.head)
                    Text(note.text.display).font(Theme.ui(12))
                        .foregroundStyle(note.status == .queued ? Theme.fg : Theme.fg3).lineLimit(2)
                }
            }
        }
    }

    /// The PRs: a header and the cards as plain rows on the canvas, each open PR its own card, and one `N merged` fold.
    /// The header's line says what needs you; the merged count is only on the fold.
    @ViewBuilder private func pullsBlock(_ pulls: [SessionLink], issues: [SessionLink], session: Session) -> some View {
        let triage = PullTriage.isMany(pulls.count) ? pullTriage(pulls) : nil
        VStack(alignment: .leading, spacing: Theme.gap) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("Pull requests").font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                    Spacer()
                    if !pulls.isEmpty || !issues.isEmpty { refreshAll }
                    if !pulls.isEmpty {
                        IconButton(
                            "arrow.up.forward.square",
                            "Every pull request in a popout",
                            command: "rail.pulls",
                            ax: "rail-glyph-\("rail.pulls")"
                        )
                    }
                }
                if let triage, !triage.summary.isEmpty {
                    Text(triage.summary).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
            }
            .padding(.horizontal, 8).padding(.top, 4)
            if pulls.isEmpty {
                emptyLinks(session).padding(.horizontal, 8)
            } else if let triage {
                triaged(triage, session: session)
            } else {
                ForEach(pulls, id: \.self) { link in linkRow(link, session: session) }
            }
        }
        .shotRegion(.inspectorPR)
    }

    /// The goal and the campaign's stage on one line: `(5.6) Anchors survive page moves  building`.
    @ViewBuilder private func crumb(_ session: Session) -> some View {
        let campaign = model.placement(of: session).flatMap { SessionCampaign.of(entry: session.id, in: $0.tree) }
        if let goal = model.goals.bySession[session.id] {
            let target = CommandTarget.session(session.id)
            HStack(spacing: 7) {
                ScoreRing(score: goal.score, size: 16)
                Text(goal.title).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg2).lineLimit(1)
                if let stage = campaign?.stage {
                    Text(stage.rawValue).font(Theme.mono(10.5)).foregroundStyle(Sidebar.tint(stage))
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "goal.jump", target: target))
            .help("Its goal: click to go there")
            .rightClickMenu { model.rightClickNamed() } _: {
                [
                    .header(goal.title),
                    .item(MenuItem("Go to the goal", CommandInvocation(name: "goal.jump", target: target))),
                    .item(MenuItem("Move to another goal", CommandInvocation(name: "goal.attach", target: target))),
                    .item(MenuItem("Take it off the goal", CommandInvocation(name: "goal.detach", target: target))),
                ]
            }
            .shotRegion(.inspectorGoal)
        } else if let campaign {
            HStack(spacing: 6) {
                Text(campaign.title).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                if let stage = campaign.stage {
                    Text(stage.rawValue).font(Theme.mono(10.5)).foregroundStyle(Sidebar.tint(stage))
                }
            }
            .help("Its campaign in the Mindmap")
        }
    }

    /// Re-reads every PR and issue this session tracks (`refresh.pulls`): a spinner while it runs.
    private var refreshAll: some View {
        IconButton(
            "arrow.clockwise",
            model.refreshingTracked ? "Refreshing every tracked PR and issue…"
                : "Refresh all: re-read every PR and issue tracked here",
            command: model.refreshingTracked ? nil : "refresh.pulls", busy: model.refreshingTracked
        )
        .disabled(model.refreshingTracked)
    }

    private func pullTriage(_ links: [SessionLink]) -> PullTriage {
        PullTriage.of(links.compactMap { if case let .pull(ref) = $0 { ref } else { nil } }) { model.github.pull($0) }
    }

    /// A session with many tracked PRs: every open one a full card, most urgent first, merged ones folded into one
    /// count that opens.
    @ViewBuilder private func triaged(_ triage: PullTriage, session: Session) -> some View {
        let open = model.sideHelper.mergedOpen.contains(session.id)
        ForEach(Array(triage.open.enumerated()), id: \.offset) { _, item in
            linkRow(.pull(item.ref), session: session)
        }
        if let merged = triage.mergedLabel {
            HStack(spacing: 8) {
                Image(systemName: open ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.fg3).frame(width: 12)
                Text(merged).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 26)
            .tap { model.toggleMergedPulls(session.id) }
            .help(open ? "Fold the merged ones" : "Show the merged ones")
            if open { finishedList(triage.finished, session: session) }
        }
    }

    /// The finished PRs as one calm island: a line each with a hairline between, no card, a wash only under the
    /// pointer. The list is a lazy stack in a scroll of bounded height, so 96 rows cost what a handful do.
    private func finishedList(_ refs: [PullRef], session: Session) -> some View {
        ListScroll {
            LazyVStack(spacing: 0) {
                ForEach(Array(refs.enumerated()), id: \.element) { index, ref in
                    FinishedPullRow(session: session, ref: ref, first: index == 0)
                        .contentShape(Rectangle())
                        .tap(hover: false) { model.open(.pull(ref), browser: true) }
                        .help("\(ref.description)\nClick opens it on GitHub; right-click for more")
                        .rightClickMenu { model.rightClickNamed() } _: { menu(for: .pull(ref)) }
                }
            }
        }
        .frame(height: CGFloat(MergedPullList.height(count: refs.count)))
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .flatIsland()
        .axID("merged-pulls")
    }

    /// A PR or an issue: a click opens it on GitHub; the right-click menu does the rest.
    private func linkRow(_ link: SessionLink, session: Session) -> some View {
        LinkCard(session: session, link: link)
            .contentShape(Rectangle())
            // A PR card lifts itself (inside its card); an issue row gets the row hover.
            .tap(hover: !link.isPull) { model.open(link, browser: true) }
            .help("\(link.url)\nClick opens it on GitHub; right-click for more")
            .rightClickMenu { model.rightClickNamed() } _: { menu(for: link) }
    }

    /// What was learned around the session's work and who else is in the same files: each only when it has something,
    /// each capped small. They scroll with the rest; the dock under them is what stays.
    @ViewBuilder private func learned(_ session: Session) -> some View {
        let decisions = model.learnedDecisions(of: session)
        let overlaps = model.overlaps(of: session)
        if !decisions.isEmpty {
            island {
                HStack {
                    SectionHeader(title: "Learned decisions")
                    Spacer()
                    Text("\(decisions.count)").font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                }
                CappedScroll(cap: Self.lines(3)) {
                    ForEach(Array(decisions.enumerated()), id: \.offset) { _, decision in decisionRow(decision) }
                }
            }
        }
        if !overlaps.isEmpty {
            island {
                SectionHeader(title: "Overlapping sessions")
                CappedScroll(cap: Self.lines(3)) {
                    ForEach(overlaps, id: \.session.id) { overlap in
                        overlapRow(overlap.session, files: overlap.files)
                    }
                }
            }
        }
    }

    /// Issues, the same way as the PRs: from four, the open ones as a line each and the closed ones folded into a
    /// count.
    @ViewBuilder private func issuesSection(_ issues: [SessionLink], session: Session) -> some View {
        let refs = issues.compactMap { if case let .issue(ref) = $0 { ref } else { nil } }
        let many = PullTriage.isMany(refs.count)
        let fold = RailLists.issueFold(refs) { model.issueInfo[$0] }
        let open = model.railFolds.contains("issues:\(session.id)")
        HStack(spacing: 8) {
            Text("Issues").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
            Text(many ? "\(refs.count) · \(fold.open.count) open" : "\(refs.count)").font(Theme.ui(12))
                .foregroundStyle(Theme.fg3)
            Spacer()
            if many {
                IconButton(
                    "arrow.up.forward.square",
                    "Every issue in a popout",
                    command: "rail.issues",
                    ax: "rail-glyph-\("rail.issues")"
                )
            }
        }
        .padding(.horizontal, 8)
        if many {
            VStack(spacing: 0) {
                ForEach(fold.open.prefix(RailLists.issueLines), id: \.self) { ref in
                    linkRow(.issue(ref), session: session)
                }
                if fold.open.count > RailLists.issueLines {
                    foldRow("\(fold.open.count - RailLists.issueLines) more open", open: false) {
                        model.perform(CommandInvocation(name: "rail.issues"))
                    }
                }
                if !fold.closed.isEmpty {
                    foldRow("\(fold.closed.count) closed", open: open) { model.toggleRailFold("issues:\(session.id)") }
                    if open { ForEach(fold.closed, id: \.self) { ref in linkRow(.issue(ref), session: session) } }
                }
            }
            .padding(.horizontal, 4)
        } else {
            VStack(spacing: 0) {
                ForEach(issues, id: \.self) { link in linkRow(link, session: session) }
            }
            .padding(.horizontal, 8)
        }
    }

    private func foldRow(_ title: String, open: Bool, _ action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: open ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.fg3).frame(width: 12)
            Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(height: 30)
        .contentShape(Rectangle())
        .tap(action)
        .help(open ? "Fold \(title)" : "Show \(title)")
    }

    /// The height of `count` one-line rows in the anchored boxes.
    private static func lines(_ count: Int) -> CGFloat { CGFloat(count) * 22 }

    private func decisionRow(_ decision: MindNode.Decision) -> some View {
        HStack(spacing: 7) {
            Rectangle().fill(decision.pinned ? Theme.block.opacity(0.7) : Theme.line).frame(width: 2, height: 14)
            Text(decision.text).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1).truncationMode(.tail)
        }
        .frame(height: 22, alignment: .leading)
        .help(decision.text)
        .rightClickMenu { model.rightClickNamed() } _: {
            [.header("Decision"), .item(MenuItem("Open the Mindmap", CommandInvocation(name: "history.mindmap")))]
        }
    }

    private func overlapRow(_ other: Session, files: [String]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 7) {
                StateGlyph(state: other.state.state, size: 9)
                Text(other.title).font(Theme.ui(12)).foregroundStyle(Theme.fg).lineLimit(1)
            }
            Text("same files · " + files.prefix(3).map { ($0 as NSString).lastPathComponent }.joined(separator: ", "))
                .font(Theme.mono(10.5)).foregroundStyle(Theme.block.opacity(0.8)).lineLimit(1).padding(.leading, 16)
        }
        .contentShape(Rectangle())
        .tap { model.select(sessionID: other.id) }
        .help(files.joined(separator: "\n"))
        .rightClickMenu { model.rightClickNamed() } _: {
            [.header(other.title), .item(MenuItem(
                "Go to it", CommandInvocation(name: "session.open", arguments: [other.title])
            ))]
        }
    }

    /// A chat: its folder where a session's worktree would be, and its agent's events. No links: it has no branch for a
    /// PR to come from.
    @ViewBuilder private func chatSections(_ session: Session, _ chat: ChatFolder) -> some View {
        island {
            HStack {
                SectionHeader(title: "Chat")
                Spacer()
                IconButton("sidebar.right", "Hide the right rail", command: "inspector.toggle") {
                    model.toggleInspector()
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    ChatKindChip()
                    ChatFolderChip(chat: chat)
                    if let host = session.host { HostChip(location: .host(host)) }
                }
                Text(Paths.tilde(chat.path)).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                    .lineLimit(1).truncationMode(.middle)
                    .help(chat.path)
                Text(chat.kind == .scratch
                    ? "An empty folder heed made for this chat. No repo, no branch."
                    : "A folder you picked. No repo, no branch; heed never removes it.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        island { GoalCard(session: session) }.shotRegion(.inspectorGoal)
        island {
            SectionHeader(title: "Events")
            UsageLine(session: session)
            let log = model.events[session.id] ?? []
            if log.isEmpty {
                HStack(spacing: 8) {
                    StateGlyph(state: session.state.state, guessed: session.state.source == .guessed)
                    Text(session.state.state.rawValue).foregroundStyle(Theme.fg)
                    Text(session.state.reason ?? "").foregroundStyle(Theme.fg3).lineLimit(1)
                }
                .font(Theme.mono(11))
            }
            ForEach(Array(log.prefix(8).enumerated()), id: \.offset) { _, event in
                HStack(spacing: 8) {
                    Text(event.at, format: .dateTime.hour().minute().second()).foregroundStyle(Theme.fg3)
                    StateGlyph(state: event.state)
                    Text(event.state.rawValue).foregroundStyle(Theme.fg)
                    Text(event.reason ?? "").foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.tail)
                }
                .font(Theme.mono(11))
            }
        }
    }

    /// A PR card's menu acts on that PR alone; an issue's on that issue.
    private func menu(for link: SessionLink) -> [MenuEntry] {
        switch link {
        case let .pull(ref): model.pullMenu(ref, place: .inspector)
        case let .issue(ref): ContextMenus.issue(ref)
        case .repo: []
        }
    }

    /// No PR and no issue yet: what comes next. A pushed branch offers the compare page that opens a PR.
    @ViewBuilder private func emptyLinks(_ session: Session) -> some View {
        let pushed = model.worktrees.contains { session.owns($0) && $0.status?.upstream != nil }
        if pushed, let repo = session.repos.first {
            VStack(alignment: .leading, spacing: 6) {
                Text("Branch pushed, no PR yet.").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                Text("Open a PR on GitHub ↗")
                    .font(Theme.ui(11.5, weight: .medium))
                    .foregroundStyle(Theme.busy)
                    .contentShape(Rectangle())
                    .tap {
                        if let url = URL(string: IssueLinks.compareURL(repo: repo, branch: session.branch)) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .help("Open GitHub's compare page for this branch, where you open the PR")
            }
        } else {
            Text("No PR or issue yet. PRs are found by branch name, or `heed pr add <url>` from the agent; issues by "
                + "the prompt's \"Closes #12\", or `heed issue add <url>`.")
                .font(Theme.ui(11.5))
                .foregroundStyle(Theme.fg3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A card of the rail: a flat island on the canvas, with no divider.
    private func island(inset: CGFloat = 16, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(.horizontal, inset)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .flatIsland()
    }
}

/// The goal the session is on: what it is, how far along, and the keys to go there, move it or take it off; with
/// none, the ways to put it on one.
struct GoalCard: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let target = CommandTarget.session(session.id)
        if let goal = model.goals.bySession[session.id] {
            HStack {
                SectionHeader(title: "Goal")
                Spacer()
                KeyHint("goal.jump", target: target, label: "go there")
            }
            HStack(alignment: .top, spacing: 10) {
                ScoreRing(score: goal.score, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(goal.title).font(Theme.ui(13, weight: .semibold)).lineLimit(2)
                    let doc = model.goals.snapshot.docs[goal.id]
                    if let summary = doc?.summary, !summary.isEmpty {
                        Text(summary).font(Theme.ui(11.5)).foregroundStyle(Theme.fg2).lineLimit(2)
                    }
                    let met = doc?.criteriaMet ?? (met: 0, total: 0)
                    Text(([
                        met.total > 0 ? "\(met.met)/\(met.total) criteria met" : nil,
                        "GOAL.md v\(goal.version)",
                        goal.status == .active ? nil : goal.status.rawValue,
                    ] as [String?])
                        .compactMap(\.self).joined(separator: " · "))
                        .font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
            }
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "goal.jump", target: target))
            .help("Go to this session's goal")
            FlowLayout(spacing: 14, lineSpacing: 6) {
                KeyHint("goal.attach", target: target, label: "move")
                // Its x is Goals' own; here x closes the session.
                KeyHint("goal.detach", target: target, key: ":goal.detach", label: "take off")
            }
        } else {
            SectionHeader(title: "Goal")
            Text("On no goal. Agents on a goal read its GOAL.md first.")
                .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 14, lineSpacing: 6) {
                KeyHint("goal.attach", target: target, label: "put on a goal")
                KeyHint("goal.new", target: target, label: "new goal from it")
            }
        }
    }
}

/// `base main ↑3 ↓0 ~2`: ahead, behind, changed.
struct WorktreeStatusLine: View {
    let status: WorktreeStatus
    var showUpstream = true

    var body: some View {
        HStack(spacing: 8) {
            if showUpstream {
                Text(status.upstream.map { "↥ \($0)" } ?? "no upstream").foregroundStyle(Theme.fg3).lineLimit(1)
            } else if status.upstream == nil {
                Text("local").foregroundStyle(Theme.block)
            }
            // Coloured like the session row's pending chips: unpushed commits amber, uncommitted files bright.
            Text("↑\(status.ahead)").foregroundStyle(status.ahead > 0 ? Theme.block : Theme.fg3)
            Text("↓\(status.behind)").foregroundStyle(status.behind > 0 ? Theme.busy : Theme.fg3)
            Text("~\(status.changedFiles + status.untrackedFiles)")
                .foregroundStyle(status.isDirty ? Theme.fg : Theme.fg3)
        }
        .font(Theme.mono(11.5))
    }
}

/// `open`, `draft`, `merged`, `closed`.
struct StateTag: View {
    let state: PullRequest.State
    let draft: Bool

    var body: some View {
        let (text, tint): (String, Color) = switch state {
        case .open: draft ? ("draft", Theme.fg2) : ("open", Theme.done)
        case .merged: ("merged", Theme.ask)
        case .closed: ("closed", Theme.err)
        }
        Text(text)
            .font(Theme.mono(10.5))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.16)))
    }
}

/// A merged or closed PR in the rail's finished list: one line, `[glyph] repo #number  title`, the glyph alone carrying
/// the outcome's colour (merged purple, closed red). No fill until the pointer is over it; a hairline above every row
/// but the first.
private struct FinishedPullRow: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let ref: PullRef
    let first: Bool

    var body: some View {
        let pull = model.github.pull(ref)
        let outcome: MergedPullList.Outcome = pull?.state == .closed ? .closed : .merged
        HStack(spacing: 7) {
            Image(systemName: outcome.symbol).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(outcome == .merged ? Theme.ask : Theme.err)
                .frame(width: 14)
            Text(verbatim: MergedPullList.lead(
                repo: ref.repo.name, number: ref.number, own: ref.repo == session.repos.first
            ))
            .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1).fixedSize()
            Text(pull?.title ?? session.title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                .lineLimit(1).truncationMode(.tail).layoutPriority(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: CGFloat(MergedPullList.rowHeight))
        .heedHover(radius: 6, outset: -4)
        .overlay(alignment: .top) {
            if !first { Theme.line.frame(height: 1).padding(.horizontal, 12) }
        }
        .accessibilityLabel("\(outcome.word): \(ref.repo.name) #\(ref.number)")
        .axID("pr-card-\(ref.number)")
    }
}

/// One of a session's links in the inspector: a PR (its state, checks, review and what heed is doing about it) or an
/// issue (its title and state).
private struct LinkCard: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let link: SessionLink

    var body: some View {
        switch link {
        case let .pull(ref):
            // Merged or closed: dimmed, no button.
            let finished = model.github.pull(ref).map { $0.state != .open } ?? false
            VStack(alignment: .leading, spacing: 8) { pull(ref) }
                .axID("pr-card-\(ref.number)")
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The card is an island: its hover lifts the surface under the text, then the section fill goes
                // behind both.
                .heedHover(radius: Theme.Radius.section)
                .flatIsland()
                .opacity(finished ? 0.65 : 1)
        case let .issue(ref):
            issue(ref).frame(maxWidth: .infinity, alignment: .leading)
        case let .repo(repo):
            Text(repo.slug).font(Theme.mono(11.5))
        }
    }

    /// GitHub's colours: open green, merged purple, closed red.
    static func pullTint(_ pull: PullRequest?) -> Color {
        switch pull?.state {
        case .open: pull?.isDraft == true ? Theme.fg3 : Theme.done
        case .merged: Theme.ask
        case .closed: Theme.err
        case nil: Theme.fg3
        }
    }

    @ViewBuilder private func pull(_ ref: PullRef) -> some View {
        let pull = model.github.pull(ref)
        HStack {
            Image(systemName: "arrow.triangle.pull").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Self.pullTint(pull))
            Text(verbatim: "\(ref.repo.name) #\(ref.number)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            // The badge keeps its width; a long repo name gives way to it.
            if let pull { StateTag(state: pull.state, draft: pull.isDraft).fixedSize().layoutPriority(1) }
        }
        // Merged or closed: done, so just what it was.
        let finished = pull.map { $0.state != .open } ?? false
        Text(pull?.title ?? session.title).font(Theme.ui(13, weight: .medium)).lineLimit(finished ? 1 : 2)
            .foregroundStyle(finished ? Theme.fg2 : Theme.fg)
        if !finished, let pull {
            PullCardRows(pull: pull, card: model.pullCard(pull, session: session), agent: session.agent)
            // A swarm's part in it, and merging that cannot do what its settings ask: worth their own line.
            if let swarm = model.swarmPulls[ref.description] { SwarmPullLine(pull: swarm) }
            PilotMergeLine(ref: ref)
        }
        if pull == nil { missingDetails(ref) }
        if let run = model.workingRun(for: ref) {
            RunCardBox(
                run: run,
                round: model.round(of: run),
                lastLine: model.lastLine(of: run),
                key: model.keyText(for: "pilot.run")
            )
            .contentShape(Rectangle())
            // Its tab, not the PR's diff the rest of the card opens.
            .tap { model.open(run: run) }
            .help("Go to the run's tab")
        }
    }

    /// A PR heed has no facts of yet: it says so, and a retry, instead of a bare header.
    @ViewBuilder private func missingDetails(_ ref: PullRef) -> some View {
        HStack(spacing: 6) {
            if model.loadingDetails.contains(ref.description) {
                ProgressView().controlSize(.mini)
                Text("Reading its checks and review…").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            } else {
                Image(systemName: "exclamationmark.circle").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                Text("No details yet").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                Text("· retry").font(Theme.ui(12)).foregroundStyle(Theme.busy)
                    .tap { model.fetchDetail(ref) }
                    .help("Ask GitHub for this PR's checks and review again")
            }
        }
    }

    /// An issue: one light row (no card), so it never reads as a PR. Its icon is green while open, purple once closed.
    @ViewBuilder private func issue(_ ref: IssueRef) -> some View {
        let info = model.issueInfo[ref]
        let known = model.issue(for: ref)
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: info?.closed == true ? "checkmark.circle" : "smallcircle.filled.circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(info == nil ? Theme.fg3 : info!.closed ? Theme.ask : Theme.done)
            // The repo only when it is not the session's own.
            Text(verbatim: ref.repo == session.repos.first ? "#\(ref.number)" : "\(ref.repo.name)#\(ref.number)")
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).fixedSize()
            Text(known?.title ?? ref.repo.slug)
                .font(Theme.ui(12.5))
                .foregroundStyle(known == nil ? Theme.fg3 : info?.closed == true ? Theme.fg2 : Theme.fg)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .help("\(ref.repo.slug)#\(ref.number)")
    }
}

/// `claude · model-a · 12.3k in / 4.1k out · ≈$0.42 · ctx 38%`: the agent's model and what it used, as far as its
/// hooks told; while rate limited, when the limit lifts.
struct UsageLine: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let usage = session.usage ?? AgentUsage()
        let resets = session.state.state == .limited ? usage.resetText(now: Clock.now) : nil
        if session.usage != nil || resets != nil {
            let summary = usage.summary(cost: model.config.usage.cost(of: usage))
            HStack(spacing: 0) {
                Text(([session.agent] + (summary.isEmpty ? [] : [summary])).joined(separator: " · "))
                    .foregroundStyle(Theme.fg2)
                if let resets { Text(" · \(resets)").foregroundStyle(Theme.block) }
            }
            .font(Theme.mono(11))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .help(Self.detail(usage, reported: usage.costUSD != nil))
        }
    }

    /// The tooltip: where the numbers come from.
    static func detail(_ usage: AgentUsage, reported: Bool) -> String {
        let tokens = usage.tokens
        return [
            "Input \(AgentUsage.count(tokens.allInput)): \(AgentUsage.count(tokens.input)) new, "
                +
                "\(AgentUsage.count(tokens.cacheRead)) cache read, \(AgentUsage.count(tokens.cacheWrite)) cache write",
            "Output \(AgentUsage.count(tokens.output))",
            reported ? "≈ cost as the agent reported it" : "≈ cost estimated from [usage.prices]",
        ].joined(separator: "\n")
    }
}

/// A run working on a PR, on its card: who, which round, how long and the key to its tab, then the last line of its
/// screen.
struct RunCardBox: View {
    let run: PilotRun
    let round: Int?
    let lastLine: String?
    let key: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                StateGlyph(state: .working, size: 10)
                // A long model name gives way first: the round and how long always show.
                Text(verbatim: "run · \(run.model.map { "\(run.agent) \($0)" } ?? run.agent)")
                    .foregroundStyle(Theme.busy)
                    .lineLimit(1)
                    .truncationMode(.tail)
                TimelineView(.periodic(from: run.startedAt, by: 30)) { _ in
                    Text(verbatim: ([round.map { "round \($0)" }, RunRow.duration(run)].compactMap(\.self))
                        .map { "· \($0)" }.joined(separator: " "))
                        .foregroundStyle(Theme.busy)
                        .fixedSize()
                }
                Spacer(minLength: 0)
                KeyCap(text: key)
            }
            if let lastLine {
                Text(verbatim: "› \(lastLine)").foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.tail)
                    .padding(.leading, 16)
            }
        }
        .font(Theme.mono(11))
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.busy.opacity(0.08)))
    }
}

/// One get it green / get it merged run in the inspector: what, with which agent, how long, how it went.
struct RunRow: View {
    @Environment(AppModel.self) private var model
    let run: PilotRun

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if run.isRunning {
                StateGlyph(state: .working, size: 11).padding(.top, 2)
            } else {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
                    .frame(width: 11).padding(.top, 3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(run.goal.rawValue) #\(run.ref.number)").font(Theme.mono(11.5))
                    .foregroundStyle(Theme.fg)
                Text(detail).font(Theme.ui(11.5)).foregroundStyle(run.isRunning ? Theme.busy : tint).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !used.isEmpty { Text(used).font(Theme.ui(11)).foregroundStyle(Theme.fg3).lineLimit(1) }
            }
            Spacer(minLength: 0)
            Text(Clock.relative(run.startedAt)).font(Theme.ui(10.5)).foregroundStyle(Theme.fg3)
        }
    }

    static func duration(_ run: PilotRun) -> String {
        PilotDuration.text((run.endedAt ?? Clock.now).timeIntervalSince(run.startedAt))
    }

    private var detail: String {
        let how = run.isRunning ? "working" : run.outcome?.text ?? "ended"
        return "\(Self.who(run)) · \(Self.duration(run)) · \(how)"
    }

    /// Its tokens and cost, as its agent's hooks reported them.
    private var used: String {
        run.usage.map { $0.summary(cost: model.config.usage.cost(of: $0), includeModel: false) } ?? ""
    }

    /// `codex model-a`, and the model it actually ran when that is another (or the only one known).
    static func who(_ run: PilotRun) -> String {
        let ran = run.usage?.model
        switch (run.model, ran) {
        case let (asked?, ran?) where ran != asked && !ran.hasPrefix(asked): return "\(run.agent) \(asked) (ran \(ran))"
        case let (asked?, _): return "\(run.agent) \(asked)"
        case let (nil, ran?): return "\(run.agent) \(ran)"
        case (nil, nil): return run.agent
        }
    }

    private var tint: Color {
        switch run.outcome {
        case .pushed: Theme.done
        case .noChanges, nil: Theme.fg3
        case .timedOut, .failed: Theme.err
        case .stopped, .interrupted: Theme.block
        }
    }

    private var icon: String {
        switch run.outcome {
        case .pushed: "arrow.up"
        case .noChanges, nil: "minus"
        case .timedOut: "clock"
        case .failed: "xmark"
        case .stopped, .interrupted: "stop.fill"
        }
    }
}

/// A run that ended, read: its PR, agent, how it went, and the last lines of its screen.
struct RunReaderView: View {
    @Environment(AppModel.self) private var model
    let run: PilotRun

    var body: some View {
        ZStack {
            Theme.scrim.opacity(0.5).tap { model.runReader = nil }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(verbatim: "\(run.goal.rawValue) · \(run.ref.repo.name) #\(run.ref.number)")
                        .font(Theme.ui(15, weight: .semibold))
                    Spacer()
                    KeyCap(text: "esc")
                }
                RunRow(run: run)
                VStack(alignment: .leading, spacing: 3) {
                    line("Branch", run.branch.isEmpty ? "none" : run.branch)
                    line("Pushed to", run.prBranch.isEmpty ? "none" : run.prBranch)
                    line("Sent", "\(run.items) feedback item\(run.items == 1 ? "" : "s")")
                    line("Started", Clock.relative(run.startedAt, named: true))
                }
                Text("Last screen").font(Theme.ui(12, weight: .semibold)).foregroundStyle(Theme.fg2)
                // At most 40 lines are kept: they fit without scrolling.
                Text(run.screen?.isEmpty == false ? run.screen! : "Nothing was kept.")
                    .font(Theme.mono(11.5))
                    .foregroundStyle(run.screen == nil ? Theme.fg3 : Theme.fg)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.pane))
            }
            .padding(20)
            .frame(width: 640, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
            .shadow(color: Theme.shadow(0.5), radius: 30)
            .shotRegion(.dialog)
        }
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(label).font(Theme.ui(12)).foregroundStyle(Theme.fg3).frame(width: 80, alignment: .leading)
            Text(value).font(Theme.mono(12))
        }
    }
}

/// A list that takes the height of its content, up to `cap`, and scrolls beyond it.
struct CappedScroll<Content: View>: View {
    let cap: CGFloat
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ListScroll {
            VStack(alignment: .leading, spacing: 10) { content }
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: ContentHeight.self, value: proxy.size.height)
                })
        }
        .frame(height: min(max(height, 1), max(cap, 60)), alignment: .top)
        .clipped()
        .onPreferenceChange(ContentHeight.self) { height = $0 }
    }
}

private struct ContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// An open PR's rows: how its checks stand (a word and a bar, one segment per check), its review (state, open threads,
/// comments and who reviewed), what the session's agent and heed are doing about it, then the buttons that make sense
/// now: Make it green, Get it merged, Request review, or progress and Stop while heed works on it.
private struct PullCardRows: View {
    @Environment(AppModel.self) private var model
    let pull: PullRequest
    let card: PullCard
    let agent: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.fg3)
                    CheckText.text(pull.checks).font(Theme.ui(12)).lineLimit(1)
                }
                CheckBar(checks: pull.checks)
            }
            reviewRow
            if let line = card.agent {
                HStack(spacing: 6) {
                    if card.agentWorking { StateGlyph(state: .working, size: 10) }
                    Text(line).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                    Spacer(minLength: 4)
                    if let rounds = card.rounds { RoundDots(rounds: rounds) }
                }
            }
            if !card.runs.isEmpty || card.holding != nil {
                HStack(spacing: 6) {
                    if !card.runs.isEmpty { RunBlocks(runs: card.runs) }
                    if let holding = card.holding {
                        Text(holding).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .help(model.pilotLine(for: pull.ref, mentionsRun: false))
            }
            PullButtons(pull: pull, card: card, agent: agent)
        }
        .padding(.top, 2)
    }

    /// `changes requested · 2 threads 💬 4` and who reviewed.
    private var reviewRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye").font(.system(size: 11)).foregroundStyle(Theme.fg3)
            (Text(reviewWord).foregroundStyle(reviewTint) + Text(threadsText).foregroundStyle(Theme.fg2))
                .font(Theme.ui(12)).lineLimit(1).layoutPriority(2)
            if card.comments > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "bubble.left").font(.system(size: 10))
                    Text("\(card.comments)")
                }
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                .help("\(card.comments) comments on its threads")
            }
            Spacer(minLength: 4)
            if !card.reviewers.isEmpty { ReviewerFaces(reviewers: card.reviewers) }
        }
    }

    private var reviewWord: String {
        switch pull.review {
        case .approved?: "approved"
        case .changesRequested?: "changes requested"
        default: card.review
        }
    }

    /// Open threads after an approval or a request for changes; the plain review text already names them.
    private var threadsText: String {
        switch pull.review {
        case .approved?, .changesRequested?:
            card.openThreads > 0 ? " · \(card.openThreads) thread\(card.openThreads == 1 ? "" : "s")" : " · no threads"
        default: ""
        }
    }

    private var reviewTint: Color {
        switch pull.review {
        case .approved?: Theme.done
        case .changesRequested?: Theme.block
        default: Theme.fg2
        }
    }
}

/// The buttons under a PR card: Make it green or Get it merged as a split button (the main part does it now; the caret
/// opens the quick settings), the open-threads count, Request review, or what heed does about it and Stop while it
/// works.
/// `PullActions` decides which shows; a merged or closed PR has none.
private struct PullButtons: View {
    @Environment(AppModel.self) private var model
    let pull: PullRequest
    let card: PullCard
    let agent: String

    var body: some View {
        let button = model.pullButton(pull)
        let effective = model.pilot(for: pull.ref)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                switch button {
                case .none:
                    EmptyView()
                case .working:
                    HStack(spacing: 6) {
                        StateGlyph(state: .working, size: 11)
                        Text(model.workText(for: pull.ref) ?? "heed is on it").font(Theme.ui(12))
                            .foregroundStyle(Theme.busy).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text("Stop").calmButtonLabel(.secondary, small: true)
                        .clickRuns(PullActions.command(for: button, ref: pull.ref))
                        .help("Stop what heed is doing on this PR")
                case .requestReview:
                    Text("Request review").calmButtonLabel(.secondary, small: true)
                        .clickRuns(PullActions.command(for: button, ref: pull.ref))
                        .help(PullActions.tooltip(
                            button,
                            repo: pull.ref.repo.name,
                            green: effective.green,
                            merge: effective.merge
                        ) ?? "")
                case let .green(glyph):
                    SplitPullButton(
                        title: "Make it green", glyph: glyph, kind: .blue,
                        help: PullActions.tooltip(
                            button,
                            repo: pull.ref.repo.name,
                            green: effective.green,
                            merge: effective.merge
                        ) ?? "",
                        run: PullActions.command(for: button, ref: pull.ref),
                        settings: CommandInvocation(name: "pilot.green.settings", target: .pull(pull.ref))
                    )
                case let .merge(glyph):
                    SplitPullButton(
                        title: "Get it merged", glyph: glyph, kind: .green,
                        help: PullActions.tooltip(
                            button,
                            repo: pull.ref.repo.name,
                            green: effective.green,
                            merge: effective.merge
                        ) ?? "",
                        run: PullActions.command(for: button, ref: pull.ref),
                        settings: CommandInvocation(name: "pilot.merge.settings", target: .pull(pull.ref))
                    )
                }
                if card.openThreads > 0, pull.state == .open {
                    // The review threads, with the code they are about: the diff, on the first open one.
                    HStack(spacing: 5) {
                        Image(systemName: "bubble.left").font(.system(size: 11, weight: .semibold))
                        Text("\(card.openThreads)").font(Theme.ui(12, weight: .semibold)).monospacedDigit()
                    }
                    .foregroundStyle(Theme.fg2)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(Theme.raised))
                    .contentShape(Rectangle())
                    .clickRuns(CommandInvocation(name: "diff.threads", target: .pull(pull.ref)))
                    .help(
                        "\(card.openThreads) open review thread\(card.openThreads == 1 ? "" : "s"): open them in the diff and send to \(agent)"
                    )
                    .axID("pr-open-threads")
                }
                Spacer(minLength: 0)
            }
            if let quick = model.pilotQuick, quick.ref == pull.ref {
                QuickSettings(quick: quick, button: button)
            }
        }
    }
}

/// A split button: the main part runs now and shows whether heed would do it on its own (a bolt) or waits for you (a
/// pointer); the caret beside it opens the quick settings.
private struct SplitPullButton: View {
    @Environment(AppModel.self) private var model
    let title: String
    let glyph: PullActions.Glyph
    let kind: CalmButtonStyle.Kind
    let help: String
    let run: CommandInvocation?
    let settings: CommandInvocation

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: glyph.symbol).font(.system(size: 10, weight: .bold))
                Text(title)
            }
            .padding(.leading, 11).padding(.trailing, 9)
            .frame(height: 26)
            .contentShape(Rectangle())
            .clickRuns(run)
            .help(help)
            Rectangle().fill(Theme.onFill(0.18)).frame(width: 1, height: 14)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
                .clickRuns(settings)
                .help("Its settings for this repo")
        }
        .font(Theme.ui(12, weight: .semibold))
        .foregroundStyle(Theme.onAccent)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            .fill(kind == .green ? Theme.done : Theme.busy))
        .fixedSize()
        .pointerStyle(.link)
    }
}

/// The caret's quick settings, drawn under the buttons: the level with its glyphs, whether it applies to this repo or
/// every repo, max rounds (get it green only), and the way to the full Settings.
private struct QuickSettings: View {
    @Environment(AppModel.self) private var model
    let quick: PilotQuick
    let button: PullActions.Button

    var body: some View {
        let setting = quick.setting
        let effective = model.pilot(for: quick.ref)
        let current = PullActions.level(setting, green: effective.green, merge: effective.merge)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: PullActions.levels(setting).first { $0.choice == current }?.glyph
                    .symbol ?? "cursorarrow")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(setting == .green ? Theme.busy : Theme.done)
                Text(setting == .green ? "Make it green" : "Get it merged").font(Theme.ui(13, weight: .semibold))
                Text(verbatim: "\(quick.ref.repo.name) #\(quick.ref.number)").font(Theme.mono(11))
                    .foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Text(explanation(current)).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                .fixedSize(horizontal: false, vertical: true)
            field("Level") {
                SegmentedControl(
                    options: PullActions.levels(setting).map { (value: $0.choice, title: $0.title) },
                    selection: current
                ) { model.setQuickLevel($0) }
            }
            field("Applies to") {
                SegmentedControl(
                    options: [(value: false, title: "this repo"), (value: true, title: "all repos")],
                    selection: quick.everywhere
                ) { model.setQuickEverywhere($0) }
            }
            if setting == .green {
                field("Max rounds, then it shows stalled") {
                    HStack(spacing: 12) {
                        Text("−").tap { model.setQuickRounds(by: -1) }.help("One round fewer")
                        Text(verbatim: "\(effective.maxRounds)").font(Theme.mono(12, weight: .semibold))
                        Text("+").tap { model.setQuickRounds(by: 1) }.help("One round more")
                    }
                    .font(Theme.ui(13))
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
                }
            }
            HStack {
                Spacer()
                Text("More in Settings ›").font(Theme.ui(12)).foregroundStyle(Theme.busy)
                    .tap {
                        model.pilotQuick = nil
                        model.perform(CommandInvocation(
                            name: "settings.open", arguments: ["pilot", setting == .green ? "green" : "merged"]
                        ))
                    }
                    .help("Open the full settings for this")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.section))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline2, lineWidth: 1))
        .shotRegion(.quickSettings)
    }

    private func field(_ label: String, @ViewBuilder _ control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            control()
        }
    }

    /// What the setting means for this repo, in a sentence; the button always works.
    private func explanation(_ current: AutopilotSwitch.Choice) -> String {
        let repo = quick.ref.repo.name
        switch (quick.setting, current) {
        case (.green, .on): return "Heed starts this on its own for \(repo): green = auto. The button does it now."
        case (.green, .ask): return "Heed will not start this on its own here: green = ask. The button always works."
        case (.green, .off): return "Heed does not watch for this here: green = off. The button always works."
        case (.merge, .off): return "Heed will not merge on its own here: merge = off. The button always works."
        case (.merge, _): return "Heed merges on its own once every requirement is met: merge = auto. The button merges now."
        }
    }
}

/// Reviewers' GitHub avatars (initials until they load), each ringed by what they said.
private struct ReviewerFaces: View {
    let reviewers: [PullCard.Reviewer]

    var body: some View {
        HStack(spacing: -5) {
            ForEach(reviewers.prefix(4), id: \.login) { reviewer in
                Group {
                    if let image = Avatars.shared.image(for: reviewer.login) {
                        Image(nsImage: image).resizable().interpolation(.high)
                    } else {
                        Text(String(reviewer.login.prefix(2)).uppercased())
                            .font(.system(size: 7.5, weight: .bold)).foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.fg3)
                    }
                }
                .frame(width: 18, height: 18)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Self.ring(reviewer.verdict), lineWidth: 1.5))
                .overlay(Circle().strokeBorder(Theme.bg3, lineWidth: 0.5).padding(-1.5))
                .help("\(reviewer.login): \(reviewer.verdict.rawValue)")
            }
        }
    }

    static func ring(_ verdict: PullCard.Reviewer.Verdict) -> Color {
        switch verdict {
        case .approved: Theme.done
        case .changes: Theme.block
        case .commented: Theme.fg3
        }
    }
}

/// heed's rounds on a PR: one dot each, lit as it is used.
private struct RoundDots: View {
    let rounds: PullCard.Rounds

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0 ..< max(rounds.of, 1), id: \.self) { index in
                Circle().fill(index < rounds.used ? Theme.busy : Theme.fg3.opacity(0.3)).frame(width: 6, height: 6)
            }
        }
        .help("round \(rounds.used) of \(rounds.of)")
    }
}

/// heed's runs on a PR, oldest first: green pushed, grey no change, red timed out or failed, blue still running. A
/// click opens one: a running one's tab, a finished one's reader.
private struct RunBlocks: View {
    @Environment(AppModel.self) private var model
    let runs: [PilotRun]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(runs) { run in
                RoundedRectangle(cornerRadius: 2).fill(Self.tint(run.outcome)).frame(width: 11, height: 7)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .tap { model.open(run: run) }
                    .help("\(run.goal.rawValue) · \(run.agent) · \(run.outcome?.text ?? "running") · "
                        + Ages.short(run.startedAt) + " ago\nClick to open it")
            }
        }
    }

    static func tint(_ outcome: PilotRun.Outcome?) -> Color {
        switch outcome {
        case nil: Theme.busy
        case .pushed?: Theme.done.opacity(0.8)
        case .noChanges?, .stopped?, .interrupted?: Theme.fg3.opacity(0.6)
        case .timedOut?, .failed?: Theme.err.opacity(0.75)
        }
    }
}

private extension SessionLink {
    var isPull: Bool { if case .pull = self { true } else { false } }
}
