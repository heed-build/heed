import Foundation

/// Which Browse runs start in the OS sandbox (`OSSandbox`), and what starts one: the profile written to a private
/// file, the loopback proxy the profile's one network door opens onto, the environment that points the agent at both.
/// The app and the live tests call the same `prepare`, so what the live suite proves is what the app does.
///
/// `[browse] sandbox` says which runs. A run that needs the sandbox and cannot get it does not start: the failure card
/// says why (`Unavailable`), and nothing here ever falls back to an unsandboxed start for it.
///
/// | `sandbox =`                  | Chat | a run on an external contributor's item | trusted Review | trusted Fix,
/// Implement |
/// |------------------------------|------|------------------------------------------|----------------|------------------------|
/// | `on`                         | yes  | yes                                      | yes            | yes             
///       |
/// | `chat-and-external` (default)| yes  | yes                                      | no             | no              
///       |
/// | `off`                        | no   | yes                                      | no             | no              
///       |
///
/// `off` is the escape hatch for a Mac where `sandbox-exec` does not work, and it is unsafe: a Chat then has the whole
/// file system, `HOME` and the network (what `BrowsePolicy` cannot see). It never reaches a run on an external
/// contributor's item, which is Chat-only because nothing it carries is to be trusted.
public enum BrowseSandbox {
    public enum Setting: String, CaseIterable, Equatable, Sendable {
        case on
        case chatAndExternal = "chat-and-external"
        case off

        public static let standard = Setting.chatAndExternal

        public init?(_ text: String) { self.init(rawValue: text.lowercased()) }
    }

    /// Whether a run is held to the sandbox. `verb` is the verb the run really has (`BrowseRun.effectiveVerb`);
    /// `external` is that its item is not trusted (`BrowseRun.mode`).
    public static func required(_ setting: Setting, verb: BrowseVerb, external: Bool) -> Bool {
        if external { return true }
        switch setting {
        case .on: return true
        case .chatAndExternal: return verb == .chat
        case .off: return false
        }
    }

    /// What the run may change under the sandbox.
    public static func access(verb: BrowseVerb, trusted: Bool) -> OSSandbox.Access {
        guard trusted else { return .readOnly }
        switch verb {
        case .chat: return .readOnly
        case .review: return .build
        case .fix, .implement: return .write
        }
    }

    /// The agents the sandbox knows the files of. Another agent keeps its login and config elsewhere, so a run it
    /// would need the sandbox for is refused to start, not started with a profile that would not let it work.
    public static func supports(agent: String) -> Bool { agent == "claude" }

    /// What the proxy lets a run reach.
    public static func hosts(for access: OSSandbox.Access, environment: [String: String]) -> [String] {
        var hosts = ["api.anthropic.com", "platform.claude.com", "console.anthropic.com"]
        if let base = environment["ANTHROPIC_BASE_URL"], let url = URL(string: base), let host = url.host {
            hosts.append("\(host):\(url.port ?? (url.scheme == "http" ? 80 : 443))")
        }
        if access != .readOnly {
            hosts += [
                "github.com", "api.github.com", "codeload.github.com", "objects.githubusercontent.com",
                "raw.githubusercontent.com", "uploads.github.com", "github.com:22", "ssh.github.com:443",
            ]
            hosts += RunSandbox.packageHosts
        }
        return hosts
    }

    /// Why a run that needs the sandbox cannot have it. Shown on the failure card as is.
    public struct Unavailable: Error, CustomStringConvertible, Equatable, Sendable {
        public var why: String
        public init(_ why: String) { self.why = why }
        public var description: String { "the sandbox could not start: \(why)" }
    }

