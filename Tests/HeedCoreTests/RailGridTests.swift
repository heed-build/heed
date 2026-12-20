import Foundation
@testable import HeedCore
import Testing

/// The Sessions rail's one inset system (`RailGrid`): the numbers are pure, and the source guards read the rail's
/// views (the app target cannot be linked here) for a bare padding that is not one of them.
struct RailGridTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theInsetIsEightAndTheContentIsSixteenIn() {
        #expect(RailGrid.inset == 8 && RailGrid.contentPad == 8)
        #expect(RailGrid.contentEdge == 16)
    }

    @Test func aWellIsConcentricToTheIslandAndNeverBelowFour() {
        #expect(RailGrid.radius(island: 16, inset: 8) == 8)
        #expect(RailGrid.wellRadius == CalmRadius.island - RailGrid.inset)
        #expect(RailGrid.radius(island: 16, inset: 14) == RailGrid.minRadius)
        #expect(RailGrid.radius(island: 6, inset: 8) == 4)
        #expect(RailGrid.minRadius == 4)
    }

    @Test func surfacesAndContentAreMirroredInAnyIslandWidth() {
        for width in [260.0, 330.0] {
            let surface = RailGrid.surface(width: width), content = RailGrid.content(width: width)
            #expect(surface.lowerBound == width - surface.upperBound)
            #expect(content.lowerBound == width - content.upperBound)
            #expect(content.lowerBound - surface.lowerBound == RailGrid.contentPad)
        }
    }

    @Test func theNumberSlotIsWhatARowSpendsBeforeItsGlyph() {
        // 22 wide, 10 to the glyph column: 6 of padding and the HStack's 4.
        #expect(RailGrid.numberSlot == 32)
        #expect(RailGrid.numberGap - SessionListLayout.glyphGap == 6)
    }

    @Test func aChildTextStartsUnderTheParentTitle() {
        #expect(RailGrid
            .childLeading(glyphColumn: SessionListLayout.glyphColumn, glyphGap: SessionListLayout.glyphGap) == 32)
    }

    @Test func aRuleLivesInsideTheSurfacesPadding() {
        #expect(RailGrid.ruleInset + RailGrid.ruleWidth < RailGrid.contentPad)
    }

    /// The rail's sources, trimmed to the parts that draw the rail.
    private func railSources() throws -> [(String, String)] {
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let cut = try #require(sidebar.range(of: "/// HINT mode's letter badge."))
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let menu = try #require(controls.range(of: "/// The Filter menu (filters A)"))
        let header = try #require(controls.range(of: "/// What the tile in a group header's glyph column draws."))
        let railHeader = String(controls[..<menu.lowerBound])
        return try [
            ("Sidebar.swift", String(sidebar[..<cut.lowerBound])),
            ("RowChildren.swift", source("Sources/HeedApp/Views/RowChildren.swift")),
            ("SessionsControls.swift (bars)", railHeader),
            ("SessionsControls.swift (group header)", String(controls[header.lowerBound...])),
        ]
    }

    @Test func noRailSurfaceOrContentTakesABareHorizontalMargin() throws {
        // A horizontal padding in the rail is a RailGrid step or an inside-the-content measure on a small control; a
        // literal 6, 10, 12 or 16 is a surface or content edge that drifted from the grid.
        let bare =
            try #require(
                try? NSRegularExpression(pattern: #"\.padding\(\.(horizontal|leading|trailing), (6|10|12|16|18|20)\)"#)
            )
        for (name, text) in try railSources() {
            for line in text.split(separator: "\n") {
                let code = String(line)
                // The popover's own rows and a bar's inner control padding are not the rail's edges.
                let found = bare.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil
                #expect(!found, "\(name): \(code.trimmingCharacters(in: .whitespaces))")
            }
        }
    }

    @Test func everyWellInTheRailTakesTheConcentricRadius() throws {
        for (name, text) in try railSources() {
            #expect(!text.contains("cornerRadius: 10"), "\(name) has a tens corner")
            #expect(!text.contains("Theme.Radius.inset"), "\(name) rounds a well like an inset")
        }
    }

    @Test func theRailHangsNothingInTheGutter() throws {
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        // The old rules sat at a leading 32 in a full-bleed row; now they are RailGrid.ruleInset inside the well.
        #expect(!sidebar.contains(".padding(.leading, 32)"))
        #expect(!sidebar.contains(".padding(.leading, 40)"))
        #expect(sidebar.contains(".padding(.leading, CGFloat(RailGrid.ruleInset))"))
        // Children are inset like a row, and carry no left rule or accent bar: the tree line is the only mark.
        let children = try source("Sources/HeedApp/Views/RowChildren.swift")
        #expect(children.contains(".padding(.horizontal, CGFloat(RailGrid.inset))"))
        #expect(children.contains(".padding(.leading, RailGridChild.leading(keys: keyVisibility))"))
        #expect(!children.contains("overlay(alignment: .leading)"))
        #expect(!children.contains("ruleWidth"))
    }

    @Test func theRailsBarsAndDividersShareTheWellsEdges() throws {
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        #expect(sidebar
            .contains("FacetFilterBar(view: .sessions, stacked: true, plus: false, railGrid: true, chipsBelow: true)"))
        #expect(sidebar.contains("inset: CGFloat(RailGrid.inset), fades: false"))
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        // The filter menu keeps its inset; the bar pads its left by the inset and its right by
        // `SessionsBar.Cluster.trailingPad`, which lands the icons' glyphs on the content edge.
        #expect(controls.components(separatedBy: ".padding(.horizontal, CGFloat(RailGrid.inset))").count == 2)
        #expect(controls.contains(".padding(.leading, CGFloat(RailGrid.inset))"))
        #expect(controls.contains(".padding(.trailing, CGFloat(SessionsBar.Cluster.trailingPad))"))
        #expect(controls.contains(".frame(width: FoldSlot.openWidth, alignment: .trailing)"))
        #expect(controls.contains("RailGrid.numberSlot - SessionListLayout.glyphGap"))
    }
}
