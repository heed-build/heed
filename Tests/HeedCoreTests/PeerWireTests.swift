import Foundation
@testable import HeedCore
import HeedWire
import Testing

/// The wire between heeds and phones. The golden lines are the contract a Kotlin or Swift client is written against:
/// change one and the protocol version changes with it.
struct PeerWireTests {
    private static let epoch = Date(timeIntervalSince1970: 0)

    private static func line(_ value: some Encodable) throws -> String {
        try String(decoding: PeerCoding.line(value), as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    private static let session = PeerSession(
        id: "s1", title: "Fix", agent: "claude", state: "blocked", needsYou: true, group: "Needs you",
        lastActivity: epoch
    )
    private static let ask = PeerAsk(
        id: "a1", session: "s1", tool: "Bash", title: "Run a command", subject: "npm test", needs: .approveAll,
        askedAt: epoch
    )
    private static let sessionJSON =
        #"{"activity":"","agent":"claude","group":"Needs you","id":"s1","lastActivity":"1970-01-01T00:00:00Z","#
            + #""needsYou":true,"state":"blocked","title":"Fix"}"#
    private static let askJSON =
        #"{"answerable":true,"askedAt":"1970-01-01T00:00:00Z","id":"a1","needs":"approve-all","session":"s1","#
            + #""subject":"npm test","title":"Run a command","tool":"Bash"}"#

    @Test func theRequestsHaveTheirGoldenLines() throws {
        #expect(try Self.line(PeerRequest.hello(id: 1, version: 1, machine: "pixel"))
            == #"{"id":1,"machine":"pixel","type":"hello","version":1}"#)
        #expect(try Self.line(PeerRequest.approve(id: 2, ask: "a1", allow: true))
            == #"{"allow":true,"ask":"a1","id":2,"type":"approve"}"#)
        #expect(try Self.line(PeerRequest.resync(id: 3)) == #"{"id":3,"type":"resync"}"#)
    }

    @Test func theEventsHaveTheirGoldenLines() throws {
        #expect(try Self.line(PeerEvent.hello(id: 1, version: 1, machine: "mini", level: .approveReads))
            == #"{"id":1,"level":"approve-reads","machine":"mini","type":"hello","version":1}"#)
        #expect(try Self.line(PeerEvent.snapshot(seq: 1, sessions: [Self.session], asks: [Self.ask]))
            == #"{"asks":[\#(Self.askJSON)],"seq":1,"sessions":[\#(Self.sessionJSON)],"type":"snapshot"}"#)
        #expect(try Self.line(PeerEvent.diff(seq: 2, PeerDiff(asksRemoved: ["a1"])))
            == #"{"diff":{"asksRemoved":["a1"],"asksUpserted":[],"sessionsRemoved":[],"sessionsUpserted":[]},"#
            + #""seq":2,"type":"diff"}"#)
        #expect(try Self.line(PeerEvent.reply(id: 2, PeerReply(.ok)))
            == #"{"id":2,"reply":{"status":"ok"},"type":"reply"}"#)
        #expect(try Self.line(PeerEvent.reply(
            id: 2,
            PeerReply(.refused, reason: "needs approve-all", needs: .approveAll)
        ))
            ==
            #"{"id":2,"reply":{"needs":"approve-all","reason":"needs approve-all","status":"refused"},"type":"reply"}"#)
        #expect(try Self.line(PeerEvent.reply(id: 2, PeerReply(.alreadyResolved)))
            == #"{"id":2,"reply":{"status":"already_resolved"},"type":"reply"}"#)
        #expect(try Self.line(PeerEvent.reply(id: 2, PeerReply(.unknownAsk)))
            == #"{"id":2,"reply":{"status":"unknown_ask"},"type":"reply"}"#)
    }

