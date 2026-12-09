import Foundation

/// What gets a repo's worktrees ready for an agent, in the order it happens: trust the repo's config once in the main
/// checkout, install its tools once in the main checkout (mise keeps tools in one shared directory, so every worktree
/// has them), then install packages in each worktree (dependencies are per worktree).
///
/// A session that starts on a repo that is not cloned yet puts two steps in front, one pair per repo
/// (`BootstrapPlanner`):
/// clone it, then make the session's worktree. They are named by the repo's slug, so a session in two uncloned repos
/// has two of each.
public enum ToolchainStepID: Hashable, Sendable, Codable {
    case trust, tools, packages
    /// Clone `org/name` where the session's repos live.
    case clone(String)
    /// Make the session's worktree in `org/name`, once it is there.
    case worktree(String)

    /// A stable name for logs and tests: `trust`, `clone:acme/widgets`.
    public var rawValue: String {
        switch self {
        case .trust: "trust"
        case .tools: "tools"
        case .packages: "packages"
        case let .clone(slug): "clone:\(slug)"
        case let .worktree(slug): "worktree:\(slug)"
        }
    }

    /// The steps of a session's own setup: what the toolchain runner and its Retry deal with.
    public var isSetup: Bool {
        switch self {
        case .trust, .tools, .packages: true
        case .clone, .worktree: false
        }
    }
}

/// Why a step did not pass: the command, how it ended, and the end of its output (shown behind Show output only).
public struct ToolchainFailure: Hashable, Sendable {
    public var command: String
    /// Nil when the command never ran to an exit: not found, or it timed out.
    public var status: Int32?
    public var reason: String
    public var output: String

    public enum Kind: Equatable, Sendable {
        case offline, notFound, permission, auth, diskFull, other
    }

    /// What went wrong, read from the output: a failed install with no network says so instead of dumping paths.
    public var kind: Kind {
        let text = (output + " " + reason).lowercased()
        func has(_ needles: [String]) -> Bool { needles.contains { text.contains($0) } }
        if has([
            "nodename nor servname", "could not resolve host", "network is unreachable", "eai_again", "enotfound",
            "no such host", "temporary failure in name resolution", "nu1301", "unable to get repository signature",
            "internet connection appears to be offline", "network connection was lost", "econnreset", "etimedout",
            "failed to connect", "connection refused", "timed out",
        ]) { return .offline }
        if has(["no space left on device", "enospc", "disk full"]) { return .diskFull }
        if has(["401 unauthorized", "403 forbidden", "authentication failed", "eauth", "e401", "bad credentials"]) {
            return .auth
        }
        if has(["permission denied", "eacces", "operation not permitted"]) { return .permission }
        if has(["command not found", "not found (set [tools]", "no such file or directory"]) { return .notFound }
        return .other
    }

    /// The first line of the output that says something: not a blank, a banner, a stack frame or a bare path.
    public var firstLine: String? {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let useful = lines.first { line in
            guard line.count > 6 else { return false }
            let lower = line.lowercased()
            if lower.hasPrefix("at ") || lower.hasPrefix("welcome to") || lower.hasPrefix("telemetry") { return false }
            if lower.hasPrefix("npm warn") || lower.hasPrefix("warn") { return false }
            return line.contains(" ")
        }
        guard let line = useful else { return nil }
        return line.count > 140 ? String(line.prefix(139)) + "…" : line
    }

    public init(command: String, status: Int32? = nil, reason: String, output: String = "") {
        self.command = command
        self.status = status
        self.reason = reason
        self.output = output
    }
}

public enum ToolchainState: Hashable, Sendable {
    case pending
    case running
    /// Done; the detail is a short fact (`6 of 6`).
    case done(String?)
    /// Left out, with the reason (`mise is not installed`, `left untrusted`).
    case skipped(String)
    case failed(ToolchainFailure)

    public var isFinished: Bool {
        switch self {
        case .pending, .running: false
        case .done, .skipped, .failed: true
        }
    }

    public var isFailed: Bool { if case .failed = self { true } else { false } }
}

