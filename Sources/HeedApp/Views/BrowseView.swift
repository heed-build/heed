import AppKit
import HeedCore
import SwiftUI

/// `gb`: the issues and PRs of an org, a repo or a Project. The rail on the left keeps saved queries and scopes with
/// their counts; the list in the middle is the query's items, cached first and fresh as GitHub answers; the reader
/// on the right is the thread under the cursor. Wide windows show all three; narrower ones
/// give the rail its icons only and drop the reader.
struct BrowseView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { geometry in
            let layout = BrowseLayout.mode(width: geometry.size.width)
            content(layout: layout, width: geometry.size.width)
                .onAppear { model.browse.layout = layout }
                .onChange(of: layout) { _, new in model.browse.layout = new }
        }
    }

    @ViewBuilder private func content(layout: BrowseLayout, width: CGFloat) -> some View {
        let browse = model.browse
        let rows = browse.rows
        let cursor = model.cursor(in: .browse)
        let picked = model.pickedIDs(.browse)
        let item = rows.indices.contains(cursor) ? rows[cursor] : nil
        let railShut = layout != .wide || model.isRailCollapsed("browse")
        let railWidth = !layout.hasRail ? 0
            : railShut ? CollapsibleRail<EmptyView, EmptyView, EmptyView>.shutWidth
            : CollapsibleRail<EmptyView, EmptyView, EmptyView>.openWidth
        let pushed = !layout.showsReaderBeside && browse.reading && item != nil && picked.count < 2
        let worktrees = model.view == .repos
        let autopilotTab = model.view.isAutopilotTab
        let autopilotQuery = model.view == .watch || model.view == .autopilotDone
        let notesTab = model.view == .notes
        HStack(alignment: .top, spacing: Theme.gap) {
            if layout.hasRail {
                // The rail's lit row is the scope you are in, not the keyboard's cursor (that is in the list): sunken.
                BrowseRail(compact: layout != .wide).environment(\.listFocused, false).shotRegion(.browseRail)
            }
            // One island holds everything else: its header (the title with how many, the sub-views and the filter)
            // over the list and the reader, which share it and are split by a hairline. A reader pushed full width
            // has its own bar and no header.
            // The header is a strip over the page: the list and the reader scroll under it with the system's soft
            // scroll-edge fade (`headerStrip`).
            Group {
                if worktrees {
                    sub(ReposView())
                } else if notesTab {
                    sub(NotesTabView())
                } else if autopilotTab {
                    sub(autopilotContent)
                } else if model.view == .watch {
                    WatchView()
                } else if model.view == .autopilotDone {
                    AutopilotDoneView()
                } else {
                    listAndReader(
                        layout: layout, width: width - railWidth, rows: rows, cursor: cursor, picked: picked,
                        item: item, pushed: pushed
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .headerStrip(shown: !pushed) {
                BrowseRepoHeader(
                    layout: layout,
                    issues: !worktrees && !notesTab && !autopilotTab && !autopilotQuery
                )
                .zIndex(10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.insideIsland, true)
            .island()
        }
        .overlay { if !layout.hasRail, browse.jumpSheet { BrowseJumpSheet() } }
    }

    /// A tab whose page is data in wells (the worktrees, how we work, what heed can do): inset from the island's edge.
    private func sub(_ page: some View) -> some View {
        page.padding(.horizontal, 12).padding(.bottom, 12).padding(.top, 2)
    }

    /// Autopilot's tab: a repo's rows, the Where matrix at every checkout, or what heed can do in full.
    @ViewBuilder private var autopilotContent: some View {
        switch model.view {
        case .autopilotRepo: AutopilotRepoTabView()
        case .autopilot: AutopilotCanDoView()
        default: AutopilotMatrixView()
        }
    }

    private func listAndReader(
        layout: BrowseLayout, width: CGFloat, rows: [BrowseItem], cursor: Int, picked: Set<String>, item: BrowseItem?,
        pushed: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if pushed, let item {
                VStack(spacing: 0) {
                    BrowseReaderBar(layout: layout, index: cursor, count: rows.count)
                    BrowseReader(item: item, compact: layout == .third).id(item.id)
                        .axID("browse-reader")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .shotRegion(.browseDetail)
                }
            } else {
                listColumn(layout: layout, rows: rows, cursor: cursor, picked: picked)
                    .axID("browse-list")
                    .frame(width: layout.showsReaderBeside ? (width * (layout == .wide ? 0.56 : 0.46)).rounded() : nil)
                    .frame(maxWidth: layout.showsReaderBeside ? nil : .infinity)
                    .shotRegion(.browseList)
                if layout.showsReaderBeside {
                    // The list and the reader share the island; one hairline, no gap, between them.
                    Theme.hairline.frame(width: 1)
                    Group {
                        if picked.count >= 2 {
                            BrowseBulkPanel().axID("browse-bulk")
                        } else if let item {
                            BrowseReader(item: item).id(item.id).axID("browse-reader")
                        } else {
                            // Nothing picked: the one empty-state pattern, centred in this pane (not the island).
                            EmptyState(
                                title: "Nothing selected",
                                detail: "Pick an item to see its detail, its checks and what you can do with it.",
                                actions: [EmptyState.Action(
                                    "Open it",
                                    "browse.open",
                                    key: model.keyText(for: "browse.open", in: "browse")
                                )]
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .shotRegion(.browseDetail)
                }
            }
        }
    }

    private func listColumn(layout: BrowseLayout, rows: [BrowseItem], cursor: Int, picked: Set<String>) -> some View {
        VStack(spacing: 0) {
            // The query's field lives in the island's header; at a third the scope button goes over the list, since
            // the rail is not there to pick one.
            if !layout.hasRail { BrowseCompactHeader() }
            BrowseCount(part: .status)
            BrowseRefreshBanner(compact: layout == .third)
            if let refusal = model.browse.refusal {
                BrowseRefusalView(refusal: refusal)
            } else {
                ListBody(
                    count: rows.count,
                    cursor: cursor,
                    ids: rows.map(\.id),
                    empty: emptyText,
                    hintView: .browse
                ) { index in
                    if layout == .third {
                        BrowseCompactRow(item: rows[index], index: index, cursor: cursor, picked: picked)
                            .axID("browse-row-\(index)")
                    } else {
                        BrowseRow(
                            item: rows[index], index: index, cursor: cursor, isPicked: picked.contains(rows[index].id),
                            anyPicked: !picked.isEmpty, narrow: layout == .half || layout == .medium
                        )
                        .axID("browse-row-\(index)")
                    }
                }
            }
            if !layout.showsReaderBeside, picked.count >= 2 { BrowseBulkPanel(sheet: true).axID("browse-bulk") }
        }
    }

    private var emptyText: String {
        let browse = model.browse
        if !model.filter(for: .browse).isEmpty { return "Nothing matches /\(model.filter(for: .browse))." }
        if case let .failed(why) = browse.load { return "GitHub did not answer: \(why)" }
        if browse.load == .loading { return "Asking GitHub…" }
        return "Nothing here in the last \(browse.cap). \(model.keyText(for: "browse.older", in: "browse")) shows older items."
    }
}

// MARK: Refusals

/// The list when Browse would not search: an org that is not checked out, or nothing checked out at all. Read only,
/// nothing is fetched, and no error banner: it says what to do.
struct BrowseRefusalView: View {
    @Environment(AppModel.self) private var model
    let refusal: BrowseFetchError

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "externaldrive.badge.plus").font(.system(size: 26)).foregroundStyle(Theme.fg3)
            switch refusal {
            case .unbounded:
                Text("Check out a repo first").font(Theme.ui(15, weight: .semibold))
                Text("Browse searches the orgs and repos you have checked out.")
                    .font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                button("Add or clone") { model.perform(CommandInvocation(name: "repo.add")) }
            case let .otherHost(_, reason):
                Text("Browse only searches github.com").font(Theme.ui(15, weight: .semibold))
                Text(reason).font(Theme.ui(13)).foregroundStyle(Theme.fg2).multilineTextAlignment(.center)
                HStack(spacing: 6) {
                    KeyCap(text: model.keyText(for: "browse.scope", in: "browse"))
                    Text("picks an org you have checked out").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                .contentShape(Rectangle())
                .tap { model.perform(CommandInvocation(name: "browse.scope")) }
            case let .notCheckedOut(name):
                Text("\(name) isn't checked out").font(Theme.ui(15, weight: .semibold))
                Text(
                    "Browse searches orgs and repos you have checked out. Clone it (Add or clone), then it shows up here."
                )
                .font(Theme.ui(13)).foregroundStyle(Theme.fg2).multilineTextAlignment(.center)
                button("Clone \(name)") { model.openAddRepo(prefill: name) }
                HStack(spacing: 6) {
                    KeyCap(text: model.keyText(for: "browse.scope", in: "browse"))
                    Text("picks an org you have checked out").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                .contentShape(Rectangle())
                .tap { model.perform(CommandInvocation(name: "browse.scope")) }
            }
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Text(title).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.ink)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.busy))
            .contentShape(Rectangle())
            .tap(action)
    }
}

// MARK: Marks

extension BrowseGlyph {
    var symbol: String {
        switch self {
        case .bolt: "bolt.fill"
        case .bug: "ladybug"
        case .sprout: "leaf"
        case .clock: "clock"
        case .flag: "flag"
        case .star: "star"
        case .pull: "arrow.triangle.pull"
        case .person: "person"
        case .tag: "tag"
        case .list: "list.bullet"
        }
    }
}

extension BrowseTint {
    var color: Color {
        switch self {
        case .amber: Theme.block
        case .red: Theme.err
        case .green: Theme.done
        case .blue: Theme.busy
        case .purple: Theme.ask
        case .teal: Color.adaptive(0x5FD3C7)
        case .gray: Theme.fg3
        }
    }
}

/// A label's color: the ones every repo has by convention, else one picked from the name.
func labelColor(_ name: String) -> Color {
    switch name.lowercased() {
    case "bug", "regression": return Theme.err
    case "enhancement", "feature": return Theme.busy
    case "good first issue", "help wanted": return Theme.done
    case "question", "idea": return Theme.ask
    case "docs", "documentation": return Color.adaptive(0x5FD3C7)
    case "perf", "performance", "redirects": return Theme.block
    case "chore", "dependencies": return Theme.fg3
    default:
        let palette = [Theme.busy, Theme.done, Theme.ask, Theme.block, Color.adaptive(0x5FD3C7), Theme.err]
        return palette[abs(name.hashValue) % palette.count]
    }
}

/// `3d`, `2w`, `5mo`: how long ago, as the list's right column says it.
func shortAge(_ date: Date, now: Date = Clock.now) -> String {
    AgeFormat.compact(from: date, to: now)
}

/// What an item is, as a glyph: a branch for a pull request, a dotted circle for an issue. The name is the tooltip.
struct TypeTag: View {
    let item: BrowseItem

    var body: some View {
        let pull = item.kind == .pull
        Image(systemName: pull ? "arrow.triangle.pull" : "smallcircle.filled.circle")
            .font(.system(size: 13, weight: .medium)).foregroundStyle(pull ? Theme.busy : Theme.done)
            .frame(width: 26, height: 18)
            .help(pull ? "Pull request" : "Issue")
    }
}

struct LabelPill: View {
    let name: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(labelColor(name)).frame(width: 6, height: 6)
            Text(name).font(Theme.mono(10.5)).foregroundStyle(Theme.fg2).lineLimit(1)
        }
        .padding(.horizontal, 6).padding(.vertical, 1)
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
        .fixedSize()
    }
}

