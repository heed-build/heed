import Foundation

/// Reads what a checkout holds and what mise and Claude Code say of it. File and process IO: off the main actor.
public enum ToolchainReader {
    /// The facts for the main checkout at `root`, for an agent named `agent`. Local checkouts only.
    public static func facts(
        root: String, repo: Repo, agent: String?, rules: SetupRules, files: [String]? = nil
    ) async -> ToolchainFacts {
        var facts = ToolchainFacts()
        let listed: [String] = if let files { files } else { await SetupDetection.files(at: root) }
        let present = Set(listed)
        let configs = SetupDetection.miseFiles.filter(present.contains)
        facts.hasMise = !configs.isEmpty
        if facts.hasMise {
            let preview = TrustPreview.read(root: root, claude: false, mise: true)
            let text = configs.compactMap { try? String(contentsOfFile: "\(root)/\($0)", encoding: .utf8) }
            facts.miseNeedsTrust = !preview.miseEnv.isEmpty || !preview.miseRuns.isEmpty
                || !preview.miseHooks.isEmpty || text.contains { MiseTrust.setsEnvironment($0) }
            facts.fingerprint = fingerprint(preview)
            facts.toolCount = text.reduce(0) { $0 + toolCount(inConfig: $1) }
            facts.miseUntrusted = await MiseCLI.trustState(root) == .untrusted
        }
        if agent == "claude" { facts.claudeUntrusted = !ClaudeTrust.isTrusted(root) && root != NSHomeDirectory() }
        if let configured = rules.commands(for: repo) {
            facts.packages = configured
            facts.packagesAreConfigured = true
        } else {
            facts.packages = SetupDetection.packages(files: listed).commands
        }
        return facts
    }

    /// What the config declares that trust turns on, as one line that changes when that does.
    static func fingerprint(_ preview: TrustPreview) -> String {
        [preview.miseEnv, preview.miseRuns, preview.miseHooks].map { $0.joined(separator: ",") }.joined(separator: "|")
    }

    /// The keys of a mise config's `[tools]` table.
    static func toolCount(inConfig toml: String) -> Int {
        guard let document = try? TOMLDocument(toml), let tools = document.root["tools"]?.table else { return 0 }
        return tools.keys.count
    }
}

/// One thing heed found in the checkout, as the Toolchain page lists it.
public struct ToolchainFound: Hashable, Sendable, Identifiable {
    public enum Badge: Hashable, Sendable {
        case trusted, untrusted
    }

    public var id: String { name }
    public var name: String
    public var detail: String
    public var badge: Badge?

    public init(name: String, detail: String, badge: Badge? = nil) {
        self.name = name
        self.detail = detail
        self.badge = badge
    }
}

/// A repo's Toolchain page: what heed found, the steps that get a worktree ready with their state, and the setting that
/// turns the per-worktree one off.
public struct ToolchainPage: Hashable, Sendable {
    public struct Row: Hashable, Sendable, Identifiable {
        public var id: ToolchainStepID
        public var title: String
        public var detail: String
        /// What stands at the right: `done Nov 3`, `6 of 6`; nil for the switch row.
        public var trailing: String?
        public var done: Bool
        /// The switch row: the per-worktree install.
        public var isSwitch: Bool
    }

    public var found: [ToolchainFound] = []
    public var rows: [Row] = []

    public init() {}

    /// The page from the checkout's files and the facts, the record and the settings. A pure function.
    public static func make(
        files: [String], facts: ToolchainFacts, record: ToolchainRecord, install: Bool, now _: Date = Date(),
        mise: MiseCLI.TrustState = .unknown
    ) -> ToolchainPage {
        var page = ToolchainPage()
        let present = Set(files)
        if let config = SetupDetection.miseFiles.first(where: present.contains) {
            let tools = facts.toolCount == 1 ? "1 tool" : "\(facts.toolCount) tools"
            let badge: ToolchainFound.Badge? = switch mise {
            case .trusted: .trusted
            case .untrusted: .untrusted
            case .unknown: nil
            }
            page.found.append(ToolchainFound(name: "mise", detail: "\(config) · \(tools)", badge: badge))
        }
        for (file, command) in SetupDetection.lockfiles where present.contains(file) {
            let name = String(command.split(separator: " ")[0])
            guard !page.found.contains(where: { $0.name == name }) else { continue }
            let covers = name == "pnpm" || name == "npm" || name == "yarn" || name == "bun"
            page.found.append(ToolchainFound(
                name: name, detail: covers ? "\(file) · one install covers the workspace" : file
            ))
        }
        if let solution = files.sorted().first(where: {
            !$0.contains("/") && ($0.hasSuffix(".sln") || $0.hasSuffix(".slnx") || $0.hasSuffix(".csproj"))
        }) {
            page.found.append(ToolchainFound(name: "dotnet", detail: solution))
        }
        if present.contains("Cargo.toml") { page.found.append(ToolchainFound(name: "cargo", detail: "Cargo.toml")) }
        if present.contains("go.mod") { page.found.append(ToolchainFound(name: "go", detail: "go.mod")) }

        let day = DateFormatter()
        day.dateFormat = "MMM d"
        if facts.hasMise {
            if facts.miseNeedsTrust || record.miseTrustedAt != nil {
                let when = record.miseTrustedAt.map { "done \(day.string(from: $0))" }
                    ?? (mise == .trusted ? "trusted" : nil)
                page.rows.append(Row(
                    id: .trust, title: "Trust the config once, in the main checkout",
                    detail: "New worktrees at the same path are covered", trailing: when,
                    done: mise == .trusted || record.miseTrustedAt != nil, isSwitch: false
                ))
            }
            let counts: String? = if let installed = record.toolsInstalled, let total = record.toolsTotal {
                "\(installed) of \(total)"
            } else {
                nil
            }
            page.rows.append(Row(
                id: .tools, title: "Install tools once, in the main checkout",
                detail: "mise install · tools are shared by every worktree", trailing: counts,
                done: record.toolsInstalledAt != nil, isSwitch: false
            ))
        }
        if !facts.packages.isEmpty {
            page.rows.append(Row(
                id: .packages, title: "Install packages in each worktree",
                detail: facts.packages.joined(separator: " · ") + " · dependencies are not shared", trailing: nil,
                done: false, isSwitch: !facts.packagesAreConfigured
            ))
            _ = install
        }
        return page
    }
}
