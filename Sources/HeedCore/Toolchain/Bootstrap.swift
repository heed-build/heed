import Foundation

// A session that starts on a repo that is not cloned yet does not make Start work wait: the session is made at once
// and its getting-ready card begins with the steps below (clone, then the worktree), in front of the toolchain's own
// (trust, tools, packages). Everything here is a pure decision with a test; `CloneRunner` and `BootstrapJob` do the IO.

/// A repo to clone as the first step of a session: where it goes and the command that does it.
public struct CloneSpec: Hashable, Sendable {
    public var repo: Repo
    /// The folder it is cloned into, absolute: the clone lands in `parent/<name>`.
    public var parent: String

    public init(repo: Repo, parent: String) {
        self.repo = repo
        self.parent = Paths.expand(parent)
    }

    public var destination: String { (parent as NSString).appendingPathComponent(repo.name) }

    /// The folder as the card says it: `~/Projects`.
    public var folder: String { Paths.abbreviate(parent) }

    /// What the card shows behind Show output. Never a URL, never a token: gh finds its own login.
    public var command: String { "gh repo clone \(repo.slug) \(Paths.abbreviate(destination))" }

    /// `gh repo clone` takes gh's own protocol and sign-in; `--progress` is git's, passed through, so git reports how
    /// far it is even though its output is a pipe and not a terminal.
    public var arguments: [String] { ["repo", "clone", repo.slug, destination, "--", "--progress"] }

    public func moved(to parent: String) -> CloneSpec { CloneSpec(repo: repo, parent: parent) }
}

/// What is at a clone's destination before it starts.
public struct DestinationFacts: Equatable, Sendable {
    public var exists: Bool
    public var isDirectory: Bool
    public var isEmpty: Bool
    /// The repo its `origin` names, when it is a git checkout with one.
    public var origin: Repo?
    public var isCheckout: Bool

    public init(
        exists: Bool, isDirectory: Bool = true, isEmpty: Bool = false, origin: Repo? = nil, isCheckout: Bool = false
    ) {
        self.exists = exists
        self.isDirectory = isDirectory
        self.isEmpty = isEmpty
        self.origin = origin
        self.isCheckout = isCheckout
    }

    public static let missing = DestinationFacts(exists: false)
}

/// What a clone step does about what is already at its destination: the same decision Add repo makes (a checkout of
/// that very repo is simply there), and a refusal for anything else, so heed never writes into a folder it does not
/// own.
public enum CloneDecision: Equatable, Sendable {
    /// Nothing there: clone. `createdByHeed` is whether the destination folder is heed's to remove if the clone stops.
    case clone(createdByHeed: Bool)
    /// A checkout of this repo is there already: it is the repo, no clone.
    case adopt
    /// Something else is there: why, in a sentence for the card.
    case conflict(String)

    public static func decide(_ repo: Repo, _ facts: DestinationFacts, folder: String) -> CloneDecision {
        guard facts.exists else { return .clone(createdByHeed: true) }
        guard facts.isDirectory else { return .conflict("\(folder) is a file, not a folder") }
        if facts.isCheckout {
            if let origin = facts.origin {
                return origin.slug.lowercased() == repo.slug.lowercased()
                    ? .adopt : .conflict("\(folder) holds \(origin.slug), not \(repo.slug)")
            }
            return .conflict("\(folder) is a git checkout with no origin, so it is not known to be \(repo.slug)")
        }
        if facts.isEmpty { return .clone(createdByHeed: false) }
        return .conflict("\(folder) exists and is not a git checkout")
    }
}

/// What may be removed when a clone stops half way: only what heed made. A folder that was there before the clone
/// started is never removed (an empty one is emptied of what the clone put in it), and nothing outside
/// `<parent>/<name>` is ever touched.
public enum CloneCleanup {
    public enum Action: Equatable, Sendable {
        case removeDirectory(String)
        /// A folder that was there and empty: its contents go, the folder stays.
        case emptyDirectory(String)
        case leave
    }

