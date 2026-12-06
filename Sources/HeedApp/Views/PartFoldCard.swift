import HeedCore
import SwiftUI

// MARK: The fold-out

/// A part folded out of the board on the goal's page: its done when, its context, the agents who could do it with their
/// fit, and Steer while it runs.
struct PartFoldCard: View {
    @Environment(AppModel.self) private var model
    let part: SplitPart
    let draft: SplitDraft
    /// The part's state on the goal's page; nil in the wizard.
    let live: PartState?

    var body: some View {
        let browser = model.goals.wizard
        let number = draft.number(of: part.id) ?? 0
        let numbers = model.splitNumbers(draft)
        let after = part.task.after.compactMap { numbers[$0].map(String.init) }
        let ranked = SplitAssign.candidates(for: part, fleet: browser.fleet, records: browser.records, draft: draft)
        let chain = model.splitSchedule(draft).chain.contains(part.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                AgentTile(id: part.agent ?? "", size: 34)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if chain {
                            Image(systemName: "diamond.fill").font(.system(size: 9)).foregroundStyle(Theme.block)
                        }
                        Text("\(number) · \(part.title)").font(Theme.ui(16, weight: .semibold))
                            .foregroundStyle(Theme.fg)
                            .lineLimit(1)
                    }
                    HStack(spacing: 8) {
                        RepoSwatch(repo: part.repo)
                        Text(part.repoName ?? "any repo").font(Theme.mono(11))
                        SizePips(size: part.size)
                        Image(systemName: "clock").font(.system(size: 10))
                        Text(SplitSchedule.text(part.hours)).font(Theme.mono(11))
                        if !after.isEmpty {
                            Image(systemName: "arrow.triangle.branch").font(.system(size: 10))
                            Text("after " + after.joined(separator: " · ")).font(Theme.mono(11))
                        }
                    }
                    .foregroundStyle(Theme.fg2)
                }
                Spacer()
            }
            .padding(16)
            .background(AgentLook.tint(part.agent ?? "").opacity(0.07))
            .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.done)
                    (Text("Done when ").bold() + Text(part.task.doneWhen.joined(separator: "; ")))
                        .font(Theme.ui(13.5)).foregroundStyle(Theme.fg).fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "square.3.layers.3d").font(.system(size: 12)).foregroundStyle(Theme.fg3)
                    FlowChips(items: part.context, added: [])
                }
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "person.2").font(.system(size: 12)).foregroundStyle(Theme.fg3)
                    HStack(spacing: 6) {
                        ForEach(ranked.prefix(5)) { candidate in
                            VStack(spacing: 3) {
                                AgentTile(id: candidate.agent.id, size: 28, selected: candidate.agent.id == part.agent)
                                Text("\(candidate.score)").font(Theme.mono(10)).foregroundStyle(Theme.fg3)
                            }
                        }
                    }
                    if let best = ranked.first {
                        Text(reason(best)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(16)
            HStack(spacing: 6) {
                if let live, case .running = live { action("Steer", "play", "page.steer") }
            }
            .padding([.horizontal, .bottom], 16)
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.bg3))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.keyCapBorder))
        .shadow(color: Theme.shadow(0.45), radius: 18, y: 8)
        .shotRegion(.splitFold)
    }

    private func reason(_ best: SplitAssign.Candidate) -> String {
        var words = ["\(best.agent.name) · \(best.merged) merged here"]
        if let quota = best.agent.quota { words.append("\(Int((quota.left * 100).rounded()))% of its window left") }
        return words.joined(separator: " · ")
    }

    private func action(_ label: String, _ symbol: String, _ command: String, primary: Bool = false) -> some View {
        let scope = "goals"
        return VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 13))
            Text(label).font(Theme.ui(12.5)).lineLimit(1)
            Text(model.keyText(for: command, in: scope)).font(Theme.mono(10)).foregroundStyle(
                primary ? Theme.ink.opacity(0.6) : Theme.fg3
            )
        }
        .foregroundStyle(primary ? Theme.ink : Theme.fg)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(RoundedRectangle(cornerRadius: 5).fill(primary ? Theme.inverse : .clear))
        .clickRuns(CommandInvocation(name: command))
    }
}

/// Chips in rows: folders, files, PRs and decisions (a decision with a star); `added` ones tinted green.
struct FlowChips: View {
    let items: [String]
    let added: [String]
    var plus = true

    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(Array((items + added).enumerated()), id: \.offset) { index, item in
                let new = index >= items.count
                HStack(spacing: 5) {
                    Image(systemName: symbol(item)).font(.system(size: 10))
                    Text(item).font(Theme.mono(11)).lineLimit(1)
                }
                .padding(.horizontal, 8).frame(height: 24)
                .foregroundStyle(new ? Theme.done : Theme.fg2)
                .background(RoundedRectangle(cornerRadius: 4).fill(new ? Theme.done.opacity(0.14) : Theme.chip))
            }
            if plus {
                Text("+ context").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                    .padding(.horizontal, 8).frame(height: 24)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.keyCapBorder))
            }
        }
    }

    private func symbol(_ item: String) -> String {
        if item.hasPrefix("decision:") { return "star" }
        if item.hasPrefix("#") { return "arrow.triangle.branch" }
        return "folder"
    }
}
