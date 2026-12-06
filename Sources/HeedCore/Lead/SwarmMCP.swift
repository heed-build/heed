import Foundation

/// The tools of a goal's ACP lead (L0 spike: `ask`, `note`, `report`).
public enum LeadTool: String, CaseIterable, Sendable {
    case ask, note, report

    private static let askText = "Ask the owner a question and offer the answers they can tap. Returns at once with "
        + "the question's id; the answer arrives as your next message. After asking, end your turn."

    public static var definitions: [JSONValue] {
        [
            [
                "name": "ask",
                "description": .string(askText),
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "question": ["type": "string", "description": "The question, one sentence."],
                        "options": [
                            "type": "array", "items": ["type": "string"],
                            "description": "Two to four short answers the owner can tap.",
                        ],
                    ],
                    "required": ["question", "options"],
                ],
            ],
            [
                "name": "note",
                "description": "A progress note: what you are doing now, in a line.",
                "inputSchema": [
                    "type": "object", "properties": ["text": ["type": "string"]], "required": ["text"],
                ],
            ],
            [
                "name": "report",
                "description": "A status report for the owner: what changed since the last one, and what comes next.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["since": ["type": "string"], "next": ["type": "string"]],
                    "required": ["since", "next"],
                ],
            ],
        ]
    }
}

/// `heed swarm mcp`: the lead's tools as a Model Context Protocol server over stdio (newline-delimited JSON-RPC 2.0).
/// Pure and synchronous as `RecallMCPServer` is: each `tools/call` goes to the app over the control socket with the
/// lead's token, and the app answers (`LeadSession.handle`).
public struct SwarmMCPServer {
    public static let name = "heed-swarm"
    public static let protocolVersions = RecallMCPServer.protocolVersions
    public static let instructions = "Tools for leading a goal: ask the owner a question with tappable answers, note "
        + "progress, report status. The owner reads them in heed."

    public typealias Call = (String, JSONValue?) -> RecallToolResult
    private let call: Call

    public init(call: @escaping Call) { self.call = call }

    public func handle(_ line: String) -> String? {
        guard let message = JSONValue.parse(line), case .object = message else {
            return RecallMCPServer.error(id: .null, code: -32700, "parse error")
        }
        let id = message["id"]
        guard let method = message["method"]?.string else {
            return id == nil ? nil : RecallMCPServer.error(id: id ?? .null, code: -32600, "invalid request")
        }
        guard let id else { return nil }
        switch method {
        case "initialize":
            let asked = message["params"]?["protocolVersion"]?.string
            let version = asked.flatMap { Self.protocolVersions.contains($0) ? $0 : nil } ?? Self.protocolVersions[0]
            return RecallMCPServer.result(id: id, [
                "protocolVersion": .string(version),
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": .string(Self.name), "version": "1"],
                "instructions": .string(Self.instructions),
            ])
        case "ping":
            return RecallMCPServer.result(id: id, [:])
        case "tools/list":
            return RecallMCPServer.result(id: id, ["tools": .array(LeadTool.definitions)])
        case "tools/call":
            guard let name = message["params"]?["name"]?.string else {
                return RecallMCPServer.error(id: id, code: -32602, "tools/call needs a tool name")
            }
            guard LeadTool(rawValue: name) != nil else {
                return RecallMCPServer.error(id: id, code: -32602, "no tool called \(name)")
            }
            let answer = call(name, message["params"]?["arguments"])
            return RecallMCPServer.result(id: id, [
                "content": [["type": "text", "text": .string(answer.text)]],
                "isError": .bool(answer.isError),
            ])
        default:
            return RecallMCPServer.error(id: id, code: -32601, "method not found: \(method)")
        }
    }
}

/// How a session is told about the server, and `heed swarm mcp`'s side of the control socket.
public enum SwarmMCPRegistration {
    public static func acpServer(heed: String, environment: [String: String]) -> JSONValue {
        .object([
            "name": .string(SwarmMCPServer.name), "command": .string(heed), "args": ["swarm", "mcp"],
            "env": .array(environment.keys.sorted()
                .map { ["name": .string($0), "value": .string(environment[$0] ?? "")] }),
        ])
    }

    public static func request(tool: String, arguments: JSONValue?, environment: [String: String]) -> ControlRequest? {
        guard let session = environment[HeedEnvironment.sessionID], !session.isEmpty else { return nil }
        return ControlRequest(
            method: .lead, session: session, arguments: [tool, (arguments ?? .null).text],
            token: environment[HeedEnvironment.token].flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    public static func result(_ reply: ControlReply) -> RecallToolResult {
        reply.ok ? RecallToolResult(text: reply.memory ?? "", isError: false)
            : .failure(reply.error ?? "heed did not answer")
    }
}