// MARK: Rail

/// A scroll view that shots draw unscrolled (an offscreen render does not lay out a ScrollView's content).
struct Scrolling<Content: View>: View {
    /// A key press that scrolls this view (ctrl-e, ctrl-y in Browse's reader); nil for a view only the mouse scrolls.
    var request: ReaderScrollRequest?
    let content: Content

    init(request: ReaderScrollRequest? = nil, @ViewBuilder content: () -> Content) {
        self.request = request
        self.content = content()
    }

    var body: some View {
        if ShotMode.active {
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
        } else {
            ScrollView {
                content.frame(maxWidth: .infinity, alignment: .topLeading)
                    .background { if let request { ScrollNudge(request: request) } }
            }
        }
    }
}

/// Scrolls the scroll view it sits in by a third of what shows (`ReaderScroll`), once for each new press.
private struct ScrollNudge: NSViewRepresentable {
    let request: ReaderScrollRequest

    final class Coordinator {
        var seen: Int
        init(seen: Int) { self.seen = seen }
    }

    func makeCoordinator() -> Coordinator { Coordinator(seen: request.seq) }

    func makeNSView(context _: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard request.seq != context.coordinator.seen else { return }
        context.coordinator.seen = request.seq
        let request = request
        // After this update: the scroll view's layout is settled by then.
        DispatchQueue.main.async { [weak view] in
            guard let scroll = view?.enclosingScrollView, let document = scroll.documentView else { return }
            let clip = scroll.contentView
            let target = ReaderScroll.next(
                offset: Double(clip.bounds.origin.y), visible: Double(clip.bounds.height),
                content: Double(document.frame.height), direction: request.direction, count: request.count
            )
            clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: target))
            scroll.reflectScrolledClipView(clip)
        }
    }
}

struct BrowseRail: View {
    /// The repos with nothing open stay out of the rail unless asked for.
    @State private var showEmptyRepos = false
    /// For you's entries show under it while one is open, or when the chevron opened them.
    @State private var forYouOpen = false
    @Environment(AppModel.self) private var model
    /// A narrow window: the rail draws as glyphs whatever was chosen.
    let compact: Bool

    private var shut: Bool { compact || model.isRailCollapsed("browse") }

    /// Every count is the same quiet figure at the same right edge: the chevron slot of an org is kept on the rows
    /// that have none, so the numbers line up.
    private static let chevronSlot: CGFloat = 16

    var body: some View {
        let browse = model.browse
        // Top to bottom: Repos (the navigation, it fills and scrolls), then Queries clamped over Autopilot at the foot.
        // The keys' focus follows that order (`BrowseRailLayout.groupOrder`).
        CollapsibleRail(id: "browse", title: "Browse", forceShut: compact) {
            let rail = browse.railScopes
            let shown = showEmptyRepos
                ? (rows: rail.rows, hidden: 0)
                : BrowseRailScopes.hidingEmpty(
                    rail.rows, count: { model.browse.count(of: $0) }, keeping: model.browse.scope
                )
            group("repos", "Repos", count: shown.rows.count + 1, first: true, trailing: AnyView(reposTrailing)) {
                allCheckoutsRow
                // Shut, the rail keeps its one square per scope: no chevron, no "Only my N repos" row, no toggle row.
                ForEach(shown.rows.filter { !shut || !$0.scope.isOwnRepos }) { row in scopeRow(row) }
                if !shut, shown.hidden > 0 || showEmptyRepos { emptyReposRow(shown.hidden) }
                if rail.more > 0 { moreRow(rail.more) }
                if rail.rows.isEmpty {
                    Text("Nothing is checked out yet: Add or clone a repo.").font(Theme.ui(12))
                        .foregroundStyle(Theme.fg3)
                        .padding(.horizontal, 18).padding(.top, 4)
                }
            }
            foot
        }
        .footer(clampedFoot)
        .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { model.browse.railHeight = $0 }
    }

    /// Pinned under the repos: Queries (folds, its rows capped to a share of the rail) over Autopilot.
    private var clampedFoot: some View {
        VStack(spacing: 2) {
            queriesGroup
            autopilotFoot
        }
    }

    @ViewBuilder private var queriesGroup: some View {
        let browse = model.browse
        group(
            "queries", "Queries", count: browse.queries.count + 1, first: true, trailing: AnyView(queriesTrailing)
        ) {
            let rows = VStack(spacing: 2) {
                forYouRow
                if forYouShown, !shut {
                    ForEach(BrowseForYou.Kind.allCases) { kind in forYouEntry(kind) }
                }
                ForEach(browse.queries) { saved in queryRow(saved) }
            }
            if let cap = BrowseRailLayout.queriesMaxHeight(railHeight: browse.railHeight) {
                // Whole while it fits under the cap, else the cap with the rows scrolling inside.
                ViewThatFits(in: .vertical) {
                    rows
                    Scrolling { rows }.frame(height: cap)
                }
                .frame(maxHeight: cap, alignment: .top)
            } else {
                rows
            }
        }
    }

    /// One group of the rail: its header folds it (the whole header is the hit area, the state is kept per list), and
    /// folded it shows how many rows it holds. A shut rail keeps every glyph.
    @ViewBuilder private func group(
        _ id: String, _ title: String, count: Int, first: Bool = false, trailing: AnyView? = nil,
        @ViewBuilder rows: () -> some View
    ) -> some View {
        RailGroupLabel(
            title: title, trailing: trailing, fold: .init(rail: "browse", group: id, count: count), first: first
        )
        if shut || !model.isRailGroupFolded(rail: "browse", group: id) { rows() }
    }

    // MARK: Header buttons

