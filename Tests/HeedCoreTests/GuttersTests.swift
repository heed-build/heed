import Foundation
@testable import HeedCore
import Testing

/// The window's gutters: every island is the same distance from its neighbours, the window's edges and the top bar's
/// switcher. The numbers are pure; the source guards read the app target (it cannot be linked here).
struct GuttersTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theSwitcherIsAGapFromTheTopAndAGapFromTheFirstIsland() {
        #expect(Gutters.aboveSwitcher == Gutters.gap)
        #expect(Gutters.belowSwitcher == Gutters.gap)
        #expect(Gutters.barHeight == Gutters.switcherHeight + 2 * Gutters.gap)
        #expect(TitleBarGeometry.barHeight == Gutters.barHeight)
    }

    @Test func theFootIsTwelveThirtyTwoTwelveAndTheStripHasNoSurface() throws {
        #expect(Gutters.footHeight == 56)
        #expect(Gutters.islandsToStrip == 12 && Gutters.stripHeight == 32 && Gutters.stripToBottom == 12)
        let bar = try source("Sources/HeedApp/Views/MainWindow.swift")
        let start = try #require(bar.range(of: "struct StatusBar: View"))
        let end = try #require(bar.range(of: "/// What you are looking at: the session"))
        let body = String(bar[start.lowerBound ..< end.lowerBound])
        #expect(body.contains(".frame(height: CGFloat(Gutters.stripHeight))"))
        #expect(!body.contains(".island("), "the status strip is plain text on the canvas")
        let settings = try source("Sources/HeedApp/Views/Settings/SettingsRowKeys.swift")
        let from = try #require(settings.range(of: "struct SettingsStatusBar"))
        #expect(!settings[from.lowerBound...].contains(".island("))
    }

    @Test func theThemeGapIsTheGutter() throws {
        #expect(try source("Sources/HeedApp/Theme/Theme.swift").contains("static let gap = CGFloat(Gutters.gap)"))
    }

    @Test func theWindowAddsNoSpacingOfItsOwnBetweenTheBarAndTheIslands() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        // The bar holds the gap under the switcher, so the stack around it has none, and the islands' stack has one.
        #expect(window.contains("VStack(spacing: 0) {\n            titleArea(layout: layout)"))
        #expect(window.contains("TitleBar().shotRegion(.titleBar)"))
        #expect(window.contains("VStack(spacing: Theme.gap) {\n                if model.tutor"))
        // The strip's foot gutter, or one gap where the strip is hidden (the narrow rungs).
        #expect(window
            .contains(
                ".padding(.horizontal, Theme.gap)\n        .padding(.bottom, stripShown ? CGFloat(Gutters.stripToBottom) : Theme.gap)"
            ))
    }

    @Test func aPageDoesNotAddAnInsetBesideItsIslandsOnTopOfTheGutter() throws {
        // The dashboard's wells sit inside the Insights island, a CalmSpace step in from its edge on every side (not
        // the
        // gutter's); the goal page's cards add no horizontal padding of their own.
        let dashboard = try source("Sources/HeedApp/Views/DashboardView.swift")
        #expect(!dashboard.contains(".padding(Theme.gap)"))
        #expect(dashboard.contains(".padding(CalmSpace.xl)"))
        let goal = try source("Sources/HeedApp/Views/GoalRunningView.swift")
        #expect(!goal.contains(".padding(.horizontal, 20).padding(.top, 6)"))
    }
}
