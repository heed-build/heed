@testable import HeedCore
import Testing

struct IconButtonSpecTests {
    @Test func theSizeTableIsThreeSteps() {
        #expect(IconButtonSpec.Size.allCases.map(IconButtonSpec.frame) == [24, 28, 32])
        #expect(IconButtonSpec.Size.allCases.map(IconButtonSpec.glyph) == [11, 13, 14])
        #expect(IconButtonSpec.Size.allCases.map(IconButtonSpec.radius) == [6, 8, 8])
    }

    @Test func noButtonIsSmallerThanAHitTarget() {
        for size in IconButtonSpec.Size.allCases {
            #expect(IconButtonSpec.frame(size) >= 24)
        }
    }

    @Test func theTooltipNamesTheKey() {
        #expect(IconButtonSpec.tooltip(title: "Collapse", key: "zs") == "Collapse (zs)")
        #expect(IconButtonSpec.tooltip(title: "Refresh", key: nil) == "Refresh")
        #expect(IconButtonSpec.tooltip(title: "Refresh", key: "") == "Refresh")
    }
}
