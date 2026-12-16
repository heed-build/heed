import HeedCore
import SwiftUI

// The sessions rail's two pieces under the filter (boards review 3, controls C): the segmented bar of Group, Sort,
// Filter and View, and the one header every group wears. What a cell offers and when it is tinted is
// `SessionsView.Control`.

/// The rail's head (design round 2, direction D): a title block, "Sessions · 15" over what waits and works, then a
/// capsule of Filter and the density toggle, and the bordered `+`, the one primary action. The collapse button stays
/// a quiet icon beside them.
struct SessionsRailHeader<NewMenu: View>: View {
    let count: Int
    let waiting: Int
    let working: Int
    let newMenu: NewMenu
    @Environment(AppModel.self) private var model
    @State private var filterMenu = false
    @State private var facet: String?

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Sessions").font(Theme.ui(16, weight: .semibold)).foregroundStyle(Theme.fg)
                    Text("· \(count)").font(Theme.ui(14)).foregroundStyle(Theme.fg3)
                }
                if let subtitle = SessionsView.countSubtitle(waiting: waiting, working: working) {
                    Text(subtitle).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                        .axID("sessions-subtitle")
                }
            }
            Spacer(minLength: 4)
            IconButton("sidebar.left", "Collapse / expand sidebar", command: "sidebar.toggle") {
                model.toggleSidebar()
            }
            capsule
            newMenu
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var capsule: some View {
        let view = model.sessionsView
        let query = model.filterQuery(for: .sessions)
        let active = SessionsView.filterCount(
            tokens: query?.tokens.count ?? 0, hasText: !(query?.freeText.isEmpty ?? true)
        )
        return HStack(spacing: 0) {
            IconButton(
                "line.3.horizontal.decrease", active == 0 ? "Filter: all sessions" : "Filter: \(active) active",
                tint: active > 0 ? Theme.filter : nil, ax: "sessions-header-filter"
            ) { facet = nil; filterMenu.toggle() }
                .popover(isPresented: $filterMenu, arrowEdge: .bottom) {
                    FilterMenu(view: .sessions, facet: $facet).environment(model)
                }
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 14)
            IconButton(
                view.rows == .dense ? "line.3.horizontal" : "rectangle.grid.1x2",
                view.rowsHover(key: model.keyText(for: SessionsView.Control.view.command)),
                ax: "sessions-header-rows"
            ) { model.perform(CommandInvocation(name: SessionsView.Control.view.command)) }
        }
        .padding(.horizontal, 2)
        .background(Capsule().fill(Theme.raised))
        .overlay(Capsule().strokeBorder(Theme.hairline2))
    }
}