/// One line of the getting-ready card, and of the repo's Toolchain page.
public struct ToolchainStep: Hashable, Sendable, Identifiable {
    public var id: ToolchainStepID
    /// What runs, in order, for the card's Show output (`mise install`, `pnpm install`).
    public var commands: [String]
    public var state: ToolchainState = .pending
    /// What the step works on, for its title: the folder a clone goes into (`~/Projects`), the branch a worktree is on.
    public var target = ""
    /// How far a running step is (0...1), when it can say: a clone reports git's own progress.
    public var progress: Double?
    /// What the step has printed so far, kept short, for Show output while it runs and after it passed.
    public var log = ""

    public init(
        _ id: ToolchainStepID, commands: [String] = [], state: ToolchainState = .pending, target: String = ""
    ) {
        self.id = id
        self.commands = commands
        self.state = state
        self.target = target
    }

    /// The card's line for the step as it stands: a failure says what went wrong in plain words.
    public var title: String {
        switch id {
        case let .clone(slug): return cloneTitle(slug)
        case let .worktree(slug): return worktreeTitle(slug)
        default: break
        }
        // Held back for work from an external contributor: what it is, and the row says why it did not run.
        if case let .skipped(why) = state, why == ToolchainPlan.externalWhy {
            switch id {
            case .trust: return "Trust the config"
            case .tools: return "Install tools"
            default: return "Install packages"
            }
        }
        if case let .failed(failure) = state {
            let what = id == .packages ? "Packages" : id == .tools ? "Tools" : "The config"
            switch failure.kind {
            case .offline: return id == .trust ? "No internet connection" : "No internet connection. \(what) need the network."
            case .notFound: return "\(failure.command.split(separator: " ").first.map(String.init) ?? "A command") was not found"
            case .permission: return "Permission denied: \(failure.command)"
            case .auth: return "\(what) need a login: the registry refused it"
            case .diskFull: return "The disk is full"
            case .other: break
            }
        }
        return switch (id, state) {
        case (.trust, .pending): "Trust the config"
        case (.trust, .running): "Trusting the config"
        case (.trust, .done): "Config trusted"
        case (.trust, .skipped): "Config left untrusted"
        case (.trust, .failed): "Config was not trusted"
        case (.tools, .pending): "Install tools"
        case (.tools, .running): "Installing tools"
        case (.tools, .done): "Tools installed"
        case (.tools, .skipped): "Tools not installed"
        case (.tools, .failed): "Tools did not install"
        case (.packages, .pending): "Install packages"
        case (.packages, .running): "Installing packages"
        case (.packages, .done): "Packages installed"
        case (.packages, .skipped): "Packages not installed"
        case (.packages, .failed): "Packages did not install"
        default: "Step"
        }
    }

    /// `Clone elastic/kibana into ~/Projects`: the same line in every state but its verb, and a failure says why.
    private func cloneTitle(_ slug: String) -> String {
        let into = target.isEmpty ? "" : " into \(target)"
        switch state {
        case .pending: return "Clone \(slug)\(into)"
        case .running: return "Cloning \(slug)\(into)"
        case .done: return "Cloned \(slug)\(into)"
        case .skipped: return "Clone of \(slug) left out"
        case let .failed(failure): return "Clone failed: \(failure.reason)"
        }
    }

    /// `Create worktree fix-links` (the target names the repo too in a session that has more than one).
    private func worktreeTitle(_: String) -> String {
        let name = target.isEmpty ? "worktree" : "worktree \(target)"
        switch state {
        case .pending: return "Create \(name)"
        case .running: return "Creating \(name)"
        case .done: return target.isEmpty ? "Worktree created" : "Worktree \(target) created"
        case .skipped: return "Worktree not created"
        case .failed: return "Worktree was not created"
        }
    }
}

/// What heed knows about one repo's toolchain from earlier: kept beside the other app data, by main checkout path.
public struct ToolchainRecord: Hashable, Sendable, Codable {
    public var miseTrustedAt: Date?
    public var claudeTrustedAt: Date?
    public var toolsInstalledAt: Date?
    /// Tools installed and tools the config names, when the install ended (`6 of 6`).
    public var toolsInstalled: Int?
    public var toolsTotal: Int?
    /// What the mise config declared when trust was last answered (`ToolchainPlan.fingerprint`). A different one asks
    /// again, and only then does a declined answer stop being remembered.
    public var trustFingerprint: String?
    /// Trust was offered and left: not asked again until the fingerprint changes.
    public var trustDeclined = false

