import HeedCore
import SwiftUI

// The sessions rail's two pieces under the filter (boards review 3, controls C): the segmented bar of Group, Sort,
// Filter and View, and the one header every group wears. What a cell offers and when it is tinted is
// `SessionsView.Control`.

/// The rail's head (design round 2, direction D): a title block, "Sessions · 15" over what waits and works (while a
/// filter narrows the list: "Sessions · 4 of 15" over "filtered"), then the quiet collapse and the bordered `+`, the
/// one primary action. Group, sort, filter and density live once, in the bar at the foot of the rail.
struct SessionsRailHeader<NewMenu: View>: View {
    let count: Int
    let waiting: Int
    let working: Int
    /// What the filter leaves, and whether one narrows the list at all.
    var matches: Int?
    var filtered = false
    let newMenu: NewMenu
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Sessions").font(Theme.ui(16, weight: .semibold)).foregroundStyle(Theme.fg)
                    Text("· \(SessionsBar.titleCount(matches: matches ?? count, total: count, filtered: filtered))")
                        .font(Theme.ui(14)).foregroundStyle(Theme.fg3).monospacedDigit()
                }
                if let subtitle = SessionsBar.subtitle(filtered: filtered, waiting: waiting, working: working) {
                    Text(subtitle).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                        .axID("sessions-subtitle")
                }
            }
            Spacer(minLength: 4)
            IconButton("sidebar.left", "Collapse / expand sidebar", command: "sidebar.toggle") {
                model.toggleSidebar()
            }
            newMenu
        }
        .padding(.horizontal, CGFloat(RailGrid.contentEdge))
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

/// The numbers the bar and the fields beside it share.
enum SessionsControls {
    /// The View cell's width: a glyph and nothing else.
    static let toggleWidth: CGFloat = 40
    static let height: CGFloat = 34
}

/// The one bar at the foot of the Sessions rail (design round 2, filters A): four quiet icon buttons on the left, Group
/// by, Sort by, Filter (a count badge and a tint while filters narrow the list) and Density, and on the right the two
/// buttons that leave for Browse, Repos and Worktrees, each with its count (a narrow rail keeps the glyphs). Each menu
/// opens above its button. In select mode the bar gives way to what the picks can do.
struct SessionsBottomBar: View {
    var width: CGFloat = 330

    @Environment(AppModel.self) private var model
    @State private var filterMenu = false
    @State private var facet: String?

    var body: some View {
        if model.sessionSelectActive {
            SessionSelectionBar()
        } else {
            bar
        }
    }

