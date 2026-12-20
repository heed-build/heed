import HeedCore
import SwiftUI

/// "Undoes a decision": the right rail's call-out for a session whose change reverses a settled decision. The title
/// row is the icon, the title (the summary) and a cross that dismisses; then the decision; then an action row: OK
/// (accept and hide: the change stands, the decision is kept, nothing is sent) has the weight, Restore (the agent puts
/// the decision back) and Replace (changed on purpose, so the old decision gives way) are quiet, and a menu holds
/// Not related, Open and Dismiss. All are one click away. Hover names
/// what
/// each does and its key; F reveals the keys. Dismiss hides the call-out for this session until it changes and keeps
/// the decision. Silent when nothing conflicts: nothing draws.
struct UndoesCard: View {
    @Environment(AppModel.self) private var model
    let flag: UndoesFlag
    var opened = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill").font(.system(size: 13)).foregroundStyle(Theme.block)
                Text(RailCardCopy.undoesTitle).font(Theme.ui(13.5, weight: .semibold)).lineLimit(2).fixedSize(
                    horizontal: false,
                    vertical: true
                )
                Spacer(minLength: 0)
                IconButton(
                    "xmark", RailCardCopy.dismissUndoesTitle, command: "undoes.dismiss", scope: "sessions",
                    size: .inline, ax: "undoes-dismiss"
                )
            }
            (Text(flag.text) + Text(" · " + flag.agreedLabel(now: Clock.now)).foregroundColor(Theme.fg3))
                .font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(opened ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
            if opened { detail }
            HStack(spacing: 8) {
                decide("OK", Self.okTitle, "undoes.ok", primary: true)
                decide("Restore", Self.restoreTitle, "undoes.restore")
                decide("Replace", Self.replaceTitle, "undoes.replace")
                Spacer(minLength: 0)
                more
            }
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

    static let okTitle = "OK: accept and hide this card (the change stands, the decision is kept, nothing is sent)"
    static let restoreTitle = "Restore the decision: tell the agent to put it back"
    static let replaceTitle = "Replace the decision: this change is on purpose, so the old decision stops counting"
    static let moreTitle = "More: not related, open the decision, dismiss"

    /// An answer, labelled, with its key beside it while keys are shown.
    private func decide(_ label: String, _ title: String, _ command: String, primary: Bool = false) -> some View {
        let key = model.keyText(for: command, in: "sessions")
        return HStack(spacing: 6) {
            Text(label)
            KeyCap(text: key)
        }
        .calmButtonLabel(primary ? .primary : .quiet, small: true)
        .clickRuns(CommandInvocation(name: command))
        .help(IconButtonSpec.tooltip(title: title, key: key))
        .accessibilityLabel(title)
    }

    /// Not related (a false alarm, remembered), Open (the decision in full) and Dismiss (hide it for this session).
    private var more: some View {
        IconMenu("ellipsis", Self.moreTitle, scope: "sessions", size: .inline, ax: "undoes-more") {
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
