import Foundation
import Testing

@testable import HeedCore

/// The numbers the Frosted light prototype rests on (`FrostedLight`): its contrast on the opaque worst-case floors, its
/// fallbacks chosen from the display options as pure logic, and the proof that dark (and the light that was there
/// before) did not move.
@Suite("Frosted light holds its contrast and leaves dark alone")
struct FrostedLightTests {
    // MARK: Dark and the old light are pinned

    /// Every `HexPair` of `CalmPalette` as design round 2 set it (the light ladder, neutral to faintly cool since the
    /// glass pass, the one accent). A change here
    /// is a
    /// design change: edit the pair and say why in the commit.
    private static let pinned: [(String, HexPair, UInt32, UInt32)] = [
        ("canvas", CalmPalette.canvas, 0x0A0B0D, 0xE8E9EC),
        ("section", CalmPalette.section, 0x141619, 0xFAFAFB),
        ("raised", CalmPalette.raised, 0x1F2226, 0xFFFFFF),
        ("raised2", CalmPalette.raised2, 0x272B30, 0xEAEBEE),
        ("islandTop", CalmPalette.islandTop, 0x141619, 0xFAFAFB),
        ("islandMid", CalmPalette.islandMid, 0x141619, 0xFAFAFB),
        ("flatTop", CalmPalette.flatTop, 0x141619, 0xFAFAFB),
        ("flatMid", CalmPalette.flatMid, 0x141619, 0xFAFAFB),
        ("well", CalmPalette.well, 0x0E0F11, 0xECEDF0),
        ("cardTop", CalmPalette.cardTop, 0x1F2226, 0xFFFFFF),
        ("cardBottom", CalmPalette.cardBottom, 0x1B1E22, 0xF7F8F9),
        ("liftTop", CalmPalette.liftTop, 0x272B30, 0xFFFFFF),
        ("liftBottom", CalmPalette.liftBottom, 0x1F2226, 0xF1F2F4),
        ("field", CalmPalette.field, 0x1F2226, 0xFFFFFF),
        ("dockTop", CalmPalette.dockTop, 0x241F2E, 0xEFEBF6),
        ("dockBottom", CalmPalette.dockBottom, 0x18141F, 0xE4DFEE),
        ("fg", CalmPalette.fg, 0xE9EBEE, 0x17191C),
        ("fg2", CalmPalette.fg2, 0xB2B7BE, 0x464B52),
        ("fg3", CalmPalette.fg3, 0x868C94, 0x5A616A),
        ("fg4", CalmPalette.fg4, 0x5E646B, 0x767D86),
        ("idInk", CalmPalette.idInk, 0xC9CDD3, 0x2C3238),
        ("busy", CalmPalette.busy, 0x67B0F9, 0x1560BD),
        ("block", CalmPalette.block, 0xF9BB51, 0x8F5A00),
        ("ask", CalmPalette.ask, 0xC79EF7, 0x7440C2),
        ("done", CalmPalette.done, 0x72D699, 0x1B7A43),
        ("err", CalmPalette.err, 0xF97770, 0xC0302A),
        ("hint", CalmPalette.hint, 0x73DFDF, 0x0A7272),
        ("ink", CalmPalette.ink, 0x101114, 0xFFFFFF),
        ("onAccent", CalmPalette.onAccent, 0x08150E, 0xFFFFFF),
        ("inverse", CalmPalette.inverse, 0xDFE3E8, 0x23272C),
        ("primaryTop", CalmPalette.primaryTop, 0x2F9A63, 0x2F9A63),
        ("primaryBottom", CalmPalette.primaryBottom, 0x237A4D, 0x237A4D),
        ("primaryText", CalmPalette.primaryText, 0xF2FFF7, 0xF2FFF7),
        ("primaryRim", CalmPalette.primaryRim, 0x72D699, 0x72D699),
        ("keyCap", CalmPalette.keyCap, 0x1E2125, 0xF1F2F4),
        ("keyCapBorder", CalmPalette.keyCapBorder, 0x373C43, 0xD3D1CB),
        ("chart", CalmPalette.chart, 0x67B0F9, 0x2468C8),
        ("chartQuiet", CalmPalette.chartQuiet, 0x7C838C, 0x8A919A),
        ("track", CalmPalette.track, 0x1E2227, 0xE6E4DF),
    ]

