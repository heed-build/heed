import HeedCore
import SwiftUI

// MARK: The pane bar

/// Above GOAL.md, Personas, Evaluations and Unassigned: the goal's title, which of them this is, and the way back to
/// the
/// goal's page. The running goal's own header (Lead, Board, Plan) is `GoalRunningView`'s; there is no tab strip.
struct GoalPaneBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let goals = model.goals
        let pane = goals.pane
        let name = switch pane {
        case .unassigned: "Unassigned"
        case .doc: "GOAL.md"
        case .personas: "Personas"
        case .evaluations: "Evaluations"
        case .overview: ""
        }
        ObjectHeader(
            title: pane == .unassigned ? "Unassigned" : goals.selected?.title ?? "Goals",
            version: pane == .unassigned ? nil : name,
            versionHelp: nil,
            trailing: {
                KeyHint(
                    "goal.overview",
                    scope: goals.scope,
                    label: pane == .unassigned ? "back to the goals" : "the goal's page",
                    color: Theme.fg2
                )
            }
        )
        .shotRegion(.goalPaneTabs)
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