    @Test func everyLineReadsBackAsItWasSent() throws {
        let requests: [PeerRequest] = [
            .hello(id: 1, version: 1, machine: "pixel"), .approve(id: 2, ask: "a1", allow: false), .resync(id: 3),
        ]
        for request in requests {
            #expect(try PeerCoding.decode(PeerRequest.self, line: PeerCoding.line(request)) == request)
        }
        let events: [PeerEvent] = [
            .hello(id: 1, version: 1, machine: "mini", level: .watch),
            .snapshot(seq: 1, sessions: [Self.session], asks: [Self.ask]),
            .diff(seq: 2, PeerDiff(sessionsUpserted: [Self.session], sessionsRemoved: ["s0"], asksRemoved: ["a0"])),
            .reply(id: 2, PeerReply(.refused, reason: "no", needs: .approveEdits)),
            .reply(id: 3, PeerReply(.error, reason: "not understood")),
        ]
        for event in events {
            #expect(try PeerCoding.decode(PeerEvent.self, line: PeerCoding.line(event)) == event)
        }
    }

    @Test func aLineOfAnUnknownTypeOrLevelIsRefusedNotGuessed() {
        func request(_ json: String) -> Bool { (try? PeerCoding.decode(PeerRequest.self, line: Data(json.utf8))) != nil
        }
        func event(_ json: String) -> Bool { (try? PeerCoding.decode(PeerEvent.self, line: Data(json.utf8))) != nil }
        #expect(request(#"{"id":1,"type":"resync"}"#))
        #expect(!request(#"{"id":1,"type":"launch"}"#))
        #expect(!request(#"{"type":"resync"}"#))
        #expect(!request(#"{"id":1,"type":"approve","ask":"a"}"#))
        #expect(event(#"{"id":1,"level":"approve-all","machine":"m","type":"hello","version":1}"#))
        #expect(!event(#"{"id":1,"level":"root","machine":"m","type":"hello","version":1}"#))
        #expect(!event(#"{"id":1,"level":2,"machine":"m","type":"hello","version":1}"#))
        #expect(!event(#"{"type":"explode"}"#))
    }

    @Test func aLevelIsItsWordOnTheWire() throws {
        for level in PeerLevel.allCases {
            #expect(try Self.line(["level": level]) == #"{"level":"\#(level.word)"}"#)
        }
    }

    @Test func anEmptyDiffSaysSo() {
        #expect(PeerDiff().isEmpty)
        #expect(!PeerDiff(asksRemoved: ["a"]).isEmpty)
        #expect(!PeerDiff(sessionsUpserted: [Self.session]).isEmpty)
    }

    // MARK: Built from what heed has

    private func permission(
        _ tool: String, kind: ACPToolKind? = nil, channel: PermissionAsk.Channel = .hook
    ) -> PermissionAsk {
        PermissionAsk(
            id: "a1", session: "s1", agent: "claude", tool: tool,
            command: tool == "Bash" ? "npm test\nnpm run lint" : nil,
            paths: tool == "Read" ? ["/tmp/x"] : [], askedAt: Self.epoch, channel: channel, kind: kind
        )
    }

    @Test func anAskCarriesWhatItNeedsFromTheAgentsOwnWord() {
        let bash = PeerAsk(permission("Bash"))
        #expect(bash.needs == .approveAll && bash.title == "Run a command" && bash.subject == "npm test")
        #expect(PeerAsk(permission("Read")).needs == .approveReads)
        #expect(PeerAsk(permission("Edit")).needs == .approveEdits)
        #expect(PeerAsk(permission("Bash", kind: .read, channel: .helper)).needs == .approveReads)
    }

    @Test func aScreenAskIsMarkedUnanswerableAndALongSubjectIsCapped() {
        #expect(!PeerAsk(permission("Read", channel: .screen)).answerable)
        #expect(PeerAsk(permission("Read")).answerable)
        var long = permission("Bash")
        long.command = String(repeating: "x", count: 5000)
        #expect(PeerAsk(long).subject.count <= PermissionAsk.commandLimit)
    }

    @Test func aSessionLeavesItsFolderBehind() {
        let control = ControlSession(
            id: "s1", title: "Fix", agent: "claude", state: "working", needsYou: false, group: "Working",
            directory: "/Users/me/secret", repo: "o/r", branch: "b", host: "mini", activity: "editing",
            lastActivity: Self.epoch
        )
        let peer = PeerSession(control)
        #expect(peer.id == "s1" && peer.repo == "o/r" && peer.host == "mini" && peer.activity == "editing")
        let json = (try? Self.line(peer)) ?? ""
        #expect(!json.contains("secret") && !json.contains("directory"))
    }
}