    public init() {}
}

public struct ToolchainStore: Codable, Sendable, Equatable {
    public var records: [String: ToolchainRecord] = [:]

    public init() {}

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Heed/toolchain.json")
    }

    public static func load(from url: URL = defaultURL) -> ToolchainStore {
        guard let data = try? Data(contentsOf: url) else { return ToolchainStore() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(ToolchainStore.self, from: data)) ?? ToolchainStore()
    }

    public func save(to url: URL = defaultURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        if let data = try? encoder.encode(self) { try? data.write(to: url, options: .atomic) }
    }

    public subscript(path: String) -> ToolchainRecord {
        get { records[path] ?? ToolchainRecord() }
        set { records[path] = newValue }
    }
}

/// The three switches of the Add repo dialog, and what the first-run card's trust step answers: all on by default.
public struct ToolchainSwitches: Hashable, Sendable {
    /// Claude Code's folder trust for the main checkout.
    public var claude = true
    /// mise's trust for the repo's config.
    public var mise = true
    /// The first `mise install`, in the main checkout.
    public var tools = true

    public init(claude: Bool = true, mise: Bool = true, tools: Bool = true) {
        self.claude = claude
        self.mise = mise
        self.tools = tools
    }
}

/// What the repo's checkout holds, as the facts the planner works from. Read once (IO), decided as a pure function.
public struct ToolchainFacts: Hashable, Sendable {
    /// A mise config is in the main checkout.
    public var hasMise = false
    /// The config sets `[env]` or `[hooks]`: what trust turns on.
    public var miseNeedsTrust = false
    /// mise says the config is not trusted (nil: not asked, as when mise is not installed).
    public var miseUntrusted = false
    /// The agent is Claude Code and its folder trust for the main checkout is not set.
    public var claudeUntrusted = false
    /// The commands for each new worktree.
    public var packages: [String] = []
    /// The packages come from the repo's own `setup` list, not from detection, so the per-worktree switch does not
    /// turn them off: they are commands the owner wrote.
    public var packagesAreConfigured = false
    /// The mise config's tools, for the card's `6 of 6` and the page's `6 tools`.
    public var toolCount = 0
    /// What the config declares that trust turns on, in one string: changes when it does.
    public var fingerprint = ""

    public init() {}
}

/// What a new worktree's first run will do, decided from the facts, the repo's record and the settings.
public struct ToolchainPlan: Equatable, Sendable {
    public var steps: [ToolchainStep]
    /// What trusting turns on, for the card's Show what they do.
    public var preview = TrustPreview()
    /// Trust is not answered yet: the card asks (the fallback for repos that did not come through Add repo).
    public var asksTrust = false
    /// Which trust the step grants when it is answered yes.
    public var claude = false
    public var mise = false
    /// What the mise config declared when this plan was made: kept with the answer to trust.
    public var fingerprint = ""
    /// The work the session was started from is an external contributor's (`BrowseOrigin`): every setup step is
    /// skipped (`heldBack(by:)`), and Run anyway puts them back (`released()`).
    public var external: ExternalWork?
    /// What the held-back steps would have run, as pending steps: the plan Run anyway runs.
    public var heldSteps: [ToolchainStep] = []

    /// The reason each held-back step gives (the card says `Skipped: from an external contributor`).
    public static let externalWhy = "from an external contributor"

    public var isEmpty: Bool { steps.isEmpty }

    /// This plan for work from an external contributor: trust, tools, packages and the repo's own setup commands are
    /// all `skipped`, nothing is asked, and what they would have run is kept for Run anyway. Pure; the clone and
    /// worktree steps of a session on a repo that is not cloned yet are untouched.
    public func heldBack(by work: ExternalWork) -> ToolchainPlan {
        var held = self
        held.external = work
        held.heldSteps = steps.filter(\.id.isSetup).map { ToolchainStep($0.id, commands: $0.commands) }
        held.asksTrust = false
        for index in held.steps.indices where held.steps[index].id.isSetup {
            held.steps[index].state = .skipped(Self.externalWhy)
        }
        return held
    }

