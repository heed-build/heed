import HeedCore
import SwiftUI

// The actions island, a pane's docked foot (boards review3 section 4, review4 and review5). One component for every
// page: a tab flush at the top right that carries the object's id and live state, a plum body (`dockSurface`), an
// optional input, the buttons laid out by count (`ActionsDockLayout`), and the destructive ones under a hairline. The
// buttons follow the normal style, not the body's hue: bordered, equal weight, no primary.
//
//     ActionsDock(tab: DockTab.of(id: "pa", state: .working), actions: [...]) { room in  // what sits under the tab
//         chips and an open list, at most `room` tall
//     }

/// The state mark of the dock's tab. The working glyph is the typed bars (`WorkingGlyphView`); every dock
/// follows.
struct DockWorkingGlyph: View {
    var size: CGFloat = 11

    var body: some View { WorkingGlyphView(size: size) }
}

/// The optional single line above the buttons: a field typed into here, or one that hands the typing to a command (the
/// line runs it when clicked, and shows the words the command's own input holds, with the caret).
struct DockInput {
    var placeholder: String
    var text: Binding<String>?
    var submit: () -> Void = {}
    /// The command a click on the line runs; the line is then a stand-in for the input that command opens.
    var command: String?
    /// The words that input holds while it is being typed into.
    var typing: EditableText?

    init(placeholder: String, text: Binding<String>, submit: @escaping () -> Void) {
        self.placeholder = placeholder
        self.text = text
        self.submit = submit
    }

    init(placeholder: String, command: String, typing: EditableText? = nil) {
        self.placeholder = placeholder
        self.command = command
        self.typing = typing
    }
}

struct ActionsDock<Under: View>: View {
    @Environment(AppModel.self) private var model
    var tab: DockTab?
    var actions: [DockAction]
    var input: DockInput?
    /// What the commands act on, when it is not what the cursor is on.
    var target: CommandTarget?
    /// A click on the tab (it opens the object's events in the Sessions dock).
    var tabAction: (() -> Void)?
    /// Whether the dock holds an open list: it grows to `ActionsDockLayout.maxGrownHeight` and the list scrolls.
    var grown = false
    /// Whether chips sit under the tab line (they take room from a list).
    var chips = false
    @ViewBuilder var under: (CGFloat) -> Under

    var body: some View {
        let plan = ActionsDockLayout.plan(actions)
        let room = grown ? ActionsDockLayout.listRoom(plan: plan, input: input != nil, chips: chips) : 0
        VStack(alignment: .trailing, spacing: 0) {
            if let tab { DockTabView(tab: tab, action: tabAction).padding(.bottom, -1).zIndex(1) }
            VStack(alignment: .leading, spacing: ActionsDockLayout.gap) {
                under(room)
                if let input { field(input) }
                ForEach(Array(plan.rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: ActionsDockLayout.gap) {
                        ForEach(row) { action in
                            DockButton(
                                action: action,
                                target: target,
                                bare: !ActionsDockLayout.glyphs(inRow: row.count)
                            )
                        }
                    }
                }
                if plan.hairline {
                    Theme.hairline2.frame(height: 1)
                    ForEach(plan.destructive) { action in DockButton(action: action, target: target) }
                }
            }
            .padding(ActionsDockLayout.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dockSurface(tabbed: tab != nil)
        }
        .shotRegion(.railDock)
    }

    @ViewBuilder private func field(_ input: DockInput) -> some View {
        if let command = input.command {
            HStack(spacing: 6) {
                if let typing = input.typing {
                    CaretText(input: typing, caret: Theme.busy).font(Theme.ui(12.5))
                } else {
                    Text(input.placeholder).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                Spacer(minLength: 4)
                Image(systemName: "return").font(.system(size: 9.5)).foregroundStyle(Theme.fg3)
                    .frame(width: 22, height: 18)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.keyCapBorder))
            }
            .lineLimit(1)
            .padding(.horizontal, 10).frame(height: ActionsDockLayout.inputHeight)
            .fieldSurface(radius: 9)
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: command, target: target))
            .axID("dock-input")
        } else if let text = input.text {
            TextField(input.placeholder, text: text)
                .textFieldStyle(.plain).font(Theme.ui(12.5))
                .padding(.horizontal, 10).frame(height: ActionsDockLayout.inputHeight)
                .fieldSurface(radius: 9)
                .onSubmit(input.submit)
        }
    }
}

