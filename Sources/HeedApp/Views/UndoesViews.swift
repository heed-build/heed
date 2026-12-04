import AppKit
import HeedCore
import SwiftUI

/// "Undoes a decision": the right rail's call-out for a session whose change reverses a settled decision. A heading,
/// one line, and glyph-only buttons with no default among them: restore (the agent puts the decision back), replace
/// (changed on purpose, so the old decision gives way) and a menu (Not related, Open). Hover names each glyph; F
/// reveals the keys. Silent when nothing conflicts: nothing draws.
struct UndoesCard: View {
    @Environment(AppModel.self) private var model
    let flag: UndoesFlag
    var opened = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "hand.raised.fill").font(.system(size: 13)).foregroundStyle(Theme.block)
                    .padding(.top, 4)
                Text("Undoes a decision").font(Theme.ui(13.5, weight: .semibold)).padding(.top, 3)
                Spacer(minLength: 0)
                glyph("arrow.uturn.backward", "Restore it: the agent puts the decision back", "undoes.restore")
                glyph("arrow.left.arrow.right", "Changed on purpose: the old decision gives way", "undoes.replace")
                menuGlyph
            }
            (Text(flag.text) + Text(" · " + flag.agreedLabel(now: Clock.now)).foregroundColor(Theme.fg3))
                .font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(opened ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
            if opened { detail }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card).fill(LinearGradient(
                colors: [Theme.block.opacity(0.07), .clear], startPoint: .leading, endPoint: .trailing
            ))
        )
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.block.opacity(0.19)))
        .padding(.horizontal, 8).padding(.bottom, 8)
        .shotRegion(.undoesCard)
    }

    /// The decision in full: why it was agreed, what was turned down, and the words it was found in.
    @ViewBuilder private var detail: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !flag.why.isEmpty { line("Why", flag.why) }
            if let rejected = flag.rejected { line("Rejected", rejected) }
            line("Said", "\u{201C}" + flag.quote + "\u{201D}")
        }
    }

    private func line(_ label: String, _ text: String) -> some View {
        (Text(label + "  ").foregroundColor(Theme.fg3) + Text(text).foregroundColor(Theme.fg2))
            .font(Theme.ui(12)).fixedSize(horizontal: false, vertical: true)
    }

    private func button(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 13, weight: .regular)).foregroundStyle(Theme.fg2)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised2))
            .contentShape(Rectangle())
    }

    private func glyph(_ symbol: String, _ help: String, _ command: String) -> some View {
        VStack(spacing: 2) {
            button(symbol).tap { model.perform(CommandInvocation(name: command)) }.help(help)
            KeyCap(text: model.keyText(for: command, in: "sessions"))
        }
        .accessibilityLabel(help)
    }

    private var menuGlyph: some View {
        // Its two items show their own keys in the menu.
        button("ellipsis").tap(showMenu).help("More: not related, or open the decision").accessibilityLabel("More")
    }

    /// Not related (a false alarm, remembered) and Open (the decision in full).
    private func showMenu() {
        let menu = RightClickMenu.menu(
            [
                .item(MenuItem("Not related", CommandInvocation(name: "undoes.notrelated"))),
                .item(MenuItem(opened ? "Close the decision" : "Open", CommandInvocation(name: "undoes.open"))),
            ],
            model: model
        )
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}
