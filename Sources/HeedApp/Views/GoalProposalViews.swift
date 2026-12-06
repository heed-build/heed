import HeedCore
import SwiftUI

/// The changes to GOAL.md the work suggests, waiting for a yes or no: y n c act on the first, clicks on any.
struct GoalProposals: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        let proposals = model.goals.proposals
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(title: "The work suggests", tint: proposals.isEmpty ? Theme.fg3 : Theme.block)
                Spacer()
                KeyHint("goal.sharpen", scope: "goaldoc", label: "ask to sharpen")
            }
            if proposals.isEmpty {
                Quiet("Nothing waiting. Decisions, answers and criteria met go in on their own; what changes the goal "
                    + "waits here.")
            }
            ForEach(Array(proposals.enumerated()), id: \.element.id) { index, edit in
                ProposalCard(edit: edit, first: index == 0)
                    .rightClickMenu { model.clicksReachLists } _: { model.goalProposalMenu(edit) }
            }
        }
    }
}

private struct ProposalCard: View {
    let edit: GoalEdit
    let first: Bool

    var body: some View {
        let target = edit.id.map { CommandTarget.row(view: "goals", id: "edit:\($0)") }
        VStack(alignment: .leading, spacing: 8) {
            Text("from \(edit.from) · \(Clock.relative(edit.at))")
                .font(Theme.mono(10.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            if let reason = edit.reason {
                Text(reason).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
            }
            Text(edit.line)
                .font(Theme.mono(11.5)).foregroundStyle(Theme.done)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.done.opacity(0.08)))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                if first {
                    KeyHint("goal.proposal.accept", target: target, scope: "goaldoc", label: "accept")
                    KeyHint("goal.proposal.reject", target: target, scope: "goaldoc", label: "no")
                    KeyHint("goal.proposal.edit", target: target, scope: "goaldoc", label: "reword")
                } else {
                    word("accept", "goal.proposal.accept", target)
                    word("no", "goal.proposal.reject", target)
                    word("reword", "goal.proposal.edit", target)
                }
            }
        }
        .padding(12)
        .raisedCard(radius: 12, accent: first ? Theme.block : nil)
    }

    private func word(_ text: String, _ command: String, _ target: CommandTarget?) -> some View {
        Text(text).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            .clickRuns(CommandInvocation(name: command, target: target))
    }
}

/// A version's changes: lines taken out and put in, a few at most.
struct VersionDiff: View {
    let lines: [GoalVersionDiff.Line]

    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { _, line in
                    Text((line.added ? "+ " : "− ") + line.text)
                        .font(Theme.mono(10.5)).foregroundStyle(line.added ? Theme.done : Theme.err)
                        .lineLimit(1)
                }
                if lines.count > 3 {
                    Text("+\(lines.count - 3) more").font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                }
            }
            .padding(.leading, 26)
        }
    }
}
