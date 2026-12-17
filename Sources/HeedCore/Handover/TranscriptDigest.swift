import Foundation

/// What an agent's transcript says of a session, read from its tail and reduced: the last things typed and answered,
/// the
/// last tool calls, the files it wrote, and the error it ended on. A handover's brief is built from it
/// (`HandoverBrief`); nothing here calls a model.
public struct TranscriptDigest: Equatable, Sendable {
    public struct Turn: Equatable, Sendable {
        public enum Role: String, Sendable { case user, assistant }
        public var role: Role
        public var text: String

        public init(_ role: Role, _ text: String) {
            self.role = role
            self.text = text
        }
    }

    /// How often one tool was called in what was read.
    public struct ToolTotal: Equatable, Sendable {
        public var name: String
        public var count: Int

        public init(_ name: String, _ count: Int) {
            self.name = name
            self.count = count
        }
    }

    public var agent: String
    /// The transcript's file, for the new agent to open itself.
    public var path: String
    /// The last turns, oldest first.
    public var turns: [Turn] = []
    /// The last tool calls, one line each ("Edit Sources/A.swift", "Bash swift test"), oldest first.
    public var recentTools: [String] = []
    public var toolTotals: [ToolTotal] = []
    /// Files the agent wrote or edited, in the order it last touched them (at most `fileLimit`).
    public var filesTouched: [String] = []
    /// The agent's own error message the transcript ends on (a usage limit, an API error), when it does.
    public var endedOnError: String?
    /// Only the end of the file was read.
    public var tailOnly = false

    public static let fileLimit = 15
    public static let toolLimit = 12

    public init(agent: String, path: String) {
        self.agent = agent
        self.path = path
    }

    public var isEmpty: Bool { turns.isEmpty && recentTools.isEmpty && endedOnError == nil }

    /// The last assistant message.
    public var lastAssistant: String? { turns.last { $0.role == .assistant }?.text }
}

/// Where an agent keeps a session's transcript, for the agents heed can read.
public enum TranscriptLocator {
    /// The transcript file of the agent's own session `id`, or nil: not an agent heed reads, no id, or no such file.
    /// Claude: `~/.claude/projects/<folder>/<id>.jsonl`, else any project folder's (a session resumed elsewhere keeps
    /// writing where it began). Codex: `~/.codex/sessions/yyyy/mm/dd/rollout-<time>-<id>.jsonl`, newest day first.
    public static func path(
        agent: String, sessionID: String?, directory: String?, home: String = NSHomeDirectory()
    ) -> String? {
        guard let sessionID, !sessionID.isEmpty, !sessionID.contains("/") else { return nil }
        let files = FileManager.default
        switch agent {
        case "claude":
            if let directory {
                let direct = "\(home)/.claude/projects/\(AgentIntegration.claudeProjectFolder(directory))/\(sessionID).jsonl"
                if files.fileExists(atPath: direct) { return direct }
            }
            let root = "\(home)/.claude/projects"
            for folder in (try? files.contentsOfDirectory(atPath: root)) ?? [] {
                let candidate = "\(root)/\(folder)/\(sessionID).jsonl"
                if files.fileExists(atPath: candidate) { return candidate }
            }
            return nil
        case "codex":
            let root = "\(home)/.codex/sessions"
            func listing(_ path: String) -> [String] {
                ((try? files.contentsOfDirectory(atPath: path)) ?? []).sorted(by: >)
            }
            for year in listing(root) {
                for month in listing("\(root)/\(year)") {
                    for day in listing("\(root)/\(year)/\(month)") {
                        let folder = "\(root)/\(year)/\(month)/\(day)"
                        if let file = listing(folder).first(where: { $0.hasSuffix("-\(sessionID).jsonl") }) {
                            return "\(folder)/\(file)"
                        }
                    }
                }
            }
            return nil
        default:
            return nil
        }
    }

    /// Where the agents heed does not read keep theirs, for the brief to say so rather than guess.
    public static func note(agent: String) -> String {
        switch agent {
        case "claude", "codex": "its transcript was not found"
        default: "heed does not read \(agent)'s own history"
        }
    }
}

public enum TranscriptReader {
    /// How much of the file's end is read: the last turns are all a brief wants.
    public static let tailBytes = 800 * 1024

