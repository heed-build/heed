import HeedCore
import SwiftUI

// Stage 2, Done when: the planner's chat on the left (what it thinks must be true when this is done; say what to
// change), the lines on the right with how each is checked, what is not the goal, and the quality bars the lines set.

struct WizardDoneStage: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard

    var body: some View {
        let draft = wizard.criteria
        let bars = model.doneBars(wizard)
        let prompt = WizardPrompt.doneWhen(
            draft: draft, busy: model.goals.wizard.busy[wizard.goal], bars: bars.count
        )
        HStack(alignment: .top, spacing: Theme.gap + 4) {
            PlannerPanel(goal: wizard.goal, header: {
                Text("done when · \(draft.criteria.count) line\(draft.criteria.count == 1 ? "" : "s")")
                    .font(Theme.mono(12)).foregroundStyle(Theme.fg3)
            }, feed: {
                ForEach(Array((wizard.doneTurns ?? []).enumerated()), id: \.offset) { index, turn in
                    ChatTurnView(turn: turn, open: index == (wizard.doneTurns?.count ?? 1) - 1)
                }
            }, prompt: prompt, placeholder: "Say what done looks like…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .shotRegion(.wizardDone)
            VStack(alignment: .leading, spacing: 0) {
                DoneLines(wizard: wizard)
                Spacer(minLength: 12)
                DoneBarsView(bars: bars)
            }
            .frame(width: 500)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 6)
    }
}

// MARK: The lines

private struct DoneLines: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard

    var body: some View {
        let draft = wizard.criteria
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Done when").font(Theme.mono(14, weight: .bold)).foregroundStyle(Theme.fg)
                Text("\(draft.criteria.count)").font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 8)
                ActionChip(
                    label: "Add a line", symbol: "plus", command: "wizard.add",
                    key: model.wizardKey("wizard.add")
                )
            }
            .frame(height: 38)
            Theme.hairline.frame(height: 1)
            ListScroll {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(draft.criteria.enumerated()), id: \.offset) { index, line in
                        LineRow(wizard: wizard, line: line, row: index)
                        Theme.hairline.frame(height: 1)
                    }
                    if let typing = model.goals.wizard.typing, typing.kind == .addLine {
                        TypingLine(text: typing.text, placeholder: "A line that must be true…")
                    }
                    if !draft.notTheGoal.isEmpty {
                        HStack(spacing: 8) {
                            Text("Not the goal").font(Theme.mono(13, weight: .bold)).foregroundStyle(Theme.fg)
                            Text("\(draft.notTheGoal.count)").font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                        }
                        .padding(.top, 16).padding(.bottom, 6)
                        ForEach(draft.notTheGoal, id: \.self) { item in
                            Text("· " + item).font(Theme.ui(13.5)).foregroundStyle(Theme.fg2).padding(.vertical, 2)
                        }
                    }
                }
            }
        }
    }
}

/// A line: an empty box (it is not met yet), the line, and how it is checked; under the one at the cursor, what
/// replaces it when nothing can check it as written.
private struct LineRow: View {
    @Environment(AppModel.self) private var model
    let wizard: GoalWizard
    let line: DoneCriterion
    let row: Int

    var body: some View {
        let cursor = model.goals.wizard.row == row
        let editing = cursor && model.goals.wizard.typing?.kind == .editLine
        let options = cursor && line.check.kind == .none ? (wizard.criteria.replacements(for: row) ?? []) : []
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.fg3, lineWidth: 1.5)
                    .frame(width: 18, height: 18).padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    if editing, let typing = model.goals.wizard.typing {
                        TypingText(text: typing.text)
                    } else {
                        Text(line.text).font(Theme.ui(14.5)).foregroundStyle(Theme.fg)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(CheckedBy.text(line.check)).font(Theme.mono(11.5))
                        .foregroundStyle(line.check.kind == .none ? Theme.err : Theme.fg3)
                }
                Spacer(minLength: 0)
            }
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                HStack(spacing: 10) {
                    Text("\(index + 1)").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                    Text(option).font(Theme.mono(12)).foregroundStyle(Theme.fg).lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).frame(minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(index == model.goals.wizard.pick ? Theme.done.opacity(0.10) : Theme.raised.opacity(0.6)))
                .contentShape(Rectangle())
                .tap { model.perform(CommandInvocation(name: "wizard.pick", arguments: [String(index + 1)])) }
                .padding(.leading, 32)
            }
            if cursor, line.check.kind == .none {
                Text("Define it with an agent").font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                    .padding(.leading, 32).clickRuns(CommandInvocation(name: "wizard.define"))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if cursor { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised.opacity(0.8)) }
        }
        .heedFocusRing(cursor && model.goals.wizard.typing != nil, radius: 10)
        .contentShape(Rectangle())
        .tap(radius: 10, hover: !cursor) {
            model.goals.wizard.row = row
            model.goals.wizard.pick = 0
        }
        .axID("done-line-\(row + 1)")
    }
}