    /// What is new in the saved queries, and the `+` that keeps one more.
    private var queriesTrailing: some View {
        HStack(spacing: 4) {
            if model.browse.newCount > 0 {
                HStack(spacing: 5) {
                    Circle().fill(Theme.filter).frame(width: 6, height: 6)
                    Text("\(model.browse.newCount) new").font(Theme.ui(11.5, weight: .medium))
                        .foregroundStyle(Theme.fg3)
                }
                .padding(.trailing, 2)
            }
            IconButton(
                "plus", "Keep a query in the rail", command: "browse.query.save", scope: "browse", style: .bordered,
                ax: "rail-button-query-add"
            ) { model.perform(CommandInvocation(name: "browse.query.save")) }
        }
    }

    /// Order, refresh and add: the order and the refresh are quiet, the add is the one bordered button.
    private var reposTrailing: some View {
        let browse = model.browse
        return HStack(spacing: 2) {
            IconMenu(
                "arrow.up.arrow.down", "Order the repos: \(browse.railOrder.title.lowercased())",
                command: "browse.repos.order", scope: "browse", ax: "rail-button-repos-order"
            ) {
                ForEach(BrowseRailScopes.Order.allCases, id: \.self) { order in
                    Button {
                        model.perform(CommandInvocation(name: "browse.repos.order", arguments: [order.word]))
                    } label: {
                        if browse.railOrder == order { Label(order.title, systemImage: "checkmark") } else {
                            Text(order.title)
                        }
                    }
                }
            }
            IconButton(
                "arrow.clockwise", "Ask GitHub for the counts again", command: "browse.repos.refresh", scope: "browse",
                spinning: browse.refreshingScopeCounts, ax: "rail-button-repos-refresh"
            ) { model.perform(CommandInvocation(name: "browse.repos.refresh")) }
            IconButton(
                "plus", "Add or clone a repo", command: "repo.add", scope: "browse", style: .bordered,
                ax: "rail-button-repo-add"
            ) { model.perform(CommandInvocation(name: "repo.add")) }
        }
    }

    // MARK: Foot

    /// Where heed looks for repos, and the way to look again. Shut, the search glyph opens the jump instead (the icon
    /// rail has no ⌘K row).
    @ViewBuilder private var foot: some View {
        if shut {
            RailRow(title: "Jump to a scope", glyph: "magnifyingglass", axName: "jump") {
                model.perform(CommandInvocation(name: "browse.scope"))
            }
        } else {
            VStack(spacing: 0) {
                Theme.hairline.frame(height: 1).padding(.horizontal, 18)
                HStack(spacing: 6) {
                    Text("Found under \(model.settings.repoRoots.joined(separator: ", ")).")
                        .lineLimit(1).truncationMode(.tail)
                    if model.view == .repos { KeyCap(text: model.keyText(for: "repo.scan", in: "repos")) }
                    Text(model.view == .repos ? "rescans" : "Rescan").fixedSize()
                }
                .font(Theme.ui(11.5))
                .foregroundStyle(Theme.fg3)
                .padding(.horizontal, 18).padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .clickRuns(CommandInvocation(name: "repo.scan"))
            }
            .padding(.top, 8)
        }
    }

