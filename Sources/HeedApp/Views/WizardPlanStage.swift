import HeedCore
import SwiftUI

// Stage 1, Plan: the planner's chat on the left (questions with tappable answers, the inline Continue prompt at its
// foot),
// the plan on the right as items you can open, and the reviewers reading it at the bottom, one line each.

struct WizardPlanStage: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard

    var body: some View {
        let readiness = model.planReadiness(wizard)
        let lenses = (model.goals.qualities[wizard.goal]?.lenses ?? []).filter { $0.score != nil }
        let prompt = WizardPrompt.plan(
            readiness: readiness, busy: model.goals.wizard.busy[wizard.goal], lenses: lenses,
            open: wizard.plan.open == nil ? 0 : 1
        )
        HStack(alignment: .top, spacing: Theme.gap + 4) {
            PlannerPanel(goal: wizard.goal, header: {
                bars(lenses)
                Text("round \(max(wizard.plan.answers, 1))").font(Theme.mono(12)).foregroundStyle(Theme.fg3)
            }, feed: {
                if let handoff = SessionHandoff.read(from: model.goals.snapshot.docs[wizard.goal]) {
                    HandoffCard(handoff: handoff)
                }
                ForEach(Array(wizard.plan.turns.enumerated()), id: \.offset) { index, turn in
                    ChatTurnView(turn: turn, open: index == wizard.plan.turns.count - 1).id(index)
                }
            }, prompt: prompt, placeholder: "Tell the planner what to change…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .shotRegion(.wizardPlan)
            PlanPane(wizard: wizard)
                .frame(width: 500)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 6)
    }

    /// `✓ plan 7.6 ✓ tests 7.5`: the bars that have a score, met ones green.
    private func bars(_ lenses: [GoalScore.Lens]) -> some View {
        HStack(spacing: 12) {
            ForEach(lenses.sorted { $0.lens < $1.lens }, id: \.lens) { lens in
                HStack(spacing: 4) {
                    Image(systemName: lens.met ? "checkmark" : "minus").font(.system(size: 9, weight: .bold))
                    Text("\(lens.lens.title) \(GoalBarTable.number(lens.score ?? 0))").font(Theme.mono(12))
                }
                .foregroundStyle(lens.met ? Theme.done : Theme.block)
            }
        }
        .lineLimit(1)
        .shotRegion(.wizardMeters)
    }
}

// MARK: The plan

private struct PlanPane: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard

    var body: some View {
        let plan = wizard.plan.current
        let items = plan?.itemsOrSteps ?? []
        let scores = PlanScores.scores(
            plan ?? WizardPlan(title: ""), objections: model.planObjections(wizard.goal),
            reviewed: model.planReviewed(wizard.goal)
        )
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Plan").font(Theme.mono(14, weight: .bold)).foregroundStyle(Theme.fg)
                if !items.isEmpty {
                    Text(counts(plan, items)).font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                }
                Spacer(minLength: 8)
                ActionChip(
                    label: model.goals.wizard.raw ? "Back to the items" : "Read the full plan", symbol: "doc.text",
                    command: "wizard.raw", key: model.wizardKey("wizard.raw")
                )
            }
            .frame(height: 38)
            Theme.hairline.frame(height: 1)
            if model.goals.wizard.raw {
                RawPlan(plan: plan)
            } else if items.isEmpty {
                Text("The plan builds here as you answer.").font(Theme.mono(12.5)).foregroundStyle(Theme.fg3)
                    .padding(.top, 18)
                Spacer(minLength: 0)
            } else {
                ListScroll {
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            PlanItemRow(
                                item: item, number: index + 1, score: scores[item.id], items: items,
                                cursor: model.goals.wizard.row == index,
                                open: model.goals.wizard.expanded.contains(item.id)
                            )
                            if index < items.count - 1 { Theme.hairline.frame(height: 1) }
                        }
                    }
                    // Room for the cursor's ring at the edges, which the scroll would clip.
                    .padding(.horizontal, 3).padding(.vertical, 3)
                }
            }
            ReviewersSection(wizard: wizard, suggestions: plan?.reviewers ?? [])
                .padding(.top, 10)
        }
        .overlay(alignment: .bottomTrailing) {
            if let offered = model.goals.wizard.inviting {
                InvitePicker(offered: offered).padding(.bottom, 40)
            }
        }
    }

    private func counts(_ plan: WizardPlan?, _ items: [PlanItem]) -> String {
        let phases = plan?.phases.count ?? 0
        return "\(items.count) item\(items.count == 1 ? "" : "s")" + (phases > 0 ? " · \(phases) phases" : "")
    }
}

/// A button-like chip with a glyph, a label and its key: Read the full plan, Invite, Add a line.
struct ActionChip: View {
    let label: String
    let symbol: String
    let command: String
    var note: String?
    var key: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 11))
            Text(label).font(Theme.mono(12))
            if let note { Text("·  " + note).font(Theme.mono(11)).foregroundStyle(Theme.fg3) }
            KeyCap(text: key)
        }
        .foregroundStyle(Theme.fg2)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2))
        .fixedSize()
        .clickRuns(CommandInvocation(name: command))
        .axID("action-\(command)")
    }
}

