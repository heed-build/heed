import Foundation
import Testing

/// The right rail is islands on the canvas, and a popover's notch is part of its outline. The app target cannot be
/// linked here, so these read its source, as `HoverAffordanceGuardTests` does.
struct RailIslandsGuardTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func thePullCardsAreIslandsNotAWellOfCards() throws {
        let inspector = try source("Sources/HeedApp/Views/Inspector.swift")
        let block = try #require(inspector.range(of: "private func pullsBlock"))
        let next = try #require(inspector.range(
            of: "/// A session with many tracked PRs",
            range: block.upperBound ..< inspector.endIndex
        ))
        #expect(!inspector[block.lowerBound ..< next.lowerBound].contains("sunkenWell"))
        let triaged = try #require(inspector.range(of: "private func triaged"))
        let rest = inspector[triaged.lowerBound...].prefix(1400)
        #expect(!rest.contains("sunkenWell"))
        #expect(rest.contains("mergedLabel"))
        // The header says what needs you, never the merged count: that is only on the fold.
        #expect(!inspector.contains("\\(pulls.count) tracked"))
    }

    @Test func theSessionsDockIsTheSharedActionsDockAndChipsNeedSomethingToCount() throws {
        let inspector = try source("Sources/HeedApp/Views/Inspector.swift")
        #expect(inspector.contains("SessionsDock(session: session)"))
        #expect(!inspector.contains("struct RailDock") && !inspector.contains("HelpersCard("))
        #expect(inspector.contains("RailSummaryCard(session: session)"))
        let dock = try source("Sources/HeedApp/Views/SessionsDock.swift")
        #expect(dock.contains("ActionsDock("))
        // A chip is drawn from the counts, so none is drawn for nothing; its list and the button read the same sets.
        #expect(dock.contains("SessionDock.chips(ports: ports.count, looseEnds: ends.count)"))
        #expect(dock.contains("model.sideHelper.looseEnds[session.id]"))
        #expect(dock.contains("SessionDock.actions(parked: session.parked, looseEnds: ends.count"))
        // Ports are the session's own listeners, and Open is the Ports popover's open.
        #expect(dock.contains("model.railPorts") && dock.contains("model.open(port: port)"))
        // Nothing is open to start with.
        #expect(dock.contains("private var open: Section?") && dock.contains("model.sideHelper.dockOpen"))
        #expect(!dock.contains("dockOpen = \""))
    }

    @Test func everyRailPopoverDrawsItsNotchWithThePopoverBox() throws {
        let views = try source("Sources/HeedApp/Views/RailViews.swift")
        #expect(views.components(separatedBy: ".popoverBox(").count - 1 == 3)
        // No popover draws its own box: the outline and the notch come from one place.
        #expect(!views.contains(".shadow(color: Theme.shadow(0.45), radius: 18)"))
    }

    @Test func theNotchIsOneSquareWithTheSameFillAndBorderOverTheCardsOutline() throws {
        let notch = try source("Sources/HeedApp/Theme/PopoverNotch.swift")
        #expect(notch.contains("fill(Theme.bg2)"))
        #expect(notch.contains("NotchEdges().stroke(Theme.hairline2, lineWidth: 1)"))
        // The notch is an overlay of the card, drawn after its border.
        let border = try #require(notch.range(of: ".overlay(shape.strokeBorder(Theme.hairline2))"))
        let arrow = try #require(notch.range(of: "PopoverNotch(edge: notch)"))
        #expect(border.lowerBound < arrow.lowerBound)
        for (edge, degrees) in [("top", "45"), ("leading", "-45"), ("trailing", "135"), ("bottom", "225")] {
            #expect(notch.contains("case .\(edge): \(degrees)"), "the \(edge) notch turns \(degrees) degrees")
        }
    }

    @Test func sessionsIslandsAreFlatAndTheHiddenRailLeavesAStripAndTheChatRailIsCards() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        // Its sidebar is a rail island (real glass in Frosted, the flat island's solids otherwise); the collapsed rail
        // is
        // bare on the canvas.
        #expect(window.contains("SessionRail().shotRegion(.rail)"))
        #expect(window.contains(".railIsland().shotRegion(.sidebar)"))
        #expect(window.contains("InspectorStrip()"))
        let strip = try source("Sources/HeedApp/Views/InspectorStrip.swift")
        #expect(strip.contains("static let width: CGFloat = 44"))
        #expect(strip.contains("model.railFacts"))
        let inspector = try source("Sources/HeedApp/Views/Inspector.swift")
        let chat = try #require(inspector.range(of: "private func chatSections"))
        let body = inspector[chat.lowerBound...].prefix(2600)
        #expect(body.components(separatedBy: "island {").count - 1 == 3)
        #expect(!body.contains("section {"))
    }

    @Test func theInsertRingIsOnlyOnTheFocusedPane() throws {
        let center = try source("Sources/HeedApp/Views/CenterArea.swift")
        // The ring comes from the tested rule, and is drawn in a margin behind the pane: an AppKit terminal paints over
        // a SwiftUI overlay, so an overlay ring never showed in INSERT.
        let ring = try #require(center
            .range(of: "PaneChrome.ring(paneFocused: active, insert: model.mode == .insert, flat: zenFlat)"))
        #expect(center[ring.lowerBound...].prefix(600).contains("case .input: shape.strokeBorder(Theme.busy"))
        #expect(center.contains(".padding(CGFloat(PaneChrome.inset(flat: zenFlat)))"))
        #expect(center.components(separatedBy: "strokeBorder(Theme.busy, lineWidth: CGFloat(PaneChrome.ringWidth))")
            .count - 1 == 1)
    }

    @Test func theCollapsedRailsAreBareOnTheCanvas() throws {
        let strip = try source("Sources/HeedApp/Views/InspectorStrip.swift")
        #expect(!strip.contains(".railIsland("))
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        #expect(window.contains("SessionRail().shotRegion(.rail)"))
        #expect(!window.contains("SessionRail().railIsland()"))
        // The expanded sidebar and the full column keep theirs.
        #expect(window.contains("Sidebar(width: width < 1000 ? 260 : 330).railIsland()"))
    }

    @Test func everyGlyphOfTheStripIsDrawnFromTheOneSizeConstant() throws {
        let strip = try source("Sources/HeedApp/Views/InspectorStrip.swift")
        let buttons = strip.components(separatedBy: "IconButton(").count - 1
        let sized = strip.components(separatedBy: "glyphSize: CGFloat(RailStrip.drawnSize(").count - 1
        #expect(buttons == 3 && sized == 3, "the collapse glyph, the chat glyph and the items")
        #expect(!strip.contains(".system(size:") && !strip.contains("glyphSize: 1"))
    }
}
