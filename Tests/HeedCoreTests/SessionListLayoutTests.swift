import Foundation
@testable import HeedCore
import Testing

/// The Sessions list's group header and its rows share one glyph column, and the space above a group is outside the
/// header's hit area. The app target cannot be linked here, so the wiring is read from its source, as
/// `HoverAffordanceGuardTests` does.
struct SessionListLayoutTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theTileFillsTheGlyphColumn() {
        #expect(SessionListLayout.tileSize == SessionListLayout.glyphColumn)
        #expect(SessionListLayout.glyphColumn == 20)
        // The tile fits the header's row, Quiet and Dense.
        #expect(SessionListLayout.tileSize <= SessionListLayout.headerHeightDense)
    }

    @Test func aGroupGapIsTwentyAndTheFirstGroupHasNone() {
        #expect(SessionListLayout.gapAbove(first: false, dense: false) == 20)
        #expect(SessionListLayout.gapAbove(first: false, dense: true) == 12)
        #expect(SessionListLayout.gapAbove(first: true, dense: false) <= 2)
        #expect(SessionListLayout.gapAbove(first: true, dense: true) == 0)
    }

    @Test func denseKeepsASpacerAboveAGroupAndTheSameColumn() {
        #expect(SessionListLayout.gapAbove(first: false, dense: true) > SessionListLayout.gapAbove(
            first: true,
            dense: true
        ))
        #expect(SessionListLayout.gapAbove(first: false, dense: true) < SessionListLayout.gapAbove(
            first: false,
            dense: false
        ))
        // One column and one inset for both modes: nothing in the layout is per mode.
        #expect(SessionListLayout.glyphColumn == SessionListLayout.tileSize)
    }

    @Test func theHeaderAndTheRowShareTheColumnAndEveryTileIsSizedToIt() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionGroupHeader"))
        let header = String(controls[start.lowerBound...])
        // One column width for the tile, and every tile kind sized to it; no per-mode scaling.
        #expect(header.contains(".frame(width: SessionListLayout.glyphColumn)"))
        #expect(header.contains("size: SessionListLayout.tileSize"))
        #expect(header.contains(".frame(width: SessionListLayout.tileSize, height: SessionListLayout.tileSize)"))
        #expect(!header.contains("scaleEffect"))
        #expect(header.contains(".padding(.horizontal, SessionListLayout.leadingInset)"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let row = try #require(sidebar.range(of: "struct SessionRow"))
        let rowBody = String(sidebar[row.lowerBound...].prefix(6000))
        #expect(rowBody.contains(".frame(width: SessionListLayout.glyphColumn)"))
        #expect(rowBody.contains(".padding(.leading, SessionListLayout.leadingInset)"))
    }

    @Test func theSpaceAboveAGroupIsASpacerOutsideTheHitArea() throws {
        let controls = try source("Sources/HeedApp/Views/SessionsControls.swift")
        let start = try #require(controls.range(of: "struct SessionGroupHeader"))
        let header = String(controls[start.lowerBound...])
        // The header is its row: no padding above or below inside its own hit area, and no `first` to decide one.
        #expect(!header.contains(".padding(.top"))
        #expect(!header.contains(".padding(.bottom"))
        #expect(!header.contains("var first"))
        let sidebar = try source("Sources/HeedApp/Views/Sidebar.swift")
        let fn = try #require(sidebar.range(of: "private func groupHeader"))
        let body = String(sidebar[fn.lowerBound...].prefix(900))
        let spacer = try #require(body.range(of: "Color.clear.frame(height: SessionListLayout.gapAbove"))
        let tap = try #require(body.range(of: ".tap(radius: SessionListLayout.hoverRadius)"))
        // The spacer comes before, and outside, the view that takes the hover and the tap.
        #expect(spacer.lowerBound < tap.lowerBound)
        #expect(!body[..<spacer.lowerBound].contains(".tap("))
    }
}
