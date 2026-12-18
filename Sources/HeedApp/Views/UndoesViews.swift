import HeedCore
import SwiftUI

/// "Undoes a decision": the right rail's call-out for a session whose change reverses a settled decision. A heading,
/// one line, and glyph-only buttons with no default among them: restore (the agent puts the decision back), replace
/// (changed on purpose, so the old decision gives way), a menu (Not related, Open, Dismiss). Every button is an
/// `IconButton` or `IconMenu`, so hover names it (and its key); F reveals
/// the
/// keys. Dismiss hides the call-out for this session until it changes and keeps the decision. Silent when nothing
/// conflicts: nothing draws.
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
                    .lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                decide("arrow.uturn.backward", Self.restoreTitle, "undoes.restore")
                decide("arrow.left.arrow.right", Self.replaceTitle, "undoes.replace")
                more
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

    static let restoreTitle = "Restore the decision: tell the agent to put it back"
    static let replaceTitle = "Replace the decision: this change is on purpose"
    static let moreTitle = "More: not related, open the decision, dismiss"

    /// A decision button with its key under it while keys are shown.
    private func decide(_ symbol: String, _ title: String, _ command: String) -> some View {
        VStack(spacing: 2) {
            IconButton(symbol, title, command: command, scope: "sessions", style: .bordered, ax: command)
            KeyCap(text: model.keyText(for: command, in: "sessions"))
        }
    }

    /// Not related (a false alarm, remembered), Open (the decision in full) and Dismiss (hide it for this session).
    private var more: some View {
        IconMenu("ellipsis", Self.moreTitle, scope: "sessions", style: .bordered, ax: "undoes-more") {
            entry("Not related", "undoes.notrelated")
            entry(opened ? "Close the decision" : "Open the decision", "undoes.open")
            entry("Dismiss", "undoes.dismiss")
        }
    }

    private func entry(_ title: String, _ command: String) -> some View {
        Button("\(title)  \(model.keyText(for: command, in: "sessions"))") {
            model.perform(CommandInvocation(name: command))
        }
    }
}
