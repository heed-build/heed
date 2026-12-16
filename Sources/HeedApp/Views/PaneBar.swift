import HeedCore
import SwiftUI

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
        .bare()
        .subtitle(model.view == .dashboard ? "last \(DashboardText.range(model.dashboard.range))" : "")
        // The page you are on, not the keyboard's cursor: sunken, as the other rails.
        .environment(\.listFocused, false)
        .shotRegion(.historyPaneTabs)
    }
}

/// Every Insights view: the bare rail on the canvas, and the page in one island beside it. The dashboard draws its
/// figures and charts in wells inside it.
struct InsightsPage<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: Theme.gap) {
            InsightsRail().shotRegion(.historyPaneBar)
            // The rail is bare on the canvas; ONE island holds the page (design round 2, `island-insights-3`). The
            // pages' own islands draw nothing inside it, so a list page is its rows and detail split by hairlines.
            VStack(spacing: Theme.gap) {
                if model.view == .telemetry {
                    HStack { Spacer(minLength: 0); TelemetryReceiverPill() }.padding(.horizontal, 6)
                }
                content()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.insideIsland, true)
            .island()
        }
    }
}
