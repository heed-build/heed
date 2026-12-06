import Foundation

/// The tools of a goal's ACP lead, as `heed goal mcp` offers them. Each maps to an op heed already has (`heed goal`,
/// `heed swarm`): the MCP form only gives them typed arguments (an `ask` carries options, which is what makes a
/// tappable
/// card), so the lead needs no shell and no permission prompt.
public enum LeadTool: String, CaseIterable, Sendable {
    case planShow = "plan_show"
    case ask, answer, note, send, brief, report, preview, propose, summary

    private static func text(_ description: String) -> JSONValue {
        ["type": "string", "description": .string(description)]
    }

    private static func schema(
        _ properties: [String: JSONValue], required: [String] = []
    ) -> JSONValue {
        ["type": "object", "properties": .object(properties), "required": .array(required.map(JSONValue.string))]
    }

    private static let changeProperties: [String: JSONValue] = [
        "kind": [
            "type": "string", "enum": ["add_task", "skip_task", "resize_task", "pause", "resume"],
            "description": "add_task, skip_task (a task that has not started), resize_task, pause or resume the goal.",
        ],
        "task": text("The task's number (2.1) or id, for skip_task and resize_task."),
        "title": text("The new task's title, for add_task."),
        "minutes": ["type": "integer", "description": "The estimate in minutes, for add_task and resize_task."],
        "after": ["type": "array", "items": ["type": "string"], "description": "Tasks the new one waits for."],
    ]

    public var summaryLine: String {
        switch self {
        case .planShow: "Read the approved plan, the state of each task and what waits for you."
        case .ask: "Ask the owner a question and offer the answers they can tap. Returns at once with the question's "
            + "number; the answer arrives as your next message. After asking, end your turn."
        case .answer: "Answer a question heed handed you: a worker's scope question, when it reaches your step. The "
            + "answer goes to the asker."
        case .note: "A progress note: what you are doing now, in a line."
        case .send: "A message to a worker (its task number), or @all. heed hands it over when the agent is idle."
        case .brief: "Brief a worker as its task starts: what it must know that the plan does not say."
        case .report: "A status report for the owner. heed fills the numbers and drops a report that changes nothing, "
            + "so say only what the numbers cannot: what happened since the last one, and what comes next."
        case .preview: "What a change to the plan would do, in heed's numbers (finish time, spend, whom it would ask), "
            + "before you propose it. Changes nothing."
        case .propose: "Propose a change to the plan. The owner sees heed's numbers for it and confirms; nothing "
            + "changes until they do. Call preview first."
        case .summary: "The end-of-build summary, once the work is done: what got built, the decisions taken, what is left."
        }
    }

    public var definition: JSONValue {
        let input: JSONValue = switch self {
        case .planShow:
            Self.schema([:])
        case .ask:
            Self.schema([
                "question": Self.text("The question, one sentence."),
                "options": [
                    "type": "array", "items": ["type": "string"],
                    "description": "Two to four short answers the owner can tap.",
                ],
                "to": Self.text("Whom to ask: you (default), a task's number, or lead."),
            ], required: ["question", "options"])
        case .answer:
            Self.schema([
                "question": ["type": "integer", "description": "The question's number."],
                "text": Self.text("Your answer."),
            ], required: ["question", "text"])
        case .note:
            Self.schema(["text": Self.text("One line.")], required: ["text"])
        case .send:
            Self.schema(
                ["to": Self.text("A task's number (2.1), or @all."), "text": Self.text("The message.")],
                required: ["to", "text"]
            )
        case .brief:
            Self.schema(
                ["task": Self.text("The task's number (2.1)."), "text": Self.text("The brief.")],
                required: ["task", "text"]
            )
        case .report:
            Self.schema([
                "since": Self.text("What happened since your last report."), "next": Self.text("What comes next."),
            ], required: ["since", "next"])
        case .preview:
            Self.schema(Self.changeProperties, required: ["kind"])
        case .propose:
            Self.schema(
                Self.changeProperties.merging(["why": Self.text("Why, in one sentence.")]) { first, _ in first },
                required: ["kind", "why"]
            )
        case .summary:
            Self.schema([
                "outcome": Self.text("What got built."),
                "decisions": ["type": "array", "items": ["type": "string"]],
                "follow_ups": ["type": "array", "items": ["type": "string"]],
            ])
        }
        return ["name": .string(rawValue), "description": .string(summaryLine), "inputSchema": input]
    }

    public static var definitions: [JSONValue] { allCases.map(\.definition) }
}

/// `heed goal mcp`: the lead's tools as a Model Context Protocol server over stdio (newline-delimited JSON-RPC 2.0).
/// Pure and synchronous as `RecallMCPServer` is: each `tools/call` goes to the app over the control socket with the
/// lead's token, and the app answers (`LeadSession.handle`).
public struct SwarmMCPServer {
    public static let name = "heed-goal"
    public static let protocolVersions = RecallMCPServer.protocolVersions
    public static let instructions = "Tools for leading a goal: read the plan, ask the owner with tappable answers, brief and "
        + "message workers, report, and propose plan changes with heed's numbers. The owner reads them in heed."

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

/// How a session is told about the server, and `heed goal mcp`'s side of the control socket.
public enum SwarmMCPRegistration {
    public static func acpServer(heed: String, environment: [String: String]) -> JSONValue {
        .object([
            "name": .string(SwarmMCPServer.name), "command": .string(heed), "args": ["goal", "mcp"],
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