    /// Autopilot, pinned at the foot of the rail: one row that opens what is running, with the three numbers that
    /// used to be rows of their own, each a click to its list. Shut it is the bolt.
    @ViewBuilder private var autopilotFoot: some View {
        let counts = model.autopilotRailCounts
        let on = model.view == .watch || model.view == .autopilotDone
        if shut {
            RailRow(
                title: "Autopilot", glyph: "bolt.fill", count: counts.running, selected: on, axName: "autopilot",
                lit: true
            ) { model.perform(CommandInvocation(name: "autopilot.now")) }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "bolt.fill").font(.system(size: 14)).foregroundStyle(on ? Theme.fg : Theme.fg3)
                    .frame(width: 22)
                Text("Autopilot").font(Theme.ui(13.5, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Theme.fg : Theme.fg2).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                autopilotFigure(
                    counts.running, "Running now", "autopilot.now", [], dot: counts.running > 0
                )
                autopilotFigure(counts.done, "Done this week", "autopilot.done", ["all"], symbol: "checkmark")
                autopilotFigure(counts.stalled, "Stalled", "autopilot.stalled", [], symbol: "flag")
            }
            .padding(.horizontal, 8)
            .frame(height: 38)
            .railSelected(on, lit: true)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .tap(radius: 9, hover: !on) { model.perform(CommandInvocation(name: "autopilot.now")) }
            .help("Autopilot: what heed is running on its own")
            .axID("rail-row-autopilot")
        }
    }

    /// One of Autopilot's numbers: a glyph and the figure, quiet, its own click.
    private func autopilotFigure(
        _ count: Int, _ title: String, _ command: String, _ arguments: [String], symbol: String = "bolt",
        dot: Bool = false
    ) -> some View {
        HStack(spacing: 3) {
            if dot { Circle().fill(Theme.filter).frame(width: 6, height: 6) } else {
                Image(systemName: symbol).font(.system(size: 9.5, weight: .medium))
            }
            Text(verbatim: BrowseNumber.compact(count)).font(Theme.ui(12).monospacedDigit()).fixedSize()
        }
        .foregroundStyle(Theme.fg3)
        .padding(.horizontal, 3).frame(height: 24)
        .contentShape(Rectangle())
        .tap(radius: 6) { model.perform(CommandInvocation(name: command, arguments: arguments)) }
        .help("\(title): \(count)")
        .axID("rail-row-autopilot-\(command)")
    }

    // MARK: Queries

    private var forYouShown: Bool { model.browse.forYou != nil || forYouOpen }

    /// For you is the first of the queries, built in: its chevron opens its entries (they stay open while you are in
    /// one), a click on the row opens the first.
    private var forYouRow: some View {
        let browse = model.browse
        let waiting = browse.count(of: .waiting) ?? 0
        let on = browse.forYou != nil
        return HStack(spacing: 10) {
            Image(systemName: "person.crop.circle").font(.system(size: 14))
                .foregroundStyle(on ? Theme.fg : Theme.fg3).frame(width: 22)
            if !shut {
                Text("For you").font(Theme.ui(13.5, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Theme.fg : Theme.fg2).lineLimit(1)
                Spacer(minLength: 6)
                if waiting > 0 { Circle().fill(Theme.filter).frame(width: 6, height: 6) }
                Text(verbatim: BrowseNumber.compact(waiting)).font(Theme.ui(12).monospacedDigit())
                    .foregroundStyle(Theme.fg4)
                KeyCap(text: model.keyText(for: "browse.foryou"))
                IconButton(
                    forYouShown ? "chevron.down" : "chevron.right",
                    forYouShown ? "Hide For you's lists" : "Show For you's lists", size: .inline
                ) { forYouOpen.toggle() }
                    .frame(width: Self.chevronSlot, height: 20)
            }
        }
        .padding(.horizontal, shut ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: shut ? .center : .leading)
        .frame(height: shut ? 38 : 36)
        .overlay(alignment: .topTrailing) {
            if shut, waiting > 0 { Circle().fill(Theme.filter).frame(width: 6, height: 6).padding(6) }
        }
        .padding(.horizontal, shut ? 8 : 6)
        .contentShape(Rectangle())
        .tap(radius: 9) {
            // On the entries already: the row takes no new place. Off them: the first entry.
            if browse.forYou == nil { model.perform(CommandInvocation(name: "browse.foryou", arguments: ["waiting"])) }
        }
        .help("The work that comes to you (\(model.keyText(for: "browse.foryou")))")
        .axID("rail-row-foryou")
    }

    /// One of For you's entries, under it: its glyph, its name and how many are in it, a blue dot while something is.
    private func forYouEntry(_ kind: BrowseForYou.Kind) -> some View {
        let browse = model.browse
        let count = browse.count(of: kind)
        return RailRow(
            title: kind.title, glyph: kind.glyph.symbol, countText: count.map(BrowseNumber.compact) ?? "–",
            news: kind.dots && (count ?? 0) > 0, selected: browse.forYou == kind, axName: "foryou-\(kind.word)",
            lit: true
        ) { model.perform(CommandInvocation(name: "browse.foryou", arguments: [kind.word])) }
            .padding(.leading, 14)
    }

    private func queryRow(_ saved: SavedQuery) -> some View {
        let browse = model.browse
        return RailRow(
            title: saved.name, glyph: saved.glyph.symbol,
            countText: browse.count(of: saved).map(BrowseNumber.compact) ?? "–",
            news: browse.newQueries.contains(saved.id), selected: browse.activeQuery == saved.id,
            help: browse.countProblems[saved.id] ?? browse.count(of: saved).map(BrowseNumber.exact) ?? "not searched",
            axName: "query-\(saved.id)", lit: true
        ) { model.browse.run(saved); model.browseOpenedQuery(query: true) }
            .rightClickMenu { model.rightClickBrowseRail() } _: { model.browseQueryMenu(saved) }
    }

    // MARK: Repos

    /// No scope: the queries run inside every org with a checkout.
    private var allCheckoutsRow: some View {
        let browse = model.browse
        let active = browse.scope == nil && browse.forYou == nil
        return HStack(spacing: 10) {
            Image(systemName: "square.stack.3d.up").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.fg)
                .frame(width: 20, height: 20)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(
                    Theme.fg2,
                    style: StrokeStyle(lineWidth: 1.2, dash: [2, 2])
                ))
                .frame(width: shut ? nil : 22)
            if !shut {
                Text("All checkouts").font(Theme.ui(13.5, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Theme.fg : Theme.fg2).lineLimit(1)
                Spacer(minLength: 4)
                Text(browse.checkouts.orgs.count == 1 ? "1 org" : "\(browse.checkouts.orgs.count) orgs")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg4)
                Color.clear.frame(width: Self.chevronSlot, height: 1)
            }
        }
        .padding(.horizontal, shut ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: shut ? .center : .leading)
        .frame(height: shut ? 38 : 36)
        .railSelected(active, lit: true)
        .padding(.horizontal, shut ? 8 : 6)
        .contentShape(Rectangle())
        .help("Every org you have checked out a repo of")
        .tap(radius: 9, hover: !active) { model.browse.go(to: nil); model.browseOpenedQuery() }
    }

    private func scopeRow(_ row: BrowseRailScopes.Row) -> some View {
        let browse = model.browse
        let scope = row.scope
        let indent = row.indent
        let active = browse.scope == scope
        return HStack(spacing: 10) {
            if !shut, indent { Color.clear.frame(width: 16, height: 1) }
            scopeMark(scope)
            if !shut {
                Text(row.title)
                    .font(Theme.ui(indent ? 13 : 13.5, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Theme.fg : indent ? Theme.fg3 : Theme.fg2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                // A session in this repo needs you: a quiet amber raised hand, as the title bar's.
                if case let .repo(repo) = scope, model.repoNeedsYou(repo) {
                    Image(systemName: "hand.raised.fill").font(.system(size: 9)).foregroundStyle(Theme.block)
                        .help("A session here needs you")
                }
                Spacer(minLength: 4)
                Text(verbatim: browse.count(of: scope).map(BrowseNumber.compact) ?? "–")
                    .font(Theme.ui(12).monospacedDigit())
                    .foregroundStyle(Theme.fg4)
                    .help(browse.count(of: scope).map(BrowseNumber.exact)
                        ?? browse.checkouts.excludedReason(owner: scope.owner) ?? "not checked out")
                chevron(row)
            }
        }
        .padding(.horizontal, shut ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: shut ? .center : .leading)
        .frame(height: shut ? 38 : 34)
        .railSelected(active, lit: true)
        .padding(.horizontal, shut ? 8 : 6)
        .opacity(browse.count(of: scope) == nil ? 0.55 : 1)
        .contentShape(Rectangle())
        .tap(radius: 9, hover: !active) {
            if case let .org(org) = scope { model.browse.clickOrg(org) } else { model.browse.go(to: scope) }
            model.browseOpenedQuery()
        }
        .rightClickMenu { model.rightClickBrowseRail() } _: {
            if case let .org(org) = scope { model.browseOrgMenu(org) } else { [] }
        }
    }

    /// The disclosure chevron of an org with repos checked out, at the right of its row; a space of its width where
    /// there is none, so the counts line up. Its own click opens or closes the org and leaves the scope alone.
    @ViewBuilder private func chevron(_ row: BrowseRailScopes.Row) -> some View {
        if row.expandable, case let .org(org) = row.scope {
            IconButton(
                row.expanded ? "chevron.down" : "chevron.right",
                row.expanded ? "Hide the repos you have checked out" : "Show the repos you have checked out",
                size: .inline
            ) { model.browse.toggleExpansion(of: org) }
                .frame(width: Self.chevronSlot, height: 20)
        } else {
            Color.clear.frame(width: Self.chevronSlot, height: 1)
        }
    }

    @ViewBuilder private func scopeMark(_ scope: BrowseScope) -> some View {
        switch scope {
        case let .org(org):
            Text(String(org.prefix(1)).uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.ink)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(Repo(org: org, name: "").color.foreground))
                .frame(width: shut ? nil : 22)
        case let .repo(repo):
            Text(String(repo.name.prefix(1)).uppercased()).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(repo.color.foreground)
                .frame(width: 18, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(repo.color.foreground, lineWidth: 1.2))
                .frame(width: shut ? nil : 22)
        case .ownRepos:
            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.fg2)
                .frame(width: 18, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.fg2, lineWidth: 1.2))
                .frame(width: shut ? nil : 22)
        case .view:
            Image(systemName: "line.3.horizontal.decrease").font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(Repo(org: scope.owner, name: "").color.foreground))
                .frame(width: shut ? nil : 22)
        case .project:
            Image(systemName: "rectangle.split.3x1").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.done)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.done.opacity(0.18)))
                .frame(width: shut ? nil : 22)
        }
    }

    /// The repos with nothing open are left out of the rail; this row says how many and brings them back.
    private func emptyReposRow(_ hidden: Int) -> some View {
        moreAffordance(
            showEmptyRepos ? "Hide repos with nothing open" :
                "Show \(hidden) repo\(hidden == 1 ? "" : "s") with nothing open",
            symbol: showEmptyRepos ? "chevron.up" : "chevron.down"
        ) { showEmptyRepos.toggle() }
    }

    private func moreRow(_ count: Int) -> some View {
        moreAffordance("Find \(count) more org\(count == 1 ? "" : "s")", symbol: "magnifyingglass") {
            model.perform(CommandInvocation(name: "browse.scope"))
        }
    }

    /// A quiet line under the repos that opens what the rail left out: a small glyph in the marks' column, then the
    /// words, in the rail's own hover.
    private func moreAffordance(_ title: String, symbol: String, _ action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                .frame(width: 22)
            Text(title).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .padding(.horizontal, 6)
        .opacity(shut ? 0 : 1)
        .frame(height: shut ? 0 : nil)
        .contentShape(Rectangle())
        .tap(radius: 9, action)
    }
}

// MARK: Header

/// The query is one field: the search glyph, then the chips (the scope, each filter) and `+ filter`, then what is
/// typed,
/// wrapping under the glyph when they do not fit on a line. One surface, no card in a card. While the list filter or
/// the add-filter builder takes input the field carries the focus ring, and what it offers (the filter's completions,
/// the builder's fields and values) opens under it, from its left edge, as wide as the field, 8 points below.
struct BrowseFilterField: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let typing = model.filtering && model.view == .browse
        let building = model.browse.builder != nil
        let key = model.keyText(for: "session.filter", in: "browse")
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.fg3)
                .frame(height: BrowseHeader.chipHeight)
            BrowseHeader(
                input: AnyView(input)
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                options
                if !key.isEmpty { KeyCap(text: key) }
            }
            .frame(height: BrowseHeader.chipHeight)
        }
        .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 6)
        .frame(minHeight: 40)
        .fieldSurface(radius: 12, ring: typing || building ? Theme.filter : nil)
        .overlay(alignment: .bottomLeading) {
            // Under the field, from its left edge, its own width, 8 points clear of it.
            Group {
                if typing, let list = model.filterSuggestions {
                    FilterList(list: list)
                } else if let builder = model.browse.builder, model.browse.layout != .third {
                    BrowseBuilderCard(builder: builder, anchored: true)
                }
            }
            .alignmentGuide(.bottom) { $0[.top] - 8 }
        }
        .shotRegion(.filterPill)
    }

    /// What is typed: the builder's text while it is open, else the list filter (its text, or its placeholder).
    @ViewBuilder private var input: some View {
        if let builder = model.browse.builder {
            Group {
                if builder.input.isEmpty {
                    Text("add a filter").font(Theme.ui(13)).foregroundStyle(Theme.fieldPlaceholder)
                } else {
                    CaretText(input: builder.input, caret: Theme.filter).font(Theme.ui(13))
                }
            }
            .lineLimit(1).frame(width: 110, alignment: .leading)
        } else {
            FacetFilterBar(view: .browse, embedded: true, placeholder: "filter this list")
                .frame(minWidth: 120, alignment: .leading)
        }
    }

    /// Sort, older items, refresh and keeping the query: what the list can do besides filtering.
    private var options: some View {
        let browse = model.browse
        func run(_ name: String) { model.perform(CommandInvocation(name: name)) }
        return IconMenu(
            "slider.horizontal.3",
            "Sort, show older items, refresh, keep this query",
            ax: "browse-options"
        ) {
            Button("Sort: \(browse.sort.rawValue), next (\(model.keyText(for: "browse.sort", in: "browse")))") {
                run("browse.sort")
            }
            if browse.settings.maxAgeDays > 0, !browse.query.hasOwnActivity {
                Button(browse.query
                    .showOlder ? "Back to the last \(browse.cap)" : "Show items older than \(browse.cap)")
                {
                    run("browse.older")
                }
            }
            Button("Refresh (\(model.keyText(for: "browse.refresh", in: "browse")))") { run("browse.refresh") }
            Divider()
            Button("Keep this query in the rail…") { run("browse.query.save") }
        }
    }
}

