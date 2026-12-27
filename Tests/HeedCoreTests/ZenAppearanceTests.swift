import Foundation
@testable import HeedCore
import Testing

/// `[zen] appearance`: Zen's field follows the window, or is forced black or white, and everything inside follows it.
struct ZenAppearanceTests {
    @Test func autoFollowsTheWindowAndTheOthersForceOne() {
        for windowDark in [true, false] {
            #expect(ZenAppearance.auto.resolved(windowIsDark: windowDark) == windowDark)
            #expect(ZenAppearance.dark.resolved(windowIsDark: windowDark))
            #expect(!ZenAppearance.light.resolved(windowIsDark: windowDark))
        }
        #expect(ZenAppearance.auto.forcedDark == nil)
        #expect(ZenAppearance.dark.forcedDark == true && ZenAppearance.light.forcedDark == false)
    }

    @Test func theFieldIsTheForcedSchemesNotTheWindows() {
        #expect(ZenField.hex(dark: ZenAppearance.dark.resolved(windowIsDark: false)) == "000000")
        #expect(ZenField.hex(dark: ZenAppearance.light.resolved(windowIsDark: true)) == "ffffff")
    }

    /// The terminal inside Zen: a forced Zen picks its own palette (the dark one has Ghostty's ANSI colours, the light
    /// one a set that reads on white), whatever the window or `[ui] dark_terminal` say; auto changes nothing.
    @Test func theTerminalTakesTheForcedSchemesPalette() {
        #expect(ZenAppearance.dark.terminalDark(windowIsDark: false, darkTerminal: false))
        #expect(!ZenAppearance.light.terminalDark(windowIsDark: true, darkTerminal: true))
        for windowDark in [true, false] {
            for darkTerminal in [true, false] {
                #expect(
                    ZenAppearance.auto.terminalDark(windowIsDark: windowDark, darkTerminal: darkTerminal)
                        == (windowDark || darkTerminal)
                )
            }
        }
        // A black field with the dark palette, a white one with the light palette: the overlay is those, every pair.
        let black = TerminalPalette.zen(dark: ZenAppearance.dark.terminalDark(windowIsDark: false, darkTerminal: false))
        #expect(black.background == "000000" && black.ansi == nil)
        let white = TerminalPalette.zen(dark: ZenAppearance.light.terminalDark(windowIsDark: true, darkTerminal: false))
        #expect(white.background == "ffffff" && white.ansi == TerminalPalette.light.ansi)
        #expect(TerminalPalette.contrast(white.foreground, white.background) >= 4.5)
        #expect(TerminalPalette.contrast(black.foreground, black.background) >= 4.5)
    }

    @Test func theCommandCyclesThroughAllThree() {
        var seen: [ZenAppearance] = []
        var current = ZenAppearance.auto
        for _ in 0 ..< 3 {
            current = current.next
            seen.append(current)
        }
        #expect(seen == [.dark, .light, .auto])
        #expect(Commands.spec("zen.appearance") != nil)
    }

    @Test func theConfigReadsItAndAutoIsTheDefault() {
        #expect(HeedConfig.default.zenAppearance == .auto)
        for choice in ZenAppearance.allCases {
            let (config, problems) = ConfigLoader.decode("[zen]\nappearance = \"\(choice.rawValue)\"\n")
            #expect(problems.isEmpty && config?.zenAppearance == choice)
        }
        let (loud, _) = ConfigLoader.decode("[zen]\nappearance = \"DARK\"\n")
        #expect(loud?.zenAppearance == .dark)
    }

    @Test func aBadValueFallsBackToAutoWithAProblem() {
        let (config, problems) = ConfigLoader.decode("[zen]\nappearance = \"night\"\n")
        #expect(problems.map(\.path) == ["zen.appearance"])
        #expect(problems.first?.message == "expected auto, dark or light")
        #expect(config?.zenAppearance == .auto)
    }

    @Test func theSettingIsInTheCatalogWithTheHelperText() throws {
        let entry = try #require(SettingsCatalog.entry("zen.appearance"))
        #expect(entry.detail == "Zen uses a flat black or white field. Auto follows the window.")
        #expect(entry.page == .general)
        #expect(SettingsCatalog.defaultValue(entry) == .text("auto"))
        var config = HeedConfig.default
        config.zenAppearance = .dark
        #expect(SettingsCatalog.isModified(entry, in: config))
    }
}
