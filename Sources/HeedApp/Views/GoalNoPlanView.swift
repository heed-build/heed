import HeedCore
import SwiftUI

// MARK: No plan

/// A goal with no swarm and no plan yet. It is planned in the wizard, which this opens (its own pages are the
/// wizard's).
/// The page says the one next step and what it does; what the goal could have (work on it, item sources, a GitHub
/// mirror) is a compact line each until it has content, and only then a panel. Beside it, on a wide window, what
/// GOAL.md says, so the page reads as the goal and the space is its own. An archived goal offers bringing it back or
/// deleting it instead of a plan.
struct NoPlanView: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        ListScroll {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 56) {
                    main.frame(maxWidth: 540, alignment: .leading)
                    NoPlanDoc(goal: goal).frame(width: 340, alignment: .leading)
                }
                .frame(minWidth: 940)
                main.frame(maxWidth: 620, alignment: .leading)
            }
            .padding(.horizontal, 28).padding(.top, 36).padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .shotRegion(.goalsOverview)
    }

    private var main: some View {
        let archived = goal.status == .archived
        let overview = model.goalOverview(goal)
        let sources = model.goals.snapshot.sources(of: goal.id)
        let hasSources = !sources.sources.isEmpty || sources.proposal != nil
        return VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(goal.title).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                Text(archived ? "Archived \(Clock.relative(goal.updatedAt))" :
                    "No plan yet · started \(Clock.relative(goal.createdAt))")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            if archived { ArchivedStep(goal: goal) } else { PlanStep(goal: goal) }
            VStack(alignment: .leading, spacing: 0) {
                if overview.rows.isEmpty {
                    GoalLine(
                        title: "On this goal", hint: "Nothing attached yet", action: "Find work",
                        command: "goal.unassigned", help: "Sessions, chats and PRs heed has not placed on a goal"
                    )
                }
                if !hasSources {
                    GoalLine(
                        title: "Sources", hint: "Items from GitHub PRs or issues", action: "Add a source",
                        command: "goal.source.add"
                    )
                }
                if goal.tracker?.repo == nil {
                    GoalLine(
                        title: "On GitHub", hint: "Not mirrored", action: "Mirror it", command: "goal.mirror",
                        help: "Follow the goal as a GitHub issue, with a sub-issue per item"
                    )
                }
            }
            if !overview.rows.isEmpty { OnTheGoal(rows: overview.rows).fixedSize(horizontal: false, vertical: true) }
            if hasSources {
                GoalSourcesPanel(goal: goal).fixedSize(horizontal: false, vertical: true).shotRegion(.goalSources)
            }
            if goal.tracker?.repo != nil {
                GoalMirrorPanel(goal: goal).fixedSize(horizontal: false, vertical: true).shotRegion(.goalMirror)
            }
        }
    }
}

/// The next step for a goal with no plan: what planning does, and the one button that starts it.
private struct PlanStep: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Next: plan it").font(Theme.ui(15, weight: .semibold)).foregroundStyle(Theme.fg)
                Text(
                    "Planning is a short talk with the planner. It asks what done looks like, then splits \(goal.title) "
                        + "into parts you can check. Nothing starts until you press Go; then the lead takes over."
                )
                .font(Theme.prose(13)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                StepButton(label: "Plan it", command: "goal.wizard", arguments: [goal.id], primary: true)
                StepButton(label: "Edit GOAL.md", command: "goal.edit")
                Spacer(minLength: 0)
                KeyHint("goal.wizard", scope: model.goals.scope, label: "plan it", color: Theme.fg3)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedCard()
        .axID("goal-plan-step")
    }
}

/// An archived goal's step: bring it back, or delete it for good (the second step, with a dialog that names what goes).
private struct ArchivedStep: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("This goal is archived").font(Theme.ui(15, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("It stays in the list under Archived and nothing on it changes. Bring it back to carry on, or "
                    + "delete it for good: whatever was on it stays as unassigned work.")
                    .font(Theme.prose(13)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                StepButton(label: "Bring it back", command: "goal.archive", primary: true)
                StepButton(label: "Delete for good…", command: "goal.delete", destructive: true)
                Spacer(minLength: 0)
                KeyHint("goal.delete", scope: model.goals.scope, label: "delete", color: Theme.fg3)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedCard()
        .axID("goal-archived-step")
    }
}

/// A 30 pt button on a step card: the 13 pt medium, radius 8 look of the rail's icon buttons. One primary per card
/// carries the border and fill; the rest are quiet.
private struct StepButton: View {
    @Environment(AppModel.self) private var model
    let label: String
    let command: String
    var arguments: [String] = []
    var primary = false
    var destructive = false

    var body: some View {
        Text(label).font(Theme.ui(13, weight: .medium))
            .foregroundStyle(primary ? Theme.primaryText : destructive ? Theme.err : Theme.fg2)
            .padding(.horizontal, 14).frame(height: 30)
            .background { if primary { PrimaryFill(radius: 8) } }
            .contentShape(Rectangle())
            .tap(radius: 8, hover: !primary) { model.perform(CommandInvocation(name: command, arguments: arguments)) }
            .help(Commands.spec(command)?.summary ?? label)
    }
}

/// What a goal could have and has not yet, in one line: the title, one line of hint and the action. It takes a panel's
/// place once there is something to put in it.
private struct GoalLine: View {
    @Environment(AppModel.self) private var model
    let title: String
    let hint: String
    let action: String
    let command: String
    var help: String?

    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg)
                .frame(width: 104, alignment: .leading)
            Text(hint).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            Spacer(minLength: 8)
            Text(action).font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg2)
                .padding(.horizontal, 10).frame(height: 28)
                .contentShape(Rectangle())
                .tap(radius: 8) { model.perform(CommandInvocation(name: command)) }
        }
        .frame(height: 44)
        .overlay(alignment: .bottom) { Theme.hairline2.frame(height: 1) }
        .help(help ?? hint)
    }
}

/// What GOAL.md says: the statement, what it is not, and when it is done. On the canvas, in a column that reads.
private struct NoPlanDoc: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        let doc = model.goals.snapshot.docs[goal.id]
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("GOAL.md").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("v\(goal.version)").font(Theme.mono(11.5)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 8)
                Text("Open").font(Theme.ui(12.5, weight: .medium)).foregroundStyle(Theme.fg2)
                    .padding(.horizontal, 8).frame(height: 24)
                    .contentShape(Rectangle())
                    .tap(radius: 8) { model.perform(CommandInvocation(name: "goal.doc")) }
            }
            if let doc, !doc.goal.isEmpty || !doc.doneWhen.isEmpty {
                if !doc.goal.isEmpty {
                    Text(doc.goal).font(Theme.prose(13)).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !doc.doneWhen.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Done when").font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg3)
                        ForEach(Array(doc.doneWhen.enumerated()), id: \.offset) { _, criterion in
                            HStack(alignment: .firstTextBaseline, spacing: 9) {
                                Image(systemName: criterion.met ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 11)).foregroundStyle(criterion.met ? Theme.done : Theme.fg4)
                                Text(criterion.text).font(Theme.ui(12.5))
                                    .foregroundStyle(criterion.met ? Theme.fg3 : Theme.fg2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                if !(doc.notTheGoal.isEmpty) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Not the goal").font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg3)
                        ForEach(doc.notTheGoal, id: \.self) { line in
                            Text(line).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                Text("It says nothing yet. Planning asks what done looks like and writes it here.")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 4)
        .overlay(alignment: .leading) { Theme.hairline2.frame(width: 1).offset(x: -28) }
    }
}
