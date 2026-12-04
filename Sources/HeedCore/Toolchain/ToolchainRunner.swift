import Foundation

/// mise as the first-run sequence uses it. What the live checks on mise 2026.9 showed (written down because mise's
/// docs do not say):
/// - `mise trust --show` exits 0 and prints `<dir>: trusted` or `<dir>: untrusted` for each config directory (the
///   config file's own path in paranoid mode).
/// - A command that loads an untrusted config with `[env]` (`mise env`, `mise exec`) exits 1 with "Config files in
///   <path> are not trusted"; `mise install` on it does not fail, it ignores the config and installs nothing.
/// - `MISE_YES=1` does trust the config, and keeps it trusted afterwards, so heed never sets it: trust is only ever
///   what you answered.
/// - Trusting the main checkout covers every worktree of it, existing and new, with no step of their own. With
///   `MISE_PARANOID=1` it does not: each worktree's own path has to be trusted.
public enum MiseCLI {
    public enum TrustState: Equatable, Sendable {
        case trusted, untrusted
        /// mise did not list the directory: it has no config there, or mise is not installed.
        case unknown
    }

    /// Whether mise trusts the config of the checkout at `root`.
    public static func trustState(_ root: String) async -> TrustState {
        guard let result = try? await ProcessRunner.run(
            "mise", ["-C", root, "trust", "--show"], timeout: .seconds(10), caller: "toolchain.mise"
        ) else { return .unknown }
        return parseTrust(result.stdout, root: root)
    }

    /// The state `mise trust --show` printed for `root` itself.
    static func parseTrust(_ output: String, root: String) -> TrustState {
        let resolved = URL(fileURLWithPath: root).resolvingSymlinksInPath().path
        for line in output.split(separator: "\n") {
            guard let colon = line.range(of: ": ", options: .backwards) else { continue }
            let path = URL(fileURLWithPath: String(line[..<colon.lowerBound])).resolvingSymlinksInPath().path
            // Usually the directory; in paranoid mode mise lists the config file itself.
            let isRoot = path == resolved
                || (path.hasPrefix(resolved + "/")
                    && SetupDetection.miseFiles.contains(String(path.dropFirst(resolved.count + 1))))
            guard isRoot else { continue }
            switch line[colon.upperBound...].trimmingCharacters(in: .whitespaces) {
            case "trusted": return .trusted
            case "untrusted": return .untrusted
            default: return .unknown
            }
        }
        return .unknown
    }

    /// `mise ls --current --json`: how many tools the config names and how many of them are installed.
    public static func tools(at root: String) async -> (installed: Int, total: Int)? {
        guard let result = try? await ProcessRunner.run(
            "mise", ["-C", root, "ls", "--current", "--json"], timeout: .seconds(20), caller: "toolchain.mise"
        ), result.succeeded else { return nil }
        return parseTools(result.stdout)
    }

    static func parseTools(_ json: String) -> (installed: Int, total: Int)? {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else {
            return nil
        }
        let installed = object.values.count(where: { value in
            let versions = value as? [[String: Any]] ?? []
            return !versions.isEmpty && versions.allSatisfy { $0["installed"] as? Bool ?? false }
        })
        return (installed, object.count)
    }
}

/// Runs a `ToolchainPlan` for one worktree: what the first-run card shows, one step at a time. A step that fails is
/// recorded and the run goes on to the next; nothing here stops an agent from starting.
public enum ToolchainRunner {
    /// Commands the steps run, so tests can answer them without mise or a package manager.
    public struct Commands: Sendable {
        public var trustClaude: @Sendable (String) throws -> Void
        public var trustMise: @Sendable (String) async throws -> Void
        public var miseState: @Sendable (String) async -> MiseCLI.TrustState
        public var miseInstall: @Sendable (String) async -> StepResult
        public var tools: @Sendable (String) async -> (installed: Int, total: Int)?
        public var shell: @Sendable (String, String) async -> StepResult

        public static let live = Commands(
            trustClaude: { try ClaudeTrust.trust($0) },
            trustMise: { try await MiseTrust.trust($0) },
            miseState: { await MiseCLI.trustState($0) },
            miseInstall: { await ToolchainRunner.execute("mise", ["-C", $0, "install"], in: $0) },
            tools: { await MiseCLI.tools(at: $0) },
            shell: { command, directory in await ToolchainRunner.runShell(command, in: directory) }
        )
    }

    public struct StepResult: Sendable {
        public var status: Int32?
        public var output: String
        public var reason: String?

        public init(status: Int32?, output: String = "", reason: String? = nil) {
            self.status = status
            self.output = output
            self.reason = reason
        }

        public var passed: Bool { status == 0 }
    }

    /// What a run did that the app keeps: which trusts it granted (for the Audit log and the record).
    public struct Outcome: Sendable, Equatable {
        public var claudeTrusted = false
        public var miseTrusted = false
        /// mise was in paranoid mode: the worktree's own path was trusted too.
        public var trustedWorktreePath = false
        public var toolsInstalled: Int?
        public var toolsTotal: Int?
        public var plan: ToolchainPlan
    }