/// A line being typed: its text, and the caret.
private struct TypingText: View {
    let text: String

    var body: some View {
        HStack(spacing: 0) {
            Text(text).font(Theme.ui(14.5)).foregroundStyle(Theme.fg)
            Rectangle().fill(Theme.done).frame(width: 7, height: 17)
        }
    }
}

private struct TypingLine: View {
    let text: String
    let placeholder: String

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.fg3, lineWidth: 1.5)
                .frame(width: 18, height: 18)
            if text.isEmpty {
                Text(placeholder).font(Theme.ui(14.5)).foregroundStyle(Theme.fieldPlaceholder)
            } else {
                TypingText(text: text)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 11)
        .heedFocusRing(true, radius: 10)
    }
}

// MARK: The bars

/// The quality bars the lines set, flat: the lens, its track with the bar marked, and the number.
private struct DoneBarsView: View {
    let bars: [DoneBar]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("Quality bars").font(Theme.mono(13, weight: .bold)).foregroundStyle(Theme.fg)
                Text("set from the lines above").font(Theme.mono(12)).foregroundStyle(Theme.fg3)
            }
            .padding(.top, 10)
            ForEach(bars) { bar in
                HStack(spacing: 14) {
                    Text(bar.lens.title).font(Theme.mono(12.5)).foregroundStyle(Theme.fg2)
                        .frame(width: 96, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.chip).frame(height: 4)
                            Capsule().fill(Theme.fg3.opacity(0.5)).frame(
                                width: geometry.size.width * bar.bar / 10,
                                height: 4
                            )
                            Circle().fill(Theme.fg).frame(width: 12, height: 12)
                                .offset(x: max(geometry.size.width * bar.bar / 10 - 6, 0))
                        }
                        .frame(maxHeight: .infinity)
                    }
                    .frame(height: 16)
                    Text(GoalBarTable.number(bar.bar)).font(Theme.mono(12.5)).foregroundStyle(Theme.fg)
                        .frame(width: 30, alignment: .trailing)
                }
                .frame(height: 26)
            }
        }
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        .axID("quality-bars")
    }
}

/// One bar: its lens and where it is set.
struct DoneBar: Hashable, Identifiable {
    var lens: GoalLens
    var bar: Double
    var id: GoalLens { lens }
}

extension AppModel {
    /// A key of the wizard's stage that shows, as bound.
    func wizardKey(_ command: String) -> String {
        keyText(for: command, in: goals.wizard.scope ?? "wizardplan")
    }

    /// The bars the done-when sets: the goal's own (profile and pins) when heed has worked them out, else what an
    /// ordinary internal goal needs; the lenses of the plan, the tests, the docs and the code first.
    func doneBars(_ wizard: GoalWizard) -> [DoneBar] {
        let bars: [GoalLens: Double] = if let quality = goals.qualities[wizard.goal], !quality.lenses.isEmpty {
            Dictionary(quality.lenses.map { ($0.lens, $0.bar) }) { first, _ in first }
        } else {
            (goalProfile(wizard.goal) ?? .unknown).bars(config.goals.bars)
        }
        return bars.map { DoneBar(lens: $0.key, bar: $0.value) }.sorted { $0.lens < $1.lens }
    }
}
