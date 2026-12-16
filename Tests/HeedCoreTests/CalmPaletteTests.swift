import Foundation
import Testing

@testable import HeedCore

@Suite("The calm palette holds its contrast in both appearances")
struct CalmPaletteTests {
    @Test("ratio knows the extremes and the order")
    func extremes() {
        #expect(abs(Contrast.ratio(0x000000, 0xFFFFFF) - 21) < 0.01)
        #expect(abs(Contrast.ratio(0x777777, 0x777777) - 1) < 0.0001)
        #expect(Contrast.ratio(0x123456, 0xFEDCBA) == Contrast.ratio(0xFEDCBA, 0x123456))
        // A well-known pair: #767676 on white is the AA boundary, 4.54.
        #expect(abs(Contrast.ratio(0x767676, 0xFFFFFF) - 4.54) < 0.01)
    }

    @Test("the type scale is the one in the design and nothing is above a page title")
    func typeScale() {
        #expect(CalmType.pageTitle == .init(size: 20, line: 26, weight: 600))
        #expect(CalmType.paneTitle == .init(size: 15, line: 20, weight: 600))
        #expect(CalmType.sectionTitle == .init(size: 13.5, line: 18, weight: 600))
        #expect(CalmType.body.size == 13 && CalmType.secondary.size == 12.5 && CalmType.meta.size == 12)
        #expect(CalmType.key.size == 11)
        #expect(CalmType.modalTitle.size == 17)
        #expect(CalmType.headerRowHeight == 40 && CalmType.buttonGroupHeight == 28)
        for step in [
            CalmType.modalTitle,
            CalmType.paneTitle,
            CalmType.sectionTitle,
            CalmType.body,
            CalmType.secondary,
            CalmType.meta,
            CalmType.key,
        ] {
            #expect(step.size <= CalmType.pageTitle.size)
        }
    }

    @Test("the primary button is deep green with light text and is not the status green")
    func primaryGreen() {
        #expect(CalmPalette.primaryTop.dark == 0x2F9A63 && CalmPalette.primaryBottom.dark == 0x237A4D)
        #expect(CalmPalette.primaryText.dark == 0xF2FFF7)
        #expect(CalmPalette.primaryTop != CalmPalette.done && CalmPalette.primaryBottom != CalmPalette.done)
    }

    @Test("blend mixes per channel")
    func blending() {
        #expect(Contrast.blend(0xFFFFFF, over: 0x000000, alpha: 0.5) == 0x808080)
        #expect(Contrast.blend(0x123456, over: 0xFFFFFF, alpha: 1) == 0x123456)
        #expect(Contrast.blend(0x123456, over: 0xFFFFFF, alpha: 0) == 0xFFFFFF)
    }

    @Test("a darkened hue keeps its hue and never gets lighter")
    func darkening() {
        let dark = HexColor.darkened(0x67B0F9, to: 0.38)
        #expect(abs(HexColor.hsl(dark).hue - HexColor.hsl(0x67B0F9).hue) < 0.01)
        #expect(HexColor.hsl(dark).lightness <= 0.381)
        #expect(HexColor.darkened(0x101114, to: 0.38) == 0x101114)
    }

