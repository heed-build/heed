import Foundation
@testable import HeedCore
import Synchronization
import Testing

/// The service end to end against a fake connection, host and tailnet: who is let in, what they are told, what they
/// may answer, and what happens when config changes under a live connection.
struct PeerServiceTests {
    private static let epoch = Date(timeIntervalSince1970: 0)
    private static let me: Int64 = 1001

    /// A connection the test drives: `feed` sends a line as the peer, `next` waits for the next line the service sent.
    final class FakeConnection: PeerConnection, @unchecked Sendable {
        let remoteAddress: String
        let lines: AsyncStream<Data>
        private let input: AsyncStream<Data>.Continuation
        private let sent: AsyncStream<Data>
        private let output: AsyncStream<Data>.Continuation
        private let state = Mutex((closed: false, reads: 0))
        private var iterator: AsyncStream<Data>.Iterator

        init(address: String = "100.64.0.12") {
            remoteAddress = address
            var input: AsyncStream<Data>.Continuation!
            lines = AsyncStream { input = $0 }
            self.input = input
            var output: AsyncStream<Data>.Continuation!
            sent = AsyncStream { output = $0 }
            self.output = output
            iterator = sent.makeAsyncIterator()
        }

        var closed: Bool { state.withLock(\.closed) }

        func feed(_ request: PeerRequest) {
            input.yield((try? PeerCoding.line(request).dropLast()).map { Data($0) } ?? Data())
        }

        func feedRaw(_ text: String) { input.yield(Data(text.utf8)) }

        func peerLeaves() { input.finish() }

        func send(_ line: Data) async -> Bool {
            if closed { return false }
            output.yield(line)
            return true
        }

        func close() {
            state.withLock { $0.closed = true }
            input.finish()
            output.finish()
        }

        /// The next event the service sent, or nil when the connection closed first. A service that sends nothing
        /// is a failure by name, not a hung suite.
        func next(sourceLocation: SourceLocation = #_sourceLocation) async throws -> PeerEvent? {
            try await finished(Task<PeerEvent?, any Error> { await self.rawNext() }, sourceLocation: sourceLocation)
        }

        private func rawNext() async -> PeerEvent? {
            guard let line = await iterator.next() else { return nil }
            return try? PeerCoding.decode(PeerEvent.self, line: line.dropLast())
        }
    }

    final class FakeHost: PeerHost, @unchecked Sendable {
        let machine = "laptop"
        private let store = Mutex(PeerState())
        private let answers = Mutex<[(ask: String, allow: Bool, by: String)]>([])
        private let resolved = Mutex<Set<String>>([])

        var current: PeerState {
            get { store.withLock { $0 } }
            set { store.withLock { $0 = newValue } }
        }

        var answered: [(ask: String, allow: Bool, by: String)] { answers.withLock { $0 } }
        func resolveElsewhere(_ ask: String) { resolved.withLock { _ = $0.insert(ask) } }

        func state() async -> PeerState { current }

        func answer(ask: String, allow: Bool, by peer: String) async -> PeerAnswer {
            if resolved.withLock({ $0.contains(ask) }) { return .alreadyResolved }
            answers.withLock { $0.append((ask, allow, peer)) }
            current.asks.removeAll { $0.id == ask }
            return .answered
        }
    }

    struct FakeTailnet: PeerIdentifying {
        var who: [String: PeerIdentity]
        var me: Int64? = PeerServiceTests.me
        func identify(address: String) async -> PeerIdentity? { who[address] }
        func selfUser() async -> Int64? { me }
    }

    /// The peers config a test can change while a connection is open.
    final class Peers: @unchecked Sendable {
        private let value: Mutex<[String: PeerConfig]>
        init(_ value: [String: PeerConfig]) { self.value = Mutex(value) }
        var current: [String: PeerConfig] {
            get { value.withLock { $0 } }
            set { value.withLock { $0 = newValue } }
        }
    }

    private static func ask(_ id: String, needs: PeerLevel, answerable: Bool = true) -> PeerAsk {
        PeerAsk(
            id: id, session: "s1", tool: "Bash", title: "Run a command", subject: "ls", needs: needs,
            answerable: answerable, askedAt: epoch
        )
    }

    private static let session = PeerSession(
        id: "s1", title: "Fix", agent: "claude", state: "blocked", needsYou: true, group: "Needs you",
        lastActivity: epoch
    )

    private static let mini = PeerIdentity(machine: "mini", dnsName: "mini.example-tailnet.ts.net", userID: me)