    private var bar: some View {
        let view = model.sessionsView
        let query = model.filterQuery(for: .sessions)
        let active = SessionsView.filterCount(
            tokens: query?.tokens.count ?? 0, hasText: !(query?.freeText.isEmpty ?? true)
        )
        let counts = SessionsBar.showsCounts(width: Double(width))
        return VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: CGFloat(SessionsBar.Cluster.buttonGap)) {
                menuButton(.group, "rectangle.3.group", view)
                menuButton(.sort, "arrow.up.arrow.down", view)
                filterButton(active)
                IconButton(
                    view.rows == .dense ? "line.3.horizontal" : "rectangle.grid.1x2",
                    view.rowsHover(key: model.keyText(for: "sessions.rows")),
                    active: view.rows == .dense, ax: "sessions-view"
                ) { model.perform(CommandInvocation(name: SessionsView.Control.view.command)) }
                Spacer(minLength: 4)
                // Each count button is [count][icon]: the icon is the trailing element in a fixed slot, the count a
                // trailing-aligned slot before it, so the icons form one right-aligned row (`SessionsBar.Cluster`).
                let repos = Self.shotCounts?.repos ?? model.repos.count
                countButton(
                    "square.stack.3d.up", counts: counts, count: repos,
                    SessionsBar.reposTooltip(count: repos, key: model.keyText(for: "sessions.repos.open")),
                    ax: "sessions-repos", command: "sessions.repos.open"
                )
                let trees = Self.shotCounts?.worktrees ?? model.worktreeCount
                countButton(
                    "arrow.triangle.branch", counts: counts, count: trees,
                    SessionsBar.worktreesTooltip(count: trees, key: model.keyText(for: "sessions.worktrees.open")),
                    ax: "sessions-worktrees", command: "sessions.worktrees.open"
                )
            }
            .padding(.leading, CGFloat(RailGrid.inset))
            .padding(.trailing, CGFloat(SessionsBar.Cluster.trailingPad))
            .frame(height: 44)
            .overlay { if Self.shotGuides { guides } }
        }
        .axID("sessions-controls")
    }

    /// Shot-only (`HEED_BAR_COUNTS=repos,worktrees`, `HEED_BAR_GUIDES=1` with a snapshot): fixed counts for the design
    /// shots, and red lines at the content edge and at each icon column's right edge.
    private static var shotCounts: (repos: Int, worktrees: Int)? {
        let environment = ProcessInfo.processInfo.environment
        guard environment["HEED_SNAPSHOT"] != nil || environment["HEED_SHOTS"] != nil,
              let said = environment["HEED_BAR_COUNTS"] else { return nil }
        let parts = said.split(separator: ",").compactMap { Int($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    private static var shotGuides: Bool {
        let environment = ProcessInfo.processInfo.environment
        return (environment["HEED_SNAPSHOT"] != nil || environment["HEED_SHOTS"] != nil)
            && environment["HEED_BAR_GUIDES"] == "1"
    }

    private var guides: some View {
        let edges = SessionsBar.Cluster.iconSlotRightEdges(width: Double(width))
        let glyph = (SessionsBar.Cluster.iconSlot - SessionsBar.Cluster.glyphSize) / 2
        let xs = [width - CGFloat(RailGrid.contentEdge)] + edges.map { CGFloat($0 - glyph) }
        return ZStack(alignment: .leading) {
            ForEach(Array(xs.enumerated()), id: \.offset) { _, x in
                Rectangle().fill(Color.red.opacity(0.85)).frame(width: 1).offset(x: x)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).allowsHitTesting(false)
    }

    /// One count button. A narrow rail drops the number, not its slot, so the icon stays at the same x.
    @ViewBuilder
    private func countButton(
        _ symbol: String, counts: Bool, count: Int, _ title: String, ax: String, command: String
    ) -> some View {
        HStack(spacing: 0) {
            if !counts { Color.clear.frame(width: CGFloat(SessionsBar.Cluster.countSlot), height: 1) }
            IconButton(
                symbol, title, label: counts ? SessionsBar.countText(count) : nil,
                countSlot: counts ? CGFloat(SessionsBar.Cluster.countSlot) : nil, ax: ax
            ) { model.perform(CommandInvocation(name: command)) }
        }
    }

    private func isOpen(_ control: SessionsView.Control) -> Bool { model.railPopover == .sessionsMenu(control) }

    private func menuButton(_ control: SessionsView.Control, _ symbol: String, _ view: SessionsView) -> some View {
        IconButton(
            symbol, control.hover(view), command: control == .group ? "sessions.group" : "sessions.sort",
            active: isOpen(control), ax: "sessions-\(control.rawValue)"
        ) { model.perform(CommandInvocation(name: "sessions.menu", arguments: [control.rawValue])) }
            .popover(isPresented: menuBinding(control), arrowEdge: .top) {
                SessionsMenu(control: control).environment(model)
            }
    }

    /// Filter: the funnel, tinted with a count badge while filters narrow the list. It opens the Filter menu, the
    /// same one `:sessions.menu filter` does.
    private func filterButton(_ active: Int) -> some View {
        IconButton(
            "line.3.horizontal.decrease", SessionsBar.filterHover(active: active),
            tint: active > 0 ? Theme.filter : nil, active: model.railPopover == .sessionsFilter,
            badge: SessionsBar.badge(active: active), ax: "sessions-filter"
        ) { model.perform(CommandInvocation(name: "sessions.menu", arguments: ["filter"])) }
            .popover(isPresented: filterBinding, arrowEdge: .top) {
                SessionsFilterMenu(facet: $facet).environment(model)
            }
    }

    private var filterBinding: Binding<Bool> {
        Binding(
            get: { model.railPopover == .sessionsFilter },
            set: { if !$0, model.railPopover == .sessionsFilter { model.railPopover = nil; facet = nil } }
        )
    }

    private func menuBinding(_ control: SessionsView.Control) -> Binding<Bool> {
        Binding(
            get: { isOpen(control) },
            set: { if !$0, isOpen(control) { model.railPopover = nil } }
        )
    }
}

/// The Filter menu (filters A): SHOW ONLY the states, each with how many sessions hold it and its number key, then
/// Repo, Agent and Kind as `any ›` rows that open their values, and Clear all. It toggles the same tokens the field
/// types (`state:waiting`), so a filter set here reads in the chips and the field alike.
struct SessionsFilterMenu: View {
    @Environment(AppModel.self) private var model
    @Binding var facet: String?

    static let facets: [(key: String, title: String)] = [("repo", "Repo"), ("agent", "Agent"), ("kind", "Kind")]

    var body: some View {
        if facet != nil {
            FilterMenu(view: .sessions, facet: $facet).environment(model)
        } else {
            menu
        }
    }

    private var menu: some View {
        let query = model.filterQuery(for: .sessions)
        let states = model.sessionFilterStates
        let active = SessionsView.filterCount(
            tokens: query?.tokens.count ?? 0, hasText: !(query?.freeText.isEmpty ?? true)
        )
        return VStack(alignment: .leading, spacing: 0) {
            Text("SHOW ONLY").font(Theme.ui(11, weight: .medium)).tracking(0.6).foregroundStyle(Theme.fg4)
                .padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 2)
            ForEach(Array(states.enumerated()), id: \.element.value) { index, state in
                let on = query?.values(of: "state").contains { $0.lowercased() == state.value.lowercased() } ?? false
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.busy).opacity(on ? 1 : 0).frame(width: 16)
                    Text(state.value.capitalized).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                    Spacer(minLength: 4)
                    Text("\(state.count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3).monospacedDigit()
                    KeyCap(text: "\(index + 1)")
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .heedSelected(on, radius: 8)
                .contentShape(Rectangle())
                .tap(radius: 8) { model.toggleFilter(.sessions, "state", state.value) }
            }
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
            ForEach(Self.facets, id: \.key) { item in
                let chosen = query?.values(of: item.key) ?? []
                HStack(spacing: 8) {
                    Text(item.title).font(Theme.ui(13)).foregroundStyle(Theme.fg).padding(.leading, 26)
                    Spacer(minLength: 4)
                    Text(chosen.isEmpty ? "any" : chosen.joined(separator: ", ")).font(Theme.ui(12))
                        .foregroundStyle(chosen.isEmpty ? Theme.fg3 : Theme.filter).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .contentShape(Rectangle())
                .tap(radius: 8) { facet = item.key }
            }
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
            HStack(spacing: 8) {
                Text("esc close").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 4)
                Text("Clear all").font(Theme.ui(12.5)).foregroundStyle(active > 0 ? Theme.fg : Theme.fg4)
                    .contentShape(Rectangle())
                    .tap(radius: 6) { if active > 0 { model.clearFilter(.sessions) } }
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
        }
        .padding(6)
        .frame(width: 260)
    }
}

/// The filters that narrow the list, as removable chips under the field (`waiting ✕`) and a `clear` link. Shown only
/// while a filter is active and the field is not being typed in.
struct SessionFilterChips: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let query = model.filterQuery(for: .sessions), !query.tokens.isEmpty,
           !(model.filtering && model.view == .sessions)
        {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(query.tokens) { token in
                            FilterTokenChip(
                                title: token.facet == "state" ? "" : token.facet, value: token.valueText
                            ) { model.removeFilter(.sessions, token.facet) }
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Text("clear").font(Theme.ui(12)).foregroundStyle(Theme.fg2).underline().fixedSize()
                    .contentShape(Rectangle())
                    .tap(radius: 4) { model.clearFilter(.sessions) }
                    .help("Clear every filter (\(model.keyText(for: "filter.clear")))")
                    .axID("sessions-filter-clear")
            }
            .frame(height: 24)
            .axID("sessions-filter-chips")
        }
    }
}

/// Select mode: the button group gives way to what the picks can do (board `tree-v3b`): Pin, Delete, then Done, which
/// only
/// leaves select mode as Esc does. Park and Close stay keys. Pin and Delete run on all of the picks.
struct SessionSelectionBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.selectedSessionIDs.count
        HStack(spacing: 2) {
            Text("\(count) selected").font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.block)
                .lineLimit(1).padding(.leading, CGFloat(CalmSpace.m))
            Spacer(minLength: 4)
            button(.pin, title: "Pin or unpin the selected sessions (\(model.keyText(for: "select.pin")))")
            button(.delete, title: "Delete the selected sessions")
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 16).padding(.horizontal, 3)
            button(.done, title: "Done")
        }
        .padding(2)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: CGFloat(RailGrid.wellRadius), style: .continuous)
            .fill(Theme.block.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: CGFloat(RailGrid.wellRadius), style: .continuous)
            .strokeBorder(Theme.block.opacity(0.28)))
        .padding(.horizontal, CGFloat(RailGrid.inset))
        .padding(.bottom, 4)
        .axID("sessions-selection")
    }

    private func button(_ button: SessionSelection.BarButton, title: String) -> some View {
        IconButton(button.symbol, title, ax: "selection-\(button.symbol)") {
            model.perform(CommandInvocation(name: button.command))
        }
    }
}