    @Test("every checked pair meets its floor", arguments: PaletteAppearance.allCases)
    func floors(appearance: PaletteAppearance) {
        for check in CalmPalette.checks {
            let ratio = check.ratio(appearance)
            #expect(
                ratio >= check.floor(appearance),
                "\(check.name) in \(appearance.rawValue): \(String(format: "%.2f", ratio)) is under \(check.floor(appearance))"
            )
        }
    }

    @Test("the light floors are the WCAG ones: reading text 4.5, marks 3")
    func lightFloorsAreWCAG() {
        for check in CalmPalette.checks {
            #expect(check.floor(.light) >= 3, "\(check.name)")
            if check.name.hasPrefix("fg ") || check.name.hasPrefix("fg2 ") || check.name.hasPrefix("fg3 ") {
                #expect(check.floor(.light) >= 4.5, "\(check.name)")
            }
        }
    }

    @Test("the heat map's steps climb away from the section and the full step is a legible mark")
    func heat() {
        for appearance in PaletteAppearance.allCases {
            let section = CalmPalette.section.hex(appearance)
            let steps = (0 ... 4).map { Contrast.ratio(CalmPalette.heat($0, appearance), section) }
            #expect(
                steps[1] < steps[2] && steps[2] < steps[3] && steps[3] < steps[4],
                "\(appearance.rawValue) \(steps)"
            )
            #expect(steps[4] >= 3, "\(appearance.rawValue) full step \(steps[4])")
            #expect(steps[1] >= 1.1, "\(appearance.rawValue) faintest step \(steps[1])")
            // The empty track is told from the faintest step.
            #expect(
                Contrast.ratio(CalmPalette.heat(0, appearance), CalmPalette.heat(1, appearance)) >= 1.05,
                "\(appearance.rawValue) track vs step 1"
            )
        }
    }

    @Test("the surfaces step apart in both appearances")
    func surfacesStep() {
        for appearance in PaletteAppearance.allCases {
            let canvas = CalmPalette.canvas.hex(appearance), section = CalmPalette.section.hex(appearance)
            #expect(canvas != section)
            #expect(Contrast.ratio(canvas, section) >= 1.05, "canvas vs section \(appearance.rawValue)")
            #expect(
                Contrast.ratio(CalmPalette.section.hex(appearance), CalmPalette.raised2.hex(appearance)) >= 1.1,
                "selected row vs section \(appearance.rawValue)"
            )
        }
    }

    @Test("dark values are the ones design round 2 set")
    func darkUnchanged() {
        #expect(CalmPalette.canvas.dark == 0x0A0B0D)
        #expect(CalmPalette.section.dark == 0x141619)
        #expect(CalmPalette.fg4.dark == 0x5E646B)
        #expect(CalmPalette.busy.dark == 0x67B0F9)
        #expect(CalmPalette.onAccent.dark == 0x08150E)
        #expect(CalmPalette.adaptive(0x8FB4FF).dark == 0x8FB4FF)
    }

    @Test("mono-forward: chrome is mono at 92 percent, weights 400 and 600, prose is untouched")
    func monoForward() {
        #expect(CalmFace.size(13, role: .chrome) == 11.96)
        #expect(CalmFace.size(12.5, role: .chrome) == 11.5)
        #expect(CalmFace.size(13, role: .prose) == 13)
        #expect(CalmFace.weight(700, role: .chrome) == 600 && CalmFace.weight(500, role: .chrome) == 400)
        #expect(CalmFace.weight(600, role: .chrome) == 600 && CalmFace.weight(300, role: .chrome) == 400)
        #expect(CalmFace.weight(700, role: .prose) == 700)
        #expect(CalmFace.weights == [400, 600])
        #expect(abs(CalmFace.trackingPoints(size: 12, weight: 400, role: .chrome) - -0.18) < 1e-9)
        #expect(abs(CalmFace.trackingPoints(size: 15, weight: 600, role: .chrome) - -0.3) < 1e-9)
        #expect(CalmFace.trackingPoints(size: 15, weight: 600, role: .prose) == 0)
        #expect(CalmFace.rowLineHeight == 1.35 && CalmFace.proseLineHeight == 1.5 && CalmFace.proseMeasure == 68)
        // The title ceiling survives the scale: 20 pt sans is 18.4 pt mono, never above 20.
        #expect(CalmFace.size(CalmType.pageTitle.size, role: .chrome) <= CalmType.pageTitle.size)
    }

    @Test("the spacing scale ascends on a 2 and 4 point grid, and the radii are concentric")
    func spacingAndRadii() {
        #expect(CalmSpace.steps == CalmSpace.steps.sorted() && Set(CalmSpace.steps).count == CalmSpace.steps.count)
        for step in CalmSpace.steps {
            #expect(step.truncatingRemainder(dividingBy: 2) == 0)
        }
        #expect(CalmRadius.window == 26 && CalmRadius.island == 16 && CalmRadius.inset == 10)
        // The window is an island plus the gutter; an inset sits 6 inside an island.
        #expect(CalmRadius.inner(CalmRadius.window, gap: Gutters.gap) == CalmRadius.island)
        #expect(CalmRadius.inner(CalmRadius.island, gap: 6) == CalmRadius.inset)
        #expect(CalmRadius.inner(4, gap: 10) == 0)
    }

    @Test("the segmented control is 32 high with a 3 point track, so the capsule and the title bar agree")
    func segmentedMetrics() {
        #expect(SegmentedMetrics.itemHeight == 32 && SegmentedMetrics.sidePadding == 15)
        #expect(SegmentedMetrics.trackHeight == 38)
        #expect(Gutters.switcherHeight == SegmentedMetrics.trackHeight)
    }

    @Test("the accent is the design's blue and its selected-row text holds 4.5")
    func accent() {
        #expect(CalmPalette.accent.light == 0x2457D6 && CalmPalette.accent.dark == 0x79AEFF)
        for appearance in PaletteAppearance.allCases {
            #expect(Contrast.ratio(CalmPalette.onAccentFill.hex(appearance), CalmPalette.accent.hex(appearance)) >= 4.5)
        }
        // Attention is amber, never the accent.
        #expect(CalmPalette.block.light != CalmPalette.accent.light)
    }
}
