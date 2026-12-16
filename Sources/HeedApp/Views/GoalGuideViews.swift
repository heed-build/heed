import HeedCore
import SwiftUI

// MARK: The pane header

/// Over GOAL.md, Personas, Evaluations and Unassigned, as the running goal's header is built: the goal's pages as one
/// button group on the first row (the current one lifted, which is also the way back to the goal's page), the title
/// 20 pt below it. No pane bar, no breadcrumb, no tag naming the pane.
struct GoalPaneHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let goals = model.goals
        let pane = goals.pane
        VStack(alignment: .leading, spacing: 10) {
            SegmentedTabs(
                items: items(pane), selection: pane == .overview ? nil : pane.rawValue,
                select: { id in
                    if let command = Self.commands[id] { model.perform(CommandInvocation(name: command)) }
                }
            )
            Text(pane == .unassigned ? "Unassigned" : goals.selected?.title ?? "Goals")
                .font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .shotRegion(.goalPaneTabs)
    }

    /// What each button opens: the pane's own command, and `goal.overview` for the way back.
    static let commands = [
        "overview": "goal.overview", "doc": "goal.doc", "personas": "goal.personas", "evaluations": "goal.evaluations",
        "unassigned": "goal.unassigned",
    ]

    private func items(_ pane: GoalsBrowser.Pane) -> [ButtonGroupItem] {
        let scope = model.goals.scope
        func item(_ id: String, _ title: String, _ command: String) -> ButtonGroupItem {
            ButtonGroupItem(
                id: id, title: title, key: model.keyText(for: command, in: scope), help: Commands.spec(command)?.summary
            )
        }
        if pane == .unassigned {
            return [item("overview", "Goals", "goal.overview"), item("unassigned", "Unassigned", "goal.unassigned")]
        }
        return [
            item("overview", "Goal", "goal.overview"), item("doc", "GOAL.md", "goal.doc"),
            item("personas", "Personas", "goal.personas"), item("evaluations", "Evaluations", "goal.evaluations"),
        ]
    }
}

/// How serious an objection or a friction is: high, med, low.
struct SeverityTag: View {
    let severity: Severity
    var quiet = false

    var body: some View {
        Text(severity.label).font(Theme.mono(10.5, weight: .semibold))
            .foregroundStyle(quiet ? Theme.fg3 : tint)
            .frame(width: 46)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill((quiet ? Theme.fg3 : tint).opacity(0.14)))
    }

    private var tint: Color {
        switch severity {
        case .high: Theme.err
        case .med: Theme.block
        case .low: Theme.fg2
        }
    }
}
