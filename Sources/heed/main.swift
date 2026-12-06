// heed: what agent hooks call to tell the Heed app what they are doing.
//
// Never slows an agent down: one write to a unix socket with a short timeout, and if the app is not running the
// message is appended to a spool file the app reads on launch (`HookSpool`), with exit 0, so a hook can never fail a
// tool call or a turn.
import Foundation
import HeedCore

// Before anything is written: a reader that has gone (an app that quit, `heed watch | head`) is a failed write here,
// not a signal that ends the process (`BrokenPipe`).
BrokenPipe.ignore()

/// Writes to stdout or stderr. False when its reader has gone; `FileHandle.write(_:)` would raise instead.
@discardableResult
func emit(_ data: Data, to handle: FileHandle = .standardError) -> Bool {
    (try? handle.write(contentsOf: data)) != nil
}

let environment = ProcessInfo.processInfo.environment
let arguments = Array(CommandLine.arguments.dropFirst())

// `heed goal mcp` (and `heed goal mcp`, the same): the goal lead's tools (ask, note, report) as an MCP server over
// stdio, started by heed for the
// lead's ACP session. Each tool call goes to the app over the control socket with the lead's token.
if arguments.count == 2, arguments[0] == "goal" || arguments[0] == "swarm", arguments[1] == "mcp" {
    let server = SwarmMCPServer { tool, input in
        guard let request = SwarmMCPRegistration.request(tool: tool, arguments: input, environment: environment) else {
            return .failure("heed goal mcp: run it from a heed session (no HEED_SESSION_ID)")
        }
        do {
            let client = try ControlClient(deadline: .after(.seconds(20), on: ContinuousClock()))
            return try SwarmMCPRegistration.result(client.call(request))
        } catch {
            return .failure("heed is not answering: \(error)")
        }
    }
    while let line = readLine(strippingNewline: true) {
        guard !line.isEmpty, let answer = server.handle(line) else { continue }
        guard emit(Data((answer + "\n").utf8), to: .standardOutput) else { exit(0) }
    }
    exit(0)
}

// `heed goal …` and `heed swarm …`: the goal this pane's session is on, over the control socket. The app runs every
// change through GoalOps; this process only parses and prints (and, for `ask`, waits for the answer). Exit codes in
// `GoalExit`.
if arguments.first == "goal" || arguments.first == "swarm" {
    if GoalCommandLine.wantsHelp(arguments) {
        print(arguments.first == "swarm" ? SwarmCommandLine.usage : GoalCommandLine.usage)
        exit(0)
    }
    let request: ControlRequest
    do {
        request = try GoalCommandLine.request(arguments, environment: environment)
    } catch {
        emit(Data("\(error)\n".utf8))
        exit(GoalExit.usage.rawValue)
    }
    var reply: ControlReply
    do {
        reply = try ControlClient().call(request)
    } catch {
        emit(Data("heed \(arguments[0]): \(error)\n".utf8))
        exit(GoalExit.unreachable.rawValue)
    }
    // `ask` waits for its answer: a new connection per read, so a heed that restarts meanwhile is found again.
    reply = GoalAskWait.wait(
        first: reply, request: request, call: { try ControlClient().call($0) },
        sleep: { Thread.sleep(forTimeInterval: $0) }, clock: { Date() }
    )
    let result = GoalCommandLine.finish(reply, json: request.goal?.json == true)
    if let out = result.out { print(out) }
    if let err = result.err { emit(Data((err + "\n").utf8)) }
    exit(result.code)
}