    /// A prepared sandbox: what to start the agent with, and what to clean up when it ends.
    public final class Launch: @unchecked Sendable {
        /// `/usr/bin/sandbox-exec`.
        public let executable: String
        /// `-f <profile> -- <agent> <its arguments>`.
        public let arguments: [String]
        public let environment: [String: String]
        public let access: OSSandbox.Access
        public let proxy: EgressProxy
        public let profilePath: String
        public let runDir: String
        /// The worktree as the sandbox knows it (no links in it): the folder to start the agent in and name to it.
        public let worktree: String
        private let directory: String
        private let lock = NSLock()
        private var done = false

        init(
            executable: String, arguments: [String], environment: [String: String], access: OSSandbox.Access,
            proxy: EgressProxy, profilePath: String, runDir: String, worktree: String, directory: String
        ) {
            self.worktree = worktree
            self.executable = executable
            self.arguments = arguments
            self.environment = environment
            self.access = access
            self.proxy = proxy
            self.profilePath = profilePath
            self.runDir = runDir
            self.directory = directory
        }

        /// Stops the proxy and deletes the profile. Safe to call twice.
        public func finish() {
            let first = lock.withLock { () -> Bool in
                defer { done = true }
                return !done
            }
            guard first else { return }
            proxy.stop()
            try? FileManager.default.removeItem(atPath: directory)
        }

        /// What the run's header says.
        public var summary: String { OSSandbox.summary(access) }
    }

    public static let sandboxExec = "/usr/bin/sandbox-exec"

    // MARK: Preparing

    /// What `prepare` needs to know about the run.
    public struct Run: Sendable {
        public var id: String
        public var agent: String
        /// The adapter's executable and arguments as heed would have started them.
        public var executable: String
        public var arguments: [String]
        public var worktree: String
        public var branch: String
        /// The verb the run really has and whether its item's author is trusted.
        public var verb: BrowseVerb
        public var trusted: Bool
        /// The environment `BrowseRunEnvironment.make` made, `PATH` included.
        public var environment: [String: String]
        /// The folder `RunFolder.prepare` made for the run (the sandbox's temp folder).
        public var folder: String

        public init(
            id: String, agent: String, executable: String, arguments: [String], worktree: String, branch: String,
            verb: BrowseVerb, trusted: Bool, environment: [String: String], folder: String
        ) {
            self.id = id
            self.agent = agent
            self.executable = executable
            self.arguments = arguments
            self.worktree = worktree
            self.branch = branch
            self.verb = verb
            self.trusted = trusted
            self.environment = environment
            self.folder = folder
        }
    }

    public static func prepare(_ run: Run, home: String = NSHomeDirectory()) async throws -> Launch {
        guard FileManager.default.isExecutableFile(atPath: sandboxExec) else {
            throw Unavailable("\(sandboxExec) is not on this Mac (macOS removed it, or this is not macOS)")
        }
        guard supports(agent: run.agent) else {
            throw Unavailable(
                "heed can sandbox claude only, and this run uses \(run.agent): set [browse] agent = \"claude\""
            )
        }
        let name = URL(fileURLWithPath: run.executable).lastPathComponent
        guard !["npx", "bunx", "pnpx", "uvx", "pnpm", "yarn"].contains(name) else {
            throw Unavailable(
                "the adapter is started with \(name), which downloads and writes where a sandbox cannot let it: "
                    + "install it once (npm install -g @agentclientprotocol/claude-agent-acp)"
            )
        }
        let access = access(verb: run.verb, trusted: run.trusted)
        let home = realPath(home)
        let worktree = realPath(run.worktree)
        let runDir = realPath(run.folder)
        let tmp = runDir + "/tmp"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)

        // Where the agent lives, and what it may run: its own install, its runtime, and the tools on PATH.
        let pathDirs = (run.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let layout = Layout.find(executable: run.executable, pathDirs: pathDirs, access: access, home: home)

        // Git: the common folder and the worktree's own admin folder.
        var common: String?
        var admin: String?
        if let result = try? await ProcessRunner.run(
            "git", ["-C", worktree, "rev-parse", "--path-format=absolute", "--git-common-dir", "--git-dir"],
            environment: ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "PATH": layout.path],
            caller: "browse.sandbox"
        ), result.succeeded {
            let lines = result.stdout.split(separator: "\n").map(String.init)
            if lines.count >= 2 { common = realPath(lines[0]); admin = realPath(lines[1]) }
        }
        if access != .readOnly, common == nil || admin == nil {
            throw Unavailable("heed could not read where the worktree's git folder is")
        }