/// One full-width segmented bar: each cell shows its glyph and its current value (`Status`, `Idle`, `All`), so the
/// list's order reads without opening anything. A click opens the cell's choices under it; the open cell sits sunken.
/// Filter opens the same menu as the `+` in the input and says `All` until filters narrow the list, then how many. View
/// has two values only, so it is one narrow last cell that flips quiet and dense on a click: its glyph is the mode. A
/// cell whose value is not the default is tinted.
struct SessionsControls: View {
    /// The View cell's width: a glyph and nothing else.
    static let toggleWidth: CGFloat = 40
    static let height: CGFloat = 34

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
        return HStack(spacing: 0) {
            cell(.group, view)
            divider
            cell(.sort, view)
            divider
            filterCell
            divider
            toggleCell(view)
        }
        .padding(2)
        .frame(height: Self.height)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline2))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .axID("sessions-controls")
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 16)
    }

    private func isOpen(_ control: SessionsView.Control) -> Bool { model.railPopover == .sessionsMenu(control) }

    /// One cell's face: glyph, then its word, tinted when `changed`; sunken while `open`.
    private func face(_ symbol: String, _ word: String?, changed: Bool, open: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12))
            if let word {
                Text(word).font(Theme.ui(13)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(changed ? Theme.filter : open ? Theme.fg : Theme.fg2)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: Self.height - 4, maxHeight: Self.height - 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(changed ? Theme.filter.opacity(0.14) : open ? Theme.canvas : .clear))
        .contentShape(Rectangle())
    }

    private func cell(_ control: SessionsView.Control, _ view: SessionsView) -> some View {
        face(Self.symbol(control), control.value(view), changed: control.isChanged(view), open: isOpen(control))
            .tap(radius: 8) { model.perform(CommandInvocation(name: "sessions.menu", arguments: [control.rawValue])) }
            .help(control.hover(view))
            .axID("sessions-\(control.rawValue)")
            .popover(isPresented: menuBinding(control), arrowEdge: .bottom) {
                SessionsMenu(control: control).environment(model)
            }
    }

    /// View: two values, so a click flips them. `sessions.rows` with no word is "the next one"; `:sessions.menu view`
    /// still opens the two choices under this cell.
    private func toggleCell(_ view: SessionsView) -> some View {
        let control = SessionsView.Control.view
        return face(
            view.rows == .dense ? "line.3.horizontal" : "rectangle.grid.1x2", nil,
            changed: control.isChanged(view), open: isOpen(control)
        )
        .frame(width: Self.toggleWidth)
        .tap(radius: 8) { model.perform(CommandInvocation(name: control.command)) }
        .help(view.rowsHover(key: model.keyText(for: control.command)))
        .axID("sessions-view")
        .popover(isPresented: menuBinding(control), arrowEdge: .bottom) {
            SessionsMenu(control: control).environment(model)
        }
    }

    /// Filter: the funnel and `All`, or how many filters narrow the list, tinted. It opens what the input's `+` opens.
    private var filterCell: some View {
        let query = model.filterQuery(for: .sessions)
        let active = SessionsView.filterCount(
            tokens: query?.tokens.count ?? 0, hasText: !(query?.freeText.isEmpty ?? true)
        )
        return face(
            "line.3.horizontal.decrease.circle",
            SessionsView.filterValue(active: active),
            changed: active > 0,
            open: filterMenu
        )
        .tap(radius: 8) { facet = nil; filterMenu.toggle() }
        .help(active == 0 ? "Filter: all sessions" : "Filter: \(active) active")
        .axID("sessions-filter")
        .popover(isPresented: $filterMenu, arrowEdge: .bottom) {
            FilterMenu(view: .sessions, facet: $facet).environment(model)
        }
    }

    private func menuBinding(_ control: SessionsView.Control) -> Binding<Bool> {
        Binding(
            get: { isOpen(control) },
            set: { if !$0, isOpen(control) { model.railPopover = nil } }
        )
    }

    private static func symbol(_ control: SessionsView.Control) -> String {
        switch control {
        case .group: "line.3.horizontal.decrease"
        case .sort: "arrow.up.arrow.down"
        case .view: "rectangle.grid.1x2"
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
                .lineLimit(1).padding(.leading, 10)
            Spacer(minLength: 4)
            button(.pin, title: "Pin or unpin the selected sessions (\(model.keyText(for: "select.pin")))")
            button(.delete, title: "Delete the selected sessions")
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 16).padding(.horizontal, 3)
            button(.done, title: "Done")
        }
        .padding(2)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.block.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.block.opacity(0.28)))
        .padding(.horizontal, 16)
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

    var body: some View {
        HStack(spacing: SessionListLayout.glyphGap) {
            tileView.frame(width: SessionListLayout.glyphColumn)
            Text(title)
                .font(Theme.ui(
                    dense ? SessionListLayout.headerTitleSizeDense : SessionListLayout.headerTitleSize,
                    weight: .semibold
                )).foregroundStyle(nameColor).lineLimit(1)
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
        .padding(.horizontal, SessionListLayout.leadingInset)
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
                .frame(width: FoldSlot.openWidth)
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
