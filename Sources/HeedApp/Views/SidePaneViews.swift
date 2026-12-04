import HeedCore
import SwiftUI

// The Helpers card in the right rail (a row per helper: a name, a count, one button) and the temporary pane beside the
// terminal where the loose-ends helper works through what is left (boards side-loose and side-send).

/// One card for every helper: calm, no sentences. `⋯` holds Never here.
struct HelpersCard: View {
    @Environment(AppModel.self) private var model
    let session: Session
    /// In the rail's dock: no card, the label on the left and two rows at most (the pane has the rest).
    var docked = false

    var body: some View {
        let rows = model.helperRows(for: session)
        Group {
            if !rows.isEmpty, docked {
                dockedRows(Array(rows.prefix(RailLayout.helperRows)), more: rows.count - RailLayout.helperRows)
            } else if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Helpers").font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                        Spacer(minLength: 0)
                        Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(model.sideHelper.menuOpen ? Theme.fg : Theme.fg3)
                            .frame(width: 26, height: 22).contentShape(Rectangle())
                            .clickRuns(CommandInvocation(name: "helpers.menu"))
                            .help("Never here, and showing a helper again")
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Theme.hairline.frame(height: 1) }
                        HelperRowView(row: row, session: session)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.raised))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.hairline))
                .overlay(alignment: .topTrailing) {
                    if model.sideHelper.menuOpen { menu(shown: rows.map(\.id)).padding(.top, 36).padding(.trailing, 8) }
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .shotRegion(.helpersCard)
            }
        }
        // What is left is read again when its sources change; the card draws from the last reading meanwhile.
        .task(id: model.sideLooseEndsKey(session)) { await model.refreshSideLooseEnds(session) }
        .onChange(of: session.id) { model.sideHelper.menuOpen = false }
    }

    private func dockedRows(_ rows: [HelperRow], more: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("Helpers").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).frame(width: 46, alignment: .leading)
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(rows, id: \.id) { row in HelperRowView(row: row, session: session) }
                if more > 0 {
                    Text("\(more) more in the helper menu").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                        .clickRuns(CommandInvocation(name: "helpers.menu"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .shotRegion(.helpersCard)
    }

    private func menu(shown: [SideHelper]) -> some View {
        let lines = HelperCard.menu(shown: shown, hidden: model.sideHelper.hidden(for: session.id))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(lines, id: \.self) { line in
                Text(line.title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg)
                    .padding(.horizontal, 14).frame(height: 28, alignment: .leading).frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
                    .clickRuns(CommandInvocation(name: line.command.name, arguments: [line.command.argument]))
            }
        }
        .padding(.vertical, 5)
        .frame(width: 220)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: Theme.shadow(0.4), radius: 14, y: 4)
    }
}

struct HelperRowView: View {
    @Environment(AppModel.self) private var model
    let row: HelperRow
    let session: Session

    var body: some View {
        HStack(spacing: 10) {
            if row.faces.isEmpty {
                Image(systemName: "arrow.uturn.right").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.fg3).frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg2))
            } else {
                PersonaStack(personas: row.faces.map { ($0.id, $0.name) }, size: 20)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(row.id.name).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
                    if let count = row.count {
                        Text("\(count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    }
                }
                if let note = row.note {
                    Text(note).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if row.working {
                ProgressView().controlSize(.small).scaleEffect(0.7)
            } else {
                HStack(spacing: 6) {
                    Text(row.button).font(Theme.ui(12.5, weight: .medium)).foregroundStyle(Theme.fg)
                    if row.id == .looseEnds { KeyCap(text: model.keyText(for: row.id.command)) }
                }
                .padding(.horizontal, 12).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised2))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline2))
                .fixedSize()
                .clickRuns(CommandInvocation(name: row.id.command, target: .session(session.id)))
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: The pane

/// The helper's pane, beside the terminal: its header, what is left and what to do about each, the helper's reading,
/// a field to talk to it, and a foot that closes it. Temporary: it closes when it has sent.
struct SidePane: View {
    @Environment(AppModel.self) private var model
    let pane: SideHelperModel.Pane

    var body: some View {
        let talk = pane.talk
        VStack(spacing: 0) {
            header(talk)
            Theme.hairline.frame(height: 1)
            if talk.stage == .review {
                ReviewStage(pane: pane)
            } else {
                TalkStage(pane: pane)
            }
        }
        .background(Theme.pane)
        .shotRegion(.sidePane)
    }