/// The query as chips: the scope, then each filter, then the way to add one and whatever is typed. Every chip is the
/// one filter blue and carries its ✕ where it can go; what the list starts with (Issues + PRs, open, the age cap) is
/// not drawn until someone changes it.
struct BrowseHeader: View {
    @Environment(AppModel.self) private var model
    /// What follows the chips: the typed text, the placeholder.
    let input: AnyView

    var body: some View {
        let browse = model.browse
        let query = browse.query
        FlowLayout(spacing: 6, lineSpacing: 6) {
            // At a third the scope button over the list says it.
            let third = browse.layout == .third
            if browse.forYou != nil {
                // For you runs inside what is checked out, like any query with no place of its own.
                let orgs = browse.checkouts.orgs.count
                chip("For you", "all checkouts · \(orgs == 1 ? "1 org" : "\(orgs) orgs")")
            } else if let scope = query.scope {
                if !query.listsOneRepo, !third { scopeChip(scope) }
            }
            if browse.forYou == nil {
                let typed = typeText(query)
                if typed != "Issues + PRs" { chip("Type", typed) }
            }
            ForEach(Array(query.tokens.enumerated()), id: \.offset) { index, token in
                if !BrowseForYou.isMarker(token), let text = tokenChip(token) {
                    chip(text.0, text.1, removable: index)
                }
            }
            if query.showOlder { chip("Age", "any") }
            HStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                Text("filter").font(Theme.ui(12.5, weight: .medium))
            }
            .foregroundStyle(Theme.fg2).padding(.horizontal, 8).frame(height: Self.chipHeight)
            .contentShape(Rectangle())
            .tap(radius: 7) { model.perform(CommandInvocation(name: "browse.filter.add")) }
            .help("Add a filter (\(model.keyText(for: "browse.filter.add", in: "browse")))")
            input.frame(height: Self.chipHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Every chip is this tall with this radius, so a row of them is one rhythm.
    static let chipHeight: CGFloat = 26

    private func scopeChip(_ scope: BrowseScope) -> some View {
        HStack(spacing: 6) {
            Text(String(scope.title.prefix(1)).uppercased()).font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 16, height: 16)
                .background(RoundedRectangle(cornerRadius: 4).fill(Repo(org: scope.owner, name: "").color.foreground))
            Text(scope.chipText(model.browse.checkouts)).font(Theme.ui(12.5, weight: .semibold))
            if case .org = scope, let count = model.browse.repoCounts[scope.owner.lowercased()] ?? fixtureRepos(scope) {
                Text("\(count) repos").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            Image(systemName: "xmark").font(.system(size: 8, weight: .semibold)).foregroundStyle(Theme.fg3)
        }
        .chipBox()
        .contentShape(Rectangle())
        .tap(radius: 7) { model.browse.go(to: nil); model.browseOpenedQuery() }
        .help("Search every checkout again")
    }

    private func fixtureRepos(_ scope: BrowseScope) -> Int? {
        guard model.isFixtureWorld, case let .org(org) = scope else { return nil }
        return Fixtures.Browse.orgs.first { $0.name == org }?.repoCount
    }

    private func chip(_ name: String, _ value: String, removable: Int? = nil) -> some View {
        HStack(spacing: 5) {
            if !name.isEmpty { Text(name).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2) }
            Text(value).font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
            if let index = removable {
                IconButton("xmark", "Remove this filter", size: .inline) {
                    guard model.browse.query.tokens.indices.contains(index) else { return }
                    var next = model.browse.query
                    next.tokens.remove(at: index)
                    model.browse.applyBuilder(next)
                    model.browseOpenedQuery()
                }
                .frame(width: 16, height: 16)
            }
        }
        .chipBox()
        .contentShape(Rectangle())
        .tap(radius: 7) { model.perform(CommandInvocation(name: "browse.filter.add")) }
    }

    private func typeText(_ query: BrowseQuery) -> String {
        for token in query.tokens {
            if case let .type(type) = token { return type == .issues ? "Issues" : "PRs" }
        }
        return "Issues + PRs"
    }

    private func tokenChip(_ token: BrowseToken) -> (String, String)? {
        switch token {
        case .type, .state(.open): nil
        case let .state(state): ("State", state.rawValue)
        case let .label(mode, names): (
                mode == .none ? "No label" : mode == .all ? "Labels" : "Label",
                names.joined(separator: ", ")
            )
        case let .repo(value): ("Repo", value)
        case let .org(value): ("Org", value)
        case let .assignee(value): ("Assignee", value)
        case let .author(value): ("Author", value)
        case let .milestone(value): ("Milestone", value)
        case let .project(value): ("Project", value)
        case let .created(span): ("Opened", spanText(span))
        case let .activity(span): ("Activity", spanText(span))
        case let .linkedPull(linked): ("Linked PR", linked ? "yes" : "no")
        case let .language(value): ("Language", value)
        case let .archived(value): ("Archived", value ? "only" : "hidden")
        case let .text(text): ("Text", text)
        case let .raw(text): ("", text)
        case .heedClass, .heedSize, .heedReady, .heedExternal: token.heedChip
        }
    }

    private func spanText(_ span: BrowseSpan) -> String {
        switch span {
        case let .newerThan(days): "≤ \(days)d"
        case let .olderThan(days): "\(days)d+"
        }
    }
}

/// What was started from an item: the sessions and goals that close, track or hold it, each a link to where it lives.
/// Nothing shows for an item with none.
struct BrowseOriginLinks: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        let origin = model.browse.origins[item]
        if !origin.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("STARTED FROM HERE").font(Theme.mono(10.5, weight: .semibold)).tracking(1)
                    .foregroundStyle(Theme.fg3)
                ForEach(origin.sessions, id: \.self) { id in
                    if let session = model.sessions.first(where: { $0.id == id }) {
                        link("terminal", Theme.done, session.title, "session") { model.openBrowseOrigin(session: id) }
                    }
                }
                ForEach(origin.goals, id: \.self) { id in
                    if let goal = model.goals.snapshot.goal(id) {
                        link("star", Theme.ask, goal.title, "goal") { model.openBrowseOrigin(goal: id) }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line))
        }
    }

    private func link(_ symbol: String, _ tint: Color, _ title: String, _ kind: String, _ open: @escaping () -> Void)
        -> some View
    {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(tint).frame(width: 16)
            Text(title).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            Text(kind).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            Spacer(minLength: 0)
            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(Theme.fg3)
        }
        .contentShape(Rectangle())
        .tap(open)
    }
}

/// `47 open · last 3 months  Show older ▸` over the list.
struct BrowseCount: View {
    /// The figures belong in the island's header (how many, and the way to show older); the status is the slim row over
    /// the list (what is shown with an agent, and how old the list is).
    enum Part { case figures, status }

    @Environment(AppModel.self) private var model
    let part: Part

    var body: some View {
        switch part {
        case .figures: figures
        case .status: status
        }
    }

    private var figures: some View {
        let browse = model.browse
        let capped = browse.settings.maxAgeDays > 0 && !browse.query.showOlder && !browse.query.hasOwnActivity
        return HStack(spacing: 8) {
            if let kind = browse.forYou {
                Text(verbatim: BrowseNumber.compact(browse.rows.count)).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                Text(kind == .new ? "new since you looked" : kind.title.lowercased())
                    .font(Theme.ui(13)).foregroundStyle(Theme.fg3).lineLimit(1)
                if kind == .new, browse.rows.contains(where: { browse.isUnseen($0) }) {
                    HStack(spacing: 4) {
                        KeyCap(text: model.keyText(for: "browse.seen.all", in: "browse"))
                        Text("all done").font(Theme.ui(13)).foregroundStyle(Theme.busy)
                    }
                    .contentShape(Rectangle())
                    .tap { model.perform(CommandInvocation(name: "browse.seen.all")) }
                }
            } else {
                // GitHub's count says nothing of heed's own filters: with one, the count is what is here.
                if browse.refusal != nil {
                    Text("–").font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                } else {
                    let total = browse.query.localTokens.isEmpty ? browse.meta?.total ?? browse.rows.count : browse.rows
                        .count
                    Text(verbatim: BrowseNumber.compact(total)).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                        .help(BrowseNumber.exact(total))
                }
                Text(capped ? "open · last \(browse.cap)" : "open").font(Theme.ui(13))
                    .foregroundStyle(Theme.glassInk(.fg3))
                    .lineLimit(1)
                if browse.settings.maxAgeDays > 0, !browse.query.hasOwnActivity {
                    Text(browse.query.showOlder ? "Back to \(browse.cap) ▸" : "Show older ▸")
                        .font(Theme.ui(13)).foregroundStyle(Theme.busy)
                        .contentShape(Rectangle())
                        .tap { model.perform(CommandInvocation(name: "browse.older")) }
                }
            }
        }
        .fixedSize()
    }

