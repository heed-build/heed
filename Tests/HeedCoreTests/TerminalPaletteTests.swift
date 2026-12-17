import Testing

@testable import HeedCore

@Suite("Terminal palette")
struct TerminalPaletteTests {
    let light = TerminalPalette.light

    @Test("every light ANSI colour but black and white reads on the light background at 4.5:1")
    func ansiContrast() throws {
        let ansi = try #require(light.ansi)
        #expect(ansi.count == 16)
        for index in Array(1 ... 6) + Array(8 ... 15) {
            let ratio = TerminalPalette.contrast(ansi[index], light.background)
            #expect(ratio >= 4.5, "ANSI \(index) #\(ansi[index]) is \(ratio):1")
        }
        // ANSI 0 and 7 are text colours too (7 is "white" on a light surface).
        #expect(TerminalPalette.contrast(ansi[0], light.background) >= 7)
        #expect(TerminalPalette.contrast(ansi[7], light.background) >= 4.5)
    }

    @Test("the foreground, cursor and selected text are legible")
    func textContrast() throws {
        #expect(TerminalPalette.contrast(light.foreground, light.background) >= 7)
        let selection = try #require(light.selectionBackground)
        #expect(try TerminalPalette.contrast(#require(light.selectionForeground), selection) >= 7)
        for hex in try #require(light.ansi)[1 ... 6] {
            #expect(TerminalPalette.contrast(hex, selection) >= 3, "#\(hex) on the selection")
        }
        #expect(try TerminalPalette.contrast(#require(light.cursor), light.background) >= 7)
    }

    @Test("faint text keeps 3:1")
    func faint() {
        #expect(light.faintContrast >= 3)
    }

    @Test("colours stay colourful: no coloured slot collapses to grey or near-black")
    func notMonochrome() throws {
        for index in [1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13, 14] {
            let hex = try #require(light.ansi)[index]
            let channels = stride(from: 0, to: 6, by: 2).map { offset -> Int in
                let start = hex.index(hex.startIndex, offsetBy: offset)
                return Int(hex[start ..< hex.index(start, offsetBy: 2)], radix: 16)!
            }
            #expect(channels.max()! - channels.min()! >= 60, "ANSI \(index) #\(hex) is nearly grey")
            #expect(TerminalPalette.contrast(hex, light.background) <= 8, "ANSI \(index) #\(hex) is nearly black")
        }
    }

    @Test("the 16 colours are distinct")
    func distinct() throws {
        #expect(try Set(#require(light.ansi)).count == 16)
    }

    @Test("dark keeps the terminal's own colours and the original surface")
    func dark() {
        #expect(TerminalPalette.dark.ansi == nil)
        #expect(TerminalPalette.dark.ghosttyColors == "background = 0c0d0f\nforeground = cfd3d8")
        #expect(TerminalPalette.scheme(dark: true) == .dark)
    }

    @Test("the light config names the background, selection, faint and all 16 palette slots")
    func config() {
        let text = light.ghosttyColors
        #expect(text.contains("background = ffffff"))
        #expect(text.contains("selection-background = cfe0f7"))
        #expect(text.contains("faint-opacity = 0.7"))
        #expect(text.contains("palette = 15=#3d444d"))
        #expect(text.split(separator: "\n").count(where: { $0.hasPrefix("palette") }) == 16)
    }
}