    private func header(_ talk: LooseEndsTalk) -> some View {
        HStack(spacing: 8) {
            if talk.stage == .review {
                Text("Send to the agent").font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("\(talk.included.count) note\(talk.included.count == 1 ? "" : "s")")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            } else {
                Text("Loose ends").font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("\(talk.waiting) open").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
            Spacer(minLength: 0)
            Text("temporary").font(Theme.ui(11.5)).foregroundStyle(Theme.fg4)
            Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                .frame(width: 24, height: 24).contentShape(Rectangle())
                .tap { model.closeSidePane() }
                .help("Close without sending (\(model.keyText(for: "side.close", in: "sessionsside")))")
        }
        .padding(.horizontal, 16).frame(height: 44)
    }
}

private struct TalkStage: View {
    @Environment(AppModel.self) private var model
    let pane: SideHelperModel.Pane

    var body: some View {
        let talk = pane.talk
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ListScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("A helper reads what is left and works through it with you.")
                            .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).padding(.bottom, 10)
                        ForEach(Array(talk.items.enumerated()), id: \.element.id) { index, end in
                            LooseEndRow(end: end, index: index, talk: talk)
                                .id(end.id)
                        }
                        conversation(talk).padding(.top, 14)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                }
                .onChange(of: talk.cursor) { if let end = talk.current { proxy.scrollTo(end.id) } }
            }
            Theme.hairline.frame(height: 1)
            field
            foot(talk)
        }
    }

    @ViewBuilder private func conversation(_ talk: LooseEndsTalk) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(talk.lines.enumerated()), id: \.offset) { _, line in
                if line.fromYou {
                    HStack {
                        Spacer(minLength: 40)
                        Text(line.text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.selected))
                    }
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        Text("H").font(Theme.ui(11, weight: .bold)).foregroundStyle(Theme.busy)
                            .frame(width: 22, height: 22)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.busy.opacity(0.18)))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Helper").font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.fg)
                            Text(line.text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.raised))
                }
            }
            if talk.working {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                    Text("The helper is reading").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
            }
            if let problem = talk.problem {
                Text(problem).font(Theme.ui(12)).foregroundStyle(Theme.block).fixedSize(
                    horizontal: false,
                    vertical: true
                )
            }
        }
    }

    private var field: some View {
        let typing = pane.typing
        return HStack(spacing: 8) {
            if typing != nil, !ShotMode.active {
                SideField()
            } else {
                Text(typing?.isEmpty == false ? typing ?? "" : "Ask the helper which matters most…")
                    .foregroundStyle(Theme.fg3).frame(maxWidth: .infinity, alignment: .leading)
            }
            KeyCap(text: typing == nil ? model.keyText(for: "side.type", in: "sessionsside") : "↩")
        }
        .font(Theme.ui(12.5))
        .padding(.horizontal, 12).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(typing == nil ? Theme.line : Theme.paneActive))
        .padding(.horizontal, 12).padding(.vertical, 10)
        .contentShape(Rectangle())
        // hover-exempt: text field: a click starts typing
        .onTapGesture { if typing == nil { model.perform(CommandInvocation(name: "side.type")) } }
    }

    private func foot(_ talk: LooseEndsTalk) -> some View {
        HStack(spacing: 10) {
            Text(talk.done ? "Every one has an answer" : "Closes when every one has an answer")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            Spacer(minLength: 0)
            PaneButton(
                label: talk.done ? (talk.needsReview ? "Review what to send" : "Close") : "Done",
                key: model.keyText(for: "side.go", in: "sessionsside"), primary: talk.done,
                command: CommandInvocation(name: "side.go")
            )
            .opacity(talk.done ? 1 : 0.5)
        }
        .padding(.horizontal, 16).frame(height: 52)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
    }
}

/// The helper field, taking the keys while you type.
private struct SideField: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Ask the helper which matters most…", text: Binding(
            get: { model.sideHelper.pane?.typing ?? "" }, set: { model.sideHelper.pane?.typing = $0 }
        ))
        .textFieldStyle(.plain)
        .focused($focused)
        .onSubmit { model.submitSideTyping() }
        .onAppear { focused = true }
    }
}

/// One loose end: what it is, what to do about it, or what you did.
private struct LooseEndRow: View {
    @Environment(AppModel.self) private var model
    let end: SideLooseEnd
    let index: Int
    let talk: LooseEndsTalk

