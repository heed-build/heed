import Foundation
@testable import HeedCore
import Testing

/// What a peer is told changed, and what it may answer.
struct PeerStateTests {
    private static let epoch = Date(timeIntervalSince1970: 0)

    private static func session(_ id: String, state: String = "working") -> PeerSession {
        PeerSession(
            id: id, title: id, agent: "claude", state: state, needsYou: false, group: "Working", lastActivity: epoch
        )
    }

    private static func ask(
        _ id: String, needs: PeerLevel = .approveReads, answerable: Bool = true
    ) -> PeerAsk {
        PeerAsk(
            id: id, session: "s1", tool: "Read", title: "Read a file", subject: "x", needs: needs,
            answerable: answerable, askedAt: epoch
        )
    }

    @Test func nothingChangedIsAnEmptyDiff() {
        let state = PeerState(sessions: [Self.session("a")], asks: [Self.ask("1")])
        #expect(state.diff(from: state).isEmpty)
        #expect(PeerState().diff(from: PeerState()).isEmpty)
    }

    @Test func newChangedAndGoneAreSeparated() {
        let old = PeerState(
            sessions: [Self.session("a"), Self.session("b"), Self.session("gone")], asks: [Self.ask("1"), Self.ask("2")]
        )
        let new = PeerState(
            sessions: [Self.session("a"), Self.session("b", state: "blocked"), Self.session("c")],
            asks: [Self.ask("2"), Self.ask("3")]
        )
        let diff = new.diff(from: old)
        #expect(diff.sessionsUpserted.map(\.id) == ["b", "c"])
        #expect(diff.sessionsRemoved == ["gone"])
        #expect(diff.asksUpserted.map(\.id) == ["3"])
        #expect(diff.asksRemoved == ["1"])
    }

    @Test func aChangedAskIsUpsertedNotRemoved() {
        let diff = PeerState(asks: [Self.ask("1", needs: .approveAll)]).diff(from: PeerState(asks: [Self.ask("1")]))
        #expect(diff.asksUpserted.map(\.needs) == [.approveAll])
        #expect(diff.asksRemoved.isEmpty)
    }

    @Test func applyingTheDiffToTheOldStateGivesTheNewOne() {
        let old = PeerState(sessions: [Self.session("a"), Self.session("x")], asks: [Self.ask("1")])
        let new = PeerState(sessions: [Self.session("a", state: "idle"), Self.session("y")], asks: [Self.ask("2")])
        let diff = new.diff(from: old)
        var sessions = old.sessions.filter { !diff.sessionsRemoved.contains($0.id) }
        for upsert in diff.sessionsUpserted {
            sessions.removeAll { $0.id == upsert.id }
            sessions.append(upsert)
        }
        #expect(Set(sessions) == Set(new.sessions))
    }

    @Test func theGateAllowsExactlyWhatTheLevelCovers() {
        let table: [(PeerLevel, PeerLevel, Bool)] = [
            (.watch, .approveReads, false), (.watch, .approveAll, false),
            (.approveReads, .approveReads, true), (.approveReads, .approveEdits, false),
            (.approveEdits, .approveReads, true), (.approveEdits, .approveEdits, true),
            (.approveEdits, .approveAll, false), (.approveAll, .approveAll, true),
        ]
        for (level, needs, allowed) in table {
            let refusal = PeerGate.refusal(level: level, ask: Self.ask("1", needs: needs))
            #expect((refusal == nil) == allowed, "\(level) vs \(needs)")
            if !allowed {
                #expect(refusal?.status == .refused && refusal?.needs == needs)
            }
        }
    }

    @Test func aMissingAskIsUnknownAndAnUnanswerableOneIsRefusedAtAnyLevel() {
        #expect(PeerGate.refusal(level: .approveAll, ask: nil)?.status == .unknownAsk)
        let screen = PeerGate.refusal(level: .approveAll, ask: Self.ask("1", answerable: false))
        #expect(screen?.status == .refused && screen?.needs == nil)
    }
}
