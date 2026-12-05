import Testing

@testable import HeedCore

struct ModalSizeTests {
    @Test func aRoomyWindowGivesEachSizeItsIdealWidth() {
        #expect(ModalSize.small.width(in: 1600) == 420)
        #expect(ModalSize.form.width(in: 1600) == 880)
        #expect(ModalSize.wide.width(in: 1600) == 1260)
    }

    @Test func aModalLeavesTheAppShowingOnEachSide() {
        let wide = ModalSize.wide.width(in: 1000)
        #expect(wide == 952, "got \(wide)")
        let form = ModalSize.form.width(in: 900)
        #expect(form == 852, "got \(form)")
        let small = ModalSize.small.width(in: 430)
        #expect(small == 382, "got \(small)")
    }

    @Test func aTinyWindowStillGivesAReadableCard() {
        #expect(ModalSize.small.width(in: 200) == ModalSize.floor)
    }

    @Test func theSizesGrowInOrderAndTheScrimIsAboutSeventyPercent() {
        #expect(ModalSize.small.ideal < ModalSize.form.ideal)
        #expect(ModalSize.form.ideal < ModalSize.wide.ideal)
        #expect((1160 ... 1260).contains(ModalSize.wide.ideal))
        #expect(ModalSize.scrimOpacity == 0.7)
    }
}
