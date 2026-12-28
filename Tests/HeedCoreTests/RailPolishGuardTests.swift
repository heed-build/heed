import Foundation
@testable import HeedCore
import Testing

/// The collapsed rails and ⌃Tab. The app target cannot be linked here, so the source guards read it.
struct RailPolishGuardTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theCollapsedSessionsRailHasNoJumpNumbersAndIsInCreationOrder() throws {
        let rail = try source("Sources/HeedApp/Views/CollapsedSessionRailViews.swift")
        #expect(!rail.contains("lineNumber"), "no relative numbers")
        #expect(!rail.contains("pinIndex"), "no pin numbers either")
        #expect(rail.contains("model.railSessions") && !rail.contains("recentSessions"), "the order is creation order")
        #expect(!rail.contains("list.ordered"), "not the sidebar's own order")
        #expect(rail.contains("CollapsedSessionRail.visible"), "the overflow is the tested one")
        #expect(rail.contains("shortID"), "the two-letter id is on the tile")
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        #expect(!sidebar.contains("struct SessionRail"), "one definition of the collapsed rail")
    }

    @Test func aTileAndAGlyphOpenTheirFlyoutOnHoverAndAClickStillActs() throws {
        let rail = try source("Sources/HeedApp/Views/CollapsedSessionRailViews.swift")
        #expect(rail.contains(".onHover { model.hoverSessionTile(session.id, inside: $0) }"))
        #expect(rail.contains(".tap(hover: false) { model.clickSession(session.id) }"), "a click still selects")
        let strip = try source("Sources/HeedApp/Views/InspectorStrip.swift")
        #expect(strip.contains("model.narrowRail.hover.enterGlyph"))
        #expect(strip.contains("model.narrowRail.hover.leaveGlyph"))
        let flyouts = try source("Sources/HeedApp/Views/NarrowRailViews.swift")
        #expect(flyouts.contains("model.narrowRail.hover.enterFlyout()"), "moving into the flyout keeps it open")
        // The drawer's handle is a click and a drag: it has no hover opening.
        let drawer = try #require(flyouts.range(of: "struct NarrowDrawer"))
        #expect(!flyouts[drawer.lowerBound...].contains(".onHover"))
    }

    @Test func aFlyoutNeverResizesTheTerminal() throws {
        let flyouts = try source("Sources/HeedApp/Views/NarrowRailViews.swift")
        let layer = try #require(flyouts.range(of: "struct RailFlyoutLayer"))
        let end = try #require(flyouts.range(of: "struct RailFlyout: View"))
        let text = flyouts[layer.lowerBound ..< end.lowerBound]
        #expect(!text.contains(".frame(width") || !text.contains("Spacer"), "an overlay, not a column")
        let session = try source("Sources/HeedApp/Views/CollapsedSessionRailViews.swift")
        #expect(session.contains("struct SessionRailFlyoutLayer"))
        #expect(!session.contains("Color.clear.frame(width"), "no space is reserved for it")
    }

    @Test func controlTabIsBoundInNormalAndInInsertToTheRecencyCommands() throws {
        for table in [DefaultKeys.normal, DefaultKeys.insert] {
            let keys = Dictionary(table.map { ($0.0, $0.1) }, uniquingKeysWith: { first, _ in first })
            #expect(keys["<C-Tab>"] == "session.mru.next")
            #expect(keys["<C-S-Tab>"] == "session.mru.prev")
        }
        #expect(Commands.spec("session.mru.next") != nil && Commands.spec("session.mru.prev") != nil)
        let strokes = try KeyNotation.parse("<C-Tab>")
        #expect(strokes == [KeyStroke("Tab", .control)])
        #expect(strokes[0].glyph == "⌃⇥")
        #expect(try KeyNotation.parse("<C-S-Tab>") == [KeyStroke("Tab", [.control, .shift])])
    }

    @Test func theRouterReadsControlBeingLetGoOfWithoutAPermission() throws {
        let router = try source("Sources/HeedApp/Keys/KeyRouter.swift")
        #expect(router.contains("matching: .flagsChanged"), "an own-app event monitor")
        #expect(router.contains("commitRecencyCycle"))
        #expect(!router.contains("CGEventTap"), "no event tap: that asks for Accessibility")
        #expect(!router.contains("addGlobalMonitor"), "no global monitor: that asks for Accessibility")
    }

    @Test func theMenuHasTheTwoSessionWalks() {
        let window = MenuBar.menus(MenuBar.Facts()).first { $0.title == "Window" }
        let names = window?.items.map(\.command.name) ?? []
        #expect(names.contains("session.mru.next") && names.contains("session.mru.prev"))
    }
}
