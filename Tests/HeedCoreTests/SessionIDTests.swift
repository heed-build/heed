import Foundation
@testable import HeedCore
import Testing

struct SessionIDTests {
    private let keys = ["gs", "gb", "gG", "gr", "gi"]

    private func session(_ id: String, shortID: String? = nil, created: TimeInterval = 0) -> Session {
        var made = Session(
            id: id, title: id, repos: [Fixtures.docsToolkit], branch: id, agent: "claude",
            state: ObservedState(.working), createdAt: Date(timeIntervalSince1970: created)
        )
        made.shortID = shortID
        return made
    }

    private func upserted(_ changes: [DomainChange]) -> [Session] {
        changes.compactMap { if case let .sessionUpserted(session) = $0 { session } else { nil } }
    }

    // MARK: The pool

    @Test func noIDStartsWithAViewKeyLetterAndAllAreTwoLettersAndDistinct() {
        let all = SessionIDs.candidates()
        #expect(Set(all).count == all.count)
        #expect(all.allSatisfy { $0.count == 2 && $0.allSatisfy { $0.isLowercase && $0.isASCII } })
        #expect(!all.contains { $0.hasPrefix("g") })
        #expect(all.first.map { "kstdnhmrlfjpwbcvz".contains($0.first!) && "aeiou".contains($0.last!) } == true)
        // Equal length and distinct: no id is a prefix of another.
        #expect(HintLabels.clash(in: all) == nil)
    }

    @Test func idsClashWithNoViewKey() {
        let all = SessionIDs.candidates()
        #expect(HintLabels.clash(in: all + keys.map { $0.lowercased() }) == nil)
    }

    @Test func rebindingViewKeysToOtherLettersKeepsIDsAwayFromThem() {
        let all = SessionIDs.candidates(reservedFirst: ["g", "v"])
        #expect(!all.contains { $0.hasPrefix("v") || $0.hasPrefix("g") })
    }

    // MARK: Assigning

    @Test func anIDIsTheSameForTheSameSessionAndFreeOfWhatIsTaken() {
        let first = SessionIDs.assign(sessionID: "s1", taken: [])
        #expect(first == SessionIDs.assign(sessionID: "s1", taken: []))
        let second = SessionIDs.assign(sessionID: "s1", taken: [first!])
        #expect(second != first)
        #expect(second != nil)
    }

    @Test func theNextFreeIDIsFoundWhenAlmostEverythingIsTaken() {
        let all = SessionIDs.candidates()
        let left = all[all.count / 2]
        let taken = Set(all).subtracting([left])
        #expect(SessionIDs.assign(sessionID: "s1", taken: taken) == left)
        #expect(SessionIDs.assign(sessionID: "s1", taken: Set(all)) == nil)
    }

    @Test func aNewSessionGetsAnIDWhenItIsCommitted() throws {
        let domain = Domain(sessions: [session("a", shortID: "ka")])
        let changes = SessionIDs.assigning([.sessionUpserted(session("b"))], in: domain)
        let made = try #require(upserted(changes).first)
        #expect(made.shortID != nil)
        #expect(made.shortID != "ka")
    }

    @Test func sessionsStartedTogetherGetDistinctIDs() {
        let batch = (0 ..< 40).map { DomainChange.sessionUpserted(session("s\($0)")) }
        let ids = upserted(SessionIDs.assigning(batch, in: Domain())).compactMap(\.shortID)
        #expect(ids.count == 40)
        #expect(Set(ids).count == 40)
    }

    @Test func aSessionKeepsItsIDThroughAnyEdit() throws {
        let domain = Domain(sessions: [session("a", shortID: "ka")])
        var renamed = session("a")
        renamed.title = "A new summary"
        renamed.pinned = true
        let kept = try #require(upserted(SessionIDs.assigning([.sessionUpserted(renamed)], in: domain)).first)
        #expect(kept.shortID == "ka")
        // Even an edit that arrives with another id cannot change it.
        var other = renamed
        other.shortID = "zu"
        #expect(upserted(SessionIDs.assigning([.sessionUpserted(other)], in: domain)).first?.shortID == "ka")
    }

    @Test func aSessionThatArrivesWithAnIDAnotherLiveSessionHoldsGetsANewOne() throws {
        let domain = Domain(sessions: [session("a", shortID: "ka")])
        let reopened = session("b", shortID: "ka")
        let made = try #require(upserted(SessionIDs.assigning([.sessionUpserted(reopened)], in: domain)).first)
        #expect(made.shortID != nil)
        #expect(made.shortID != "ka")
    }

    @Test func aReopenedSessionKeepsItsOldIDWhenNobodyTookIt() throws {
        let domain = Domain()
        let back = session("b", shortID: "mo")
        #expect(upserted(SessionIDs.assigning([.sessionUpserted(back)], in: domain)).first?.shortID == "mo")
    }

    @Test func changesWithoutSessionsPassThroughUntouched() {
        let changes: [DomainChange] = [.sessionRemoved("a"), .historyRemoved("b")]
        #expect(SessionIDs.assigning(changes, in: Domain()) == changes)
    }

    // MARK: Reuse

