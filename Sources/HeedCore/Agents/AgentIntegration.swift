import Foundation

/// How each agent reports to Heed, and what Heed adds to its command line so it does. Hooks are always passed per
/// run (`--settings`, `-c`, `-e`, env), never written into the user's own agent config.
public enum AgentIntegration {
    /// Extra arguments for launching `agent` in `session`, placed right after the agent's command: its hook wiring,
    /// and the session id when Heed assigns it. When `resuming`, only the hook wiring.
    /// `signOff`: the sign-off's arguments (`WorkSettings.signOffArguments`), added after the hooks.
    public static func launchArguments(
        agent: AgentProfile, sessionID: String, files: IntegrationFiles, resuming: Bool = false,
        signOff: [String] = []
    ) -> [String] {
        var args: [String] = switch agent.name {
        case "claude": ["--settings", files.claudeSettings]
        case "codex": codexArguments(heed: files.heedBinary, sockets: files.sockets)
        case "pi": ["-e", files.piExtension]
        default: []
        }
        if !resuming, let flag = agent.sessionIDFlag { args += [flag, sessionID] }
        // The recall tools, for this run only: nothing is written to the repo or to Claude's own config.
        if files.recallMCP,
           agent.name == "claude" { args += RecallMCPRegistration.claudeArguments(heed: files.heedBinary) }
        args += files.telemetry?.arguments(agent: agent.name) ?? []
        return args + signOff
    }

    /// Environment set on the agent's command line itself (opencode's plugin travels in its config env var).
    public static func launchEnvironment(agent: AgentProfile, files: IntegrationFiles) -> [String: String] {
        let own: [String: String] = switch agent.name {
        case "opencode": ["OPENCODE_CONFIG_CONTENT": #"{"plugin":["file://\#(files.opencodePlugin)"]}"#]
        default: [:]
        }
        // Its OpenTelemetry to heed's receiver, when heed listens and you send it nowhere yourself.
        return own.merging(files.telemetry?.environment(agent: agent.name) ?? [:]) { first, _ in first }
    }

    /// The agent's own session id when Heed assigns it at launch, else nil until its start hook reports one.
    public static func preassignedSessionID(agent: AgentProfile, sessionID: String) -> String? {
        agent.sessionIDFlag == nil ? nil : sessionID
    }

    // MARK: Codex

    static let codexEvents = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PermissionRequest",
        "PostToolUse",
        "Stop",
        "SessionEnd",
        "SubagentStart",
        "SubagentStop",
        // You stopped the turn: `Stop` does not run then. Older Codex versions ignore the key.
        "Interrupt",
    ]

    /// Hooks for one run, as `-c` config layers (the user's own hooks still run alongside). Non-managed hooks need
    /// trust; the bypass flag trusts exactly these, for this run.
    static func codexArguments(heed: String, sockets: HookSockets? = nil) -> [String] {
        ["--dangerously-bypass-hook-trust"] + codexEvents.flatMap { event in
            let command = TOMLValue.quote(hookCommand(heed: heed, sockets: sockets, agent: "codex", event: event))
            return [
                "-c",
                "hooks.\(event)=[{hooks=[{type=\"command\",command=\(command),timeout=\(hookTimeout(event))}]}]",
            ]
        }
    }

    /// Seconds an agent lets a hook run. A permission hook may wait for your answer in heed (`PermissionHook`); the
    /// rest return at once.
    static func hookTimeout(_ event: String) -> Int {
        event == "PermissionRequest" ? PermissionHook.hookTimeout : 15
    }

    static func codexHook(event: String, input: [String: Any]) -> [HookMessage.Kind] {
        if let subagent = subagentHook(event: event, input: input) { return subagent }
        return inSubagent(codexTurnHook(event: event, input: input), input: input)
    }

