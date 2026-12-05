import Foundation

public struct ProcessResult: Sendable, Equatable {
    public let status: Int32
    public let stdout: String
    public let stderr: String

    public var succeeded: Bool { status == 0 }
}

public struct ProcessError: Error, Sendable, CustomStringConvertible {
    public let command: String
    public let result: ProcessResult?
    public let reason: String

    public var description: String {
        let detail = result.map { $0.stderr.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        return "\(command): \(reason)\(detail.isEmpty ? "" : " — \(detail)")"
    }
}

/// Runs a command and returns its output, entirely off the calling actor: output is read concurrently (so a full
/// pipe never deadlocks), termination is awaited, never waited on, and a timeout or task cancellation terminates it.
public enum ProcessRunner {
    /// `caller` says which part of heed ran it (`git.status`, `github.sync`): the call log records it with the
    /// command, where it ran, how long it took and how it ended (never the environment).
    public static func run(
        _ executable: String, _ arguments: [String], in directory: String? = nil,
        environment: [String: String]? = nil, timeout: Duration = .seconds(30), input: URL? = nil, caller: String
    ) async throws -> ProcessResult {
        try await logged(caller: caller, executable: executable, arguments: arguments, cwd: directory) {
            try await execute(
                executable, arguments, in: directory, environment: environment, timeout: timeout, input: input
            )
        }
    }

    /// Runs `body` and records it as a shell call, however it ends.
    static func logged(
        caller: String, host: String? = nil, executable: String, arguments: [String], cwd: String? = nil,
        _ body: () async throws -> ProcessResult
    ) async throws -> ProcessResult {
        let started = Date()
        func record(_ result: ProcessResult?, _ error: String?) {
            CallLog.record(.shell(
                at: started, caller: caller, host: host, executable: executable, arguments: arguments, cwd: cwd,
                duration: Date().timeIntervalSince(started), result: result, error: error
            ))
        }
        do {
            let result = try await body()
            record(result, nil)
            return result
        } catch let error as ProcessError {
            record(error.result, error.reason)
            throw error
        } catch {
            record(nil, "\(error)")
            throw error
        }
    }

    /// `run` without the call log: for callers that log the call their own way (GitHub, a host).
    static func execute(
        _ executable: String, _ arguments: [String], in directory: String? = nil,
        environment: [String: String]? = nil, timeout: Duration = .seconds(30), input: URL? = nil
    ) async throws -> ProcessResult {
        let command = ([executable] + arguments).joined(separator: " ")
        // A bare name is resolved through tool detection (an app opened from Finder has a minimal PATH) and runs with
        // the detected PATH, so gh finds git and git its helpers. A path runs as given.
        var path = executable
        var variables = environment ?? [:]
        if !executable.contains("/") {
            let found = await ToolLocator.shared.executable(executable)
            guard let resolved = found.path else {
                throw ProcessError(
                    command: command, result: nil,
                    reason: "\(executable) not found (set [tools] \(executable) in config.toml)"
                )
            }
            path = resolved
            if variables["PATH"] == nil { variables["PATH"] = found.pathVariable }
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = URL(fileURLWithPath: directory) }
        // Never a repository variable this process inherited (`GitEnvironment`).
        process.environment = GitEnvironment.environment(GitEnvironment.inherited, variables)
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        // A file to read from (an upload over ssh), else nothing: a command must never wait on input.
        if let input, let handle = try? FileHandle(forReadingFrom: input) {
            process.standardInput = handle
        } else {
            process.standardInput = FileHandle.nullDevice
        }

        // Output is collected as it arrives rather than read to the end: something the command started (ssh's
        // background master, a CLI's helper) can keep the pipes open long after it exits, and waiting for their end
        // would wait for that, past any timeout.
        let out = OutputBuffer(stdout.fileHandleForReading)
        let err = OutputBuffer(stderr.fileHandleForReading)

        let exited = AsyncStream<Int32> { continuation in
            process.terminationHandler = { finished in
                continuation.yield(finished.terminationStatus)
                continuation.finish()
            }
        }
        do {
            try process.run()
        } catch {
            throw ProcessError(command: command, result: nil, reason: "could not start (\(error.localizedDescription))")
        }

        let timedOut = Flag()
        let watchdog = Task.detached {
            try await Task.sleep(for: timeout)
            // A command that has exited did not time out, even when this wakes while its output is still being
            // collected (something it started holds the pipes) or before its end was picked up on a busy machine.
            guard process.isRunning else { return }
            timedOut.set()
            process.terminate()
        }
        defer { watchdog.cancel() }

        return try await withTaskCancellationHandler {
            var status: Int32 = -1
            for await code in exited {
                status = code
            }
            // The rest of its output, for as long as it takes the pipes to close, but no longer than a moment.
            let giveUp = Task.detached {
                try await Task.sleep(for: .seconds(2))
                out.abandon()
                err.abandon()
            }
            await out.ended()
            await err.ended()
            giveUp.cancel()
            let result = ProcessResult(
                status: status,
                stdout: String(decoding: out.finish(), as: UTF8.self),
                stderr: String(decoding: err.finish(), as: UTF8.self)
            )
            if timedOut.isSet {
                throw ProcessError(command: command, result: result, reason: "timed out after \(timeout)")
            }
            return result
        } onCancel: {
            process.terminate()
        }
    }

    /// Runs and throws unless the command succeeded.
    public static func output(
        _ executable: String, _ arguments: [String], in directory: String? = nil, timeout: Duration = .seconds(30),
        caller: String
    ) async throws -> String {
        let result = try await run(executable, arguments, in: directory, timeout: timeout, caller: caller)
        guard result.succeeded else {
            throw ProcessError(
                command: ([executable] + arguments).joined(separator: " "), result: result,
                reason: "exit \(result.status)"
            )
        }
        return result.stdout
    }
}

/// A pipe's output as it arrives, until its end or until it is no longer wanted.
private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private var isEnded = false
    private var abandoned = false
    /// Waiting in `ended` for the end.
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private let handle: FileHandle

    init(_ handle: FileHandle) {
        self.handle = handle
        let descriptor = handle.fileDescriptor
        handle.readabilityHandler = { [weak self] handle in
            let chunk = readAvailable(descriptor: descriptor)
            guard let self else { return }
            let ending = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
                guard chunk.isEmpty else {
                    data.append(chunk)
                    return []
                }
                isEnded = true
                handle.readabilityHandler = nil
                defer { waiting = [] }
                return waiting
            }
            for continuation in ending {
                continuation.resume()
            }
        }
    }

    /// Returns at the pipe's end, or once `abandon` gave up on it; at once when the task is cancelled.
    func ended() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let now = lock.withLock {
                    guard !isEnded, !abandoned else { return true }
                    waiting.append(continuation)
                    return false
                }
                if now { continuation.resume() }
            }
        } onCancel: {
            abandon()
        }
    }

    /// Stops waiting for the end: `ended` returns now, and from now on.
    func abandon() {
        let given = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            abandoned = true
            defer { waiting = [] }
            return waiting
        }
        for continuation in given {
            continuation.resume()
        }
    }

    /// What arrived; stops reading.
    func finish() -> Data {
        handle.readabilityHandler = nil
        return lock.withLock { data }
    }
}

/// A one-way flag shared with the watchdog task.
private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func set() { lock.withLock { value = true } }
    var isSet: Bool { lock.withLock { value } }
}