/// A button's choices: a check on the current one, its number as a key (shown while keys are), and under the sort
/// choices Reverse.
private struct SessionsMenu: View {
    @Environment(AppModel.self) private var model
    let control: SessionsView.Control

    var body: some View {
        let view = model.sessionsView
        VStack(alignment: .leading, spacing: 0) {
            Text(control.title).font(Theme.ui(11)).foregroundStyle(Theme.fg4)
                .padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 2)
            ForEach(Array(control.choices(view).enumerated()), id: \.offset) { index, choice in
                row(choice.title, checked: choice.checked, key: "\(index + 1)") {
                    model.perform(CommandInvocation(name: "sessions.menu.pick", arguments: ["\(index + 1)"]))
                }
            }
            if control == .sort {
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
                row("Reverse", checked: view.reverse, key: "r") {
                    model.perform(CommandInvocation(name: "sessions.reverse"))
                }
            }
        }
        .padding(6)
        .frame(width: 210)
    }

    private func row(_ title: String, checked: Bool, key: String, _ action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.busy)
                .opacity(checked ? 1 : 0).frame(width: 16)
            Text(title).font(Theme.ui(13)).foregroundStyle(Theme.fg)
            Spacer(minLength: 4)
            KeyCap(text: key)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .heedSelected(checked, radius: 8)
        .contentShape(Rectangle())
        .tap(radius: 8, action)
    }
}