    public static func action(
        destination: String, parent: String, repoName: String, startedClone: Bool, createdByHeed: Bool,
        home: String = NSHomeDirectory()
    ) -> Action {
        guard startedClone, !repoName.isEmpty, !repoName.contains("/"), repoName != ".", repoName != ".." else {
            return .leave
        }
        let target = URL(fileURLWithPath: destination).standardizedFileURL.path
        let folder = URL(fileURLWithPath: parent).standardizedFileURL.path
        let expected = URL(fileURLWithPath: folder).appendingPathComponent(repoName).standardizedFileURL.path
        let home = URL(fileURLWithPath: home).standardizedFileURL.path
        // Exactly the repo's folder inside the chosen one, never the folder itself, home, or the root.
        guard target == expected, target != folder, target != home, target != "/",
              URL(fileURLWithPath: target).pathComponents.count > 2
        else { return .leave }
        return createdByHeed ? .removeDirectory(target) : .emptyDirectory(target)
    }
}

/// git's own progress, read from what it prints while it clones.
public enum CloneProgress {
    public enum Phase: String, Sendable { case counting, compressing, receiving, resolving, updating }

    public struct Update: Equatable, Sendable {
        public var phase: Phase
        public var percent: Int
    }

    /// `Receiving objects:  43% (12/30), 1.20 MiB | 2.0 MiB/s` as an update; nil for any other line.
    public static func parse(_ line: String) -> Update? {
        var text = line.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("remote:") { text = String(text.dropFirst(7)).trimmingCharacters(in: .whitespaces) }
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let phase: Phase
        switch text[..<colon] {
        case "Counting objects", "Enumerating objects": phase = .counting
        case "Compressing objects": phase = .compressing
        case "Receiving objects": phase = .receiving
        case "Resolving deltas": phase = .resolving
        case "Updating files": phase = .updating
        default: return nil
        }
        let rest = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        guard let percent = rest.firstIndex(of: "%"), let value = Int(rest[..<percent]), (0 ... 100).contains(value)
        else { return nil }
        return Update(phase: phase, percent: value)
    }

    /// How far the whole clone is: receiving is most of it, resolving and checking out the end. The server's own
    /// counting and compressing say nothing of the download, so they do not move the bar.
    public static func fraction(_ update: Update) -> Double? {
        let part = Double(update.percent) / 100
        switch update.phase {
        case .counting, .compressing: return nil
        case .receiving: return part * 0.85
        case .resolving: return 0.85 + part * 0.10
        case .updating: return 0.95 + part * 0.05
        }
    }
}

/// Reads git's output as it arrives in chunks (progress ends its lines with a return, not a newline): the fraction
/// so far, which never goes back, and the lines worth showing behind Show output, each progress line kept once, as it
/// last stood.
public struct CloneProgressReader: Sendable {
    public private(set) var fraction: Double?
    public private(set) var lines: [String] = []
    private var pending = ""
    private var progressIndex: [CloneProgress.Phase: Int] = [:]

    public init() {}

    /// What the last lines say, ready for a step's log.
    public var log: String { lines.suffix(60).joined(separator: "\n") }