    private static func codexTurnHook(event: String, input: [String: Any]) -> [HookMessage.Kind] {
        let tool = input["tool_name"] as? String
        switch event {
        case "SessionStart":
            var kinds: [HookMessage.Kind] = modelOnly(input) + [.state(.idle, reason: input["source"] as? String)]
            if let id = input["session_id"] as? String { kinds.insert(.agentSession(id: id, agent: "codex"), at: 0) }
            return kinds
        case "UserPromptSubmit":
            return modelOnly(input) + [.state(.working, reason: "prompt")] + promptKinds(input)
        case "PreToolUse": return [.state(.working, reason: tool.map { describe(tool: $0, input: input) })]
        case "PostToolUse":
            return [.state(.working, reason: tool.map { describe(tool: $0, input: input) })] + created(input)
                + toolCall(input)
        // A question to you is not a permission: the session stays as its question left it.
        case "PermissionRequest":
            if PermissionAsk.isQuestion(tool: tool) { return [] }
            return [.state(.blocked, reason: tool.map { describe(tool: $0, input: input) })]
        case "Stop":
            let lastWords = input["last_assistant_message"] as? String
            return codexUsage(input) + LastMessage.kinds(lastWords) + [TurnEnd.kind(lastWords: lastWords)]
        case "SessionEnd": return codexUsage(input) + [.state(.exited, reason: input["reason"] as? String)]
        case "Interrupt": return [.state(.idle, reason: "interrupted")]
        default: return []
        }
    }

    /// The model every Codex hook carries, with the totals, context and rate limits of its rollout's tail.
    static func codexUsage(_ input: [String: Any]) -> [HookMessage.Kind] {
        var report = (input["transcript_path"] as? String).flatMap { UsageTranscripts.tail(path: $0) }
            .flatMap { UsageTranscripts.codex($0) } ?? UsageReport()
        if let model = input["model"] as? String, !model.isEmpty { report.model = model }
        return report.isEmpty ? [] : [.usage(report)]
    }

    /// The hook's `model` (codex, cursor), when it has one.
    static func modelOnly(_ input: [String: Any]) -> [HookMessage.Kind] {
        guard let model = input["model"] as? String, !model.isEmpty else { return [] }
        return [.usage(UsageReport(model: model))]
    }

    // MARK: Cursor

