import HeedCore
import SwiftUI

/// L0 spike: the goal's Lead page: the lead's words as bubbles, quiet event lines, a question card with its answers
/// as buttons, a status card, and a field to steer by typing. Behind `HEED_LEAD_CHAT=1`.
struct LeadChatView: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        let lead = model.lead
        VStack(spacing: 0) {
            header(lead)
            if lead.session == nil {
                VStack(spacing: 12) {
                    Text("The lead of \"\(goal.title)\" is not running.").font(Theme.ui(14)).foregroundStyle(Theme.fg2)
                    Button("Start the lead") { Task { await model.startLeadSpike(goal: goal) } }
                    if let failure = lead.failure {
                        Text(failure).font(Theme.ui(12)).foregroundStyle(Theme.block)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ListScroll {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(lead.items.enumerated()), id: \.offset) { _, item in row(item, lead) }
                    }
                    .padding(.horizontal, 28).padding(.vertical, 18)
                }
                composer(lead)
            }
        }
    }

    private func header(_ lead: LeadModel) -> some View {
        HStack(spacing: 10) {
            Text("Lead").font(Theme.ui(15, weight: .bold)).foregroundStyle(Theme.fg)
            Text(phaseText(lead.phase)).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            Spacer()
            if let cost = lead.usage.cost {
                Text(AgentUsage.dollars(cost)).font(Theme.mono(12)).foregroundStyle(Theme.fg3)
            }
            if lead.session != nil { Button("Stop") { lead.stop() }.buttonStyle(.plain).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 28).padding(.vertical, 12)
    }

    @ViewBuilder
    private func row(_ item: LeadItem, _ lead: LeadModel) -> some View {
        switch item {
        case let .user(text):
            Text(text).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                .padding(10).background(Theme.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case let .agent(text):
            Text(text).font(Theme.ui(13)).foregroundStyle(Theme.fg).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case let .line(text):
            Text(text).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
        case let .status(since, next):
            VStack(alignment: .leading, spacing: 4) {
                Text("Status").font(Theme.ui(11, weight: .bold)).foregroundStyle(Theme.fg3)
                Text(since).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                Text("Next: " + next).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).well(radius: 10)
        case let .question(question):
            VStack(alignment: .leading, spacing: 8) {
                Text(question.text).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                if let answer = question.answer {
                    Text("You answered: \(answer)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                } else {
                    HStack(spacing: 8) {
                        ForEach(question.options, id: \.self) { option in
                            Button(option) { lead.tap(question.id, option) }
                        }
                    }
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).well(radius: 10)
        }
    }

    private func composer(_ lead: LeadModel) -> some View {
        @Bindable var lead = lead
        return HStack(spacing: 8) {
            TextField("Steer the lead (stop cancels the turn)", text: $lead.typing)
                .textFieldStyle(.plain).font(Theme.ui(13)).onSubmit { lead.send() }
            Button("Send") { lead.send() }.disabled(lead.typing.isEmpty)
        }
        .padding(12).well(radius: 10).padding(.horizontal, 28).padding(.bottom, 14)
    }

    private func phaseText(_ phase: LeadSession.Phase) -> String {
        switch phase {
        case .idle: "not running"
        case .connecting: "connecting"
        case .ready: "waiting"
        case .turn: "working"
        case .respawning: "reconnecting"
        case let .lost(why): "lost: \(why)"
        }
    }
}