/// The tab: the object's id and its state, 24 high, joined to the dock's top right.
private struct DockTabView: View {
    let tab: DockTab
    let action: (() -> Void)?

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9, style: .continuous)
        HStack(spacing: 7) {
            switch tab.mark {
            case .working: DockWorkingGlyph()
            case let .lit(tone):
                Circle().fill(tone == .block ? Theme.block : tone == .fail ? Theme.err : Theme.ask)
                    .frame(width: 7, height: 7)
            case .none: EmptyView()
            }
            Text(tab.text).font(Theme.ui(11.5)).foregroundStyle(Theme.fg2).lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: ActionsDockLayout.tabHeight)
        .background(shape.fill(Theme.dockTop))
        .overlay(alignment: .top) {
            shape.strokeBorder(
                LinearGradient(colors: [Theme.dockLight, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1
            )
        }
        .contentShape(shape)
        .modifier(TabTap(action: action))
        .help(tab.detail ?? tab.text)
    }
}

private struct TabTap: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action { content.tap(radius: 9, action) } else { content }
    }
}

/// One button: glyph, label, key cap. Locked, it keeps its fill and its label, wears a lock in place of the glyph and
/// says why in its tooltip.
private struct DockButton: View {
    @Environment(AppModel.self) private var model
    let action: DockAction
    let target: CommandTarget?
    /// In a row of three the glyph goes (it would take the label's room); a lock stays, it is the reason.
    var bare = false

    var body: some View {
        let invocation = CommandInvocation(name: action.command, arguments: action.arguments, target: target)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let key = action.scope.map { model.keyText(for: action.command, in: $0) } ?? model.keyText(for: action.command)
        // Mono is wider: the glyph goes before the label shrinks or clips (the lock stays, it is the reason).
        ViewThatFits(in: .horizontal) {
            if !bare || action.isLocked { content(key: key, glyph: true, fits: true) }
            content(key: key, glyph: false, fits: true)
            content(key: key, glyph: false, fits: false)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: ActionsDockLayout.buttonHeight)
        .background(shape.fill(Theme.dockButtonFill))
        .overlay(shape.strokeBorder(Theme.dockButtonEdge, lineWidth: 1))
        .tap(radius: 10, enabled: !action.isLocked) { model.clickHint(invocation) }
        .help(action.locked ?? [action.help, Clicks.help(invocation)].compactMap(\.self).joined(separator: "\n"))
        .axID("dock-\(action.command)")
    }

    private func content(key: String, glyph: Bool, fits: Bool) -> some View {
        HStack(spacing: 6) {
            if glyph {
                Image(systemName: action.isLocked ? "lock" : action.glyph).font(.system(size: 11.5))
                    .foregroundStyle(action.destructive ? Theme.err : Theme.fg2).frame(width: 14)
            } else if action.isLocked {
                Image(systemName: "lock").font(.system(size: 11.5)).foregroundStyle(Theme.fg2).frame(width: 14)
            }
            Text(action.label).font(Theme.ui(12, weight: .medium))
                .foregroundStyle(action.destructive ? Theme.err : Theme.fg)
                .lineLimit(1).truncationMode(.tail)
                .fixedSize(horizontal: fits, vertical: false)
            Spacer(minLength: 2)
            KeyCap(text: key).layoutPriority(1)
        }
    }
}

/// A chip under the tab line: a dot, what it counts and a chevron; it opens its list inside the dock.
struct DockChipView: View {
    let chip: DockChip
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        let tint = chip.kind == .ports ? Theme.done : Theme.block
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text(chip.title).font(Theme.ui(12)).foregroundStyle(Theme.fg)
            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .semibold))
                .foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 10).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.dockButtonFill))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(open ? tint.opacity(0.55) : Theme.dockButtonEdge, lineWidth: 1)
        )
        .tap(radius: 8, toggle)
        .axID("dock-chip-\(chip.id)")
    }
}
