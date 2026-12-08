import Foundation

/// Clones one repo as a session's first step: looks at what is at the destination (a checkout of the repo is simply
/// adopted), runs `gh repo clone ... -- --progress` and reports git's progress as it comes, and when it is stopped or
/// fails removes what it made and nothing else.
public enum CloneRunner {
    public enum Outcome: Equatable, Sendable {
        case cloned
        /// The destination was a checkout of the repo already: nothing was cloned.
        case adopted
        case failed(ToolchainFailure)
        case cancelled
    }

    /// What runs: tests answer with a script, the app with gh.
    public struct Command: Sendable {
        public var executable: String
        public var arguments: [String]

        public init(executable: String, arguments: [String]) {
            self.executable = executable
            self.arguments = arguments
        }

        public static func gh(_ spec: CloneSpec) -> Command { Command(executable: "gh", arguments: spec.arguments) }
    }

    /// Progress as it changes: how far (nil: not known yet) and what git printed so far.
    public typealias Report = @Sendable (_ fraction: Double?, _ log: String) -> Void

    public static func run(
        _ spec: CloneSpec, command: (CloneSpec) -> Command = Command.gh, report: @escaping Report = { _, _ in }
    ) async -> Outcome {
        let destination = spec.destination
        let facts = await inspect(destination)
        let folder = Paths.abbreviate(destination)
        let createdByHeed: Bool
        switch CloneDecision.decide(spec.repo, facts, folder: folder) {
        case .adopt: return .adopted
        case let .conflict(why):
            return .failed(ToolchainFailure(command: spec.command, reason: why))
        case let .clone(created): createdByHeed = created
        }
        do {
            try FileManager.default.createDirectory(atPath: spec.parent, withIntermediateDirectories: true)
        } catch {
            return .failed(ToolchainFailure(
                command: spec.command, reason: "could not make \(spec.folder): \(error.localizedDescription)"
            ))
        }

        let run = await StreamedProcess.run(command(spec), report: report)
        let cancelled = Task.isCancelled || run.cancelled
        let outcome: Outcome
        if cancelled {
            outcome = .cancelled
        } else if run.startError == nil, run.status == 0 {
            outcome = .cloned
        } else {
            outcome = .failed(CloneFailure.failure(
                command: spec.command, status: run.status, output: run.output + (run.startError.map { "\n" + $0 } ?? ""),
                ghMissing: run.notFound
            ))
        }
        if outcome != .cloned {
            clean(spec, createdByHeed: createdByHeed)
        }
        return outcome
    }

    /// What the destination is now, read off the main actor.
    static func inspect(_ destination: String) async -> DestinationFacts {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: destination, isDirectory: &isDirectory) else { return .missing }
        guard isDirectory.boolValue else { return DestinationFacts(exists: true, isDirectory: false) }
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: destination)) ?? []
        let isCheckout = FileManager.default.fileExists(atPath: (destination as NSString).appendingPathComponent(".git"))
        var origin: Repo?
        if isCheckout {
            let found = await Git.repo(at: destination)
            origin = found.org == "local" ? nil : found
        }
        return DestinationFacts(
            exists: true, isDirectory: true, isEmpty: contents.isEmpty, origin: origin, isCheckout: isCheckout
        )
    }

    /// Removes what a stopped clone left, by `CloneCleanup`'s rule.
    static func clean(_ spec: CloneSpec, createdByHeed: Bool) {
        let action = CloneCleanup.action(
            destination: spec.destination, parent: spec.parent, repoName: spec.repo.name, startedClone: true,
            createdByHeed: createdByHeed
        )
        let manager = FileManager.default
        func removeAll(_ path: String) {
            for attempt in 0 ..< 3 {
                try? manager.removeItem(atPath: path)
                if !manager.fileExists(atPath: path) { return }
                if attempt < 2 { Thread.sleep(forTimeInterval: 0.2) }
            }
        }
        switch action {
        case .leave: break
        case let .removeDirectory(path): removeAll(path)
        case let .emptyDirectory(path):
            for name in (try? manager.contentsOfDirectory(atPath: path)) ?? [] {
                removeAll((path as NSString).appendingPathComponent(name))
            }
        }
    }
}

/// One process, its output streamed to a reader as it arrives, stopped with the whole tree under it.
enum StreamedProcess {
    struct Result: Sendable {
        var status: Int32?
        var output: String
        var startError: String?
        /// The executable is not installed.
        var notFound = false
        var cancelled = false
    }

    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var reader = CloneProgressReader()
        var pid: Int32?
        var cancelled = false

        func feed(_ text: String, _ report: @escaping CloneRunner.Report) {
            let snapshot: (Double?, String)? = lock.withLock {
                reader.feed(text) ? (reader.fraction, reader.log) : nil
            }
            if let snapshot { report(snapshot.0, snapshot.1) }
        }
    }

    static func run(_ command: CloneRunner.Command, report: @escaping CloneRunner.Report) async -> Result {
        var path = command.executable
        var variables: [String: String] = ["GIT_TERMINAL_PROMPT": "0", "GH_PROMPT_DISABLED": "1", "NO_COLOR": "1"]
        if !command.executable.contains("/") {
            let found = await ToolLocator.shared.executable(command.executable)
            guard let resolved = found.path else {
                return Result(
                    status: nil, output: "", startError: "\(command.executable) not found (set [tools] in config.toml)",
                    notFound: true
                )
            }
            path = resolved
            variables["PATH"] = found.pathVariable
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = command.arguments
        process.environment = GitEnvironment.environment(GitEnvironment.inherited, variables)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        let state = State()
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = readAvailable(descriptor: descriptor)
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            state.feed(String(decoding: chunk, as: UTF8.self), report)
        }
        let exited = AsyncStream<Int32> { continuation in
            process.terminationHandler = { finished in
                continuation.yield(finished.terminationStatus)
                continuation.finish()
            }
        }
        do {
            try process.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            return Result(status: nil, output: "", startError: "could not start (\(error.localizedDescription))")
        }
        state.lock.withLock { state.pid = process.processIdentifier }
        // A cancel that came before the pid was known stops it as soon as it is.
        if Task.isCancelled { stop(state) }

        var status: Int32 = -1
        await withTaskCancellationHandler {
            for await code in exited {
                status = code
            }
        } onCancel: {
            stop(state)
            // A process that ignores the first signal is not waited on for ever.
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                if let pid = state.lock.withLock({ state.pid }), kill(pid, 0) == 0 {
                    ProcessTree.signal(pid, SIGKILL)
                }
            }
        }
        // What is still in the pipe, for a moment, then no more: something it started can hold the pipe open.
        try? await Task.sleep(for: .milliseconds(150))
        pipe.fileHandleForReading.readabilityHandler = nil
        let (output, cancelled) = state.lock.withLock { () -> (String, Bool) in
            state.reader.finish()
            return (state.reader.lines.joined(separator: "\n"), state.cancelled)
        }
        return Result(status: status, output: output, startError: nil, cancelled: cancelled)
    }

    private static func stop(_ state: State) {
        let pid = state.lock.withLock { () -> Int32? in
            state.cancelled = true
            return state.pid
        }
        if let pid { ProcessTree.signal(pid, SIGTERM) }
    }
}