    /// Runs the steps of `plan`: trust and tools in `main`, packages in `worktree`. `trust` is the answer the card got
    /// (false: left untrusted, so its tools step is left out too). `report` is told each step's state as it changes.
    public static func run(
        _ plan: ToolchainPlan, main: String, worktree: String, trust: Bool, commands: Commands = .live,
        report: @Sendable (ToolchainStepID, ToolchainState) async -> Void
    ) async -> Outcome {
        var plan = plan
        var outcome = Outcome(plan: plan)
        var miseOK = true
        func set(_ id: ToolchainStepID, _ state: ToolchainState) async {
            plan.set(id, state)
            await report(id, state)
        }

        if plan.step(.trust) != nil, !Task.isCancelled {
            if !trust {
                miseOK = !plan.mise
                await set(.trust, .skipped("left untrusted"))
            } else {
                await set(.trust, .running)
                var failure: ToolchainFailure?
                if plan.claude {
                    do {
                        try commands.trustClaude(main)
                        outcome.claudeTrusted = true
                    } catch {
                        failure = ToolchainFailure(command: "trust for Claude Code", reason: "\(error)")
                    }
                }
                if plan.mise {
                    do {
                        try await commands.trustMise(main)
                        outcome.miseTrusted = true
                        // Trusting the main checkout covers its worktrees; checked on this one, not assumed.
                        if worktree != main, await commands.miseState(worktree) == .untrusted {
                            try await commands.trustMise(worktree)
                            outcome.trustedWorktreePath = true
                        }
                    } catch {
                        failure = ToolchainFailure(command: "mise trust", reason: "\(error)")
                        miseOK = false
                    }
                }
                if let failure {
                    await set(.trust, .failed(failure))
                } else {
                    let paranoid = outcome
                        .trustedWorktreePath ? "also this worktree's own path (mise is paranoid)" : nil
                    await set(.trust, .done(paranoid))
                }
            }
        }

        if plan.step(.tools) != nil, !Task.isCancelled {
            if !miseOK {
                await set(.tools, .skipped("its config is not trusted"))
            } else {
                await set(.tools, .running)
                let result = await commands.miseInstall(main)
                let counts = await commands.tools(main)
                outcome.toolsInstalled = counts?.installed
                outcome.toolsTotal = counts?.total
                if result.passed {
                    await set(.tools, .done(counts.map { "\($0.installed) of \($0.total)" }))
                } else {
                    await set(.tools, .failed(failure("mise install", result)))
                }
            }
        }

        if let step = plan.step(.packages), !Task.isCancelled {
            await set(.packages, .running)
            var failed: ToolchainFailure?
            for command in step.commands {
                if Task.isCancelled { break }
                if let manifest = WorktreeSetup.manifest(for: command),
                   !FileManager.default.fileExists(atPath: "\(worktree)/\(manifest)")
                {
                    continue
                }
                let result = await commands.shell(command, worktree)
                if !result.passed {
                    failed = failure(command, result)
                    break
                }
            }
            if Task.isCancelled {
                // Cut short: the caller marks what did not finish.
            } else if let failed {
                await set(.packages, .failed(failed))
            } else {
                await set(.packages, .done(nil))
            }
        }
        outcome.plan = plan
        return outcome
    }

    static func failure(_ command: String, _ result: StepResult) -> ToolchainFailure {
        ToolchainFailure(
            command: command, status: result.status, reason: result.reason ?? "did not finish",
            output: result.output
        )
    }

    /// Runs one executable, keeping the end of its output.
    static func execute(_ executable: String, _ arguments: [String], in directory: String) async -> StepResult {
        do {
            let result = try await ProcessRunner.run(
                executable, arguments, in: directory, timeout: .seconds(900), caller: "toolchain.run"
            )
            return StepResult(status: result.status, output: tail(result.stderr + result.stdout))
        } catch let error as ProcessError {
            return StepResult(
                status: error.result?.status, output: tail((error.result?.stderr ?? "") + (error.result?.stdout ?? "")),
                reason: error.reason
            )
        } catch {
            return StepResult(status: nil, reason: "\(error)")
        }
    }

    /// A package command, run as sh in the worktree. In a repo that uses mise it runs under `mise exec`, so the tools
    /// the repo pins (its node, its pnpm) are the ones that run.
    static func runShell(_ command: String, in directory: String) async -> StepResult {
        let usesMise = SetupDetection.miseFiles.contains {
            FileManager.default.fileExists(atPath: "\(directory)/\($0)")
        }
        let environment = await ["PATH": ToolLocator.shared.executable("sh").pathVariable]
        do {
            let result: ProcessResult = if usesMise {
                try await ProcessRunner.run(
                    "mise", ["exec", "--", "sh", "-c", command], in: directory, environment: environment,
                    timeout: .seconds(900), caller: "toolchain.packages"
                )
            } else {
                try await ProcessRunner.run(
                    "/bin/sh", ["-c", command], in: directory, environment: environment,
                    timeout: .seconds(900), caller: "toolchain.packages"
                )
            }
            return StepResult(status: result.status, output: tail(result.stderr + result.stdout))
        } catch let error as ProcessError {
            return StepResult(
                status: error.result?.status, output: tail((error.result?.stderr ?? "") + (error.result?.stdout ?? "")),
                reason: error.reason
            )
        } catch {
            return StepResult(status: nil, reason: "\(error)")
        }
    }

    /// The last 6000 characters: enough to see why, never the whole log of a big install.
    static func tail(_ text: String) -> String {
        let limit = 6000
        return text.count > limit ? "…" + text.suffix(limit) : text
    }
}