// `heed mcp`: heed's read-only recall tools as an MCP server over stdio. Heed starts it for a session (claude
// --mcp-config, ACP session/new); each tool call goes to the app over the control socket with the pane's token, and
// the app answers for the org that token names. Nothing here reads memory or chooses an org.
if arguments.first == "mcp" {
    if arguments.count > 1 {
        print(RecallMCPCommandLine.usage)
        exit(arguments.dropFirst().allSatisfy { ["-h", "--help", "help"].contains($0) } ? 0 : 2)
    }
    let server = RecallMCPServer { tool, input in
        guard let request = RecallMCPCommandLine.request(tool: tool, arguments: input, environment: environment) else {
            return .failure("heed mcp: run it from a heed session (no HEED_SESSION_ID)")
        }
        do {
            let client = try ControlClient(deadline: .after(.seconds(20), on: ContinuousClock()))
            return try RecallMCPCommandLine.result(client.call(request))
        } catch {
            return .failure("heed is not answering: \(error)")
        }
    }
    while let line = readLine(strippingNewline: true) {
        guard !line.isEmpty, let answer = server.handle(line) else { continue }
        guard emit(Data((answer + "\n").utf8), to: .standardOutput) else { exit(0) }
    }
    exit(0)
}

// `heed memory show|search|note`: what heed's Mindmap keeps about the work this session continues.
if arguments.first == "memory" {
    if arguments.count < 2 || ["-h", "--help", "help"].contains(arguments[1]) {
        print(MemoryCommandLine.usage)
        exit(0)
    }
    do {
        let reply = try ControlClient().call(MemoryCommandLine.request(arguments, environment: environment))
        guard reply.ok else {
            emit(Data("heed memory: \(reply.error ?? "failed")\n".utf8))
            exit(1)
        }
        print(reply.memory ?? "")
        exit(0)
    } catch {
        emit(Data("\(error)\n".utf8))
        exit(2)
    }
}

// `heed sessions|watch|start|send|show`: the control socket, from a terminal or a script. Not a hook: no time limit.
if let verb = arguments.first, ControlCommandLine.verbs.contains(verb) {
    do {
        let request = try ControlCommandLine.parse(
            arguments, directory: FileManager.default.currentDirectoryPath, environment: environment
        )
        let client = try ControlClient()
        let reply = try client.call(request)
        guard reply.ok else {
            emit(Data("heed \(verb): \(reply.error ?? "failed")\n".utf8))
            exit(1)
        }
        switch request.method {
        case .sessions:
            let table = ControlCommandLine.table(reply.sessions ?? [])
            if !table.isEmpty { print(table) }
        case .watch:
            setvbuf(stdout, nil, _IOLBF, 0)
            // Until whatever reads it goes away (`heed watch | head`): that ends the watch, quietly.
            guard try emit(ControlCoding.line(reply), to: .standardOutput) else { exit(0) }
            while true {
                guard try emit(ControlCoding.line(client.next()), to: .standardOutput) else { exit(0) }
            }
        case .start, .send, .show, .goal, .memory, .permission, .recall, .lead:
            print(reply.session ?? "")
        }
        exit(0)
    } catch {
        emit(Data("\(error)\n".utf8))
        exit(2)
    }
}

// A hook must never hold up an agent: whatever happens (a stdin that never closes, a stuck socket), give up quietly.
// A permission hook waits for your answer in heed, but never past `PermissionHook.ceiling`: then the agent asks.
let permissionHook = PermissionHook.handles(arguments)
if arguments.first != "tools", arguments.first != "cleanup" {
    signal(SIGALRM) { _ in _exit(0) }
    alarm(permissionHook ? UInt32(PermissionHook.ceiling) + 5 : 3)
}

if arguments.isEmpty || arguments.first == "--help" || arguments.first == "-h" {
    print(HookCommandLine.usage)
    exit(0)
}

// `heed tools`: what the app's tool detection finds, from wherever this runs (`env -i heed tools` mimics Finder).
if arguments.first == "tools" {
    let source = (try? String(contentsOf: ConfigLoader.defaultFile(), encoding: .utf8)) ?? ""
    let settings = ConfigLoader.decode(source).config?.tools ?? ToolSettings()
    let report = await ToolDetection.detect(settings)
    print("shell   \(report.shell) (\(report.shellPath == nil ? "did not report its PATH" : "PATH read"))")
    for tool in report.tools {
        print("\(tool.name.padding(toLength: 8, withPad: " ", startingAt: 0))\(tool.path ?? "not found")"
            + [tool.version, tool.source.map { "from \($0.rawValue)" }].compactMap(\.self).map { "  \($0)" }.joined())
        if let problem = tool.problem { print("        \(problem)") }
    }
    print("PATH    \(report.pathVariable)")
    exit(report.tools.allSatisfy { $0.path != nil } ? 0 : 1)
}