    /// The digest of the transcript at `path`, or nil when it cannot be read or holds nothing heed understands.
    /// File IO: call it off the main actor.
    public static func digest(agent: String, path: String, maxTurns: Int = 6) -> TranscriptDigest? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        var tailOnly = false
        if size > UInt64(tailBytes) {
            try? handle.seek(toOffset: size - UInt64(tailBytes))
            tailOnly = true
        } else {
            try? handle.seek(toOffset: 0)
        }
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return nil }
        var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
        // The first line of a tail starts mid-line.
        if tailOnly, !lines.isEmpty { lines.removeFirst() }
        var digest = parse(agent: agent, path: path, lines: lines, maxTurns: maxTurns)
        digest.tailOnly = tailOnly
        return digest.isEmpty ? nil : digest
    }

    /// The digest of transcript lines (one JSON object each), oldest first.
    public static func parse(
        agent: String, path: String, lines: [some DataProtocol], maxTurns: Int = 6
    ) -> TranscriptDigest {
        var digest = TranscriptDigest(agent: agent, path: path)
        var turns: [TranscriptDigest.Turn] = []
        var tools: [String] = []
        var totals: [String: Int] = [:]
        var touched: [String] = []
        var error: String?
        for line in lines {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
            let event: Event = switch agent {
            case "claude": claudeEvent(json)
            case "codex": codexEvent(json)
            default: Event()
            }
            if let turn = event.turn {
                turns.append(turn)
                // Anything said after an error means the agent went on.
                error = nil
            }
            if let failure = event.error { error = failure }
            for call in event.calls {
                error = nil
                tools.append(call.line)
                totals[call.name, default: 0] += 1
                for file in call.files {
                    touched.removeAll { $0 == file }
                    touched.append(file)
                }
            }
        }
        digest.turns = Array(turns.suffix(maxTurns))
        digest.recentTools = Array(tools.suffix(TranscriptDigest.toolLimit))
        digest.toolTotals = totals.map { TranscriptDigest.ToolTotal($0.key, $0.value) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
        digest.filesTouched = Array(touched.suffix(TranscriptDigest.fileLimit))
        digest.endedOnError = error
        return digest
    }

    struct Call {
        var name: String
        var line: String
        var files: [String] = []
    }

    struct Event {
        var turn: TranscriptDigest.Turn?
        var calls: [Call] = []
        var error: String?
    }

    // MARK: Claude Code

    /// A Claude Code transcript line: `{"type":"user"|"assistant","message":{"content":…}}`; what a subagent said
    /// (`isSidechain`) and what Claude Code records as user turns that nobody typed (commands, caveats, tool results)
    /// are left out. A failed API call is an assistant line with `isApiErrorMessage`.
    static func claudeEvent(_ json: [String: Any]) -> Event {
        var event = Event()
        guard json["isSidechain"] as? Bool != true, json["isMeta"] as? Bool != true,
              let type = json["type"] as? String, let message = json["message"] as? [String: Any]
        else { return event }
        let content = message["content"]
        let parts = (content as? [[String: Any]]) ?? []
        let text = (content as? String) ?? parts.filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }.joined(separator: "\n")
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch type {
        case "user":
            guard !trimmed.isEmpty, !trimmed.hasPrefix("<"),
                  !parts.contains(where: { $0["type"] as? String == "tool_result" })
            else { return event }
            event.turn = .init(.user, trimmed)
        case "assistant":
            if json["isApiErrorMessage"] as? Bool == true {
                event.error = trimmed.isEmpty ? (json["error"] as? String ?? "an API error") : trimmed
                return event
            }
            if !trimmed.isEmpty { event.turn = .init(.assistant, trimmed) }
            for part in parts where part["type"] as? String == "tool_use" {
                guard let name = part["name"] as? String else { continue }
                event.calls.append(claudeCall(name, part["input"] as? [String: Any] ?? [:]))
            }
        default:
            break
        }
        return event
    }

    private static func claudeCall(_ name: String, _ input: [String: Any]) -> Call {
        func first(_ keys: [String]) -> String? {
            keys.compactMap { input[$0] as? String }.first
        }
        let target = first(["file_path", "path", "notebook_path"])
        let detail = target ?? first(["command", "pattern", "query", "url", "description", "prompt"]) ?? ""
        let line = detail.isEmpty ? name : "\(name) \(oneLine(detail, limit: 100))"
        let writes = ["Edit", "Write", "MultiEdit", "NotebookEdit"].contains(name)
        return Call(name: name, line: line, files: writes ? target.map { [$0] } ?? [] : [])
    }

    // MARK: Codex

    /// A codex rollout line: `response_item` messages (`input_text` from you, `output_text` from the model),
    /// `function_call`s and `custom_tool_call`s (`apply_patch` names the files it writes), and `event_msg` errors.
    static func codexEvent(_ json: [String: Any]) -> Event {
        var event = Event()
        guard let type = json["type"] as? String, let payload = json["payload"] as? [String: Any] else { return event }
        let kind = payload["type"] as? String
        switch (type, kind) {
        case ("response_item", "message"):
            let role = payload["role"] as? String
            let text = ((payload["content"] as? [[String: Any]]) ?? []).compactMap { $0["text"] as? String }
                .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return event }
            if role == "assistant" {
                event.turn = .init(.assistant, text)
            } else if role == "user", !text.hasPrefix("<"), !text.hasPrefix("# AGENTS.md") {
                event.turn = .init(.user, text)
            }
        case ("response_item", "function_call"), ("response_item", "local_shell_call"):
            let name = payload["name"] as? String ?? "shell"
            let arguments = payload["arguments"] as? String ?? ""
            let command = (try? JSONSerialization.jsonObject(with: Data(arguments.utf8)) as? [String: Any])
                .flatMap { object -> String? in
                    if let list = object["command"] as? [String] { return list.joined(separator: " ") }
                    return object["command"] as? String ?? object["cmd"] as? String
                } ?? ""
            event.calls.append(Call(
                name: name,
                line: command.isEmpty ? name : "\(name) \(oneLine(command, limit: 100))"
            ))
        case ("response_item", "custom_tool_call"):
            let name = payload["name"] as? String ?? "tool"
            let input = payload["input"] as? String ?? ""
            let files = patchFiles(in: input)
            let line = files.isEmpty ? name : "\(name) \(files.joined(separator: ", "))"
            event.calls.append(Call(name: name, line: oneLine(line, limit: 120), files: files))
        case ("event_msg", "error"), ("event_msg", "stream_error"):
            if let message = payload["message"] as? String, !message.isEmpty { event.error = message }
        default:
            break
        }
        return event
    }

    /// The paths an `apply_patch` body adds, updates or deletes (`*** Update File: path`).
    static func patchFiles(in patch: String) -> [String] {
        patch.split(separator: "\n").compactMap { line -> String? in
            for marker in ["*** Add File: ", "*** Update File: ", "*** Delete File: "] where line.hasPrefix(marker) {
                return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
            }
            return nil
        }
    }

    static func oneLine(_ text: String, limit: Int) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return flat.count > limit ? String(flat.prefix(limit - 1)) + "…" : flat
    }
}
