import Foundation
import Testing

@testable import HeedCore

struct ModalFitTests {
    @Test func aShortBodyKeepsItsOwnHeightHoweverTallTheWindowIs() {
        let available = ModalFit.available(cardMaxHeight: 1400)
        #expect(ModalFit.height(content: 700, available: available) == 700)
        #expect(!ModalFit.scrolls(content: 700, available: available))
    }

    @Test func aTallBodyIsCutAtWhatTheWindowAllowsAndScrolls() {
        let available = ModalFit.available(cardMaxHeight: 600)
        #expect(available == 460)
        #expect(ModalFit.height(content: 900, available: available) == 460)
        #expect(ModalFit.scrolls(content: 900, available: available))
    }

    @Test func aBodyExactlyAsTallAsTheRoomDoesNotScroll() {
        #expect(!ModalFit.scrolls(content: 460, available: 460))
    }

    @Test func aTinyWindowStillGivesTheBodyItsFloor() {
        #expect(ModalFit.available(cardMaxHeight: 100) == ModalFit.floor)
    }

    /// A ScrollView takes all the height it is offered, so around a short body it makes the card as tall as the
    /// window. The shared card may only scroll through ModalFit's measured path, never a bare scroll view.
    @Test func theModalCardNeverWrapsItsBodyInAnUnmeasuredScroll() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/HeedApp/Theme/Modal.swift"),
            encoding: .utf8
        )
        #expect(!source.contains("ViewThatFits"), "ViewThatFits picks the scrolling branch and fills the window")
        #expect(source.contains("ModalFit.scrolls("), "the body scrolls only when ModalFit says it is taller")
        #expect(source.contains("ModalFit.height("), "the scrolling body is given min(content, available)")
        let scrolls = source.components(separatedBy: "ListScroll").count - 1 + source
            .components(separatedBy: "ScrollView").count - 1
        #expect(scrolls == 1, "one scroll in the card, inside the ModalFit branch; found \(scrolls)")
    }
}
