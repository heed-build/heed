import Foundation
@testable import HeedCore
import Testing

/// The slider a peer sits on, and what each ask needs of it: the agent's own word for the call, never its text.
struct PeerLevelTests {
    private static func ask(
        tool: String,
        kind: ACPToolKind? = nil,
        channel: PermissionAsk.Channel = .hook
    ) -> PermissionAsk {
        PermissionAsk(id: "a", session: "s", agent: "claude", tool: tool, askedAt: Date(), channel: channel, kind: kind)
    }

    @Test func theSliderRunsFromWatchingToApprovingAnything() {
        #expect(PeerLevel.allCases == [.watch, .approveReads, .approveEdits, .approveAll])
        #expect(PeerLevel.watch < .approveReads && .approveReads < .approveEdits && .approveEdits < .approveAll)
    }

    @Test func eachLevelHasItsConfigWordAndOnlyThatWord() {
        for level in PeerLevel.allCases {
            #expect(PeerLevel(word: level.word) == level)
        }
        #expect(PeerLevel(word: "Approve-All") == .approveAll)
        #expect(PeerLevel(word: "everything") == nil)
        #expect(PeerLevel(word: "") == nil)
    }

    @Test func aLevelAllowsExactlyTheNeedsAtOrBelowIt() {
        let table: [(PeerLevel, [PeerNeed])] = [
            (.watch, []),
            (.approveReads, [.read]),
            (.approveEdits, [.read, .edit]),
            (.approveAll, [.read, .edit, .all]),
        ]
        for (level, allowed) in table {
            for need in [PeerNeed.read, .edit, .all] {
                #expect(level.allows(need) == allowed.contains(need), "\(level) vs \(need)")
            }
        }
    }

    @Test func anAcpAgentsOwnKindDecidesWhatItNeeds() {
        let expected: [ACPToolKind: PeerNeed] = [
            .read: .read, .search: .read, .think: .read,
            .edit: .edit, .delete: .edit, .move: .edit,
            .execute: .all, .fetch: .all, .switchMode: .all, .other: .all,
        ]
        #expect(Set(expected.keys) == Set([
            .read,
            .search,
            .think,
            .edit,
            .delete,
            .move,
            .execute,
            .fetch,
            .switchMode,
            .other,
        ]))
        for (kind, need) in expected {
            #expect(Self.ask(tool: "anything", kind: kind).peerNeed == need, "\(kind)")
        }
    }

    @Test func theKindWinsOverTheFlattenedToolName() {
        // A helper's execute is shown as `Bash`, an ACP read as `Read`: the kind is what the agent said, the tool is
        // what heed made of it. A delete shown as `Edit` still needs an edit; a kind that says execute needs all even
        // when the tool name reads like a file tool.
        #expect(Self.ask(tool: "Read", kind: .execute).peerNeed == .all)
        #expect(Self.ask(tool: "Bash", kind: .read).peerNeed == .read)
    }

    @Test func aHooksToolNameFallsBackToTheFileToolsAndNothingElse() {
        for tool in ["Read", "Glob", "Grep", "LS", "NotebookRead"] {
            #expect(Self.ask(tool: tool).peerNeed == .read, "\(tool)")
        }
        for tool in ["Edit", "MultiEdit", "Write", "NotebookEdit", "apply_patch"] {
            #expect(Self.ask(tool: tool).peerNeed == .edit, "\(tool)")
        }
        for tool in [
            "Bash",
            "WebFetch",
            "WebSearch",
            "Task",
            "mcp__github__create_pull_request",
            "",
            "read",
            "a tool",
        ] {
            #expect(Self.ask(tool: tool).peerNeed == .all, "\(tool)")
        }
    }

    @Test func theCommandsTextNeverLowersWhatAnAskNeeds() {
        var shell = Self.ask(tool: "Bash")
        shell.command = "cat README.md"
        #expect(shell.peerNeed == .all)
        #expect(!PeerLevel.approveEdits.allows(shell.peerNeed))
    }

    @Test func aScreenAskCannotBeAnsweredFromAPeerAtAnyLevel() {
        #expect(!Self.ask(tool: "Read", channel: .screen).peerAnswerable)
        #expect(Self.ask(tool: "Read", channel: .hook).peerAnswerable)
        #expect(Self.ask(tool: "Read", kind: .read, channel: .helper).peerAnswerable)
    }

    @Test func anAskWrittenBeforeKindExistedStillDecodes() throws {
        let old = Self.ask(tool: "Edit")
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json["kind"] = nil
        let decoded = try JSONDecoder().decode(PermissionAsk.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.kind == nil)
        #expect(decoded.peerNeed == .edit)
    }

    @Test func theKindSurvivesTheWire() throws {
        let sent = Self.ask(tool: "Edit", kind: .delete, channel: .helper)
        let back = try JSONDecoder().decode(PermissionAsk.self, from: JSONEncoder().encode(sent))
        #expect(back.kind == .delete)
        #expect(back.peerNeed == .edit)
    }
}