    final class Notes: @unchecked Sendable {
        private let list = Mutex<[PeerNote]>([])
        var all: [PeerNote] { list.withLock { $0 } }
        func add(_ note: PeerNote) { list.withLock { $0.append(note) } }
    }

    private struct Rig {
        let notes = Notes()
        let host: FakeHost
        let peers: Peers
        let clock: ManualClock
        let service: PeerService

        init(
            peers: [String: PeerConfig] = ["mini": PeerConfig(name: "mini", level: .approveEdits)],
            tailnet: FakeTailnet = FakeTailnet(who: ["100.64.0.12": PeerServiceTests.mini]),
            connections: Int = 16
        ) {
            let host = FakeHost()
            let config = Peers(peers)
            let clock = ManualClock()
            let notes = notes
            self.host = host
            self.peers = config
            self.clock = clock
            service = PeerService(
                host: host, identifier: tailnet, peers: { config.current }, maxConnections: connections,
                sleep: { try await clock.sleep(for: $0) }, record: { notes.add($0) }
            )
        }
    }

    /// Serves `connection` until it ends, as a failure and not a hang when it never does.
    static func done(_ service: PeerService, _ connection: FakeConnection) async throws {
        try await finished(Task<Void, any Error> { await service.serve(connection) })
    }

    static func wait(_ task: Task<Void, Never>) async throws {
        try await finished(Task<Void, any Error> { await task.value })
    }

    /// Serves `connection` and says hello; returns the task that serves it.
    @discardableResult
    private func connect(_ rig: Rig, _ connection: FakeConnection) -> Task<Void, Never> {
        let service = rig.service
        let task = Task { await service.serve(connection) }
        connection.feed(.hello(id: 1, version: PeerProtocol.version, machine: "whatever-it-says"))
        return task
    }

    // MARK: Who gets in