    private var status: some View {
        let browse = model.browse
        return HStack(spacing: 8) {
            Spacer()
            if browse.forYou != nil {
                if browse.load == .loading, !browse.silent {
                    Text("asking GitHub…").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                } else if let at = browse.meta?.fetchedAt {
                    BrowseUpdatedAgo(at: at)
                }
            } else {
                ForEach(browse.offeredFilters, id: \.self) { filter in workToggle(filter, browse) }
                // A refresh on its own is quiet: no "asking GitHub", only how old the list is.
                if browse.refusal != nil {
                    EmptyView()
                } else if browse.load == .loading, !browse.silent {
                    Text("asking GitHub…").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                } else if let meta = browse.meta, meta.groupsTotal > meta.groups {
                    Text(
                        "first \(meta.groups) of \(meta.groupsTotal) org groups; narrow with \(model.keyText(for: "browse.scope", in: "browse"))"
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                } else if let at = browse.meta?.fetchedAt {
                    BrowseUpdatedAgo(at: at)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
}

private extension BrowseCount {
    /// `● 2 with an agent`, `2 from sessions`, `1 in goals`: each shows only while some item qualifies, and narrows the
    /// list to those items.
    func workToggle(_ filter: BrowseWorkFilter, _ browse: BrowseModel) -> some View {
        let on = browse.shownFilter == filter
        let tint = filter == .agent ? Theme.busy : filter == .session ? Theme.done : Theme.ask
        return HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text("\(browse.count(of: filter)) \(filter.title)").font(Theme.ui(12, weight: on ? .semibold : .regular))
                .lineLimit(1).fixedSize()
        }
        .foregroundStyle(on ? Theme.fg : Theme.fg2)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 5).fill(on ? tint.opacity(0.22) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(on ? tint : Theme.keyCapBorder))
        .contentShape(Rectangle())
        .help(on ? "Show every item again" : "Show only the items \(filter.title)")
        .tap { model.toggleBrowseFilter(filter) }
    }
}

/// `updated 2m ago`, counting on while the list is open.
struct BrowseUpdatedAgo: View {
    let at: Date

    var body: some View {
        if ShotMode.active {
            text(now: Clock.now)
        } else {
            TimelineView(.periodic(from: .now, by: 20)) { context in text(now: context.date) }
        }
    }

    private func text(now: Date) -> some View {
        Text(verbatim: "updated \(Self.ago(at, now: now))").font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
    }

    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(now.timeIntervalSince(date), 0)
        if seconds < 45 { return "just now" }
        return "\(shortAge(date, now: now)) ago"
    }
}

/// Over the list: what a refresh found that waits for you (new, gone and reordered rows, held while an item is
/// open), or why a refresh failed. One slim line; `r` applies or tries again.
struct BrowseRefreshBanner: View {
    @Environment(AppModel.self) private var model
    var compact = false

    var body: some View {
        VStack(spacing: 0) {
            if let problem = model.browse.cacheProblem {
                line {
                    Image(systemName: "externaldrive.badge.xmark").font(.system(size: 10.5))
                        .foregroundStyle(Theme.block)
                    Text(problem).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                        .help(problem)
                    Spacer(minLength: 0)
                }
            }
            if let problem = model.browse.writeProblem {
                line {
                    Image(systemName: "externaldrive.badge.xmark").font(.system(size: 10.5))
                        .foregroundStyle(Theme.block)
                    Text(problem).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                        .help(problem)
                    Spacer(minLength: 0)
                }
            }
            ForEach(model.browse.notices, id: \.text) { notice in
                line {
                    Image(systemName: "lock.trianglebadge.exclamationmark").font(.system(size: 10.5))
                        .foregroundStyle(Theme.block)
                    Text(notice.text).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                        .help(notice.text).textSelection(.enabled)
                    Spacer(minLength: 0)
                }
            }
            banner
        }
    }

    @ViewBuilder private var banner: some View {
        let browse = model.browse
        if let diff = browse.pending {
            line {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.busy)
                pip(diff.added.count, "new", Theme.busy)
                pip(diff.removed.count, "gone", Theme.err)
                pip(diff.moved.count, "reordered", Theme.fg3)
                Spacer(minLength: 8)
                KeyHint("browse.refresh", scope: "browse") { Text("Refresh").font(Theme.ui(12)) }
            }
        } else if case let .failed(why) = browse.load {
            line {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 10.5)).foregroundStyle(Theme.err)
                Text("Could not refresh: \(why)").font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                Spacer(minLength: 8)
                Text("See the call").font(Theme.ui(12)).foregroundStyle(Theme.busy)
                    .clickRuns(CommandInvocation(name: "log.see", arguments: [BrowseFetch.caller]))
                KeyHint("browse.refresh", scope: "browse") { Text("Try again").font(Theme.ui(12)) }
            }
        }
    }

    private func line(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 10, content: content)
            .padding(.horizontal, 16).frame(height: compact ? 26 : 28)
            .background(Theme.wellFill)
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }

    @ViewBuilder private func pip(_ count: Int, _ word: String, _ tint: Color) -> some View {
        if count > 0 {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(verbatim: "\(count)").font(Theme.mono(11.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Text(word).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            }.fixedSize()
        }
    }
}

// MARK: Rows

struct BrowseRow: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem
    let index: Int
    let cursor: Int
    let isPicked: Bool
    /// Some row is picked: the number gives way to a checkbox on every row.
    var anyPicked = false
    /// Half width: the read is a ring beside the verb, not the three columns.
    var narrow = false
    /// The right edge's columns: the readiness chip (`82% ready`) and the age.
    private static let readinessColumn: CGFloat = 84
    private static let ageColumn: CGFloat = 36

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // The distance from the cursor (the cursor's own row says where it is), as every list has it: the count
            // for `5j`. A pick gives the number's place to a checkbox on every row.
            if anyPicked {
                PickBox(on: isPicked).frame(width: 24, alignment: .trailing).padding(.top, 1)
            } else {
                RowNumber(index: index, cursor: cursor).padding(.top, 2)
            }
            TypeTag(item: item).padding(.top, 1)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    // A list of one repo has the repo in its header: the pill names it only where rows mix repos.
                    if !model.browse.query.listsOneRepo { RepoChip(repo: item.repo).fixedSize() }
                    if !model.browseIsCloned(item.repo) {
                        Image(systemName: "icloud").font(.system(size: 10)).foregroundStyle(Theme.fg3)
                            .help("not cloned on this Mac")
                    }
                    Text(item.title.display).font(Theme.ui(13, weight: .regular)).foregroundStyle(Theme.fg).lineLimit(1)
                    Text(verbatim: "#\(item.number)").font(Theme.mono(11)).foregroundStyle(Theme.fg3).fixedSize()
                    Spacer(minLength: 0)
                }
                FlowLayout(spacing: 5) {
                    // In For you: why it is here, then the labels.
                    if let kind = model.browse.forYou {
                        ForEach(BrowseForYou.reasons(
                            for: item, kind: kind, viewer: model.browse.viewer, viewerTeams: model.browse.viewerTeams
                        ), id: \.self) {
                            BrowseTag(text: $0, tint: Theme.busy)
                        }
                    }
                    if !item.labels.isEmpty {
                        Text(item.labels.joined(separator: " · ")).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                            .lineLimit(1)
                    }
                    if model.browse.forYou == nil,
                       let viewer = model.github.viewer ?? (model.isFixtureWorld ? "you" : nil),
                       item.assignees.contains(where: { $0.caseInsensitiveCompare(viewer) == .orderedSame })
                    {
                        Text("assigned to you").font(Theme.ui(12.5)).foregroundStyle(Theme.ask)
                    }
                    if item.kind == .issue, item.hasLinkedPull {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.pull").font(.system(size: 9))
                            Text("open PR").font(Theme.ui(11.5))
                        }.foregroundStyle(Theme.fg2)
                    }
                    if item.kind == .pull, item.isDraft { BrowseTag(text: "draft", tint: Theme.fg3) }
                    BrowseExternalMark(item: item)
                    let origin = model.browse.origins[item]
                    if !origin.sessions.isEmpty {
                        BrowseTag(
                            text: origin.sessions.count == 1 ? "session" : "\(origin.sessions.count) sessions",
                            tint: Theme.done
                        )
                    }
                    if !origin.goals.isEmpty {
                        BrowseTag(
                            text: origin.goals.count == 1 ? "goal" : "\(origin.goals.count) goals",
                            tint: Theme.ask
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) { if !narrow { BrowseVerbHint(item: item) } }
            }
            if narrow {
                BrowseVerbHint(item: item).padding(.top, 1)
                BrowseReadRing(item: item).frame(width: 22).padding(.top, 1)
                Text(shortAge(item.updatedAt)).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
                    .frame(width: Self.ageColumn, alignment: .trailing).padding(.top, 1)
            } else {
                // Two fixed columns at the right edge: the readiness (empty when heed has none to say, so the verb
                // beside it stays where it is on every row) and the age, right-aligned.
                Color.clear.frame(width: Self.readinessColumn, height: 1)
                    .overlay(alignment: .trailing) { BrowseReadiness(item: item).fixedSize() }
                    .padding(.top, 1)
                Text(shortAge(item.updatedAt)).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
                    .frame(width: Self.ageColumn, alignment: .trailing).padding(.top, 2)
            }
        }
        .padding(.leading, 12).padding(.trailing, 12).padding(.vertical, 9)
        .overlay(alignment: .topLeading) { BrowseFreshPip(id: item.id) }
        .overlay(alignment: .topLeading) {
            // In For you, a thread that is new to you has the blue dot until you open it.
            if model.browse.forYou != nil, model.browse.isUnseen(item) {
                Circle().fill(Theme.busy).frame(width: 6, height: 6).padding(.leading, 6).padding(.top, 14)
            }
        }
        .background(tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .litRow(selected: index == cursor && tint == .clear)
        .padding(.horizontal, 8)
    }

    /// Picked, then an agent on it (tinted by its verb, stronger under the cursor); else the cursor's fill is the
    /// row's.
    private var tint: Color {
        if isPicked { return Theme.block.opacity(0.16) }
        if let run = model.browse.runs.current(for: item.id) {
            return run.effectiveVerb.tint.opacity(index == cursor ? 0.24 : 0.12)
        }
        return .clear
    }
}

