import Testing

@testable import HeedCore

/// Where real glass is drawn, and what every display option falls back to (`GlassPlan`): pure logic, no window.
@Suite("Liquid Glass is chrome only and falls back to solids")
struct GlassPlanTests {
    @Test func aRailIsGlassInBothAppearancesWhileGlassIsOn() {
        for dark in [false, true] {
            #expect(GlassPlan.fill(role: .rail, enabled: true, dark: dark, mode: .glass) == .liquidGlass)
        }
    }

    @Test func aContentIslandIsNeverGlass() {
        for dark in [false, true] {
            for mode in FrostedMode.allCases {
                let fill = GlassPlan.fill(role: .content, enabled: true, dark: dark, mode: mode)
                #expect(fill != .liquidGlass && fill != .materialGlass)
                #expect(fill == (dark ? .flat : .frostedSolid))
            }
        }
    }

    @Test func reduceTransparencyAndIncreaseContrastFallBackToTheSolidLadder() {
        for mode in [FrostedMode.reduceTransparency, .increaseContrast] {
            #expect(GlassPlan.fill(role: .rail, enabled: true, dark: false, mode: mode) == .frostedSolid)
            #expect(GlassPlan.fill(role: .rail, enabled: true, dark: true, mode: mode) == .flat)
            #expect(!GlassPlan.liquidGlassAvailable(enabled: true, mode: mode))
            #expect(!GlassPlan.windowShowsDesktop(enabled: true, mode: mode))
            #expect(!GlassPlan.chromeIsGlass(enabled: true, mode: mode, insideGlass: false))
        }
    }

    @Test func frostedOffDrawsNoGlass() {
        for role in IslandRole.allCases {
            for dark in [false, true] {
                #expect(GlassPlan.fill(role: role, enabled: false, dark: dark, mode: .glass) == .flat)
            }
        }
        #expect(!GlassPlan.windowShowsDesktop(enabled: false, mode: .glass))
    }

    @Test func aFloatingPanelKeepsItsLightMaterialAndNothingInDark() {
        #expect(GlassPlan.fill(role: .floating, enabled: true, dark: false, mode: .glass) == .materialGlass)
        #expect(GlassPlan.fill(role: .floating, enabled: true, dark: false, mode: .reduceTransparency) == .frostedSolid)
        #expect(GlassPlan.fill(role: .floating, enabled: true, dark: true, mode: .glass) == .flat)
    }

    @Test func chromeInsideGlassIsNeverGlass() {
        #expect(GlassPlan.chromeIsGlass(enabled: true, mode: .glass, insideGlass: false))
        #expect(!GlassPlan.chromeIsGlass(enabled: true, mode: .glass, insideGlass: true))
    }

    @Test func theDisplayOptionsPickTheMode() {
        #expect(FrostedLight.mode(AccessibilityDisplay()) == .glass)
        #expect(FrostedLight.mode(AccessibilityDisplay(reduceTransparency: true)) == .reduceTransparency)
        #expect(FrostedLight
            .mode(AccessibilityDisplay(reduceTransparency: true, increaseContrast: true)) == .increaseContrast)
    }

    @Test func aMorphNeedsGlassAndMotion() {
        #expect(GlassPlan.morphs(glass: true, reduceMotion: false))
        #expect(!GlassPlan.morphs(glass: true, reduceMotion: true))
        #expect(!GlassPlan.morphs(glass: false, reduceMotion: false))
    }

    @Test func smallTextOnGlassIsNeverFainterThanFg2() {
        #expect(GlassPlan.inkOnGlass(.fg) == .fg)
        #expect(GlassPlan.inkOnGlass(.fg2) == .fg2)
        #expect(GlassPlan.inkOnGlass(.fg3) == .fg2)
        #expect(GlassPlan.inkOnGlass(.fg4) == .fg2)
    }

    @Test func theWindowWashIsCoolInLightAndDeepInDark() {
        #expect(GlassPlan.windowWash(dark: false) == FrostedLight.windowWash)
        let dark = GlassPlan.windowWash(dark: true)
        #expect(dark.hex == 0x0B0D16 && dark.alpha > 0 && dark.alpha < 1)
    }
}
