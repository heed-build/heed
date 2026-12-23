import Testing

@testable import HeedCore

@Suite("Terminal limits")
struct TerminalLimitsTests {
    @Test("the config states the three limits with Ghostty's own key names")
    func configText() {
        #expect(
            TerminalLimits.ghosttyConfig
                == "scrollback-limit-bytes = 16000000\nscrollback-compression = true\nimage-storage-limit = 64000000"
        )
    }

    @Test("the limits stay under Ghostty's defaults and image storage fits Ghostty's u32")
    func bounds() {
        #expect(TerminalLimits.scrollbackBytes < 50_000_000)
        #expect(TerminalLimits.imageStorageBytes < 320_000_000)
        #expect(TerminalLimits.imageStorageBytes <= Int(UInt32.max))
        #expect(TerminalLimits.scrollbackCompression)
    }

    @Test("limits do not touch the colours")
    func coloursSeparate() {
        for dark in [true, false] {
            #expect(!TerminalPalette.scheme(dark: dark).ghosttyColors.contains("scrollback"))
        }
        #expect(TerminalPalette.dark.ghosttyColors == "background = 0c0d0f\nforeground = cfd3d8")
    }
}