/// The readiness chip: `82% ready`, only on an issue heed has read as ready for an agent; a spinner while it reads.
struct BrowseReadiness: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        let state = model.browseReadState(item)
        if let read = state.read, item.kind == .issue, read.agentReady >= BrowseRead.readyLine {
            let stale = if case .stale = state { true } else { false }
            CalmChip(text: "\(read.agentReady)% ready", tint: Theme.done).opacity(stale ? 0.5 : 1)
                .help("heed's read: ready for an agent")
        } else if case let .reading(run) = state {
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text(run.queued ? "queued" : "reading").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            }
        }
    }
}

/// A small outlined tag on a row: why it is here, or what it is.
struct BrowseTag: View {
    let text: String
    var tint = Theme.fg2

    var body: some View {
        Text(text).font(Theme.mono(10.5)).foregroundStyle(tint)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(tint.opacity(0.45)))
            .fixedSize()
    }
}

/// The blue dot on a row a refresh just brought, until the next answer.
struct BrowseFreshPip: View {
    @Environment(AppModel.self) private var model
    let id: String

    var body: some View {
        if model.browse.fresh.contains(id) {
            Circle().fill(Theme.busy).frame(width: 6, height: 6).padding(.leading, 6).padding(.top, 8)
                .help("new since the last refresh")
        }
    }
}

// MARK: Reader

