import Testing

@testable import HeedCore

@Suite struct SettingsNavLookTests {
    @Test func aSelectedItemIsHeavierAndFullInkWhateverTheWellDoes() {
        for keyboard in [false, true] {
            for contrast in [false, true] {
                let look = SettingsNavLook.of(selected: true, keyboard: keyboard, increaseContrast: contrast)
                #expect(look.bold && look.fullInk)
            }
        }
    }

    @Test func anItemThatIsNotSelectedStaysQuiet() {
        let look = SettingsNavLook.of(selected: false, keyboard: true, increaseContrast: true)
        #expect(look == SettingsNavLook(bold: false, fullInk: false, outlined: false))
    }

    @Test func increaseContrastOutlinesTheWellButNotTheAccentFill() {
        #expect(SettingsNavLook.of(selected: true, keyboard: false, increaseContrast: true).outlined)
        #expect(!SettingsNavLook.of(selected: true, keyboard: true, increaseContrast: true).outlined)
        #expect(!SettingsNavLook.of(selected: true, keyboard: false, increaseContrast: false).outlined)
    }

    @Test func columnsFollowTheWidth() {
        #expect(SettingsColumnPlan.columns(width: 0) == 1)
        #expect(SettingsColumnPlan.columns(width: 700) == 1)
        #expect(SettingsColumnPlan.columns(width: 960) == 2)
        #expect(SettingsColumnPlan.columns(width: 3000) == 2)
    }

    @Test func blocksKeepTheirOrderAndFillColumnsEvenly() {
        #expect(SettingsColumnPlan.assign(heights: [200, 200, 200, 200, 200, 200], columns: 2) == [0, 0, 0, 1, 1, 1])
        #expect(SettingsColumnPlan.assign(heights: [300, 100, 100], columns: 2) == [0, 1, 1])
        #expect(SettingsColumnPlan.assign(heights: [10, 20], columns: 1) == [0, 0])
        #expect(SettingsColumnPlan.assign(heights: [], columns: 2) == [])
    }
}
