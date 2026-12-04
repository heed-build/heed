import HeedCore
import SwiftUI

/// Needs you's asks that are not sessions, at the top of Sessions' list: one row each, newest first. The row under
/// j and k is the one the center shows (`AskDetail`).
struct AskRows: View {
    @Environment(AppModel.self) private var model
    let asks: [NeedsYouAsk]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                SectionHeader(title: "Needs you · asks · \(asks.count)", tint: Theme.block)
                Spacer()
                KeyCap(text: model.keyText(for: "asks.focus"))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            ForEach(asks) { ask in
                AskRow(ask: ask, isCursor: model.askFocus == ask.id)
                    .contentShape(Rectangle())
                    .tap(radius: 10) { model.clickAsk(ask.id) }
                    .id("ask:\(ask.id)")
            }
        }
    }
}

private struct AskRow: View {
    let ask: NeedsYouAsk
    let isCursor: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("?").font(Theme.mono(11, weight: .bold)).foregroundStyle(Theme.block).frame(width: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(ask.title).font(Theme.ui(13, weight: .semibold)).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(ask.reason.text) · \(Ages.short(ask.updatedAt))").font(Theme.ui(11.5))
                    .foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isCursor ? Theme.bg3 : Color.clear)
    }
}

/// The ask Sessions shows in place of a session's panes: what it is, the card that answers it, and the keys.
struct AskDetail: View {
    @Environment(AppModel.self) private var model
    let ask: NeedsYouAsk

    var body: some View {
        let scope = model.swarmQuestion(for: ask) != nil ? "swarmask" : "asks"
        ListScroll {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) {
                    Text("Needs you · \(ask.reason.text)").font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                    Spacer()
                    Text(Ages.short(ask.updatedAt)).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                Text(ask.title).font(Theme.ui(15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                if let key = GoalAttachAsks.key(of: ask.id),
                   let decision = model.goals.attach.asks.first(where: { $0.subject.key == key })
                {
                    AskCard(decision: decision, isCursor: true, scope: scope, ring: Theme.askMode).shotRegion(.goalAsk)
                }
                if let (board, question) = model.swarmQuestion(for: ask) {
                    SwarmAskCard(board: board, question: question).shotRegion(.swarmAsk)
                }
                section("Summary") {
                    Text(ask.summary).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                section("Do something") {
                    VStack(alignment: .leading, spacing: 7) {
                        if GoalAttention.isRetarget(ask) {
                            HStack(spacing: 14) {
                                action("goal.ask.yes", "try again", scope)
                                action("goal.ask.no", "leave it", scope)
                                action("open.reader", "its plan", scope)
                            }
                        } else if GoalAttention.question(of: ask) != nil {
                            action("open.reader", "its plan", scope)
                        } else if ask.reason == .swarmAsk {
                            HStack(spacing: 14) {
                                action("goal.ask.yes", "raise the limit, go on", scope)
                                action("goal.ask.no", "keep it paused", scope)
                                action("open.reader", "its plan", scope)
                            }
                        } else if ask.reason == .goalSpawn {
                            HStack(spacing: 14) {
                                action("goal.ask.yes", "start it", scope)
                                action("goal.ask.no", "drop it", scope)
                                action("open.reader", "its board", scope)
                            }
                        } else if ask.reason == .goalMirror {
                            HStack(spacing: 14) {
                                action("goal.ask.yes", "follow it", scope)
                                action("goal.ask.no", "put it back", scope)
                                action("open.reader", "its goal", scope)
                            }
                        } else if ask.reason != .goalAttach {
                            action("open.reader", "open it", scope)
                        }
                        if ask.session != nil, model.sessions.contains(where: { $0.id == ask.session }) {
                            action("asks.leave", "back to the session", scope)
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionHeader(title: title)
            content()
        }
    }

    private func action(_ command: String, _ label: String, _ scope: String) -> some View {
        KeyHint(command, scope: scope, spacing: 7) {
            Text(label).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
        }
    }
}

/// A swarm's question in Needs you: who asks and about what, each choice with what it would change, the controller's
/// suggestion; a key for each choice, one to type, one to ask the controller, one to answer similar questions alike.
private struct SwarmAskCard: View {
    @Environment(AppModel.self) private var model
    let board: SwarmBoard
    let question: SwarmSteering.Question

    var body: some View {
        let armed = model.similarArmed == "\(board.swarm.id)#\(question.id)"
        let suggestion = SwarmSteering.suggestion(question, rows: board.steering)
        VStack(alignment: .leading, spacing: 12) {
            SwarmQuestionView(board: board, question: question, keyed: true, large: true)
            FlowLayout(spacing: 14, lineSpacing: 6) {
                if !question.row.options.isEmpty {
                    KeyHint(
                        "swarm.answer.option", ["1"],
                        key: question.row.options.count == 1 ? "1" : "1…\(min(question.row.options.count, 9))",
                        scope: "swarmask", label: "pick", color: Theme.fg
                    )
                }
                if suggestion != nil {
                    KeyHint("goal.ask.yes", scope: "swarmask", label: "take the suggestion")
                }
                KeyHint("swarm.answer", scope: "swarmask", label: "type an answer")
                if suggestion == nil {
                    KeyHint("swarm.controller", scope: "swarmask", label: "ask the controller")
                }
                KeyHint(
                    "swarm.similar", scope: "swarmask", label: armed ? "same for similar: on" : "same for similar",
                    color: armed ? Theme.block : Theme.fg3
                )
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.askMode.opacity(0.7), lineWidth: 1.5))
    }
}