    /// The plan Run anyway runs: the steps as they would have run, pending, with nothing held back and no question.
    public func released() -> ToolchainPlan {
        var plan = self
        plan.external = nil
        plan.asksTrust = false
        plan.steps = steps.filter { !$0.id.isSetup } + heldSteps
        plan.heldSteps = []
        return plan
    }

    public init(steps: [ToolchainStep] = []) { self.steps = steps }

    /// `offerTrust` is `[worktrees] offer_trust`; `install` is `install_per_worktree`; `record` what is kept for the
    /// repo; `switches` what Add repo answered (nil: nothing answered, so the card asks).
    public static func make(
        facts: ToolchainFacts, record: ToolchainRecord, offerTrust: Bool, install: Bool, switches: ToolchainSwitches?,
        external: ExternalWork? = nil
    ) -> ToolchainPlan {
        let plan = make(facts: facts, record: record, offerTrust: offerTrust, install: install, switches: switches)
        return external.map(plan.heldBack(by:)) ?? plan
    }

    /// The strip over a session that came back (a reopen, a worktree made again). A session of your own work gets none,
    /// as before: its agent resumes where it was. One that started from an external contributor's work gets the same
    /// held-back plan its first start showed, so Run anyway… is there to choose; nil when there is nothing to hold.
    public static func reopened(
        facts: ToolchainFacts, record: ToolchainRecord, offerTrust: Bool, install: Bool, origin: SessionOrigin?
    ) -> ToolchainPlan? {
        guard let origin else { return nil }
        let plan = make(
            facts: facts, record: record, offerTrust: offerTrust, install: install, switches: nil,
            external: origin.work
        )
        return plan.isEmpty ? nil : plan
    }

    private static func make(
        facts: ToolchainFacts, record: ToolchainRecord, offerTrust: Bool, install: Bool, switches: ToolchainSwitches?
    ) -> ToolchainPlan {
        var plan = ToolchainPlan()
        plan.fingerprint = facts.fingerprint
        let wantsClaude = facts.claudeUntrusted
        let wantsMise = facts.hasMise && facts.miseNeedsTrust && facts.miseUntrusted
        let askedBefore = record.trustDeclined && record.trustFingerprint == facts.fingerprint
        if offerTrust, wantsClaude || wantsMise, !askedBefore {
            if let switches {
                plan.claude = wantsClaude && switches.claude
                plan.mise = wantsMise && switches.mise
                if plan.claude || plan.mise {
                    plan.steps.append(ToolchainStep(.trust, commands: trustCommands(plan.claude, plan.mise)))
                }
            } else {
                plan.claude = wantsClaude
                plan.mise = wantsMise
                plan.asksTrust = true
                plan.steps.append(ToolchainStep(.trust, commands: trustCommands(wantsClaude, wantsMise)))
            }
        }
        let wantsTools = facts.hasMise && (switches?.tools ?? true) && record.toolsInstalledAt == nil
        if wantsTools { plan.steps.append(ToolchainStep(.tools, commands: ["mise install"])) }
        if !facts.packages.isEmpty, install || facts.packagesAreConfigured {
            plan.steps.append(ToolchainStep(.packages, commands: facts.packages))
        }
        return plan
    }

    /// What the card says trusting turns on, in a sentence or two: `Its mise.toml sets 3 variables and runs 1 hook
    /// after install.` Counts, never the values; the lines behind Show what they do name each one.
    public var trustSentence: String {
        var parts: [String] = []
        if mise {
            var does: [String] = []
            let variables = preview.miseEnv.count
            if variables > 0 { does.append("sets \(variables) variable\(variables == 1 ? "" : "s")") }
            let reads = preview.miseRuns.count
            if reads > 0 { does.append("reads or runs \(reads) more thing\(reads == 1 ? "" : "s")") }
            let hooks = preview.miseHooks.count
            if hooks > 0 { does.append("runs \(hooks) hook\(hooks == 1 ? "" : "s")") }
            parts
                .append("Its mise config " +
                    (does.isEmpty ? "is not trusted yet." : does.joined(separator: " and ") + "."))
        }
        if claude {
            let hooks = preview.claudeCommands.count
            let servers = preview.claudeServers.count
            var does: [String] = []
            if hooks > 0 { does.append("run \(hooks) hook command\(hooks == 1 ? "" : "s")") }
            if servers > 0 { does.append("start \(servers) MCP server\(servers == 1 ? "" : "s")") }
            parts.append(
                does.isEmpty ? "Claude Code asks about this folder in every new worktree; trusting it once skips that."
                    : "Trusting the folder lets Claude Code " + does.joined(separator: " and ") + " from the repo's settings."
            )
        }
        return parts.joined(separator: " ")
    }

