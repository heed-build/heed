import HeedCore
import SwiftUI

// The sessions rail's two pieces under the filter (boards tree-v2 and tree-v3b): the Group, Sort and View buttons, and
// the one header every group wears. What a button offers and when it shows its dot is `SessionsView.Control`.

/// Three equal glyph buttons in one raised track. Hover names the current value; a blue dot marks a value that is not
/// the default; a click opens the button's choices under it, and the open button sits sunken.
struct SessionsControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.sessionSelectActive {
            SessionSelectionBar()
        } else {
            buttons
        }
    }

    private var buttons: some View {
        let view = model.sessionsView
        return HStack(spacing: 2) {
            ForEach(SessionsView.Control.allCases, id: \.self) { control in
                button(control, view)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private func isOpen(_ control: SessionsView.Control) -> Bool { model.railPopover == .sessionsMenu(control) }

    private func button(_ control: SessionsView.Control, _ view: SessionsView) -> some View {
        let open = isOpen(control)
        return Image(systemName: Self.symbol(control))
            .font(.system(size: 13))
            .foregroundStyle(open ? Theme.fg : Theme.fg2)
            .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(open ? Theme.canvas : .clear))
            .overlay(alignment: .topTrailing) {
                if control.isChanged(view) {
                    Circle().fill(Theme.filter).frame(width: 6, height: 6).padding(.top, 5).padding(.trailing, 14)
                }
            }
            .contentShape(Rectangle())
            .tap(radius: 8) { model.perform(CommandInvocation(name: "sessions.menu", arguments: [control.rawValue])) }
            .help(control.hover(view))
            .axID("sessions-\(control.rawValue)")
            .popover(isPresented: Binding(
                get: { isOpen(control) },
                set: { if !$0, isOpen(control) { model.railPopover = nil } }
            ), arrowEdge: .bottom) {
                SessionsMenu(control: control).environment(model)
            }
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
        Image(systemName: button.symbol)
            .font(.system(size: 13))
            .foregroundStyle(Theme.fg2)
            .frame(width: 34, height: 30)
            .contentShape(Rectangle())
            .tap(radius: 8) { model.perform(CommandInvocation(name: button.command)) }
            .help(title)
            .axID("selection-\(button.symbol)")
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
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(checked ? Theme.raised2 : .clear))
        .contentShape(Rectangle())
        .tap(radius: 8, action)
    }
}

/// What the tile in a group header's glyph column draws.
enum GroupTileKind {
    case symbol(String, Color)
    case repo(Repo)
}

/// A group's header, the same for every group, special or repo: a tile in the glyph column, the name in bold, a count
/// pill, how long it has been idle, and a chevron in a fixed slot. Folded, the pill gives way to a bordered button with
/// the hidden count (`› 3`). Dense is the same on one 24 pt line.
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

    var body: some View {
        HStack(spacing: SessionListLayout.glyphGap) {
            tileView.frame(width: SessionListLayout.glyphColumn)
            HStack(spacing: dense ? 6 : 7) {
                Text(title).font(Theme.ui(dense ? 12 : 13, weight: .semibold)).foregroundStyle(nameColor).lineLimit(1)
                if folded != true { countView }
            }
            Spacer(minLength: 4)
            if folded != true {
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

    private var nameColor: Color {
        switch tone {
        case .plain: dense ? Theme.fg2 : Theme.fg
        case .warn: Theme.block
        case .bad: Theme.err
        }
    }

    @ViewBuilder private var countView: some View {
        if dense {
            Text("\(count)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg4)
        } else {
            Text("\(count)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised))
        }
    }

    /// The fixed slot at the right: a quiet chevron while open, a bordered button with the hidden count while folded.
    @ViewBuilder private var chevron: some View {
        if let folded {
            if folded {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                    Text("\(count)").font(Theme.ui(dense ? 11.5 : 12, weight: .semibold))
                }
                .foregroundStyle(Theme.fg2)
                .padding(.horizontal, 8).frame(height: dense ? 20 : 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairline2))
                .fixedSize()
                .help("\(count) hidden. Open the group")
            } else {
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                    .frame(width: 18)
            }
        } else {
            Color.clear.frame(width: 18, height: 1)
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
