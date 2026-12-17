import Foundation
@testable import HeedCore
import Testing

/// Reading the end of a Claude Code or codex transcript into what a handover brief needs.
struct TranscriptDigestTests {
    private func lines(_ objects: [[String: Any]]) -> [Data] {
        objects.compactMap { try? JSONSerialization.data(withJSONObject: $0) }
    }

    private func claude(_ role: String, _ content: Any, extra: [String: Any] = [:]) -> [String: Any] {
        ["type": role, "message": ["role": role, "content": content]].merging(extra) { _, new in new }
    }

    @Test func claudeTurnsToolsAndFilesAreReadAndNoiseIsLeftOut() {
        let digest = TranscriptReader.parse(agent: "claude", path: "/p", lines: lines([
            claude("user", "Fix the anchors"),
            claude("user", "<command-name>/clear</command-name>"),
            claude("assistant", [
                ["type": "text", "text": "Looking."],
                ["type": "tool_use", "name": "Read", "input": ["file_path": "/r/a.md"]],
                ["type": "tool_use", "name": "Edit", "input": ["file_path": "/r/a.md"]],
                ["type": "tool_use", "name": "Bash", "input": ["command": "mise run test\nsecond line"]],
            ]),
            claude("user", [["type": "tool_result", "content": "ok"]]),
            claude("assistant", [["type": "text", "text": "subagent chatter"]], extra: ["isSidechain": true]),
            claude("assistant", [["type": "text", "text": "Done with the edit."]]),
        ]))
        #expect(digest.turns.map(\.text) == ["Fix the anchors", "Looking.", "Done with the edit."])
        #expect(digest.recentTools == ["Read /r/a.md", "Edit /r/a.md", "Bash mise run test second line"])
        #expect(digest.filesTouched == ["/r/a.md"])
        #expect(digest.toolTotals.first == .init("Bash", 1) || digest.toolTotals.count == 3)
        #expect(digest.lastAssistant == "Done with the edit.")
        #expect(digest.endedOnError == nil)
    }

    @Test func aTranscriptThatEndsOnALimitErrorSaysSoUntilTheAgentGoesOn() {
        let error = claude(
            "assistant", [["type": "text", "text": "You've hit your session limit · resets 6:20pm"]],
            extra: ["isApiErrorMessage": true]
        )
        let ended = TranscriptReader.parse(agent: "claude", path: "/p", lines: lines([claude("user", "go"), error]))
        #expect(ended.endedOnError == "You've hit your session limit · resets 6:20pm")
        let later = TranscriptReader.parse(agent: "claude", path: "/p", lines: lines([
            error, claude("assistant", [["type": "text", "text": "back again"]]),
        ]))
        #expect(later.endedOnError == nil)
    }

    @Test func codexMessagesCallsAndPatchesAreRead() {
        func item(_ payload: [String: Any]) -> [String: Any] { ["type": "response_item", "payload": payload] }
        let digest = TranscriptReader.parse(agent: "codex", path: "/p", lines: lines([
            item([
                "type": "message",
                "role": "user",
                "content": [["type": "input_text", "text": "<environment_context>x"]],
            ]),
            item(["type": "message", "role": "user", "content": [["type": "input_text", "text": "Fix it"]]]),
            item(["type": "function_call", "name": "shell", "arguments": "{\"command\":[\"bash\",\"-lc\",\"ls\"]}"]),
            item([
                "type": "custom_tool_call",
                "name": "apply_patch",
                "input": "*** Begin Patch\n*** Update File: a/b.swift\n@@\n*** End Patch",
            ]),
            item(["type": "message", "role": "assistant", "content": [["type": "output_text", "text": "Patched."]]]),
            ["type": "event_msg", "payload": ["type": "error", "message": "You've hit your usage limit."]],
        ]))
        #expect(digest.turns.map(\.text) == ["Fix it", "Patched."])
        #expect(digest.recentTools.first == "shell bash -lc ls")
        #expect(digest.filesTouched == ["a/b.swift"])
        #expect(digest.endedOnError == "You've hit your usage limit.")
    }

    @Test func aFileIsReadFromItsTailAndAMissingOrEmptyOneIsNil() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("heed-tr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("t.jsonl")
        var text = ""
        for index in 0 ..< 4000 {
            let line = try JSONSerialization.data(withJSONObject: claude(
                "user",
                "turn \(index) " + String(repeating: "x", count: 300)
            ))
            text += String(decoding: line, as: UTF8.self) + "\n"
        }
        try text.write(to: file, atomically: true, encoding: .utf8)
        let digest = try #require(TranscriptReader.digest(agent: "claude", path: file.path))
        #expect(digest.tailOnly)
        #expect(digest.turns.last?.text.hasPrefix("turn 3999") == true)
        #expect(TranscriptReader.digest(agent: "claude", path: folder.appendingPathComponent("nope").path) == nil)
        try "".write(to: folder.appendingPathComponent("e.jsonl"), atomically: true, encoding: .utf8)
        #expect(TranscriptReader.digest(agent: "claude", path: folder.appendingPathComponent("e.jsonl").path) == nil)
    }

    @Test func theLocatorFindsClaudeAndCodexFilesAndNothingForTheRest() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("heed-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let claude = home.appendingPathComponent(".claude/projects/\(AgentIntegration.claudeProjectFolder("/wt/a.b"))")
        let codex = home.appendingPathComponent(".codex/sessions/2026/12/16")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: codex, withIntermediateDirectories: true)
        try "{}".write(to: claude.appendingPathComponent("abc.jsonl"), atomically: true, encoding: .utf8)
        try "{}".write(
            to: codex.appendingPathComponent("rollout-2026-12-16T10-00-00-xyz.jsonl"),
            atomically: true,
            encoding: .utf8
        )
        #expect(TranscriptLocator
            .path(agent: "claude", sessionID: "abc", directory: "/wt/a.b", home: home.path) == claude
            .appendingPathComponent("abc.jsonl").path)
        #expect(TranscriptLocator
            .path(agent: "claude", sessionID: "abc", directory: "/elsewhere", home: home.path) != nil)
        #expect(TranscriptLocator.path(agent: "codex", sessionID: "xyz", directory: nil, home: home.path)?
            .hasSuffix("-xyz.jsonl") == true)
        #expect(TranscriptLocator.path(agent: "gemini", sessionID: "abc", directory: "/wt/a.b", home: home.path) == nil)
        #expect(TranscriptLocator.path(agent: "claude", sessionID: "../abc", directory: nil, home: home.path) == nil)
        #expect(TranscriptLocator.path(agent: "claude", sessionID: nil, directory: nil, home: home.path) == nil)
    }
}
