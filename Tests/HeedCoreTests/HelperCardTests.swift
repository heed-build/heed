import Foundation
@testable import HeedCore
import Testing

/// The Helpers card: a row per helper, a name, a count, one button.
struct HelperCardTests {
    private let now = Date(timeIntervalSince1970: 2_000_000)
    private func end(_ id: String, days: Double) -> SideLooseEnd {
        SideLooseEnd(id: id, kind: .followUp, text: id, raisedAt: now.addingTimeInterval(-days * 86400), sources: [])
    }

    private let faces = [HelperRow.Face(id: "skeptic", name: "Skeptic"), .init(id: "purist", name: "Purist")]

    @Test func twoQuietRows() {
        let rows = HelperCard.rows(
            looseEnds: [end("a", days: 9), end("b", days: 8), end("c", days: 1), end("d", days: 0)],
            opinions: .init(faces: faces), hidden: [], now: now
        )
        #expect(rows.map(\.id) == [.secondOpinions, .looseEnds])
        #expect(rows[0].button == "Ask")
        #expect(rows[0].count == nil)
        #expect(rows[1].count == 4)
        #expect(rows[1].note == "2 are over a week old")
        #expect(rows[1].button == "Tackle")
    }

    @Test func nothingLeftAndNobodyToAskMeansNoCard() {
        #expect(HelperCard.rows(looseEnds: [], opinions: nil, hidden: [], now: now).isEmpty)
        #expect(HelperCard.rows(looseEnds: [], opinions: .init(faces: []), hidden: [], now: now).isEmpty)
    }

    @Test func aVerdictTurnsAskIntoOpenWithTheConcerns() {
        let rows = HelperCard.rows(
            looseEnds: [], opinions: .init(faces: faces, concerns: 2), hidden: [], now: now
        )
        #expect(rows[0].button == "Open")
        #expect(rows[0].count == 2)
        let happy = HelperCard.rows(looseEnds: [], opinions: .init(faces: faces, concerns: 0), hidden: [], now: now)
        #expect(happy[0].count == nil)
        #expect(happy[0].note == "everyone is happy")
    }

    @Test func neverHereLeavesAHelperOut() {
        let rows = HelperCard.rows(
            looseEnds: [end("a", days: 1)], opinions: .init(faces: faces), hidden: [.looseEnds], now: now
        )
        #expect(rows.map(\.id) == [.secondOpinions])
    }

    @Test func theMenuOffersNeverForWhatShowsAndBringsBackWhatIsHidden() {
        let menu = HelperCard.menu(shown: [.secondOpinions], hidden: [.looseEnds])
        #expect(menu.map(\.title) == ["Never here: Second opinions", "Show Loose ends again"])
        #expect(menu[0].command.name == "helpers.never")
        #expect(menu[1].command.argument == "loose-ends")
    }
}