    @Test func aClosedSessionsIDIsReservedForAWhileThenFree() throws {
        let now = Date(timeIntervalSince1970: 100 * 86400)
        let closed = HistoryEntry(
            session: session("old", shortID: "ka"), closedAt: now.addingTimeInterval(-86400), outcome: .closed
        )
        let domain = Domain(history: [closed])
        #expect(SessionIDs.taken(in: domain, now: now) == ["ka"])
        let later = now.addingTimeInterval(SessionIDs.reuseAfter)
        #expect(SessionIDs.taken(in: domain, now: later).isEmpty)
        // A new session that would have been given it takes another while it is reserved.
        let probe = SessionIDs.assign(sessionID: "x", taken: [])
        let withProbeReserved = Domain(history: [
            HistoryEntry(session: session("old", shortID: probe), closedAt: now, outcome: .closed),
        ])
        let made = try #require(upserted(SessionIDs.assigning(
            [.sessionUpserted(session("x"))], in: withProbeReserved, now: now
        )).first)
        #expect(made.shortID != probe)
        let afterWhile = try #require(upserted(SessionIDs.assigning(
            [.sessionUpserted(session("x"))], in: withProbeReserved, now: now.addingTimeInterval(SessionIDs.reuseAfter)
        )).first)
        #expect(afterWhile.shortID == probe)
    }

    // MARK: Migration

    @Test func theMigrationGivesEverySessionAUniqueIDAndLeavesTheRest() {
        let old = (0 ..< 30).map { session("s\($0)", created: TimeInterval($0)) }
        let domain = Domain(sessions: old + [session("keeps", shortID: "ka", created: 99)])
        let migrated = domain.assigningSessionIDs()
        let ids = migrated.sessions.compactMap(\.shortID)
        #expect(ids.count == 31)
        #expect(Set(ids).count == 31)
        #expect(migrated.sessions.last?.shortID == "ka")
        #expect(migrated.sessions.map(\.id) == domain.sessions.map(\.id))
        // Running it again changes nothing.
        #expect(migrated.assigningSessionIDs() == migrated)
    }

    @Test func theMigrationMakesARepeatedIDUniqueAndTheOlderSessionKeepsIt() {
        let domain = Domain(sessions: [
            session("new", shortID: "ka", created: 50), session("old", shortID: "ka", created: 1),
        ])
        let migrated = domain.assigningSessionIDs()
        #expect(migrated.session("old")?.shortID == "ka")
        #expect(migrated.session("new")?.shortID != "ka")
        #expect(migrated.session("new")?.shortID != nil)
    }

    // MARK: Storage

    @Test func theIDIsStoredWithTheSessionAndOldRecordsStillLoad() throws {
        var made = session("a", shortID: "ti")
        let data = try JSONEncoder.heed.encode(made)
        #expect(try JSONDecoder.heed.decode(Session.self, from: data).shortID == "ti")
        made.shortID = nil
        let bare = try JSONEncoder.heed.encode(made)
        #expect(try JSONDecoder.heed.decode(Session.self, from: bare).shortID == nil)
    }

    // MARK: Finding and HINT

    @Test func goFindsASessionByItsIDInAnyCase() {
        let sessions = [session("a", shortID: "ka"), session("b", shortID: "mo")]
        #expect(SessionIDs.session(named: "MO", in: sessions)?.id == "b")
        #expect(SessionIDs.session(named: " ka ", in: sessions)?.id == "a")
        #expect(SessionIDs.session(named: "zz", in: sessions) == nil)
        #expect(SessionIDs.session(named: "", in: sessions) == nil)
        #expect(SessionIDs.session(named: "k", in: sessions) == nil)
    }

    @Test func goIsAnAliasForTheCommand() {
        let invocation = CommandAliases.resolve("go ka")
        #expect(invocation.name == "session.go")
        #expect(invocation.arguments == ["ka"])
        #expect(Commands.all.contains { $0.name == "session.go" })
    }

    @Test func idsPanesAndKeysFormOnePrefixFreeSetWhoseKeysJump() {
        let ids = ["ka", "mo", "ti", "pe", "wu"]
        let panes = HintLabels.generate(count: 3, avoiding: keys + ids)
        #expect(HintLabels.clash(in: ids + panes + keys.map { $0.lowercased() }) == nil)
        let labels = ids + panes
        #expect(HintTyping.type("k", typed: "", thenInsert: false, labels: labels, keys: keys)
            == .wait(typed: "k", thenInsert: false))
        #expect(HintTyping.type("a", typed: "k", thenInsert: false, labels: labels, keys: keys)
            == .jump(label: "ka", thenInsert: false))
        #expect(HintTyping.type("m", typed: "", thenInsert: false, labels: labels, keys: keys)
            == .wait(typed: "m", thenInsert: false))
        #expect(HintTyping.type("o", typed: "m", thenInsert: false, labels: labels, keys: keys)
            == .jump(label: "mo", thenInsert: false))
        // A view key still runs.
        #expect(HintTyping.type("b", typed: "g", thenInsert: false, labels: labels, keys: keys) == .run(keys: "gb"))
        // A wrong second letter keeps what was typed.
        #expect(HintTyping.type("x", typed: "k", thenInsert: false, labels: labels, keys: keys) == .stay)
    }

    @Test func titleCrumbKeepsTheIDWholeAndLeavesRoomForIt() {
        let crumb = TitleCrumb(id: "ti", lead: "docs-toolkit", main: "fix-anchors-redirects", tags: ["#2841"])
        let fitted = crumb.fitted(columns: 24)
        #expect(fitted.id == "ti")
        let without = TitleCrumb(lead: "docs-toolkit", main: "fix-anchors-redirects", tags: ["#2841"])
            .fitted(columns: 24)
        #expect(fitted.main.count <= without.main.count)
    }
}