    @Test func aListedMachineOfYoursGetsHelloThenASnapshot() async throws {
        let rig = Rig()
        rig.host.current = PeerState(sessions: [Self.session], asks: [Self.ask("a1", needs: .approveReads)])
        let connection = FakeConnection()
        connect(rig, connection)
        #expect(try await connection.next() == .hello(id: 1, version: 1, machine: "laptop", level: .approveEdits))
        #expect(try await connection.next() == .snapshot(
            seq: 1, sessions: [Self.session], asks: [Self.ask("a1", needs: .approveReads)]
        ))
        connection.peerLeaves()
    }

    @Test func aMachineTheTailnetDoesNotKnowIsClosedWithoutReadingAByte() async throws {
        let rig = Rig()
        let connection = FakeConnection(address: "203.0.113.9")
        connection.feed(.hello(id: 1, version: 1, machine: "mini"))
        try await Self.done(rig.service, connection)
        #expect(connection.closed)
        #expect(try await connection.next() == nil)
        #expect(await rig.service.connections == 0)
    }

    @Test func aMachineOfAnotherUserOrNobodyListedIsClosedBeforeAnyReply() async throws {
        for who in [
            PeerIdentity(machine: "mini", dnsName: "mini.example-tailnet.ts.net", userID: 2002),
            PeerIdentity(machine: "stranger", dnsName: "stranger.example-tailnet.ts.net", userID: Self.me),
        ] {
            let rig = Rig(tailnet: FakeTailnet(who: ["100.64.0.99": who]))
            let connection = FakeConnection(address: "100.64.0.99")
            connection.feed(.hello(id: 1, version: 1, machine: "mini"))
            try await Self.done(rig.service, connection)
            #expect(connection.closed)
            #expect(try await connection.next() == nil)
        }
    }

    @Test func whatThePeerSaysItIsChangesNothing() async throws {
        // The tailnet says "mini"; the hello claims another name and a listed one: only the tailnet counts.
        let rig = Rig(peers: ["laptop2": PeerConfig(name: "laptop2", level: .approveAll)])
        let connection = FakeConnection()
        connection.feed(.hello(id: 1, version: 1, machine: "laptop2"))
        try await Self.done(rig.service, connection)
        #expect(connection.closed)
    }

    @Test func withoutKnowingWhoThisMacIsNobodyGetsIn() async throws {
        let rig = Rig(tailnet: FakeTailnet(who: ["100.64.0.12": Self.mini], me: nil))
        let connection = FakeConnection()
        connection.feed(.hello(id: 1, version: 1, machine: "mini"))
        try await Self.done(rig.service, connection)
        #expect(connection.closed)
    }

    // MARK: The conversation

    @Test func aWrongVersionIsToldSoAndClosed() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        let service = rig.service
        let task = Task { await service.serve(connection) }
        connection.feed(.hello(id: 5, version: 99, machine: "mini"))
        let reply = try await connection.next()
        guard case let .reply(id, body)? = reply else { Issue.record("no reply: \(String(describing: reply))"); return }
        #expect(id == 5 && body.status == .error && body.reason?.contains("99") == true)
        try await Self.wait(task)
        #expect(connection.closed)
    }

    @Test func aFirstLineThatIsNotHelloIsClosedAndNothingElseIsAnswered() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveReads)])
        let connection = FakeConnection()
        let service = rig.service
        let task = Task { await service.serve(connection) }
        connection.feed(.approve(id: 1, ask: "a1", allow: true))
        try await Self.wait(task)
        #expect(connection.closed)
        #expect(rig.host.answered.isEmpty)
    }

    @Test func aPeerThatNeverSaysHelloIsClosedWhenTheTimeoutPasses() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        let service = rig.service
        let task = Task { await service.serve(connection) }
        // Time moves only when the test says so; the service is waiting on its timeout.
        try await waitUntil { rig.clock.sleeping > 0 }
        rig.clock.advance(by: .seconds(5))
        try await Self.wait(task)
        #expect(connection.closed)
    }

    @Test func aLineThatIsNotARequestIsRefusedAndClosed() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        let service = rig.service
        let task = Task { await service.serve(connection) }
        connection.feedRaw("not json")
        let reply = try await connection.next()
        guard case let .reply(_, body)? = reply else { Issue.record("no reply"); return }
        #expect(body.status == .error)
        try await Self.wait(task)
        #expect(connection.closed)
    }

    @Test func aSecondHelloIsAnError() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        let task = connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.hello(id: 2, version: 1, machine: "mini"))
        let reply = try await connection.next()
        guard case let .reply(_, body)? = reply else { Issue.record("no reply"); return }
        #expect(body.status == .error)
        try await Self.wait(task)
    }

    // MARK: Diffs

    @Test func whatChangesIsSentOnceAsADiffAndNothingIsSentWhenNothingChanged() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        await rig.service.stateChanged()
        rig.host.current = PeerState(sessions: [Self.session], asks: [Self.ask("a1", needs: .approveReads)])
        await rig.service.stateChanged()
        #expect(try await connection.next() == .diff(seq: 2, PeerDiff(
            sessionsUpserted: [Self.session], asksUpserted: [Self.ask("a1", needs: .approveReads)]
        )))
        await rig.service.stateChanged()
        rig.host.current = PeerState()
        await rig.service.stateChanged()
        #expect(try await connection.next() == .diff(seq: 3, PeerDiff(sessionsRemoved: ["s1"], asksRemoved: ["a1"])))
        connection.peerLeaves()
    }

    @Test func aPeerThatHasNotSaidHelloHearsNoDiffs() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        let service = rig.service
        let task = Task { await service.serve(connection) }
        rig.host.current = PeerState(sessions: [Self.session])
        await rig.service.stateChanged()
        connection.close()
        try await Self.wait(task)
        #expect(try await connection.next() == nil)
    }

    @Test func resyncSendsAFreshSnapshotWithTheNextSeq() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        rig.host.current = PeerState(sessions: [Self.session])
        connection.feed(.resync(id: 2))
        #expect(try await connection.next() == .snapshot(seq: 2, sessions: [Self.session], asks: []))
        // The diff after it is against what the snapshot said.
        rig.host.current = PeerState()
        await rig.service.stateChanged()
        #expect(try await connection.next() == .diff(seq: 3, PeerDiff(sessionsRemoved: ["s1"])))
        connection.peerLeaves()
    }

    // MARK: Answering

    @Test func approvingAnAskWithinTheLevelAnswersItOnThisMac() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveEdits)])
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 7, ask: "a1", allow: true))
        #expect(try await connection.next() == .reply(id: 7, PeerReply(.ok)))
        #expect(rig.host.answered.count == 1)
        #expect(rig.host.answered[0].ask == "a1" && rig.host.answered[0].allow && rig.host.answered[0].by == "mini")
        // The answer took the ask away: the peer hears that too.
        #expect(try await connection.next() == .diff(seq: 2, PeerDiff(asksRemoved: ["a1"])))
        connection.peerLeaves()
    }

    @Test func aDenyIsPassedOnAsADeny() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveReads)])
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 7, ask: "a1", allow: false))
        _ = try await connection.next()
        #expect(rig.host.answered.map(\.allow) == [false])
        connection.peerLeaves()
    }

    @Test func anAskAboveThePeersLevelIsRefusedAndNeverReachesTheHost() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveAll)])
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 7, ask: "a1", allow: true))
        let reply = try await connection.next()
        guard case let .reply(7, body)? = reply else { Issue.record("no reply"); return }
        #expect(body.status == .refused && body.needs == .approveAll)
        #expect(rig.host.answered.isEmpty)
        connection.peerLeaves()
    }

    @Test func anAskNobodyCanAnswerFromAPeerIsRefusedAtTheTopLevelToo() async throws {
        let rig = Rig()
        rig.peers.current = ["mini": PeerConfig(name: "mini", level: .approveAll)]
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveAll, answerable: false)])
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 7, ask: "a1", allow: true))
        let reply = try await connection.next()
        guard case let .reply(7, body)? = reply else { Issue.record("no reply"); return }
        #expect(body.status == .refused)
        #expect(rig.host.answered.isEmpty)
        connection.peerLeaves()
    }

    @Test func aWatchingPeerCanAnswerNothing() async throws {
        let rig = Rig()
        rig.peers.current = ["mini": PeerConfig(name: "mini", level: .watch)]
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveReads)])
        let connection = FakeConnection()
        connect(rig, connection)
        #expect(try await connection.next() == .hello(id: 1, version: 1, machine: "laptop", level: .watch))
        _ = try await connection.next()
        connection.feed(.approve(id: 7, ask: "a1", allow: true))
        let reply = try await connection.next()
        guard case let .reply(7, body)? = reply else { Issue.record("no reply"); return }
        #expect(body.status == .refused)
        #expect(rig.host.answered.isEmpty)
        connection.peerLeaves()
    }

    @Test func anAskThatIsNotThereIsUnknownAndOneAnsweredFirstIsAlreadyResolved() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveReads)])
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 7, ask: "nope", allow: true))
        let unknown = try await connection.next()
        guard case let .reply(7, one)? = unknown else { Issue.record("no reply"); return }
        #expect(one.status == .unknownAsk)
        rig.host.resolveElsewhere("a1")
        connection.feed(.approve(id: 8, ask: "a1", allow: true))
        let late = try await connection.next()
        guard case let .reply(8, two)? = late else { Issue.record("no reply"); return }
        #expect(two.status == .alreadyResolved)
        #expect(rig.host.answered.isEmpty)
        connection.peerLeaves()
    }

    // MARK: Config changes under a live connection

    @Test func loweringAPeersLevelTakesHoldAtOnceOnAnOpenConnection() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveEdits), Self.ask("a2", needs: .approveEdits)])
        let connection = FakeConnection()
        connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 1, ask: "a1", allow: true))
        #expect(try await connection.next() == .reply(id: 1, PeerReply(.ok)))
        _ = try await connection.next()
        rig.peers.current = ["mini": PeerConfig(name: "mini", level: .watch)]
        connection.feed(.approve(id: 2, ask: "a2", allow: true))
        let reply = try await connection.next()
        guard case let .reply(2, body)? = reply else { Issue.record("no reply"); return }
        #expect(body.status == .refused)
        #expect(rig.host.answered.map(\.ask) == ["a1"])
        connection.peerLeaves()
    }

    @Test func removingAPeerFromConfigClosesItsConnectionAtItsNextRequest() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [Self.ask("a1", needs: .approveReads)])
        let connection = FakeConnection()
        let task = connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        rig.peers.current = [:]
        connection.feed(.approve(id: 1, ask: "a1", allow: true))
        try await Self.wait(task)
        #expect(connection.closed)
        #expect(rig.host.answered.isEmpty)
    }

    // MARK: What is recorded

    @Test func aTurnedAwayConnectionIsRecordedWithItsAddress() async throws {
        let rig = Rig()
        let unknown = FakeConnection(address: "203.0.113.9")
        try await Self.done(rig.service, unknown)
        #expect(rig.notes.all == [.rejected(address: "203.0.113.9")])
    }

    @Test func aPeerJoiningAnsweringAndLeavingLeavesItsTrail() async throws {
        let rig = Rig()
        rig.host.current = PeerState(asks: [
            Self.ask("a1", needs: .approveReads), Self.ask("a2", needs: .approveAll), Self.ask(
                "a3",
                needs: .approveReads
            ),
        ])
        let connection = FakeConnection()
        let task = connect(rig, connection)
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 2, ask: "a1", allow: true))
        _ = try await connection.next()
        _ = try await connection.next()
        connection.feed(.approve(id: 3, ask: "a2", allow: true))
        _ = try await connection.next()
        connection.feed(.approve(id: 4, ask: "gone", allow: false))
        _ = try await connection.next()
        rig.host.resolveElsewhere("a3")
        connection.feed(.approve(id: 5, ask: "a3", allow: false))
        _ = try await connection.next()
        connection.peerLeaves()
        try await Self.wait(task)
        let what = "Run a command · ls"
        #expect(rig.notes.all == [
            .joined(peer: "mini", level: .approveEdits),
            .answered(peer: "mini", level: .approveEdits, ask: "a1", what: what, allow: true, status: .ok),
            .answered(peer: "mini", level: .approveEdits, ask: "a2", what: what, allow: true, status: .refused),
            .answered(peer: "mini", level: .approveEdits, ask: "gone", what: nil, allow: false, status: .unknownAsk),
            .answered(
                peer: "mini",
                level: .approveEdits,
                ask: "a3",
                what: what,
                allow: false,
                status: .alreadyResolved
            ),
            .left(peer: "mini"),
        ])
    }

    @Test func aPeerThatNeverGreetedLeavesNoTrailOfLeaving() async throws {
        let rig = Rig()
        let connection = FakeConnection()
        let service = rig.service
        let task = Task { await service.serve(connection) }
        connection.close()
        try await Self.wait(task)
        #expect(rig.notes.all.isEmpty)
    }

    @Test func eachNoteBecomesACallLogRowThatSaysWhatHappened() {
        let at = Date(timeIntervalSince1970: 0)
        let rejected = PeerNote.rejected(address: "203.0.113.9").logged(at: at)
        #expect(rejected.caller == "connect" && rejected.failed)
        #expect(rejected.command == "refused a connection from 203.0.113.9")
        #expect(PeerNote.joined(peer: "mini", level: .approveEdits).logged(at: at)
            .command == "mini connected (approve-edits)")
        #expect(PeerNote.left(peer: "mini").logged(at: at).command == "mini left")
        func answered(_ allow: Bool, _ status: PeerReply.Status, what: String? = "Run a command · ls") -> LoggedCall {
            PeerNote.answered(peer: "mini", level: .approveEdits, ask: "a1", what: what, allow: allow, status: status)
                .logged(at: at)
        }
        #expect(answered(true, .ok).command == "mini allowed: Run a command · ls" && !answered(true, .ok).failed)
        #expect(answered(false, .ok).command == "mini denied: Run a command · ls")
        #expect(answered(true, .refused)
            .command == "mini tried to allow: Run a command · ls, refused: not within its level")
        #expect(answered(true, .refused).failed)
        #expect(answered(false, .alreadyResolved).command.contains("answered first by someone else"))
        #expect(answered(true, .unknownAsk, what: nil).command == "mini tried to allow an ask that is not there")
        #expect(answered(true, .ok).detail == ["peer": "mini", "level": "approve-edits", "ask": "a1", "result": "ok"])
    }

    // MARK: Stopping

    @Test func closingAllConnectionsEndsEveryOneOfThemEvenOneStillSayingHello() async throws {
        let rig = Rig()
        let greeted = FakeConnection()
        let greetedTask = connect(rig, greeted)
        _ = try await greeted.next()
        _ = try await greeted.next()
        let silent = FakeConnection()
        let service = rig.service
        let silentTask = Task { await service.serve(silent) }
        try await waitUntil { rig.clock.sleeping > 0 }
        await rig.service.closeAll()
        try await Self.wait(greetedTask)
        try await Self.wait(silentTask)
        #expect(greeted.closed && silent.closed)
        #expect(await rig.service.connections == 0)
    }

    // MARK: Limits

    @Test func connectionsPastTheCapAreClosedAndTheCountComesBackDown() async throws {
        let rig = Rig(connections: 1)
        let first = FakeConnection()
        let firstTask = connect(rig, first)
        _ = try await first.next()
        _ = try await first.next()
        let second = FakeConnection()
        try await Self.done(rig.service, second)
        #expect(second.closed && !first.closed)
        #expect(await rig.service.connections == 1)
        first.peerLeaves()
        try await Self.wait(firstTask)
        #expect(await rig.service.connections == 0)
    }
}