    /// Adds a chunk; true when the fraction or the lines changed.
    @discardableResult
    public mutating func feed(_ chunk: String) -> Bool {
        pending += chunk
        var changed = false
        var complete: [String] = []
        var current = ""
        for character in pending {
            if character == "\r" || character == "\n" || character == "\r\n" {
                complete.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        pending = current
        for segment in complete {
            if add(segment) { changed = true }
        }
        return changed
    }

    /// The text that never ended with a return.
    public mutating func finish() { if !pending.isEmpty { _ = add(pending) }; pending = "" }

    private mutating func add(_ segment: String) -> Bool {
        let line = CloneFailure.scrub(segment.trimmingCharacters(in: .whitespaces))
        guard !line.isEmpty else { return false }
        if let update = CloneProgress.parse(line) {
            var changed = false
            if let next = CloneProgress.fraction(update), next > (fraction ?? 0) || fraction == nil {
                fraction = max(next, fraction ?? 0)
                changed = true
            }
            if let index = progressIndex[update.phase] {
                if lines[index] != line { lines[index] = line; changed = true }
            } else {
                progressIndex[update.phase] = lines.count
                lines.append(line)
                changed = true
            }
            return changed
        }
        lines.append(line)
        return true
    }
}

/// Why a clone failed, in plain words, from what gh and git printed.
public enum CloneFailure {
    public enum Reason: Equatable, Sendable {
        case notFound, noAccess, auth, offline, diskFull, ghMissing
        /// The destination holds something else (the decision's sentence).
        case exists(String)
        case other(String)

        /// The words after `Clone failed: ` on the card.
        public var text: String {
            switch self {
            case .notFound: "repository not found"
            case .noAccess: "no access to this repository"
            case .auth: "GitHub did not accept the login"
            case .offline: "no internet connection"
            case .diskFull: "the disk is full"
            case .ghMissing: "gh is not installed"
            case let .exists(why): why
            case let .other(line): line
            }
        }
    }

    public static func classify(output: String, ghMissing: Bool = false) -> Reason {
        if ghMissing { return .ghMissing }
        let text = output.lowercased()
        func has(_ needles: [String]) -> Bool { needles.contains { text.contains($0) } }
        if has(["no space left on device"]) { return .diskFull }
        if has(["already exists and is not an empty directory"]) {
            return .exists("the folder already exists and is not empty")
        }
        if has([
            "could not resolve to a repository",
            "repository not found",
            "' not found",
            "not found (404",
            "http 404",
            "404 not found",
        ]) {
            return .notFound
        }
        if has([
            "authentication failed", "bad credentials", "gh auth login", "not logged in", "could not read username",
            "http 401", "terminal prompts disabled", "invalid username or password",
        ]) { return .auth }
        if has(["permission denied", "http 403", "access denied", "resource not accessible", "forbidden"]) {
            return .noAccess
        }
        if has([
            "could not resolve host", "network is unreachable", "failed to connect", "connection timed out",
            "connection refused", "unable to access", "timed out", "the remote end hung up", "early eof",
            "network connection was lost", "ssl_error", "connection reset",
        ]) { return .offline }
        let line = ToolchainFailure(command: "", reason: "", output: scrub(output)).firstLine
        return .other(line ?? "the clone did not finish")
    }

    /// A failed clone as the card's step state carries it: the reason in words, the exit, the output (scrubbed).
    public static func failure(command: String, status: Int32?, output: String, ghMissing: Bool = false)
        -> ToolchainFailure
    {
        let clean = scrub(output)
        let reason = classify(output: clean, ghMissing: ghMissing)
        return ToolchainFailure(
            command: command, status: status, reason: reason.text, output: ToolchainRunner.tail(clean)
        )
    }

    /// Nothing that looks like a login leaves heed in text it shows: credentials inside a URL and GitHub's tokens.
    public static func scrub(_ text: String) -> String {
        var result = text
        let patterns: [(String, String)] = [
            ("://[^/\\s:@]+:[^/\\s@]+@", "://"),
            ("://[A-Za-z0-9_\\-]{20,}@", "://"),
            ("gh[pousr]_[A-Za-z0-9]{20,}", "•••"),
            ("github_pat_[A-Za-z0-9_]{20,}", "•••"),
        ]
        for (pattern, replacement) in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern) else { continue }
            result = expression.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result), withTemplate: replacement
            )
        }
        return result
    }
}

/// The processes a clone leaves behind when it is stopped: gh starts git, and stopping gh alone leaves git writing.
public enum ProcessTree {
    /// Every descendant of `root` in a process table (`pid`, `ppid`), children before parents.
    public static func descendants(of root: Int32, in table: [(pid: Int32, parent: Int32)]) -> [Int32] {
        var result: [Int32] = []
        func walk(_ pid: Int32) {
            for entry in table where entry.parent == pid && entry.pid != pid && !result.contains(entry.pid) {
                walk(entry.pid)
                result.append(entry.pid)
            }
        }
        walk(root)
        return result
    }

    /// `ps -axo pid=,ppid=` read as a table.
    public static func parse(_ output: String) -> [(pid: Int32, parent: Int32)] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count == 2, let pid = Int32(parts[0]), let parent = Int32(parts[1]) else { return nil }
            return (pid, parent)
        }
    }

    /// The whole tree under `root`, now (the table is read with `ps`; blocking, for a moment).
    public static func signal(_ root: Int32, _ signal: Int32) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,ppid="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        var table: [(pid: Int32, parent: Int32)] = []
        if (try? process.run()) != nil {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            table = parse(String(decoding: data, as: UTF8.self))
        }
        for pid in descendants(of: root, in: table) {
            kill(pid, signal)
        }
        kill(root, signal)
    }
}

