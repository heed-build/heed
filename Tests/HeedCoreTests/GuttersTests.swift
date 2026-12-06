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

    @Test func theThemeGapIsTheGutter() throws {
        #expect(try source("Sources/HeedApp/Theme/Theme.swift").contains("static let gap = CGFloat(Gutters.gap)"))
    }

    @Test func theWindowAddsNoSpacingOfItsOwnBetweenTheBarAndTheIslands() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        // The bar holds the gap under the switcher, so the stack around it has none, and the islands' stack has one.
        #expect(window.contains("VStack(spacing: 0) {\n            TitleBar()"))
        #expect(window.contains("VStack(spacing: Theme.gap) {\n                if model.tutor"))
        #expect(window.contains(".padding(.horizontal, Theme.gap)\n        .padding(.bottom, Theme.gap)"))
        #expect(window.contains(".frame(height: Gutters.switcherHeight)"))
    }

    @Test func aPageDoesNotAddAnInsetBesideItsIslandsOnTopOfTheGutter() throws {
        // The dashboard's wells and the goal page's cards sit in the page's gutter: no horizontal padding of their own.
        let dashboard = try source("Sources/HeedApp/Views/DashboardView.swift")
        #expect(!dashboard.contains(".padding(Theme.gap)"))
        #expect(dashboard.contains(".padding(.vertical, Theme.gap)"))
        let goal = try source("Sources/HeedApp/Views/GoalRunningView.swift")
        #expect(!goal.contains(".padding(.horizontal, 20).padding(.top, 6)"))
    }
}
