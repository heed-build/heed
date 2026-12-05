import HeedCore
import SwiftUI

/// One part of a pane bar's breadcrumb; a click runs `runs` when it has one.
struct PaneCrumb {
    var text: String
    var runs: CommandInvocation?

    init(_ text: String, runs: CommandInvocation? = nil) {
        self.text = text
        self.runs = runs
    }
}

/// A breadcrumb, `Goals › title › pane`: the parts with a command are clickable, the last is where you are.
struct CrumbLine: View {
    let crumb: [PaneCrumb]

    var body: some View {
        HStack(spacing: 7) {
            ForEach(Array(crumb.enumerated()), id: \.offset) { index, part in
                if index > 0 { Text("›").foregroundStyle(Theme.fg3) }
                let last = index == crumb.count - 1
                Text(part.text)
                    .foregroundStyle(last ? Theme.fg : Theme.fg2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .clickRuns(last ? nil : part.runs)
            }
        }
        .font(Theme.ui(13, weight: .medium))
    }
}

/// Insights' left navigation rail: a row per view with its glyph, its key (HINT shows it) and how much is in it. The
/// title bar already says Insights, so there is no breadcrumb; a collapsed rail is its glyphs with a dot where
/// something is counted.
struct InsightsRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let pane = model.view.rawValue
        let tabs = HistoryPaneTabs.tabs(
            counts: .init(
                sessions: model.history.count, ledger: model.ledger.entries.count,
                open: model.mindmap.shown.roots.reduce(0) { $0 + model.mindmap.shown.stillOpen(under: $1.id).count },
                audit: model.audit.weekCount()
            )
        )
        CollapsibleRail(id: "insights", title: HistoryPaneTabs.area) {
            ForEach(tabs) { tab in
                // Every view has its key (shown in HINT); a view's key again comes back to the dashboard.
                RailRow(
                    title: tab.title, glyph: tab.glyph, count: tab.count, key: model.keyText(
                        for: tab.command,
                        in: pane
                    ),
                    selected: pane == tab.pane, help: Commands.spec(tab.command)?.summary, axName: tab.pane
                ) { model.showHistoryPane(tab.pane, command: tab.command) }
                    .axID("pane-tab-\(tab.pane)")
            }
        }
        .shotRegion(.historyPaneTabs)
    }
}

/// Every Insights view: the rail on the left, the page beside it. The dashboard draws its own wells on the canvas; the
/// others are one section.
struct InsightsPage<Content: View>: View {
    @Environment(AppModel.self) private var model
    let sectioned: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: Theme.gap) {
            InsightsRail().shotRegion(.historyPaneBar)
            VStack(spacing: Theme.gap) {
                if model.view == .telemetry {
                    HStack { Spacer(minLength: 0); TelemetryReceiverPill() }.padding(.horizontal, 6)
                }
                if sectioned {
                    content().section()
                } else {
                    content()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