/// The steps in front of a session whose repos are not all cloned, and the rules between them.
public enum BootstrapPlanner {
    /// A clone step per spec, then a worktree step per repo, in the session's order. The worktree of a repo waits for
    /// its own clone and for nothing else.
    public static func steps(specs: [CloneSpec], repos: [Repo], branch: String) -> [ToolchainStep] {
        var steps = specs.map { spec in
            ToolchainStep(.clone(spec.repo.slug), commands: [spec.command], target: spec.folder)
        }
        for repo in repos {
            steps.append(ToolchainStep(
                .worktree(repo.slug), commands: ["git worktree add -b \(branch)"],
                target: repos.count > 1 ? "\(branch) in \(repo.name)" : branch
            ))
        }
        return steps
    }

    /// Where the session's panes stand while there is no worktree yet: the nearest folder that exists above the first
    /// clone's destination (the clone's own folder once it is made), else home. Never a path that is not there.
    public static func safeDirectory(
        for specs: [CloneSpec], exists: (String) -> Bool, home: String = NSHomeDirectory()
    ) -> String {
        guard var path = specs.first?.parent else { return home }
        while path != "/", !path.isEmpty {
            if exists(path) { return path }
            path = (path as NSString).deletingLastPathComponent
        }
        return home
    }
}

public extension ToolchainPlan {
    /// The steps that get the session its worktrees: clones and worktrees, not the toolchain's own.
    var bootstrapSteps: [ToolchainStep] { steps.filter { !$0.id.isSetup } }

    /// Every clone and worktree is done: the toolchain's own steps may follow, then the agent.
    var bootstrapComplete: Bool { bootstrapSteps.allSatisfy { if case .done = $0.state { true } else { false } } }

    /// Some clone or worktree step is running.
    var bootstrapRunning: Bool { bootstrapSteps.contains { $0.state == .running } }

    /// Something stopped the session from getting its worktrees and nothing is moving: the card asks you.
    var bootstrapStuck: Bool {
        !bootstrapRunning && bootstrapSteps.contains { $0.state.isFailed } && ready().isEmpty
    }

    func state(_ id: ToolchainStepID) -> ToolchainState? { step(id)?.state }

    /// The card's plan with the clone and worktree steps taken from the job's (the toolchain's own stay as they are).
    func replacingBootstrap(with job: ToolchainPlan) -> ToolchainPlan {
        var copy = self
        copy.steps = job.bootstrapSteps + steps.filter { $0.id.isSetup }
        return copy
    }

    /// The steps that may start now. Clones run in parallel, `cap` at a time; a worktree starts once its own clone is
    /// done (or there was none), however the other repos are doing.
    func ready(cap: Int = 2) -> [ToolchainStepID] {
        var result: [ToolchainStepID] = []
        let running = steps.count(where: { if case .clone = $0.id { $0.state == .running } else { false } })
        var room = max(0, cap - running)
        for step in steps where step.state == .pending {
            switch step.id {
            case .clone:
                if room > 0 {
                    result.append(step.id)
                    room -= 1
                }
            case let .worktree(slug):
                switch state(.clone(slug)) {
                case nil, .done?: result.append(step.id)
                default: break
                }
            case .trust, .tools, .packages: break
            }
        }
        return result
    }

    /// A failed step goes again: pending, with nothing of its last try.
    mutating func retry(_ id: ToolchainStepID) {
        guard let index = steps.firstIndex(where: { $0.id == id }), steps[index].state.isFailed else { return }
        steps[index].state = .pending
        steps[index].progress = nil
        steps[index].log = ""
    }

    /// A clone to another folder: the step says where, and goes again.
    mutating func move(_ id: ToolchainStepID, to spec: CloneSpec) {
        guard case .clone = id, let index = steps.firstIndex(where: { $0.id == id }) else { return }
        steps[index].target = spec.folder
        steps[index].commands = [spec.command]
        steps[index].state = .pending
        steps[index].progress = nil
        steps[index].log = ""
    }

    /// The session is cancelled: whatever has not finished did not run.
    mutating func cancelBootstrap(_ why: String = "cancelled") {
        for index in steps.indices where !steps[index].id.isSetup && !steps[index].state.isFinished {
            steps[index].state = .skipped(why)
            steps[index].progress = nil
        }
    }

    mutating func setProgress(_ id: ToolchainStepID, _ fraction: Double?, log: String? = nil) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { return }
        steps[index].progress = fraction
        if let log { steps[index].log = log }
    }
}