/// What the tile in a group header's glyph column draws.
enum GroupTileKind {
    case symbol(String, Color)
    case repo(Repo)
}

/// A group's header, the same for every group, special or repo: a tile in the glyph column, the name in semibold, and
/// the chevron at the right,
/// and
/// Open, the header is quiet: just the chevron (the rows say who waits). Folded, the count sits left of the chevron;
/// when the group hides sessions that wait on you, the name takes their colour (violet asking, amber
/// as soon as one is blocked) and the right end leads with the question mark or the hand. Dense is the same on one 24
/// pt
/// line.
struct SessionGroupHeader: View {
    let title: String
    let tile: GroupTileKind
    let count: Int
    /// The quiet note on the right: `idle 1h`, or `1h` in Dense; `merged` on Can close.
    var note: String?
    /// A key's cap after the note, shown while keys are (Pinned's `'`).
    var keyCap: String?
    /// Can close: the key that closes everything in it.
    var closeAll = false
    /// Nil: the header does not fold.
    var folded: Bool?
    var dense = false
    var tone: CalmGroupHeader<EmptyView, EmptyView>.Tone = .plain
    /// A repo or goal group's sessions that need you, and how many of them are blocked: nothing is lifted out of the
    /// group, so a folded header says so.
    var needing = 0
    var blocked = 0
    @Environment(\.keyVisibility) private var keyVisibility