/// One item: a line (its number, title, size, a dot where the planner is unsure, the summary, and its confidence ring),
/// which opens on a tap to what it is, what it waits for, what it touches, how it is tested and what the planner
/// doubts.
private struct PlanItemRow: View {
    @Environment(AppModel.self) private var model
    let item: PlanItem
    let number: Int
    let score: GoalScore?
    let items: [PlanItem]
    let cursor: Bool
    let open: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(Theme.mono(11)).foregroundStyle(Theme.fg4).frame(width: 14, alignment: .trailing)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(item.title).font(Theme.mono(13.5, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
                    if item
                        .isUnsure
                    { Circle().fill(Theme.block).frame(width: 6, height: 6).help("the planner is unsure")
                    }
                    if let size = item.size {
                        Text(size.rawValue).font(Theme.mono(10.5)).foregroundStyle(Theme.fg2)
                            .padding(.horizontal, 6).frame(height: 18)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.chip))
                    }
                    Spacer(minLength: 0)
                }
                if !item.summary.isEmpty {
                    Text(item.summary).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                        .lineLimit(open ? nil : 1).fixedSize(horizontal: false, vertical: open)
                }
                if open { details }
            }
            HStack(spacing: 7) {
                ConfidenceRing(score: score?.value, size: 20)
                Text(score.map { GoalBarTable.number($0.value) } ?? "–").font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                    .frame(width: 26, alignment: .leading)
            }
            .help(score?.basis ?? "not scored yet")
        }
        .padding(.horizontal, 10).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if open {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised.opacity(0.8))
            }
        }
        .heedFocusRing(cursor, radius: 10)
        .contentShape(Rectangle())
        .tap(radius: 10, hover: !open) {
            model.goals.wizard.row = number - 1
            model.perform(CommandInvocation(name: "wizard.expand"))
        }
        .axID("plan-item-\(number)")
    }

    private var details: some View {
        let waits = item.after.compactMap { id in items.firstIndex { $0.id == id }.map { String($0 + 1) } }
        return VStack(alignment: .leading, spacing: 4) {
            detail("after", waits.isEmpty ? "none" : waits.joined(separator: ", "))
            if !item.touches.isEmpty { detail("touches", item.touches.joined(separator: ", ")) }
            if !item.tests.isEmpty { detail("tests", item.tests.joined(separator: ", ")) }
            if let phase = item.phase { detail("phase", phase) }
            if let unsure = item.unsure { detail("unsure", unsure, tint: Theme.block) }
        }
        .padding(.top, 6)
    }

    private func detail(_ name: String, _ value: String, tint: Color = Theme.fg2) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(name).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).frame(width: 52, alignment: .leading)
            Text(value).font(Theme.mono(11.5)).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The plan as it is written, for reading in full.
private struct RawPlan: View {
    let plan: WizardPlan?

    var body: some View {
        ListScroll {
            Text(plan.map(PlanTalk.render) ?? "")
                .font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
        }
    }
}

// MARK: Reviewers

/// Reviewers at the foot: one line each (who, what it scored the plan, what it said), the ones the planner suggests and
/// you have not invited, and Invite (at most three).
private struct ReviewersSection: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    let suggestions: [PlanReviewerSuggestion]

    var body: some View {
        let invited = wizard.invited ?? []
        let lines = PlanReviewerLine.lines(
            invited: invited, suggestions: suggestions, reviewers: model.goals.qualities[wizard.goal]?.reviewers ?? []
        )
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text("Reviewers").font(Theme.mono(13, weight: .bold)).foregroundStyle(Theme.fg)
                Spacer(minLength: 8)
                if PlanReviewerLine.canInvite(invited) {
                    ActionChip(
                        label: "Invite", symbol: "plus", command: "wizard.invite", note: "3 max",
                        key: model.wizardKey("wizard.invite")
                    )
                }
            }
            .frame(height: 34)
            ForEach(lines) { line in
                ReviewerLineView(line: line, goal: wizard.goal)
            }
        }
        .padding(.top, 8)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
    }
}

private struct ReviewerLineView: View {
    @Environment(AppModel.self) private var model
    let line: PlanReviewerLine
    let goal: String

    var body: some View {
        HStack(spacing: 12) {
            if line.reading {
                WorkingGlyphView(size: 11).frame(width: 20)
            } else {
                ConfidenceRing(score: line.score, size: 20)
            }
            Text(line.kind.title.replacingOccurrences(of: " reviewer", with: ""))
                .font(Theme.mono(12.5, weight: .semibold)).foregroundStyle(line.invited ? Theme.fg : Theme.fg3)
                .frame(width: 118, alignment: .leading).lineLimit(1)
            Text(line.score.map { GoalBarTable.number($0) } ?? "").font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                .frame(width: 28, alignment: .leading)
            Text(line.text).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !line.invited, PlanReviewerLine.canInvite(model.goals.wizard.current?.invited ?? []) {
                Text("Invite").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairline2))
                    .clickRuns(CommandInvocation(name: "wizard.invite", arguments: [line.kind.rawValue]))
            }
        }
        .frame(height: 30)
        .axID("reviewer-\(line.kind.rawValue)")
    }
}

/// The Invite picker: the reviewers it offers, the planner's suggestions first.
private struct InvitePicker: View {
    @Environment(AppModel.self) private var model
    let offered: [ReviewerKind]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SectionHeader(title: "Invite").padding(.bottom, 6)
            ForEach(Array(offered.enumerated()), id: \.element) { index, kind in
                HStack(spacing: 10) {
                    Text(kind.title).font(Theme.mono(12.5, weight: .medium)).foregroundStyle(Theme.fg)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .heedSelected(index == model.goals.wizard.inviteRow, radius: 6)
                .contentShape(Rectangle())
                .tap {
                    model.goals.wizard.inviteRow = index
                    model.perform(CommandInvocation(name: "wizard.invite.pick"))
                }
            }
        }
        .padding(12)
        .frame(width: 250)
        .island(radius: 12)
        .shadow(color: Theme.shadow(0.4), radius: 12, y: 4)
    }
}