    /// Every line behind Show what they do.
    public var trustLines: [String] {
        (claude ? preview.claudeLines : []) + (mise ? preview.miseLines : [])
            + (preview.unreadableLine.map { [$0] } ?? [])
    }

    static func trustCommands(_ claude: Bool, _ mise: Bool) -> [String] {
        (claude ? ["trust the folder for Claude Code"] : []) + (mise ? ["mise trust"] : [])
    }

    /// Steps that never finished (still pending or running) become skipped: the run was cut short, and the agent is
    /// told they did not run.
    public mutating func abandon(_ why: String = "did not finish") {
        for index in steps.indices where !steps[index].state.isFinished {
            steps[index].state = .skipped(why)
        }
    }

    /// The step, for updating one as the run goes.
    public func step(_ id: ToolchainStepID) -> ToolchainStep? { steps.first { $0.id == id } }

    public mutating func set(_ id: ToolchainStepID, _ state: ToolchainState) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { return }
        steps[index].state = state
    }

    /// The steps that did not run to the end, and why, as one note for the agent. Nil when everything passed. It
    /// names commands heed ran and never carries their output.
    public var note: String? {
        if external != nil {
            let skipped = heldSteps.flatMap(\.commands).filter { !$0.hasPrefix("trust the folder") }
            let list = skipped.isEmpty ? "" : " Skipped: " + skipped.map { "`\($0)`" }.joined(separator: ", ") + "."
            return BrowseOrigin.noSetupNote.text + list
        }
        var lines: [String] = []
        for step in steps {
            switch step.state {
            case let .failed(failure):
                let how = failure.status.map { "exit \($0)" } ?? failure.reason
                lines.append("`\(failure.command)` failed (\(how))")
            case let .skipped(why) where step.id != .trust:
                lines.append("\(step.commands.map { "`\($0)`" }.joined(separator: ", ")) did not run (\(why))")
            case .skipped:
                lines.append("the repo's mise config was left untrusted, so its tools and environment are not loaded")
            default:
                break
            }
        }
        guard !lines.isEmpty else { return nil }
        return "Heed could not get this worktree ready: " + lines.joined(separator: "; ")
            + ". Say so if a missing tool or package gets in the way, instead of failing on it."
    }
}

/// How long the card waits before it offers Start now, and before it starts the agent by itself. Counted from the last
/// step to start or end, so a long install that is making progress between steps is not cut, and one that hangs is.
public enum ToolchainWait {
    public static let offerAfter: TimeInterval = 30
    public static let giveUpAfter: TimeInterval = 90

    public enum Stage: Equatable, Sendable {
        case quiet, offer, giveUp
    }

    public static func stage(sinceProgress seconds: TimeInterval) -> Stage {
        seconds >= giveUpAfter ? .giveUp : seconds >= offerAfter ? .offer : .quiet
    }
}

/// What happens when a first run ends, however it ended: the agent always starts. The decision is a pure function so
/// every outcome is checked: success, a failed step, a skipped one, a run cut short, a retry that passed.
public struct ToolchainFinish: Equatable, Sendable {
    /// The agent's pane is released. True in every outcome: nothing in the card can hold it back.
    public var startsAgent: Bool
    /// The card stays, as a strip over the running agent, because something did not pass or did not run.
    public var keepsCard: Bool
    /// Appended to the agent's prompt; nil when everything passed.
    public var note: String?

    public static func decide(plan: ToolchainPlan, cutShort: Bool) -> ToolchainFinish {
        let note = plan.note
        let unfinished = plan.steps.contains { $0.state.isFailed } || cutShort
        return ToolchainFinish(startsAgent: true, keepsCard: unfinished || note != nil, note: note)
    }
}