// `heed cleanup runs [path]`: removes what get it green runs left behind (heed/get-it-green/*, heed/get-it-merged/*
// branches and their worktrees) in the repo at path (or here), when safe: no uncommitted changes, nothing that is not
// on the pull request's branch, and not touched in the last hour (a run may still be working).
if arguments.first == "cleanup" {
    guard arguments.dropFirst().first == "runs" else {
        print("usage: heed cleanup runs [path]")
        exit(2)
    }
    let path = arguments.dropFirst(2).first ?? FileManager.default.currentDirectoryPath
    guard let record = await Git.record(at: path) else {
        emit(Data("heed cleanup runs: no git repo at \(path)\n".utf8))
        exit(2)
    }
    let leftovers = await RunCleanup.clean(record, live: [], untouchedFor: 3600)
    if leftovers.isEmpty { print("nothing left by runs in \(record.repo.slug)") }
    for leftover in leftovers {
        print("\(leftover.removed ? "removed" : "kept   ") \(leftover.branch)  (\(leftover.reason))")
    }
    exit(0)
}

let kinds: [HookMessage.Kind]
var hookInput: Data?
do {
    kinds = try HookCommandLine.parse(arguments, environment: environment) {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        hookInput = data
        return data
    }
} catch {
    emit(Data("\(error)\n".utf8))
    exit(2)
}

guard let session = environment[HeedEnvironment.sessionID], !session.isEmpty else {
    // Run outside a Heed pane (e.g. the agent started from another terminal): nothing to report to.
    exit(0)
}

let socketPath = environment[HeedEnvironment.socket] ?? HeedEnvironment.defaultSocketPath()
let pane = environment[HeedEnvironment.pane]
let token = environment[HeedEnvironment.token]
let agent = HookCommandLine.agent(arguments)
// Where a tool result came from, for Claude's auto mode: read from the facts heed keeps beside its socket, never asked
// for here, so the hook stays fast (`OriginNote`).
let origin = agent == "claude" && arguments.dropFirst(2).first == "PostToolUse"
    ? hookInput.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }.flatMap { input in
        OriginNote.report(input: input) { OriginBook.read(OriginBook.path(forSocket: socketPath)) }
    } : nil
let lines = (kinds + (origin.map { [.origin($0)] } ?? [])).compactMap {
    try? HookMessage(
        session: session, pane: pane, kind: $0, agent: agent, token: token,
        cause: environment[Cause.environment].flatMap { Cause.isID($0) ? $0 : nil }
    ).encodedLine()
}

func send(_ data: Data, to path: String) -> Bool {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    // An app that closes the connection first fails the write, rather than raising SIGPIPE.
    var on: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    var timeout = timeval(tv_sec: 0, tv_usec: 300_000)
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let capacity = MemoryLayout.size(ofValue: address.sun_path)
    guard path.utf8.count < capacity else { return false }
    withUnsafeMutableBytes(of: &address.sun_path) { buffer in
        buffer.copyBytes(from: path.utf8)
        buffer[path.utf8.count] = 0
    }
    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { return false }
    return data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) } == data.count
}

let data = lines.reduce(Data(), +)
if !lines.isEmpty, !send(data, to: socketPath) {
    let spool = HookSpool.path(forSocket: socketPath)
    let outcome = HookSpool.append(data, to: spool) ? "kept in \(spool) for its next launch" : "message dropped"
    emit(Data("heed: app not reachable at \(socketPath), \(outcome)\n".utf8))
}

if let note = origin?.note { emit(OriginNote.hookOutput(note), to: .standardOutput) }

// The ask goes to heed's queue, and this hook waits for your answer there; a pass prints nothing, so the agent asks.
if permissionHook, let input = hookInput,
   let ask = PermissionHook.ask(arguments, input: input, environment: environment),
   let output = PermissionHook.output(PermissionHook.wait(for: ask, token: token), for: ask)
{
    emit(output, to: .standardOutput)
}

exit(0)