/// The thread under the cursor: its header (where it is, its title, its state and labels), then the conversation as
/// GitHub renders it, loaded once the cursor rests on the row.
struct BrowseReader: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem
    /// Third width: the verbs in a 2x2 grid, and the extra actions behind a menu.
    var compact = false

    var body: some View {
        let run = model.browse.runs.current(for: item.id)
        if let run, run.phase != .needsClone, run.phase != .cloning || !run.worktree.isEmpty {
            // A run is on the item: a horizontal split. The issue or PR stays readable on top, the run takes the
            // rest below it, so what the agent is working on is never hidden by what it does.
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    thread(actions: false).frame(height: max(geometry.size.height * Self.threadShare, 140)).clipped()
                    Theme.line.frame(height: 1)
                    BrowseRunPanel(run: run).frame(maxWidth: 900).frame(maxWidth: .infinity)
                }
            }
        } else {
            // The thread, then the dock pinned at the foot of the island's reader column (the clone card where the
            // repo is not on this Mac yet).
            let dock = BrowseItemDock(item: item)
            let foot = if let run { AnyView(BrowseCloneCard(run: run).frame(maxWidth: 900)) } else {
                AnyView(dock)
            }
            if ShotMode.active {
                // An offscreen render lays the thread out at its whole height: it keeps what the foot leaves.
                GeometryReader { geometry in
                    VStack(spacing: Theme.gap) {
                        thread.frame(
                            height: max(
                                geometry.size.height - BrowseItemDock.height(of: item, model: model) - Theme.gap - 14,
                                0
                            ), alignment: .top
                        )
                        .clipped()
                        foot.padding(.horizontal, 14).padding(.bottom, 14)
                    }
                }
            } else {
                VStack(spacing: Theme.gap) {
                    thread.frame(maxHeight: .infinity)
                    foot.padding(.horizontal, 14).padding(.bottom, 14)
                }
            }
        }
    }

    /// The share of the reader the thread keeps while a run is on the item.
    static let threadShare: CGFloat = 0.38

    private var thread: some View { thread(actions: true) }

    private func thread(actions: Bool) -> some View {
        let conversation = model.conversation(item.repo, item.number)
        let key = ThreadConversation.key(repo: item.repo, number: item.number)
        return Scrolling(request: model.browse.readerScroll) {
            VStack(alignment: .leading, spacing: 18) {
                BrowseExternalBanner(item: item)
                ThreadHeader(
                    repo: item.repo, kind: item.kind == .pull ? .pr : .issue, number: item.number,
                    title: conversation?.title ?? item.title.display,
                    author: conversation?.author?.login ?? item.author,
                    openedAt: conversation?.createdAt ?? item.createdAt, chips: chips,
                    actions: [.init(
                        command: "open.browser", label: "GitHub", key: model.keyText(for: "open.browser")
                    )],
                    openCommand: "open.browser"
                )
                BrowseReadCard(item: item)
                if item.kind == .pull { BrowseChecksSection(item: item) }
                // A GitHub write or "open many" started from this one item (a right-click): its step shows here.
                if let form = model.browse.bulk { BrowseBulkStep(form: form) }
                if actions, model.browse.runs.current(for: item.id) == nil {
                    if let kept = BrowseRuns.kept(for: item.id, in: model.browse.runs.runs) {
                        BrowseRunKeptCard(run: kept)
                    } else if let failed = BrowseRunFailure.failed(for: item.id, in: model.browse.runs.runs),
                              case let .failed(why) = failed.phase
                    {
                        BrowseRunFailedCard(verb: failed.verb, why: why)
                    } else if let refused = model.browse.startRefusals[item.id] {
                        BrowseRunFailedCard(verb: refused.verb, why: refused.why)
                    }
                }
                if actions, model.browse.layout != .wide { BrowseItemActions(item: item, compact: compact) }
                if let conversation {
                    ThreadConversationView(conversation: conversation, seenAt: nil)
                } else if let error = model.threads[key]?.error {
                    Text("Could not load the thread: \(error)").font(Theme.ui(12)).foregroundStyle(Theme.block)
                } else {
                    Text("Loading the thread…").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
            }
            .padding(.horizontal, compact ? 16 : 28).padding(.vertical, 22)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private var chips: [ThreadHeader.Chip] {
        var chips: [ThreadHeader.Chip] = []
        let tint: Color = item.state == .open ? Theme.done : item.state == .merged ? Theme.ask : Theme.fg2
        chips.append(.init(text: item.state.rawValue, tint: tint))
        if let viewer = model.github.viewer ?? (model.isFixtureWorld ? "you" : nil),
           item.assignees.contains(where: { $0.caseInsensitiveCompare(viewer) == .orderedSame })
        {
            chips.append(.init(text: "assigned to you", tint: Theme.busy))
        }
        chips += item.labels.map { .init(text: $0, tint: labelColor($0)) }
        if let milestone = item.milestone { chips.append(.init(text: "milestone \(milestone)")) }
        chips += item.projects.map { .init(text: $0, tint: Theme.fg2) }
        if item.kind == .pull, item.isDraft { chips.append(.init(text: "draft", tint: Theme.fg3)) }
        return chips
    }
}

// MARK: Quick jump

/// ⌘K: orgs and accounts, then the repos matching what was typed, and what a big org needs said.
struct BrowsePaletteView: View {
    @Environment(AppModel.self) private var model
    let palette: BrowsePalette

    var body: some View {
        let rows = palette.rows
        ZStack(alignment: .top) {
            Theme.scrim.opacity(0.5)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.fg2)
                    CaretText(input: palette.input).font(Theme.ui(15))
                    Spacer()
                    Text("jump or search").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 18).padding(.vertical, 14)
                Theme.line.frame(height: 1)
                if rows.count > Self.scrollsAbove {
                    // Long lists scroll instead of running off the window.
                    ScrollViewReader { proxy in
                        ScrollView { content(rows) }
                            .frame(maxHeight: 560)
                            .onChange(of: palette.cursor) { _, cursor in proxy.scrollTo(cursor) }
                    }
                } else {
                    content(rows)
                }
            }
            .frame(width: 700)
            .island(radius: 12)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
            .shadow(color: Theme.shadow(0.5), radius: 30)
            .padding(.top, 100)
            .shotRegion(.browsePalette)
        }
    }

    /// More rows than this scroll.
    private static let scrollsAbove = 10

    private func content(_ rows: [BrowsePalette.Row]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if rows.contains(where: { if case .query = $0 { true } else { false } }) {
                section("Saved queries")
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if case let .query(saved) = row {
                        queryRow(saved, selected: index == palette.cursor).id(index)
                    }
                }
            }
            if rows.contains(where: { if case let .org(org) = $0 { org.checkedOut } else { false } }) {
                section("Orgs and accounts")
            }
            orgRows(rows, checkedOut: true)
            if rows.contains(where: { if case .repo = $0 { true } else { false } }) {
                section("Repos matching “\(palette.query)”")
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if case let .repo(repo) = row {
                        repoRow(repo, selected: index == palette.cursor).id(index)
                    }
                }
            }
            orgRows(rows, checkedOut: false)
            ForEach(palette.problemLines, id: \.self) { line in
                Label(line, systemImage: "exclamationmark.triangle").font(Theme.ui(12.5)).foregroundStyle(Theme.block)
                    .padding(.horizontal, 18).padding(.top, 8)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if case let .search(text) = row {
                    searchRow(text, selected: index == palette.cursor).id(index)
                }
            }
            if case let .createOrgView(count)? = palette.guidance,
               case let .org(org)? = rows[safeRow: palette.cursor]
            {
                guidance(org: org.name, repos: count)
            }
        }
        .padding(.bottom, 12)
    }

    private func section(_ title: String) -> some View {
        Text(title.uppercased()).font(Theme.mono(10.5, weight: .semibold)).tracking(1).foregroundStyle(Theme.fg3)
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 6)
    }

    private func orgRows(_ rows: [BrowsePalette.Row], checkedOut: Bool) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
            if case let .org(org) = row, org.checkedOut == checkedOut {
                orgRow(org, selected: index == palette.cursor).id(index)
            } else if checkedOut, case let .ownRepos(org) = row {
                ownReposRow(org, selected: index == palette.cursor).id(index)
            }
        }
    }

    private func queryRow(_ row: BrowsePalette.QueryRow, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: row.query.glyph.symbol).font(.system(size: 13)).foregroundStyle(row.query.tint.color)
                .frame(width: 22, height: 22)
            Text(row.query.name).font(Theme.ui(13.5, weight: .semibold))
            Spacer()
            if let count = row.count { Text("\(count)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2) }
            if selected { Text("↩").font(Theme.mono(10)).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .heedSelected(selected, radius: 6)
    }

    private func searchRow(_ text: String, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(Theme.busy)
                .frame(width: 22, height: 22)
            Text("Search GitHub for “\(text)”").font(Theme.ui(13.5, weight: .semibold)).lineLimit(1)
            Spacer()
            if selected { Text("↩").font(Theme.mono(10)).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .heedSelected(selected, radius: 6)
    }

    private func orgRow(_ org: BrowsePalette.Org, selected: Bool) -> some View {
        let big = org.checkedOut && org.repoCount
            .map { BrowseGuidance.advice(repoCount: $0, threshold: palette.threshold) != .browse } ?? false
        return HStack(spacing: 12) {
            Text(String(org.name.prefix(1)).uppercased()).font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 5).fill(Repo(org: org.name, name: "").color.foreground))
            Text(org.name).font(Theme.ui(13.5, weight: .semibold)).frame(width: 120, alignment: .leading)
            if big, let count = org.repoCount {
                Label(
                    "\(count.formatted()) repos · too many to browse at once",
                    systemImage: "exclamationmark.triangle"
                )
                .font(Theme.ui(13)).foregroundStyle(Theme.block)
            } else {
                Text(org.checkedOut ? detail(org) : (org.hostReason ?? "not checked out: clone a repo first"))
                    .font(Theme.ui(13))
                    .foregroundStyle(Theme.fg2)
            }
            Spacer()
            if selected { Text("↩").font(Theme.mono(10)).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .opacity(org.checkedOut ? 1 : 0.55)
        .heedSelected(selected, radius: 6)
    }

    /// "<org> · only my 3 repos", under its org: the outlined small square of a repo.
    private func ownReposRow(_ org: BrowsePalette.Org, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: 4, height: 1)
            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.fg2)
                .frame(width: 18, height: 18)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.fg2, lineWidth: 1.2))
            Text("\(org.name) · \(BrowseScope.ownRepoWords(org.ownRepos))").font(Theme.ui(13.5))
            Spacer()
            if selected { Text("↩").font(Theme.mono(10)).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .heedSelected(selected, radius: 6)
    }

    private func detail(_ org: BrowsePalette.Org) -> String {
        var parts: [String] = []
        if let count = org.repoCount { parts.append("\(count.formatted()) repos") }
        if let open = org.openCount { parts.append("\(open) open") }
        if org.personal { parts.append("personal") }
        return parts.joined(separator: " · ")
    }

    private func repoRow(_ row: BrowsePalette.RepoRow, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Text(String(row.listing.repo.org.prefix(1)).uppercased()).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(row.listing.repo.color.foreground)
                .frame(width: 20, height: 20)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(
                    row.listing.repo.color.foreground,
                    lineWidth: 1.2
                ))
            Text(row.listing.repo.slug).font(Theme.ui(13.5)).frame(width: 260, alignment: .leading)
            HStack(spacing: 5) {
                if row.place.clones {
                    Image(systemName: "icloud").font(.system(size: 11))
                    Text("not cloned")
                } else {
                    Text("cloned ✓")
                }
                if let open = row.openCount { Text("· \(open) open") }
            }
            .font(Theme.ui(13)).foregroundStyle(Theme.fg2)
            Spacer()
            if selected { Text("↩").font(Theme.mono(10)).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .heedSelected(selected, radius: 6)
    }

    private func guidance(org: String, repos: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                "\(org) has \(repos.formatted()) repos. Start with a view of the ones you care about.",
                systemImage: "exclamationmark.triangle"
            )
            .font(Theme.ui(14, weight: .semibold))
            Text(
                "Browsing every repo is slow and mostly noise. Narrow by language or leave out archived repos; heed keeps the filters as a scope in the rail, GitHub applies them on every search, and you can still search the whole org."
            )
            .font(Theme.ui(13)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(["Language", "Archived"], id: \.self) { name in
                    Text(name).font(Theme.ui(13)).foregroundStyle(Theme.fg2).padding(.horizontal, 10).padding(
                        .vertical,
                        4
                    )
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.chip.opacity(0.5)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                }
                HStack(spacing: 4) {
                    Image(systemName: "plus").font(.system(size: 10))
                    Text("narrow").font(Theme.ui(13))
                }.foregroundStyle(Theme.fg2).padding(.horizontal, 6)
            }
            HStack(spacing: 10) {
                Spacer()
                HStack(spacing: 6) {
                    Text("Browse all anyway").font(Theme.ui(13))
                    KeyCap(text: "⌃b")
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                HStack(spacing: 8) {
                    Text("Create \(org) view").font(Theme.ui(13.5, weight: .semibold))
                    Text("↩").font(Theme.mono(10)).padding(.horizontal, 5)
                        .background(RoundedRectangle(cornerRadius: 3).fill(Theme.bg)).foregroundStyle(Theme.fg)
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, 14).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.solid()))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.block.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.block.opacity(0.5)))
        .padding(.horizontal, 18).padding(.top, 12)
    }
}

private extension Array {
    subscript(safeRow index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

private extension View {
    /// A query chip's box: 26 tall, radius 7, the one filter-blue tint every chip shares.
    func chipBox() -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let fill = Theme.filter.opacity(0.13)
        let edge = Theme.filter.opacity(0.45)
        return padding(.horizontal, 9).frame(height: 26)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(edge, lineWidth: 1))
    }
}