    var body: some View {
        HStack(spacing: SessionListLayout.glyphGap) {
            // Where a row shows its relative number the glyph column starts later; the tile follows it.
            if keyVisibility == .always {
                Color.clear.frame(width: CGFloat(RailGrid.numberSlot - SessionListLayout.glyphGap), height: 1)
            }
            tileView.frame(width: SessionListLayout.glyphColumn)
            Text(title)
                .font(Theme.ui(SessionListLayout.headerTitleSize, weight: .semibold)).foregroundStyle(nameColor)
                .lineLimit(1)
            Spacer(minLength: 4)
            if folded == true {
                foldedEnd
            } else {
                if let note {
                    Text(note).font(Theme.ui(dense ? 11.5 : 12)).foregroundStyle(Theme.fg4).lineLimit(1)
                }
                if let keyCap { KeyCap(text: keyCap) }
                if closeAll { KeyHint("sessions.close.ready", label: "close all") }
            }
            chevron
        }
        .padding(.horizontal, CGFloat(RailGrid.contentPad))
        // The header is just its row. The space above a group is a spacer in the sidebar, outside the hit and hover
        // area.
        .frame(height: dense ? SessionListLayout.headerHeightDense : SessionListLayout.headerHeight)
        .contentShape(Rectangle())
    }

    private var waitingTint: Color? {
        switch SessionsView.headerTint(folded: folded == true, needing: needing, blocked: blocked) {
        case .none: nil
        case .asking: Theme.ask
        case .blocked: Theme.block
        }
    }

    private var nameColor: Color {
        if let waitingTint { return waitingTint }
        return switch tone {
        case .plain: Theme.fg
        case .warn: Theme.block
        case .bad: Theme.err
        }
    }

    /// Folded: the mark for what waits on you, then the count, right-aligned against the chevron.
    private var foldedEnd: some View {
        HStack(spacing: 7) {
            if needing > 0 {
                WaitingGlyph(symbol: blocked > 0 ? "hand.raised.fill" : nil, tint: waitingTint ?? Theme.ask, size: 12)
                    .help(needing == 1 ? "1 needs you" : "\(needing) need you")
                    .accessibilityLabel(needing == 1 ? "1 needs you" : "\(needing) need you")
            }
            Text("\(count)").font(Theme.ui(dense ? 12 : 13)).foregroundStyle(Theme.fg3).monospacedDigit()
                .help("\(count) hidden. Open the group")
        }
    }

    /// The fixed slot at the right: a quiet chevron, down while open and right while folded. A header that does not
    /// fold
    /// keeps the slot empty, so the notes line up.
    @ViewBuilder private var chevron: some View {
        if let folded {
            Image(systemName: folded ? "chevron.right" : "chevron.down")
                .font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                .frame(width: FoldSlot.openWidth, alignment: .trailing)
        } else {
            Color.clear.frame(width: FoldSlot.openWidth, height: 1)
        }
    }

    @ViewBuilder private var tileView: some View {
        switch tile {
        case let .symbol(name, color):
            Image(systemName: name)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: SessionListLayout.tileSize, height: SessionListLayout.tileSize)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color.opacity(0.18)))
        case let .repo(repo):
            OrgTile(org: repo.org, color: repo.color, size: SessionListLayout.tileSize)
        }
    }
}