    /// Cursor reads hooks only from files, so Heed writes `.cursor/hooks.json` into the worktree it created and keeps
    /// it out of git (`.git/info/exclude`). A repo that tracks its own hooks file is left alone.
    public static func installCursorHooks(worktree: String, heed: String) throws {
        let folder = URL(fileURLWithPath: worktree).appendingPathComponent(".cursor")
        let file = folder.appendingPathComponent("hooks.json")
        if FileManager.default.fileExists(atPath: file.path),
           (try? String(contentsOf: file, encoding: .utf8))?.contains("hook cursor") != true
        {
            return
        }
        var hooks: [String: Any] = [:]
        for event in [
            "sessionStart", "beforeShellExecution", "afterShellExecution", "afterMCPExecution", "afterFileEdit",
            "postToolUse", "afterAgentResponse", "stop",
        ] {
            hooks[event] = [["command": "\(ShellQuote.quote(heed)) hook cursor \(event)", "timeout": 15]]
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONSerialization.data(
            withJSONObject: ["version": 1, "hooks": hooks], options: [
                .prettyPrinted,
                .sortedKeys,
                .withoutEscapingSlashes,
            ]
        )
        try data.write(to: file)
        try excludeFromGit(".cursor/hooks.json", worktree: worktree)
    }

    /// Adds a line to the worktree's `info/exclude` (shared by all worktrees of the repo), once.
    static func excludeFromGit(_ pattern: String, worktree: String) throws {
        let gitPath = URL(fileURLWithPath: worktree).appendingPathComponent(".git")
        var gitDir = gitPath
        if let pointer = try? String(contentsOf: gitPath, encoding: .utf8), pointer.hasPrefix("gitdir:") {
            // A worktree's .git file points at <repo>/.git/worktrees/<name>; info/exclude lives in the common dir.
            let dir = pointer.dropFirst(7).trimmingCharacters(in: .whitespacesAndNewlines)
            gitDir = URL(fileURLWithPath: dir).deletingLastPathComponent().deletingLastPathComponent()
        }
        let exclude = gitDir.appendingPathComponent("info/exclude")
        let current = (try? String(contentsOf: exclude, encoding: .utf8)) ?? ""
        guard !current.split(separator: "\n").contains(Substring(pattern)) else { return }
        try FileManager.default.createDirectory(
            at: exclude.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try (current + (current.isEmpty || current.hasSuffix("\n") ? "" : "\n") + pattern + "\n")
            .write(to: exclude, atomically: true, encoding: .utf8)
    }

    static func cursorHook(event: String, input: [String: Any]) -> [HookMessage.Kind] {
        switch event {
        case "sessionStart":
            let id = (input["session_id"] as? String) ?? (input["conversation_id"] as? String)
            return (id.map { [.agentSession(id: $0, agent: "cursor")] } ?? []) + modelOnly(input)
                + [.state(.idle, reason: nil)]
        case "beforeShellExecution", "afterFileEdit":
            return [.state(.working, reason: (input["command"] as? String) ?? (input["file_path"] as? String))]
        case "afterShellExecution":
            return PullCreation.urls(
                tool: "shell", command: input["command"] as? String, output: PullCreation.text(input["output"])
            ).map { .prAdd(url: $0) }
        case "afterMCPExecution":
            return PullCreation.urls(
                tool: input["tool_name"] as? String, command: nil, output: PullCreation.text(input["result_json"])
            ).map { .prAdd(url: $0) }
        case "postToolUse":
            let tool = input["tool_name"] as? String
            return [.state(.working, reason: tool)] + PullCreation.urls(
                tool: tool, command: PullCreation.command(input["tool_input"]),
                output: PullCreation.text(input["tool_output"])
            ).map { .prAdd(url: $0) }
        // The agent's reply, before `stop`: a reply that asks you leaves the session asking (`stop` keeps it).
        case "afterAgentResponse":
            let text = input["text"] as? String
            guard let text, TurnEnd.asksYou(text) else { return LastMessage.kinds(text) }
            return LastMessage.kinds(text) + [.guess(.asking, reason: TurnEnd.question)]
        case "stop":
            switch input["status"] as? String {
            case "aborted": return modelOnly(input) + [.state(.idle, reason: "aborted")]
            case "error": return modelOnly(input) + [.state(.done, reason: "error")]
            default: return modelOnly(input) + [.state(.done, reason: nil)]
            }
        default: return []
        }
    }

    // MARK: pi and opencode (they call `heed hook <agent> <event> <session id> [detail] [last text]`)

    /// `text` is the turn's last assistant text, sent with the turn's end.
    static func piHook(event: String, sessionID: String?, detail: String?, text: String? = nil) -> [HookMessage.Kind] {
        switch event {
        case "start":
            (sessionID.flatMap { $0.isEmpty ? nil : [.agentSession(id: $0, agent: "pi")] } ?? [])
                + [.state(.idle, reason: detail)]
        case "busy": [.state(.working, reason: "prompt")]
        case "tool": [.state(.working, reason: detail)]
        // The extension sends a PR it saw the agent create; the URL is checked here.
        case "pr": PullRef(url: detail ?? "") == nil ? [] : [.prAdd(url: detail!)]
        case "waiting": [.state(.asking, reason: detail)]
        case "idle": LastMessage.kinds(text) + [TurnEnd.kind(lastWords: text)]
        case "aborted": [.state(.idle, reason: "aborted")]
        case "error": [.state(.done, reason: "error")]
        case "exit": [.state(.exited, reason: nil)]
        default: []
        }
    }

    static func opencodeHook(
        event: String, sessionID: String?, detail: String?, text: String? = nil
    ) -> [HookMessage.Kind] {
        switch event {
        case "session.created":
            sessionID.flatMap { $0.isEmpty ? nil : [.agentSession(id: $0, agent: "opencode")] } ?? []
        case "session.status":
            switch detail {
            case "busy": [.state(.working, reason: nil)]
            case "idle": LastMessage.kinds(text) + [TurnEnd.kind(lastWords: text)]
            case "retry": [.state(.limited, reason: "retrying")]
            default: []
            }
        case "permission.asked": [.state(.blocked, reason: detail)]
        case "pr": PullRef(url: detail ?? "") == nil ? [] : [.prAdd(url: detail!)]
        case "question.asked": [.state(.asking, reason: nil)]
        case "session.error": [.state(.done, reason: "error")]
        case "usage": opencodeUsage(detail)
        default: []
        }
    }

    /// One finished assistant message, as the plugin sends it: `{"id", "model", "cost", "input", "output",
    /// "reasoning", "cacheRead", "cacheWrite"}`.
    static func opencodeUsage(_ detail: String?) -> [HookMessage.Kind] {
        guard let data = detail?.data(using: .utf8),
              let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let id = message["id"] as? String
        else { return [] }
        let int = UsageTranscripts.int
        let tokens = TokenCounts(
            input: int(message["input"]), output: int(message["output"]) + int(message["reasoning"]),
            cacheRead: int(message["cacheRead"]), cacheWrite: int(message["cacheWrite"])
        )
        let model = (message["model"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let cost = (message["cost"] as? NSNumber)?.doubleValue
        return [.usage(UsageReport(model: model, requests: [RequestUsage(id: id, tokens: tokens, costUSD: cost)]))]
    }

    public static let piExtensionSource = #"""
    // Heed: reports pi's state to the Heed app. Loaded per run with `pi -e`; does nothing outside a Heed pane.
    export default function (pi) {
      const bin = process.env.HEED_BIN;
      const send = (state, ctx, detail, text) => {
        if (!bin) return;
        let sid = "";
        try { sid = ctx.sessionManager.getSessionId() ?? ""; } catch {}
        const args = ["hook", "pi", state, sid, String(detail ?? "")];
        if (text) args.push(text);
        Promise.resolve(pi.exec(bin, args)).catch(() => {});
      };
      // The turn's last assistant text goes with its end, so Heed can tell a question to you from a finished turn.
      let last = "";
      pi.on("session_start", (e, ctx) => send("start", ctx, e?.reason));
      pi.on("agent_start", (_e, ctx) => { last = ""; send("busy", ctx); });
      pi.on("message_end", (e) => {
        const m = e?.message;
        if (m?.role !== "assistant" || !Array.isArray(m.content)) return;
        const text = m.content.filter((c) => c?.type === "text").map((c) => c.text ?? "").join("\n").trim();
        if (text) last = text.slice(-600);
      });
      pi.on("tool_execution_start", (e, ctx) => send("tool", ctx, e?.toolName));
      // A PR the agent opened (gh pr create, a create_pull_request tool) belongs to this session.
      pi.on("tool_result", (e, ctx) => {
        let text = "";
        try { text = JSON.stringify(e ?? {}); } catch { return; }
        if (!/gh\s+pr\s+create|create_pull_request|hub\s+pull-request/.test(text)) return;
        for (const url of new Set(text.match(/https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/pull\/\d+/g) ?? [])) send("pr", ctx, url);
      });
      pi.on("ui_prompt_start", (e, ctx) => send("waiting", ctx, e?.kind));
      pi.on("agent_before_settle", (e, ctx) => { if (e?.outcome === "error") send("error", ctx); });
      pi.on("agent_settled", (e, ctx) => send(e?.aborted ? "aborted" : "idle", ctx, "", e?.aborted ? "" : last));
      pi.on("session_shutdown", (_e, ctx) => send("exit", ctx));
    }
    """#

    public static let opencodePluginSource = #"""
    // Heed: reports opencode's state to the Heed app (plugin API of opencode 1.x). Loaded per run through
    // OPENCODE_CONFIG_CONTENT; does nothing outside a Heed pane.
    export const HeedPlugin = async ({ $ }) => {
      const args = new Map();
      const roles = new Map();
      const last = new Map();
      const reported = new Set(["session.created", "session.status", "permission.asked", "question.asked", "session.error"]);
      const sent = new Set();
      return {
      // A PR the agent opened (gh pr create, a create_pull_request tool) belongs to this session.
      "tool.execute.before": async (input, output) => { args.set(input.callID, output?.args); },
      "tool.execute.after": async (input, output) => {
        const bin = process.env.HEED_BIN;
        const ran = args.get(input.callID);
        args.delete(input.callID);
        if (!bin) return;
        let text = "";
        try { text = JSON.stringify({ tool: input.tool, args: ran, output: output?.output }); } catch { return; }
        if (!/gh\s+pr\s+create|create_pull_request|hub\s+pull-request/.test(text)) return;
        for (const url of new Set(text.match(/https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/pull\/\d+/g) ?? [])) {
          await $`${bin} hook opencode pr ${input.sessionID ?? ""} ${url}`.quiet().nothrow();
        }
      },
      event: async ({ event }) => {
        const bin = process.env.HEED_BIN;
        if (!bin) return;
        const p = event.properties ?? {};
        // The last assistant text per session goes with its idle, so Heed can tell a question to you from a finished
        // turn. Parts of user messages are skipped by their message's role.
        if (event.type === "message.updated" && p.info?.id) {
          const m = p.info;
          roles.set(m.id, m.role);
          // A finished assistant message: its model, tokens and cost, once.
          if (m.role === "assistant" && m.time?.completed && !sent.has(m.id)) {
            sent.add(m.id);
            const t = m.tokens ?? {};
            const usage = JSON.stringify({ id: m.id, model: m.modelID ?? "", cost: m.cost ?? 0, input: t.input ?? 0,
              output: t.output ?? 0, reasoning: t.reasoning ?? 0, cacheRead: t.cache?.read ?? 0, cacheWrite: t.cache?.write ?? 0 });
            await $`${bin} hook opencode usage ${m.sessionID ?? ""} ${usage}`.quiet().nothrow();
          }
          return;
        }
        if (event.type === "message.part.updated") {
          const part = p.part ?? {};
          if (part.type === "text" && !part.synthetic && roles.get(part.messageID) === "assistant" && part.text) {
            last.set(part.sessionID, part.text.trim().slice(-600));
          }
          return;
        }
        if (!reported.has(event.type)) return;
        const detail = event.type === "session.status" ? (p.status?.type ?? "") : (p.permission ?? "");
        const sid = p.sessionID ?? p.info?.id ?? "";
        if (event.type === "session.status" && detail === "idle") {
          const text = last.get(sid) ?? "";
          last.delete(sid);
          await $`${bin} hook opencode ${event.type} ${sid} ${detail} ${text}`.quiet().nothrow();
          return;
        }
        await $`${bin} hook opencode ${event.type} ${sid} ${detail}`.quiet().nothrow();
      },
      };
    };
    """#

    /// Whether the agent still has session `id` for `directory`: true or false when Heed can tell (claude keeps
    /// `~/.claude/projects/<cwd with / and . as ->/<id>.jsonl`), nil when it cannot (assume it does). Claude's
    /// `--resume` finds a session from any folder and keeps writing it where it began, so a session resumed elsewhere
    /// (resumed by hand from another folder) is looked for in every project folder when it is not under `directory`'s.
    public static func hasSession(
        agent: String,
        id: String,
        directory: String,
        home: String = NSHomeDirectory()
    ) -> Bool? {
        switch agent {
        case "claude":
            FileManager.default.fileExists(
                atPath: "\(home)/.claude/projects/\(claudeProjectFolder(directory))/\(id).jsonl"
            ) || claudeSessionAnywhere(id: id, home: home)
        default:
            nil
        }
    }

    static func claudeSessionAnywhere(id: String, home: String) -> Bool {
        let root = "\(home)/.claude/projects"
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
        return folders.contains { FileManager.default.fileExists(atPath: "\(root)/\($0)/\(id).jsonl") }
    }

    // MARK: Claude Code

    /// The folder Claude Code keeps a directory's sessions in: every character that is not an ASCII letter or digit
    /// becomes `-` (`/Users/me/wt/docs_x` → `-Users-me-wt-docs-x`).
    public static func claudeProjectFolder(_ directory: String) -> String {
        String(directory.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
    }

    /// Hook events Heed listens to, and the matcher for each. `PostToolUseFailure` (a tool call that failed: its
    /// `error`, and `is_interrupt` when you stopped it) is in Claude Code since 2.1.0, before `StopFailure` (2.1.78),
    /// so it asks nothing more of the installed version than the list already does.
    static let claudeEvents: [(event: String, matcher: String?)] = [
        ("SessionStart", nil), ("UserPromptSubmit", nil), ("PreToolUse", "*"), ("PostToolUse", "*"),
        ("PostToolUseFailure", "*"), ("PermissionRequest", "*"), ("Notification", nil), ("Stop", nil), (
            "StopFailure",
            nil
        ), ("SessionEnd", nil),
        ("SubagentStart", nil), ("SubagentStop", nil),
    ]

    /// A hook's command line: heed's own `heed` (an absolute path, or `true` when the app has none) and, on this Mac,
    /// heed's sockets, written into the line rather than read from the pane's environment, which a repo's config can
    /// change. Outside a heed pane the hook does nothing (no `HEED_SESSION_ID`).
    public static func hookCommand(heed: String, sockets: HookSockets?, agent: String, event: String) -> String {
        let prefix = sockets.map {
            "\(HeedEnvironment.socket)=\(ShellQuote.quote($0.hooks)) "
                + "\(HeedControl.socketVariable)=\(ShellQuote.quote($0.control)) "
        } ?? ""
        return prefix + "\(ShellQuote.quote(heed)) hook \(agent) \(event)"
    }

    /// The `--settings` JSON: every event runs `heed hook claude <event>`, which reads the hook's JSON on stdin, with
    /// `heed` and the sockets as `hookCommand` writes them.
    public static func claudeSettingsJSON(heed: String = "true", sockets: HookSockets? = nil) -> String {
        var hooks: [String: Any] = [:]
        for (event, matcher) in claudeEvents {
            var entry: [String: Any] = [
                "hooks": [[
                    "type": "command",
                    "command": hookCommand(heed: heed, sockets: sockets, agent: "claude", event: event),
                    "timeout": hookTimeout(event),
                ]],
            ]
            if let matcher { entry["matcher"] = matcher }
            hooks[event] = [entry]
        }
        let data = try? JSONSerialization.data(withJSONObject: ["hooks": hooks], options: [.prettyPrinted, .sortedKeys])
        return data.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// The session's inbox, from the hook's environment: said when the session starts, and again with each prompt
    /// and turn's end (so a heed restarted under a running agent learns it again), never on the busy tool events.
    public static func claudeInbox(event: String, environment: [String: String]) -> [HookMessage.Kind] {
        guard ["SessionStart", "UserPromptSubmit", "Stop"].contains(event),
              let socket = ClaudeInbox.socket(from: environment)
        else { return [] }
        return [.inbox(socket: socket)]
    }

    /// Maps one Claude Code hook call to what Heed should record. `input` is the hook's stdin JSON.
    public static func claudeHook(event: String, input: [String: Any]) -> [HookMessage.Kind] {
        if let subagent = subagentHook(event: event, input: input) { return subagent }
        return inSubagent(claudeTurnHook(event: event, input: input), input: input)
    }

    private static func claudeTurnHook(event: String, input: [String: Any]) -> [HookMessage.Kind] {
        let tool = input["tool_name"] as? String
        switch event {
        case "SessionStart":
            var kinds: [HookMessage.Kind] = modelOnly(input) + [.state(.idle, reason: input["source"] as? String)]
            if let id = input["session_id"] as? String { kinds.insert(.agentSession(id: id, agent: "claude"), at: 0) }
            return kinds
        case "UserPromptSubmit":
            return [.state(.working, reason: "prompt")] + promptKinds(input)
        case "PreToolUse":
            if tool == "AskUserQuestion" {
                let count = ((input["tool_input"] as? [String: Any])?["questions"] as? [Any])?.count
                return [.state(.asking, reason: count.map { "\($0) question\($0 == 1 ? "" : "s")" })]
            }
            // Plan mode's plan, waiting for you to approve it (or not); the next prompt or tool call moves on.
            if tool == "ExitPlanMode" {
                return [.state(.asking, reason: "plan to approve")] +
                    (PlanCapture.exitPlanMode(input).map { [.plan($0)] } ?? [])
            }
            return [.state(.working, reason: tool.map { describe(tool: $0, input: input) })]
        case "PostToolUse":
            return [.state(.working, reason: tool)] + created(input) + toolCall(input)
                + (PlanCapture.todoWrite(input).map { [.plan($0)] } ?? [])
                + NoteSources.answers(input).map { .answered(question: $0.question, answer: $0.answer) }
        case "PostToolUseFailure":
            // You stopped the call: not the agent failing, so it does not count toward being stuck.
            guard input["is_interrupt"] as? Bool == true else { return toolCall(input) }
            var stopped = input
            stopped["error"] = nil
            return toolCall(stopped)
        // AskUserQuestion and ExitPlanMode reach the permission flow too, but ask you something: they stay asking
        // (their PreToolUse said so).
        case "PermissionRequest":
            if PermissionAsk.isQuestion(tool: tool) { return [] }
            return [.state(.blocked, reason: tool.map { describe(tool: $0, input: input) })]
        case "Notification":
            switch input["notification_type"] as? String {
            case "permission_prompt":
                let message = input["message"] as? String
                if PermissionAsk.isQuestion(message: message) { return [.state(.asking, reason: message)] }
                return [.state(.blocked, reason: message)]
            case "idle_prompt": return [.atPrompt]
            case "elicitation_dialog": return [.state(.asking, reason: input["message"] as? String)]
            default: return [.notify(input["message"] as? String ?? "")]
            }
        case "Stop":
            // A turn that left background work running, or a scheduled prompt, is not finished with: background tasks
            // keep it working (their results start the next turn), a schedule leaves it idle until it fires. A
            // question in the turn's last words outranks both.
            let lastWords = input["last_assistant_message"] as? String
            let usage = claudeUsage(input) + LastMessage.kinds(lastWords)
            if let lastWords, TurnEnd.asksYou(lastWords) { return usage + [TurnEnd.kind(lastWords: lastWords)] }
            if let tasks = input["background_tasks"] as? [Any], !tasks.isEmpty {
                return usage + [.state(
                    .working,
                    reason: "\(tasks.count) background task\(tasks.count == 1 ? "" : "s")"
                )]
            }
            // Nothing in the background (when Claude says so): no subagent the session lost track of still runs.
            let ended: [HookMessage.Kind] = (input["background_tasks"] as? [Any])?.isEmpty == true
                ? [.subagentsEnded] : []
            if let crons = input["session_crons"] as? [Any], !crons.isEmpty {
                return usage + ended + [.state(.idle, reason: "\(crons.count) scheduled")]
            }
            return usage + ended + [.state(.done, reason: nil)]
        case "StopFailure":
            // Usage first: a rate limit's reset time is known by the time the limited state arrives.
            let error = input["error"] as? String
            return claudeUsage(input)
                + [error == "rate_limit" ? .state(.limited, reason: "rate limited") : .state(.done, reason: error)]
        case "SessionEnd":
            return claudeUsage(input) + [.state(.exited, reason: input["reason"] as? String)]
        default:
            return []
        }
    }

    /// What the tail of the session's transcript says about its requests and model. Read at the end of a turn; the
    /// turn's last lines may still be on their way, and are counted at the next one.
    static func claudeUsage(_ input: [String: Any]) -> [HookMessage.Kind] {
        guard let path = input["transcript_path"] as? String, let data = UsageTranscripts.tail(path: path),
              let report = UsageTranscripts.claude(data)
        else { return [] }
        return [.usage(report)]
    }

    // MARK: Subagents (Claude Code and Codex)

    /// `SubagentStart` and `SubagentStop`, the same for both agents; nil for any other event. A subagent's last
    /// message (`last_assistant_message` on its stop) is its answer to its parent, so it is never read as the turn's.
    static func subagentHook(event: String, input: [String: Any]) -> [HookMessage.Kind]? {
        guard event == "SubagentStart" || event == "SubagentStop" else { return nil }
        guard let id = input["agent_id"] as? String, !id.isEmpty else { return [] }
        return [.subagent(id: id, type: input["agent_type"] as? String, started: event == "SubagentStart")]
    }

    /// What a hook that fired inside a subagent (its input carries `agent_id`) reports: its states as the subagent's,
    /// not the session's; a guess about its turn's end, or its prompt, is nobody's news. A main-thread hook (no
    /// `agent_id`; `agent_type` alone is the session's `--agent`) is left as it is.
    static func inSubagent(_ kinds: [HookMessage.Kind], input: [String: Any]) -> [HookMessage.Kind] {
        guard let id = input["agent_id"] as? String, !id.isEmpty else { return kinds }
        let type = input["agent_type"] as? String
        return kinds.compactMap { kind in
            switch kind {
            case let .state(state, reason): .subagentState(state, reason: reason, id: id, type: type)
            case .guess, .atPrompt, .subagentsEnded, .agentSession, .lastMessage, .prompt, .answered, .plan: nil
            default: kind
            }
        }
    }

    /// The PRs a Claude Code or Codex tool call created (`PostToolUse`: `tool_input`, `tool_response`).
    static func created(_ input: [String: Any]) -> [HookMessage.Kind] {
        PullCreation.urls(
            tool: input["tool_name"] as? String, command: PullCreation.command(input["tool_input"]),
            output: PullCreation.text(input["tool_response"])
        ).map { .prAdd(url: $0) }
    }

    /// What you typed, for "How we work here" (`NoteSources.prompt`).
    static func promptKinds(_ input: [String: Any]) -> [HookMessage.Kind] {
        NoteSources.prompt(input).map { [.prompt($0)] } ?? []
    }

    /// The tool call a `PostToolUse` hook reports, short (`ToolCall`).
    static func toolCall(_ input: [String: Any]) -> [HookMessage.Kind] {
        ToolCall.from(hook: input).map { [.toolCall($0)] } ?? []
    }

    /// `Bash(dotnet publish)`, `Edit(src/a.cs)`: the tool with its most telling argument.
    static func describe(tool: String, input: [String: Any]) -> String {
        let args = input["tool_input"] as? [String: Any] ?? [:]
        let detail = (args["command"] ?? args["file_path"] ?? args["pattern"] ?? args["url"]) as? String
        guard let detail else { return tool }
        let short = detail.split(separator: "\n").first.map(String.init) ?? detail
        return "\(tool)(\(short.count > 60 ? String(short.prefix(59)) + "…" : short))"
    }
}

/// Files Heed writes once at launch and points agents at.
public struct IntegrationFiles: Hashable, Sendable {
    public var claudeSettings: String
    public var piExtension: String
    public var opencodePlugin: String
    /// The bundled `heed`, for hooks that run without Heed's PATH (codex, cursor).
    public var heedBinary: String
    /// heed's Claude Code plugin folder (`HeedPlugin`), passed with `--plugin-dir` to claude sessions on a goal.
    public var plugin: String
    /// heed's version, which the plugin carries: a new heed rewrites it.
    public var version: String
    /// Where the agents' OpenTelemetry goes: heed's receiver on this Mac, once it listens; nil on a host, or when the
    /// receiver is off.
    public var telemetry: TelemetryExport?
    /// heed's sockets, written into the hooks' command lines (`AgentIntegration.hookCommand`); nil on a host, where
    /// hooks write to the event log.
    public var sockets: HookSockets?
    /// Claude sessions on this Mac are offered heed's read-only recall tools (`[recall] mcp`, `heed mcp`). Off on a
    /// host: the tools reach the app over its socket, which a host does not have.
    public var recallMCP = false

    public init(directory: URL, heedBinary: String = "heed", version: String = "dev", sockets: HookSockets? = nil) {
        self.sockets = sockets
        claudeSettings = directory.appendingPathComponent("claude-hooks.json").path
        piExtension = directory.appendingPathComponent("heed-pi.js").path
        opencodePlugin = directory.appendingPathComponent("heed-opencode.js").path
        plugin = directory.appendingPathComponent("plugin").path
        self.heedBinary = heedBinary
        self.version = version
    }

    public static func `default`(heedBinary: String = "heed", version: String = "dev") -> IntegrationFiles {
        IntegrationFiles(
            directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Heed"),
            heedBinary: heedBinary, version: version, sockets: .default
        )
    }

    /// Writes the files if their content changed. Called off the main actor at launch.
    public func write() throws {
        let files = [
            (claudeSettings, AgentIntegration.claudeSettingsJSON(heed: heedBinary, sockets: sockets)),
            (piExtension, AgentIntegration.piExtensionSource),
            (opencodePlugin, AgentIntegration.opencodePluginSource),
        ]
        for (path, content) in files {
            let url = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if (try? String(contentsOf: url, encoding: .utf8)) != content {
                try content.write(to: url, atomically: true, encoding: .utf8)
            }
        }
        try HeedPlugin.write(to: URL(fileURLWithPath: plugin, isDirectory: true), version: version)
    }
}

/// heed's two sockets on this Mac, as a hook's command line names them.
public struct HookSockets: Hashable, Sendable {
    public var hooks: String
    public var control: String

    public init(hooks: String, control: String) {
        self.hooks = hooks
        self.control = control
    }

    public static var `default`: HookSockets {
        HookSockets(hooks: HeedEnvironment.defaultSocketPath(), control: HeedControl.defaultSocketPath())
    }
}
