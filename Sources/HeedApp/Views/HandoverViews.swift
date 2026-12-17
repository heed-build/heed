import HeedCore
import SwiftUI

/// `gE` in Sessions: the agents a session's work can go to, why some cannot start, and an optional note for the one
/// that takes over. ↩ starts it, p reads the brief first, y copies it.
struct HandoverPickerView: View {
    @Environment(AppModel.self) private var model
    let form: HandoverForm

    var body: some View {
        HeedModal(
            title: "Hand over to…", subtitle: "\(form.title) · \(form.from) stops here",
            chip: ModalChip(form.focus == .note ? "INSERT" : "NORMAL", form.focus == .note ? Theme.done : Theme.fg3),
            size: .form, dismissOnScrim: true, onClose: { model.closeHandover() }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text(
                    "A new session starts in the same worktree and branch, so uncommitted work is still there. "
                        + "It is told what is done from what heed knows here. This session stays, marked handed over."
                )
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(form.choices.enumerated()), id: \.element.id) { index, choice in
                        row(choice, selected: index == form.cursor && form.focus == .agents)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Note for \(form.current?.agent ?? "it") (optional)")
                        .font(Theme.ui(11, weight: .semibold)).foregroundStyle(Theme.fg3)
                    HStack {
                        if form.noteText.isEmpty, form.focus != .note {
                            Text("what to do first, what to leave alone…").font(Theme.ui(12.5))
                                .foregroundStyle(Theme.fg3)
                        } else {
                            CaretText(input: form.noteInput, active: form.focus == .note).font(Theme.ui(12.5))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(8)
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(form.focus == .note ? Theme.busy : Theme.line))
                }
                HStack(spacing: 14) {
                    hint("↩", "hand over")
                    hint("p", "read the brief")
                    hint("y", "copy it")
                    hint("⇥", "note")
                    hint("⎋", "cancel")
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .shotRegion(.dialog)
    }

    private func row(_ choice: HandoverChoice, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: choice.available ? "arrow.right.circle" : "minus.circle")
                .font(.system(size: 12)).foregroundStyle(choice.available ? Theme.done : Theme.fg3)
            Text(choice.agent).font(Theme.ui(13, weight: .medium))
                .foregroundStyle(choice.available ? Theme.fg : Theme.fg3)
            Text(choice.note ?? choice.detail).font(Theme.ui(12))
                .foregroundStyle(choice.available && choice.note != nil ? Theme.block : Theme.fg3).lineLimit(1)
            Spacer(minLength: 8)
            if !choice.readsHistory {
                Text("no transcript read").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .heedSelected(selected, radius: 6)
        .contentShape(Rectangle())
    }

    private func hint(_ key: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            KeyCap(text: key, always: true)
            Text(text).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        }
    }
}

/// The brief as it would be sent, read-only: the exact text, fences and all. y copies it.
struct HandoverPreviewView: View {
    @Environment(AppModel.self) private var model
    let preview: AppModel.HandoverPreview

    var body: some View {
        HeedModal(
            title: "Handover brief", subtitle: "for \(preview.agent) · \(preview.text.count) characters",
            size: .wide, onClose: { model.closeHandoverPreview() }
        ) {
            Text(preview.text)
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            HStack(spacing: 6) {
                Text("Copy").fontWeight(.semibold)
                KeyCap(text: "y")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
            .contentShape(Rectangle())
            .tap { model.copyHandoverPreview() }
        }
        .shotRegion(.dialog)
    }
}

/// The slim strip across the top of a session whose agent ran out of its limit: it names the agent and offers the
/// handover. Quiet, like the resume strip: nothing starts without you.
struct HandoverOfferStrip: View {
    @Environment(AppModel.self) private var model
    let offer: HandoverOffer

    var body: some View {
        HStack(spacing: 14) {
            Text("\(offer.headline).").font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.busy)
                .lineLimit(1).layoutPriority(1)
            if let detail = offer.detail { Text(detail).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1) }
            KeyHint("session.handover", target: .session(offer.sessionID), scope: "sessions", spacing: 6) {
                Text("Hand over to \(offer.suggested)…").font(Theme.ui(12, weight: .semibold)).foregroundStyle(Theme.fg)
                    .fixedSize()
            }
            .fixedSize()
            Spacer(minLength: 8)
            KeyHint("agent.resume.dismiss", target: .session(offer.sessionID), scope: "sessions", spacing: 6) {
                Text("Dismiss").font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize()
            }
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Theme.busy.opacity(0.10))
        .overlay(alignment: .bottom) { Theme.busy.opacity(0.4).frame(height: 1) }
        .shotRegion(.resumeBanner)
    }
}