        let signing = access == .write ? await signing(run, worktree: worktree, home: home) : nil
        let developer = developerDir()
        var request = OSSandbox.Request(
            access: access, worktree: worktree, gitCommonDir: common, gitAdminDir: admin,
            branches: access == .write ? [run.branch] : [], home: home, runDir: runDir,
            installRoots: layout.installRoots, toolDirs: layout.toolDirs, developerDir: developer,
            cacheDirs: access == .readOnly ? [] : cacheDirs(home: home), proxyPort: 1, signing: signing,
            userGitConfig: access == .write
        )
        if access != .readOnly, !BrowseRunEnvironment.emptyGitHubLogin(trusted: run.trusted, verb: run.verb) {
            request.ghConfig = home + "/.config/gh"
        }

        // The proxy first, so the profile names its port.
        let proxy: EgressProxy
        do {
            proxy = try await EgressProxy.start(allow: .init(hosts(for: access, environment: run.environment)))
        } catch {
            throw Unavailable("heed could not start the proxy the run's network goes through: \(error)")
        }
        request.proxyPort = proxy.port
        let text: String
        do { text = try OSSandbox.profile(for: request) } catch {
            proxy.stop()
            throw Unavailable("\(error)")
        }
        // Written to a folder of its own that the run cannot reach, private to this user.
        sweepStale()
        let directory = realPath(NSTemporaryDirectory()) + "/heed-sandbox-\(run.id)"
        let profilePath = directory + "/profile.sb"
        do {
            try? FileManager.default.removeItem(atPath: directory)
            try FileManager.default.createDirectory(
                atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
            try Data(text.utf8).write(to: URL(fileURLWithPath: profilePath), options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: profilePath)
        } catch {
            proxy.stop()
            throw Unavailable("heed could not write the profile: \(error)")
        }
        // Proof it is accepted, with a program that does nothing, before the agent is trusted to it.
        let probe = try? await ProcessRunner.run(
            sandboxExec, ["-f", profilePath, "/usr/bin/true"], timeout: .seconds(10), caller: "browse.sandbox"
        )
        guard probe?.succeeded == true else {
            proxy.stop()
            try? FileManager.default.removeItem(atPath: directory)
            let detail = probe.map { $0.stderr.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            throw Unavailable("macOS did not accept the profile\(detail.isEmpty ? "" : ": \(detail.prefix(200))")")
        }

        var environment = run.environment
        environment["PATH"] = layout.path
        environment.merge(
            sandboxEnvironment(
                access: access, port: proxy.port, runDir: runDir, developer: developer, home: home,
                signing: signing
            )
        ) { _, new in new }
        return Launch(
            executable: sandboxExec, arguments: ["-f", profilePath, "--", run.executable] + run.arguments,
            environment: environment, access: access, proxy: proxy, profilePath: profilePath, runDir: runDir,
            worktree: worktree, directory: directory
        )
    }

    /// A crash leaves a run's profile folder behind: one over a day old is removed.
    static func sweepStale(now: Date = Date()) {
        let root = realPath(NSTemporaryDirectory())
        let files = FileManager.default
        for name in (try? files.contentsOfDirectory(atPath: root)) ?? [] where name.hasPrefix("heed-sandbox-") {
            let path = root + "/" + name
            let modified = (try? files.attributesOfItem(atPath: path))?[.modificationDate] as? Date
            if let modified, now.timeIntervalSince(modified) > 86400 { try? files.removeItem(atPath: path) }
        }
    }

    /// The variables that point the run at its proxy, its temp folder and the tools the profile lets it use.
    static func sandboxEnvironment(
        access: OSSandbox.Access, port: Int, runDir: String, developer: String?, home _: String,
        signing _: OSSandbox.Signing?
    ) -> [String: String] {
        let proxy = "http://127.0.0.1:\(port)"
        var out: [String: String] = [
            "HTTPS_PROXY": proxy, "https_proxy": proxy, "HTTP_PROXY": proxy, "http_proxy": proxy,
            "ALL_PROXY": proxy, "all_proxy": proxy, "NO_PROXY": "", "no_proxy": "",
            "TMPDIR": runDir + "/tmp", "CLAUDE_CODE_TMPDIR": runDir + "/tmp",
        ]
        if let developer { out["DEVELOPER_DIR"] = developer }
        if access != .write {
            // Reads do not need the user's git config, and a read must not try to refresh the index.
            out["GIT_CONFIG_GLOBAL"] = "/dev/null"
            out["GIT_CONFIG_NOSYSTEM"] = "1"
            out["GIT_OPTIONAL_LOCKS"] = "0"
        } else {
            // ssh reaches GitHub through the proxy, as the profile has no other way out.
            out["GIT_SSH_COMMAND"] = "/usr/bin/ssh -o ProxyCommand='/usr/bin/nc -X connect -x 127.0.0.1:\(port) %h %p'"
        }
        return out
    }

    // MARK: Where things are

    /// The folders of a run: what it reads and runs, and the `PATH` it gets.
    struct Layout {
        var installRoots: [String]
        var toolDirs: [String]
        var path: String

        static func find(executable: String, pathDirs: [String], access: OSSandbox.Access, home _: String) -> Layout {
            let fileManager = FileManager.default
            var roots: [String] = []
            // The adapter: its package folder (the folder above `node_modules`), or its own folder.
            let real = realPath(executable)
            var url = URL(fileURLWithPath: real)
            var package: String?
            while url.path != "/" {
                if url.lastPathComponent == "node_modules" { package = url.deletingLastPathComponent().path; break }
                url.deleteLastPathComponent()
            }
            roots.append(package ?? URL(fileURLWithPath: real).deletingLastPathComponent().path)
            // The runtime its shebang finds on PATH: `node`.
            var nodeDirs: [String] = []
            for dir in pathDirs where fileManager.isExecutableFile(atPath: dir + "/node") {
                let resolved = realPath(dir + "/node")
                let bin = URL(fileURLWithPath: resolved).deletingLastPathComponent()
                roots.append(bin.lastPathComponent == "bin" ? bin.deletingLastPathComponent().path : bin.path)
                nodeDirs.append(realPath(dir))
                break
            }
            let system = ["/usr/bin", "/bin", "/usr/sbin", "/sbin", "/opt/homebrew/bin", "/usr/local/bin"]
            // Homebrew's tools are links into its Cellar: the places they resolve to, not its `etc` or `var` (a
            // database's data lives there).
            for prefix in ["/opt/homebrew", "/usr/local"] where fileManager.fileExists(atPath: prefix + "/Cellar") {
                roots += ["bin", "sbin", "Cellar", "opt", "lib", "share", "include", "Frameworks"]
                    .map { prefix + "/" + $0 }.filter { fileManager.fileExists(atPath: $0) }
            }
            var tools = nodeDirs + system
            if access != .readOnly { tools += pathDirs }
            tools = tools.filter { fileManager.fileExists(atPath: $0) }.map(realPath)
            var seen: Set<String> = []
            tools = tools.filter { seen.insert($0).inserted }
            // git before its shim (`/usr/bin/git` asks xcode-select, which a sandbox cannot let it do): the real one.
            var path = tools
            if let developer = developerDir(), fileManager.fileExists(atPath: developer + "/usr/bin/git") {
                path.insert(developer + "/usr/bin", at: 0)
                tools.append(developer + "/usr/bin")
            }
            return Layout(installRoots: roots, toolDirs: tools, path: path.joined(separator: ":"))
        }
    }

    /// `xcode-select -p`, from its default places (a sandbox cannot ask the tool).
    static func developerDir() -> String? {
        if let set = ProcessInfo.processInfo.environment["DEVELOPER_DIR"], FileManager.default.fileExists(atPath: set) {
            return realPath(set)
        }
        let known = ["/Applications/Xcode.app/Contents/Developer", "/Library/Developer/CommandLineTools"]
        return known.first { FileManager.default.fileExists(atPath: $0 + "/usr/bin/git") }
    }

    static func cacheDirs(home: String) -> [String] {
        [
            ".nuget",
            ".dotnet",
            ".npm",
            ".yarn",
            ".pnpm-store",
            ".bun",
            ".cache",
            ".cargo",
            ".gradle",
            ".m2",
            "go",
            "Library/Caches",
        ]
        .map { home + "/" + $0 }
        .filter { FileManager.default.fileExists(atPath: $0) }
        .map(realPath)
    }

    /// What a commit's signing and a push over ssh read: the public signing key, `known_hosts`, the ssh config, the
    /// ssh agent's socket, gpg's home. Never a private key.
    static func signing(_ run: Run, worktree: String, home: String) async -> OSSandbox.Signing? {
        let environment = run.environment
        var files: [String] = []
        for name in ["known_hosts", "config"] where FileManager.default.fileExists(atPath: home + "/.ssh/" + name) {
            files.append(realPath(home + "/.ssh/" + name))
        }
        // The user's own git config, whatever the environment heed itself runs in says (a test process points git at
        // /dev/null).
        let userConfig = FileManager.default.fileExists(atPath: home + "/.gitconfig")
            ? ["GIT_CONFIG_GLOBAL": home + "/.gitconfig"] : [:]
        if let key = try? await ProcessRunner.run(
            "git", ["-C", worktree, "config", "--get", "user.signingkey"], environment: userConfig,
            caller: "browse.sandbox"
        ), key.succeeded {
            var path = key.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if path.hasPrefix("~/") { path = home + String(path.dropFirst(1)) }
            // A path to a key, never inline key text (`key::ssh-ed25519 …`): its public half, which git and
            // ssh-keygen read to find the key in the agent. The private half is not named.
            if path.hasPrefix("/") {
                let publicKey = path.hasSuffix(".pub") ? path : path + ".pub"
                if FileManager.default.fileExists(atPath: publicKey) { files.append(realPath(publicKey)) }
            }
        }
        let socket = environment["SSH_AUTH_SOCK"].flatMap { $0.isEmpty ? nil : realPath($0) }
        let gpg = environment["GNUPGHOME"].flatMap { $0.isEmpty ? nil : realPath($0) }
        return OSSandbox.Signing(agentSocket: socket, readableFiles: files, gpgHome: gpg)
    }

    /// `realpath(3)` of a path that need not exist: the longest existing part is resolved, the rest is kept.
    static func realPath(_ path: String) -> String {
        var existing = path
        var tail: [String] = []
        while !existing.isEmpty, existing != "/" {
            if let resolved = realpath(existing, nil) {
                defer { free(resolved) }
                let base = String(cString: resolved)
                return tail.isEmpty ? base : base + "/" + tail.reversed().joined(separator: "/")
            }
            tail.append(URL(fileURLWithPath: existing).lastPathComponent)
            existing = URL(fileURLWithPath: existing).deletingLastPathComponent().path
        }
        return path
    }
}

public extension OSSandbox {
    /// What a run's header says it is in: `read-only`, `can build`, `can commit`, as a few words.
    static func summary(_ access: Access) -> String {
        switch access {
        case .readOnly: "sandboxed: reads the worktree, writes nothing, reaches the model only"
        case .build: "sandboxed: builds in the worktree, no git writes, reaches the model, GitHub and registries"
        case .write: "sandboxed: writes the worktree and its own branch, reaches the model, GitHub and registries"
        }
    }
}