    @Test("every dark colour of the calm palette is what the design set")
    func darkIsUnchanged() {
        #expect(Self.pinned.count == 39)
        for (name, pair, dark, _) in Self.pinned {
            #expect(pair.dark == dark, "\(name).dark moved")
        }
    }

    @Test("every light colour of the calm palette is what the design set")
    func oldLightIsUnchanged() {
        for (name, pair, _, light) in Self.pinned {
            #expect(pair.light == light, "\(name).light moved")
        }
    }

    @Test("the dark palette's own checks still pass with their dark floors")
    func darkChecksStillHold() {
        for check in CalmPalette.checks {
            #expect(check.ratio(.dark) >= check.floor(.dark) - 0.0001, "\(check.name) in dark")
        }
    }

    @Test("Frosted offers a dark appearance nothing: it is never active there")
    func neverActiveInDark() {
        #expect(!FrostedLight.isActive(enabled: true, dark: true))
        #expect(!FrostedLight.isActive(enabled: false, dark: false))
        #expect(FrostedLight.isActive(enabled: true, dark: false))
    }

    // MARK: Fallback selection from the display options

    @Test("the display options pick the look, and Increase Contrast wins")
    func modeFromOptions() {
        #expect(FrostedLight.mode(.init()) == .glass)
        #expect(FrostedLight.mode(.init(reduceTransparency: true)) == .reduceTransparency)
        #expect(FrostedLight.mode(.init(increaseContrast: true)) == .increaseContrast)
        #expect(FrostedLight.mode(.init(reduceTransparency: true, increaseContrast: true)) == .increaseContrast)
    }

    @Test("glass tints by thickness, the dark-desktop tint is higher, and the fallbacks are solid")
    func tints() {
        let (thin, regular, thick) = (FrostedLight.spec(.thin), FrostedLight.spec(.regular), FrostedLight.spec(.thick))
        #expect(thin.tintAlpha == 0.64 && regular.tintAlpha == 0.78 && thick.tintAlpha == 0.92)
        #expect(thin.tintAlpha < regular.tintAlpha && regular.tintAlpha < thick.tintAlpha)
        for spec in [thin, regular, thick] {
            #expect(spec.darkBackdropAlpha > spec.tintAlpha && spec.darkBackdropAlpha <= 0.96)
            #expect(spec.fillAlpha(.glass) == spec.tintAlpha)
            #expect(spec.fillAlpha(.glass, darkBackdrop: true) == spec.darkBackdropAlpha)
            #expect(spec.fillAlpha(.reduceTransparency) == 1 && spec.fillAlpha(.increaseContrast) == 1)
            #expect(spec.solidFill(.reduceTransparency) == spec.solid)
            #expect(spec.solidFill(.increaseContrast) == spec.solidIncreaseContrast)
            #expect(!spec.shadows.isEmpty && !spec.shadowsSolid.isEmpty)
            // A firmer edge once the glass is gone.
            #expect(spec.outerHairlineAlphaSolid > spec.outerHairlineAlpha)
        }
        // The floor is what the thinnest glass is held to: thinner is never lighter than thicker.
        #expect(thin.floor != 0 && Contrast.luminance(thin.floor) < Contrast.luminance(regular.floor))
        #expect(Contrast.luminance(regular.floor) < Contrast.luminance(thick.floor))
    }

    // MARK: Contrast on the opaque worst-case floor