    var body: some View {
        let answer = talk.answer(of: end)
        let current = talk.cursor == index
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(end.kind.rawValue).font(Theme.mono(10.5)).foregroundStyle(Self.tint(end.kind))
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Self.tint(end.kind).opacity(0.16)))
                    .fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    Text(end.title).font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail { Text(detail).font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
                }
            }
            if let answer {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.done)
                    Text(answer.label).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                    Text("take it back").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        .contentShape(Rectangle())
                        .tap {
                            model.sideHelper.edit { $0.cursor = index }
                            model.perform(CommandInvocation(name: "side.undo"))
                        }
                }
            } else {
                HStack(spacing: 8) {
                    choice(.askAgent, command: "side.ask", primary: true)
                    choice(.openIssue, command: "side.issue")
                    choice(.dismiss, command: "side.dismiss")
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(current ? Theme.selected : .clear))
        .contentShape(Rectangle())
        .tap(radius: 10) { model.sideHelper.edit { $0.cursor = index } }
        .overlay(alignment: .bottom) { if index < talk.items.count - 1 { Theme.hairline.frame(height: 1) } }
    }

    private var detail: String? {
        var parts: [String] = []
        if let age = end.ageLine(now: Clock.now) { parts.append(age) }
        if end.said != nil, let pull = end.pull { parts.append("on \(pull)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func choice(_ answer: LooseEndAnswer, command: String, primary: Bool = false) -> some View {
        Text(answer.label).font(Theme.ui(12.5, weight: .medium))
            .foregroundStyle(primary ? Theme.ink : answer == .dismiss ? Theme.fg2 : Theme.fg)
            .padding(.horizontal, 11).frame(height: 27)
            .background(RoundedRectangle(cornerRadius: 7).fill(primary ? Theme.inverse : .clear))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .strokeBorder(primary || answer == .dismiss ? .clear : Theme.line))
            .fixedSize()
            .contentShape(Rectangle())
            .tap {
                model.sideHelper.edit { $0.cursor = index }
                model.perform(CommandInvocation(name: command))
            }
    }

    static func tint(_ kind: SideLooseEnd.Kind) -> Color {
        switch kind {
        case .followUp: Color.adaptive(0xC6E07A)
        case .reviewThreads, .quietPR, .unanswered: Theme.block
        case .redCI: Theme.err
        case .savedWork, .noPR, .abandoned: Theme.ask
        case .later, .neverTackled: Theme.fg2
        }
    }
}

/// The review: what is going to the agent, ticked, and the exact message it will read. Send and close ends the pane.
private struct ReviewStage: View {
    @Environment(AppModel.self) private var model
    let pane: SideHelperModel.Pane

    var body: some View {
        let talk = pane.talk
        let agent = model.sessions.first { $0.id == pane.session }?.agent ?? "the agent"
        VStack(spacing: 0) {
            ListScroll {
                VStack(alignment: .leading, spacing: 0) {
                    Text("What the agent will read. Untick what it does not need.")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).padding(.bottom, 10)
                    ForEach(Array(talk.asks.enumerated()), id: \.element.id) { _, end in
                        let on = talk.included.contains(end.id)
                        let current = talk.current?.id == end.id
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: on ? "checkmark.square.fill" : "square")
                                .font(.system(size: 15)).foregroundStyle(on ? Theme.busy : Theme.fg3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(end.title).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(end.kind.rawValue).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(current ? Theme.selected : .clear))
                        .contentShape(Rectangle())
                        .tap {
                            model.sideHelper.edit { talk in
                                if let at = talk.items.firstIndex(where: { $0.id == end.id }) { talk.cursor = at }
                                talk.toggle(end.id)
                            }
                        }
                    }
                    messageBox(talk, agent: agent).padding(.top, 14)
                    if let why = pane.notSent {
                        Text("Not sent: \(why). The pane stays open.").font(Theme.ui(12)).foregroundStyle(Theme.block)
                            .padding(.top, 10).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            HStack(spacing: 10) {
                PaneButton(
                    label: "Back to the talk", key: model.keyText(for: "side.close", in: "sessionsside"),
                    primary: false,
                    command: CommandInvocation(name: "side.close")
                )
                Spacer(minLength: 0)
                Text("the pane closes").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                PaneButton(
                    label: pane.sending ? "Sending…" : "Send and close",
                    key: model.keyText(for: "side.go", in: "sessionsside"), primary: true,
                    command: CommandInvocation(name: "side.go")
                )
            }
            .padding(.horizontal, 16).frame(height: 52)
            .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        }
    }

    private func messageBox(_ talk: LooseEndsTalk, agent: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("The message, as \(agent) will read it").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            Text(talk.message(agent: agent)?.display ?? "Nothing is ticked: nothing is sent.")
                .font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.hairline))
    }
}

/// A button at the pane's foot: filled when it is the way on, with its key.
private struct PaneButton: View {
    let label: String
    let key: String
    var primary: Bool
    let command: CommandInvocation

    var body: some View {
        HStack(spacing: 7) {
            Text(label).font(Theme.ui(12.5, weight: .semibold))
            if !key.isEmpty { if primary { KeyCapDark(text: key) } else { KeyCap(text: key) } }
        }
        .foregroundStyle(primary ? Theme.ink : Theme.fg)
        .padding(.horizontal, 13).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 7).fill(primary ? Theme.inverse : .clear))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(primary ? .clear : Theme.line))
        .fixedSize()
        .clickRuns(command)
    }
}
