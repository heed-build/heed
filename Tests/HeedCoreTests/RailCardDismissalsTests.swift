import Foundation
@testable import HeedCore
import Testing

struct RailCardDismissalsTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aDismissedCardIsHiddenForThatSessionOnly() {
        var dismissals = RailCardDismissals()
        let print = RailCardDismissals.fingerprint("note-1", "Run the tests · seen in 3 sessions")
        #expect(!dismissals.isDismissed(.noteAdded, session: "s1", fingerprint: print))
        dismissals.dismiss(.noteAdded, session: "s1", fingerprint: print, now: now)
        #expect(dismissals.isDismissed(.noteAdded, session: "s1", fingerprint: print))
        #expect(!dismissals.isDismissed(.noteAdded, session: "s2", fingerprint: print))
        #expect(!dismissals.isDismissed(.undoes, session: "s1", fingerprint: print))
    }

    @Test func aCardThatChangedShowsAgain() {
        var dismissals = RailCardDismissals()
        let before = RailCardDismissals.fingerprint("note-1", "Run the tests · seen in 3 sessions")
        let after = RailCardDismissals.fingerprint("note-1", "Run the tests · seen in 4 sessions")
        dismissals.dismiss(.noteAdded, session: "s1", fingerprint: before, now: now)
        #expect(before != after)
        #expect(!dismissals.isDismissed(.noteAdded, session: "s1", fingerprint: after))
    }

    @Test func theUndoesFingerprintFollowsTheDecision() {
        let flag = Fixtures.Undoes.retryCap(session: "s1")
        var other = flag
        other.card = "another"
        var reworded = flag
        reworded.text = "No cap"
        #expect(flag.fingerprint == Fixtures.Undoes.retryCap(session: "s9").fingerprint)
        #expect(flag.fingerprint != other.fingerprint)
        #expect(flag.fingerprint != reworded.fingerprint)
    }

    @Test func itKeepsTheNewestAndForgetsASession() {
        var dismissals = RailCardDismissals()
        for index in 0 ..< RailCardDismissals.limit + 5 {
            dismissals.dismiss(
                .undoes, session: "s\(index)", fingerprint: "f", now: now.addingTimeInterval(Double(index))
            )
        }
        #expect(dismissals.entries.count == RailCardDismissals.limit)
        #expect(!dismissals.isDismissed(.undoes, session: "s0", fingerprint: "f"))
        #expect(dismissals.isDismissed(.undoes, session: "s204", fingerprint: "f"))
        dismissals.forget(session: "s204")
        #expect(!dismissals.isDismissed(.undoes, session: "s204", fingerprint: "f"))
        #expect(dismissals.isDismissed(.undoes, session: "s203", fingerprint: "f"))
    }

    @Test func itSurvivesARestartAndHoldsNoText() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("heed-dismissals-\(UUID().uuidString)/rail-card-dismissals.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var dismissals = RailCardDismissals()
        dismissals.dismiss(
            .noteAdded,
            session: "s1",
            fingerprint: RailCardDismissals.fingerprint("Run the tests"),
            now: now
        )
        try dismissals.save(to: url)
        #expect(RailCardDismissals.load(from: url) == dismissals)
        #expect(try !String(contentsOf: url, encoding: .utf8).contains("Run the tests"))
        #expect(RailCardDismissals.load(from: url.appendingPathExtension("missing")) == RailCardDismissals())
    }
}