    @Test("every reading text colour holds its floor on every Frosted surface")
    func everyCheckHolds() {
        let checks = FrostedLight.checks()
        #expect(checks.count > 200)
        for check in checks {
            #expect(
                check.ratio >= check.floor,
                "\(check.name): \(String(format: "%.2f", check.ratio)) is under \(check.floor)"
            )
        }
    }

    @Test("reading text is held to 4.5:1 and only fg4 to 3:1")
    func floorsAreTheWCAGNumbers() {
        for check in FrostedLight.checks() {
            let isFaintest = check.name.hasSuffix(": fg4")
            #expect(check.floor == (isFaintest ? 3.0 : 4.5), "\(check.name)")
        }
    }

    @Test("a check can fail: ink too faint for the thin floor is caught")
    func checkCanFail() {
        let faint = FrostedLight.Check(
            name: "faint", text: FrostedInk(hex: 0x0E1328, alpha: 0.40), surface: FrostedLight.spec(.thin).floor,
            floor: 4.5
        )
        #expect(faint.ratio < 4.5)
        // And a tint too thin lets the hues under 4.5 on a dark desktop: 50% white over near black.
        let thin = Contrast.blend(0xFFFFFF, over: FrostedLight.nearBlack, alpha: 0.5)
        #expect(Contrast.ratio(FrostedLight.ramp(.glass).err, thin) < 4.5)
    }

    @Test("the increase contrast ramp is darker at every step than the glass ramp")
    func increaseContrastIsStronger() {
        let (glass, strong) = (FrostedLight.ramp(.glass), FrostedLight.ramp(.increaseContrast))
        let white: UInt32 = 0xFFFFFF
        for (soft, hard) in [
            (glass.fg, strong.fg),
            (glass.fg2, strong.fg2),
            (glass.fg3, strong.fg3),
            (glass.fg4, strong.fg4),
        ] {
            #expect(Contrast.ratio(hard.over(white), white) > Contrast.ratio(soft.over(white), white))
        }
        #expect(Contrast.ratio(strong.fg4.over(0xF7F9FD), 0xF7F9FD) >= 4.5)
    }

    // MARK: Accent

    @Test("each system accent gets a label that reads on its fill and an ink that reads on glass")
    func accents() {
        #expect(FrostedLight.systemAccents.count == 8)
        for (name, fill) in FrostedLight.systemAccents {
            let accent = FrostedLight.accent(fill: fill)
            #expect(Contrast.ratio(accent.label, fill) >= 4.5, "\(name) label")
            #expect(Contrast.ratio(accent.ink, FrostedLight.spec(.thin).floor) >= 4.5, "\(name) ink")
            // The ink keeps the accent's hue.
            let (a, b) = (HexColor.hsl(accent.ink), HexColor.hsl(fill))
            if b.saturation > 0.1 { #expect(abs(a.hue - b.hue) < 0.03, "\(name) hue") }
        }
        // Yellow cannot carry white: its label is the dark one.
        #expect(FrostedLight.accent(fill: 0xE3B100).label == 0x1A1400)
        #expect(FrostedLight.accent(fill: FrostedLight.fallbackAccent).label == 0xFFFFFF)
    }

    @Test("a selected row keeps the status hues readable and does not move with the accent's text colour")
    func selectionKeepsHues() {
        for (_, fill) in FrostedLight.systemAccents {
            let tinted = FrostedLight.selection(accent: fill, over: FrostedLight.spec(.thin).floor)
            for hue in FrostedLight.ramp(.glass).hues {
                #expect(Contrast.ratio(hue.hex, tinted) >= 4.5, "\(hue.name) on selection")
            }
        }
    }

    @Test("the selection drawn as one colour lands where the lift and tint do over any floor")
    func selectionFillMatches() {
        for (_, accent) in FrostedLight.systemAccents {
            for mode in FrostedMode.allCases {
                let fill = FrostedLight.selectionFill(accent: accent, mode: mode)
                for surface in [FrostedLight.spec(.thin).floor, FrostedLight.spec(.thick).floor, 0xFFFFFF, 0x8C8F96] {
                    let (one, two) = (
                        fill.over(surface),
                        FrostedLight.selection(accent: accent, over: surface, mode: mode)
                    )
                    for shift in [UInt32(16), 8, 0] {
                        let gap = abs(Int((one >> shift) & 0xFF) - Int((two >> shift) & 0xFF))
                        #expect(gap <= 2, "channel \(shift) differs by \(gap)")
                    }
                }
            }
        }
    }

    @Test("status hues are fixed: the accent never changes them")
    func hueIsNotTheAccent() {
        let ramp = FrostedLight.ramp(.glass)
        for (_, fill) in FrostedLight.systemAccents {
            #expect(!ramp.hues.map(\.hex).contains(FrostedLight.accent(fill: fill).fill))
        }
    }
}
