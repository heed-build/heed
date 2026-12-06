import HeedCore
import SwiftUI

/// The goal's Lead page: the lead's words as bubbles, quiet event lines, a question card whose answers are buttons, a
/// proposal card with heed's numbers on its confirm chips, a status card with heed's deltas, and a field to steer by
/// typing. The page reads `LeadModel` and acts only through its methods.
struct LeadChatView: View {
    @Environment(AppModel.self) private var model
    let swarm: GoalSwarm
    let goal: HeedGoal

    var body: some View {
        let lead = model.leadModel(swarm.id)
        VStack(spacing: 0) {
            header(lead)
            if lead.items.isEmpty, !lead.isRunning {
                VStack(spacing: 12) {
                    Text("The lead of \"\(goal.title)\" is not running.").font(Theme.ui(14)).foregroundStyle(Theme.fg2)
                    notices(lead)
                    Button("Start the lead") { model.restartLead(swarm, higher: false) }
                        .buttonStyle(.calm(.primary))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ListScroll {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(lead.items.enumerated()), id: \.offset) { _, item in row(item, lead) }
                        notices(lead)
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
            if lead.needYou > 0 {
                Text("\(lead.needYou) need you").font(Theme.ui(11, weight: .semibold)).foregroundStyle(Theme.block)
            }
            Spacer()
            if lead.spend > 0 {
                Text(AgentUsage.dollars(lead.spend) + (lead.cap > 0 ? " of " + AgentUsage.dollars(lead.cap) : ""))
                    .font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                    .help("What the lead itself has cost: its own line in the goal's spend")
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 12)
    }

    /// What needs a button: the lead lost, capped, or the higher tier on a complex goal.
    @ViewBuilder
    private func notices(_ lead: LeadModel) -> some View {
        if let failure = lead.failure {
            Text(failure).font(Theme.ui(12)).foregroundStyle(Theme.block)
        }
        if let fallback = lead.fallback {
            Text("This lead runs in a terminal: \(fallback).").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
        switch lead.phase {
        case let .lost(why):
            HStack(spacing: 8) {
                Text("The lead is lost: \(why)").font(Theme.ui(12)).foregroundStyle(Theme.block)
                Button("Restart the lead") { model.restartLead(swarm, higher: false) }.buttonStyle(.calm(
                    .secondary,
                    small: true
                ))
                Button("Use a terminal lead") { model.useTerminalLead(swarm) }.buttonStyle(.calm(.quiet, small: true))
            }
        case .capped:
            HStack(spacing: 8) {
                Text("The lead waits: its cap is reached.").font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                Button("Raise it by $2") { lead.raiseCap(to: lead.cap + 2) }.buttonStyle(.calm(.secondary, small: true))
            }
        default:
            let tasks = model.goals.board?.tasks.count ?? 0
            if TaskCountComplexity(tasks: tasks).isComplex, lead.isRunning {
                Button("Use \(model.config.goals.lead.complexModel) for this complex goal") {
                    model.restartLead(swarm, higher: true)
                }
                .buttonStyle(.calm(.quiet, small: true))
            }
        }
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
        case let .status(since, next, deltas):
            VStack(alignment: .leading, spacing: 4) {
                Text("Status").font(Theme.ui(11, weight: .bold)).foregroundStyle(Theme.fg3)
                ForEach(deltas, id: \.self) { delta in
                    Text(delta).font(Theme.mono(12)).foregroundStyle(Theme.fg)
                }
                if !since.isEmpty { Text(since).font(Theme.ui(13)).foregroundStyle(Theme.fg) }
                if !next.isEmpty { Text("Next: " + next).font(Theme.ui(12)).foregroundStyle(Theme.fg2) }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).well(radius: 10)
        case let .question(question):
            card {
                Text(question.text).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                if let answer = question.answer {
                    Text("You answered: \(answer)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                } else {
                    HStack(spacing: 8) {
                        ForEach(question.options, id: \.self) { option in
                            Button(option) { lead.tap(question.id, option) }.buttonStyle(.calm(.secondary, small: true))
                        }
                    }
                }
            }
        case let .proposal(proposal):
            card {
                Text(proposal.change.line).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                if !proposal.why.isEmpty { Text(proposal.why).font(Theme.ui(12)).foregroundStyle(Theme.fg2) }
                // heed's numbers, not the lead's words.
                ForEach(proposal.preview.lines, id: \.self) { line in
                    Text(line).font(Theme.mono(12)).foregroundStyle(Theme.fg)
                }
                switch proposal.state {
                case .pending:
                    HStack(spacing: 8) {
                        Button("Confirm") { lead.confirm(proposal.id) }.buttonStyle(.calm(.primary, small: true))
                        Button("Not now") { lead.dismiss(proposal.id) }.buttonStyle(.calm(.quiet, small: true))
                    }
                case .confirmed: Text("Confirmed").font(Theme.ui(12)).foregroundStyle(Theme.done)
                case .dismissed: Text("Dismissed").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                case .failed: Text("Could not apply: \(proposal.note ?? "")").font(Theme.ui(12))
                    .foregroundStyle(Theme.block)
                }
            }
        case let .approval(_, text, state):
            card {
                Text(text).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                if state == "waiting" {
                    Button("Open approvals") { model.showApprovals(true) }.buttonStyle(.calm(.secondary, small: true))
                } else {
                    Text(state).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
            }
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).well(radius: 10)
    }

    private func composer(_ lead: LeadModel) -> some View {
        @Bindable var lead = lead
        return HStack(spacing: 8) {
            TextField("Steer the lead (stop cancels the turn)", text: $lead.typing)
                .textFieldStyle(.plain).font(Theme.ui(13)).onSubmit { lead.send() }
            Button("Send") { lead.send() }.buttonStyle(.calm(.secondary, small: true)).disabled(lead.typing.isEmpty)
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
        case .capped: "waiting for the cap"
        case let .lost(why): "lost: \(why)"
        }
    }
}
