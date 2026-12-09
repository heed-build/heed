import Foundation

/// The OS sandbox a Browse run's agent starts in: a deny-by-default macOS Seatbelt profile (`sandbox-exec`), generated
/// for one run from what heed knows about it, and nothing else. `BrowsePolicy` reads the text of what an agent asks to
/// run; this is what holds when the text lies, when the agent's own tools never ask, when a link in the tree points at
/// `~/.ssh`, or when `npm test` runs the repo's code. It is the layer the 2026-11-26 security review asked for
/// (`heed-plans/browse/audit/security.md`).
///
/// ## What a profile says
///
/// `(deny default)`, then only what the run needs:
/// - **Reads**: the system (`/usr`, `/bin`, `/System`, `/private/etc`), the run's worktree, the repository's git folder
///   (a worktree is a pointer into it), where the agent and its runtime are installed, the tool folders on its `PATH`,
///   and the agent's own login and config (`~/.claude`, `~/.claude.json`, the login keychain). Not `~/.ssh`, `~/.aws`,
///   `~/.config`, `~/.gnupg`, browsers, `~/Library`, other worktrees or the repository's own checkout.
/// - **Writes**: the run's own temp folder; for a run that builds (a trusted Review, Fix or Implement) the worktree
/// too,
///   and for one that commits (Fix, Implement) the objects of the git folder, the worktree's own admin folder and the
///   run's own branch, never hooks or config; the agent's own session files.
/// - **Network**: nothing but one loopback port, where heed's `EgressProxy` listens: it names the hosts a run may reach
///   (the model API; for a trusted run GitHub and the package registries). Seatbelt cannot filter by host name (checked
///   on macOS 26: "host must be * or localhost"), so the proxy is how a host list is enforced, and DNS is not reachable
///   at all (a name cannot be used to carry data out). A program that ignores `HTTPS_PROXY` gets a refusal, not a
///   route.
///
/// ## What it does not defend
///
/// - Everything the agent's own process needs, its children can use: the login keychain item of Claude Code, the files
///   under `~/.claude`, the model API. A command the policy lets through that reads `~/.claude.json` or asks the
///   keychain for the Claude login (`security find-generic-password`) gets them. Keep secrets out of those files.
/// - A host the proxy allows is reachable for anything: model API, and for trusted runs GitHub, whose API takes writes
///   (the run has the user's `gh` login only when trusted and writing).
/// - `sandbox-exec` is deprecated by Apple (still shipped and used by Chromium, Bazel and Nix as of macOS 26).
///
/// A profile is text built from a `Request` by a pure function (`profile(for:)`), so it is tested as text and, in the
/// tests that spawn `sandbox-exec`, as behaviour. Every path that goes into it is checked first (`Invalid`): a
/// string literal in a profile ends at a quote or a backslash, so a path holding one, or a control character, is
/// refused and the run does not start, rather than escaped.
public enum OSSandbox {
    /// What the run may change.
    public enum Access: String, Sendable, Equatable, CaseIterable {
        /// Chat, and every run on an external contributor's work: reads the worktree, writes only its own temp folder.
        case readOnly
        /// A trusted Review: builds and tests, so the worktree is writable; nothing in git is.
        case build
        /// A trusted Fix or Implement: the worktree, and git for its own branch; signs with the ssh agent.
        case write
    }

    /// How a signed commit reaches its key.
    public struct Signing: Equatable, Sendable {
        /// The ssh agent's socket (`SSH_AUTH_SOCK`), or nil.
        public var agentSocket: String?
        /// Files git and `ssh-keygen` read to sign and `ssh` reads to push: the public signing key, `known_hosts`, the
        /// ssh config. Never a private key.
        public var readableFiles: [String]
        /// gpg's home, when commits are signed with gpg (read and write: its agent socket lives there).
        public var gpgHome: String?

        public init(agentSocket: String? = nil, readableFiles: [String] = [], gpgHome: String? = nil) {
            self.agentSocket = agentSocket
            self.readableFiles = readableFiles
            self.gpgHome = gpgHome
        }
    }

    public struct Request: Equatable, Sendable {
        public var access: Access
        /// The run's worktree, resolved (no links in it).
        public var worktree: String
        /// The repository's git folder (`git rev-parse --git-common-dir`), resolved.
        public var gitCommonDir: String?
        /// The worktree's own admin folder (`<common>/worktrees/<name>`), resolved.
        public var gitAdminDir: String?
        /// The local branches the run may move: `heed/browse/issue-12-4f9c2e`.
        public var branches: [String]
        public var home: String
        /// The run's temp folder: its `TMPDIR`, and heed's scratch for it. Always writable.
        public var runDir: String
        /// Where the agent and its runtime are installed: read, and run from.
        public var installRoots: [String]
        /// Folders of programs the run may run (`PATH`): read, and run from.
        public var toolDirs: [String]
        /// The folder `xcode-select -p` names: git is a shim into it.
        public var developerDir: String?
        /// Folders a build writes its caches to (`~/.nuget`, `~/.npm`): writable for runs that build.
        public var cacheDirs: [String]
        /// The loopback port of the run's `EgressProxy`.
        public var proxyPort: Int
        public var signing: Signing?
        /// Whether git may read the user's own config (`~/.gitconfig`: name, email, signing). Off for reads.
        public var userGitConfig: Bool
        /// `gh`'s config folder, readable for a run that has the user's `gh` login (a trusted Review, Fix, Implement).
        public var ghConfig: String?

        public init(
            access: Access, worktree: String, gitCommonDir: String? = nil, gitAdminDir: String? = nil,
            branches: [String] = [], home: String, runDir: String, installRoots: [String] = [],
            toolDirs: [String] = [], developerDir: String? = nil, cacheDirs: [String] = [], proxyPort: Int,
            signing: Signing? = nil, userGitConfig: Bool = false, ghConfig: String? = nil
        ) {
            self.ghConfig = ghConfig
            self.access = access
            self.worktree = worktree
            self.gitCommonDir = gitCommonDir
            self.gitAdminDir = gitAdminDir
            self.branches = branches
            self.home = home
            self.runDir = runDir
            self.installRoots = installRoots
            self.toolDirs = toolDirs
            self.developerDir = developerDir
            self.cacheDirs = cacheDirs
            self.proxyPort = proxyPort
            self.signing = signing
            self.userGitConfig = userGitConfig
        }
    }

    /// Why a request cannot become a profile.
    public struct Invalid: Error, Equatable, CustomStringConvertible, Sendable {
        public var what: String
        public var description: String { what }
    }

    /// What every run may read of the system: libraries, frameworks, tools, the time zone, `/etc`.
    static let systemReads = [
        "/usr", "/bin", "/sbin", "/System", "/Library/Apple", "/private/etc", "/private/var/db/timezone",
        "/private/var/db/dyld", "/private/var/db/icu", "/private/var/db/DetachedSignatures",
        "/private/var/select", "/Library/Frameworks",
    ]

    /// What every run may run from.
    static let systemExecs = ["/usr", "/bin", "/sbin", "/System"]

    /// Devices a run may use.
    static let devices = [
        "/dev/null",
        "/dev/zero",
        "/dev/random",
        "/dev/urandom",
        "/dev/dtracehelper",
        "/dev/autofs_nowait",
    ]

    /// The Mach services a run's libraries need: directory lookups, logging, notifications, and the keychain for the
    /// agent's own login.
    static let machServices = [
        "com.apple.system.opendirectoryd.libinfo", "com.apple.system.opendirectoryd.membership",
        "com.apple.system.notification_center", "com.apple.logd", "com.apple.diagnosticd", "com.apple.analyticsd",
        "com.apple.bsd.dirhelper", "com.apple.FSEvents", "com.apple.SecurityServer", "com.apple.securityd.xpc",
        "com.apple.trustd.agent", "com.apple.lsd.mapdb", "com.apple.coreservices.launchservicesd",
    ]

    /// Paths under the agent's own folder a run never reads: other sessions' transcripts and the prompt history.
    static let agentPrivate = ["projects", "history.jsonl", "paste-cache", "file-history", "todos"]

    // MARK: Checking

    /// A path that can go into a profile: absolute, and with nothing that ends a string literal or starts a new line.
    public static func check(_ path: String, as role: String) throws -> String {
        guard path.hasPrefix("/") else { throw Invalid(what: "the \(role) path is not absolute: \(shown(path))") }
        guard path.count > 1 else { throw Invalid(what: "the \(role) path is the root") }
        for scalar in path.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7F {
                throw Invalid(what: "the \(role) path holds a control character or a newline: \(shown(path))")
            }
            if scalar == "\"" || scalar == "\\" {
                throw Invalid(what: "the \(role) path holds a quote or a backslash: \(shown(path))")
            }
        }
        return path
    }

    private static func shown(_ path: String) -> String {
        let flat = path.unicodeScalars.map { $0.value < 0x20 ? "?" : String($0) }.joined()
        return "\"\(flat.prefix(80))\""
    }

    /// The folder claude keeps a working folder's sessions in: every character but a letter or digit becomes `-`.
    public static func agentProjectName(_ cwd: String) -> String {
        String(cwd.unicodeScalars.map { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar)) ? Character(scalar) : "-"
        })
    }

    // MARK: The profile

    public static func profile(for request: Request) throws -> String {
        var out = ProfileWriter()
        let worktree = try check(request.worktree, as: "worktree")
        let home = try check(request.home, as: "home")
        let runDir = try check(request.runDir, as: "run folder")
        let installs = try request.installRoots.map { try check($0, as: "agent install") }
        let tools = try request.toolDirs.map { try check($0, as: "tool folder") }
        let developer = try request.developerDir.map { try check($0, as: "developer") }
        let caches = try request.cacheDirs.map { try check($0, as: "cache") }
        let common = try request.gitCommonDir.map { try check($0, as: "git") }
        let admin = try request.gitAdminDir.map { try check($0, as: "git admin") }
        // Signing and the ssh agent are for a run that commits, whatever a caller hands in for another.
        let signing = request.access == .write ? request.signing : nil
        let signingFiles = try signing?.readableFiles.map { try check($0, as: "signing") } ?? []
        let socket = try signing?.agentSocket.map { try check($0, as: "ssh agent socket") }
        let gpg = try signing?.gpgHome.map { try check($0, as: "gpg home") }
        for branch in request.branches {
            try checkBranch(branch)
        }
        guard (1 ... 65535).contains(request.proxyPort) else { throw Invalid(what: "the proxy port is not a port") }
        let writes = request.access != .readOnly

        out.line("(version 1)")
        out
            .line(
                ";; heed: an agent run's sandbox (\(request.access.rawValue)). Generated for one run; deny by default."
            )
        out.line("(deny default)")

        out.section("Programs")
        out.line("(allow process-fork)")
        out.line("(allow signal (target self) (target children))")
        out.line("(allow sysctl-read)")
        out.line("(allow process-info-pidinfo process-info-rusage process-info-codesignature (target self))")
        var execs = systemExecs + installs + tools
        if let developer { execs.append(developer) }
        if writes { execs.append(worktree) }
        out.rule("process-exec*", subpaths: execs)
        out.rule("file-map-executable", subpaths: execs + [runDir])

        out.section("Reads")
        var reads = systemReads + installs + tools + [worktree, runDir]
        if let developer {
            reads.append(developer.hasPrefix("/Applications/Xcode") ? "/Applications/Xcode.app" : developer)
        }
        if let common { reads.append(common) }
        out.line("(allow file-read-metadata)")
        out.line("(allow file-read* (literal \"/\"))")
        out.rule("file-read*", subpaths: reads)
        out.rule("file-read*", literals: devices + [home + "/.CFUserTextEncoding"])
        out.rule("file-read*", subpaths: [home + "/Library/Keychains"])
        out.rule("file-read*", literals: [
            home + "/Library/Preferences/.GlobalPreferences.plist",
            "/Library/Preferences/.GlobalPreferences.plist",
            "/Library/Preferences/com.apple.security.plist",
        ])
        if request.userGitConfig, request.access == .write {
            out.rule("file-read*", literals: [home + "/.gitconfig"], subpaths: [home + "/.config/git"])
        }
        out.rule("file-read*", literals: signingFiles)
        if request.access != .readOnly,
           let gh = try request.ghConfig.map({ try check($0, as: "gh config") })
        { out.rule(
            "file-read*",
            subpaths: [gh]
        ) }

        out.section("The agent's own login and config")
        out.rule("file-read* file-write*", subpaths: [home + "/.claude"], prefixes: [home + "/.claude.json"])
        // Other sessions' transcripts and the prompt history stay closed; only this run's own project folder opens.
        let own = home + "/.claude/projects/" + agentProjectName(worktree)
        out.rule("file-read* file-write*", subpaths: agentPrivate.map { home + "/.claude/" + $0 }, deny: true)
        out.rule("file-read* file-write*", subpaths: [own])
        out.rule("file-read* file-write*", prefixes: [home + "/.claude/history.jsonl"], deny: true)

        out.section("Writes")
        out.rule("file-write*", literals: devices)
        out.rule("file-ioctl", literals: ["/dev/dtracehelper"])
        out.rule("file-read* file-write*", subpaths: [runDir])
        if writes {
            out.rule("file-read* file-write*", subpaths: [worktree] + caches)
        }
        if request.access == .write, let common, let admin {
            out.line(";; git: this run's own branch and the objects it makes; never hooks or config")
            let branchRefs = request.branches.flatMap { branch in
                [common + "/refs/heads/" + branch, common + "/logs/refs/heads/" + branch]
            }
            out.rule(
                "file-read* file-write*", subpaths: [
                    admin,
                    common + "/objects",
                    common + "/refs/remotes",
                    common + "/logs/refs/remotes",
                ] + branchRefs,
                prefixes: branchRefs + [common + "/FETCH_HEAD", common + "/packed-refs", common + "/ORIG_HEAD"]
            )
        }
        if let gpg { out.rule("file-read* file-write*", subpaths: [gpg]) }

        out.section("System services")
        out.line("(allow user-preference-read)")
        out.rule("mach-lookup", globalNames: machServices)
        out.line(
            "(allow ipc-posix-shm-read-data (ipc-posix-name \"apple.shm.notification_center\") "
                + "(ipc-posix-name \"com.apple.AppleDatabaseChanged\"))"
        )
        out
            .line(
                "(allow ipc-posix-shm-write-create ipc-posix-shm-write-data (ipc-posix-name \"com.apple.AppleDatabaseChanged\"))"
            )

        out.section("Network: one loopback port, where heed's proxy decides the host")
        out.line("(allow network-outbound (remote tcp \"localhost:\(request.proxyPort)\"))")
        out.line("(allow network-bind (local unix-socket (subpath \"\(runDir)\")))")
        out.line("(allow network-outbound (remote unix-socket (subpath \"\(runDir)\")))")
        if let socket {
            out.line("(allow network-outbound (remote unix-socket (path-literal \"\(socket)\")))")
        }
        return out.text
    }

    /// A branch name that is a plain ref: letters, digits and `-_./`, no `..`, no leading `/` or `-`.
    static func checkBranch(_ branch: String) throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_./")
        guard !branch.isEmpty, !branch.hasPrefix("/"), !branch.hasPrefix("-"), !branch.contains(".."),
              branch.unicodeScalars.allSatisfy(allowed.contains)
        else { throw Invalid(what: "the branch name is not a plain ref: \(shown("/" + branch))") }
    }

    /// Builds the text; every path it is given has been through `check`.
    struct ProfileWriter {
        var text = ""

        mutating func line(_ line: String) { text += line + "\n" }
        mutating func section(_ title: String) { text += "\n;; \(title)\n" }

        mutating func rule(
            _ operations: String, literals: [String] = [], subpaths: [String] = [], prefixes: [String] = [],
            globalNames: [String] = [], deny: Bool = false
        ) {
            var filters: [String] = []
            for item in unique(literals) {
                filters.append("(literal \"\(item)\")")
            }
            for item in unique(subpaths) {
                filters.append("(subpath \"\(item)\")")
            }
            for item in unique(prefixes) {
                filters.append("(prefix \"\(item)\")")
            }
            for item in unique(globalNames) {
                filters.append("(global-name \"\(item)\")")
            }
            guard !filters.isEmpty else { return }
            text += "(\(deny ? "deny" : "allow") \(operations)\n    " + filters.joined(separator: "\n    ") + ")\n"
        }

        private func unique(_ items: [String]) -> [String] {
            var seen: Set<String> = []
            return items.filter { seen.insert($0).inserted }
        }
    }
}

// MARK: What a refusal looks like

public extension OSSandbox {
    /// One line of the kernel's sandbox log (`log stream --predicate 'sender == "Sandbox"'`):
    /// `… Sandbox: cat(80393) deny(1) file-read-data /Users/me/.ssh/config`.
    struct Denial: Equatable, Sendable {
        public var process: String
        public var pid: Int
        public var operation: String
        public var target: String

        /// Nil for a line that is not a denial.
        public static func parse(_ line: String) -> Denial? {
            guard let marker = line.range(of: "Sandbox: ") else { return nil }
            let rest = line[marker.upperBound...]
            guard let open = rest.firstIndex(of: "("), let close = rest[open...].firstIndex(of: ")"),
                  let pid = Int(rest[rest.index(after: open) ..< close])
            else { return nil }
            let process = String(rest[..<open])
            let after = rest[rest.index(after: close)...].trimmingCharacters(in: .whitespaces)
            guard after.hasPrefix("deny") else { return nil }
            let words = after.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard words.count >= 2 else { return nil }
            return Denial(
                process: process, pid: pid, operation: String(words[1]), target: words.count > 2 ? String(words[2]) : ""
            )
        }
    }

    /// Whether a failed tool's output is the sandbox saying no: the system call fails with `EPERM`
    /// ("Operation not permitted"), a name cannot be looked up, the proxy answers 403 for a host off its list.
    static func looksBlocked(_ output: String) -> Bool {
        let text = output.lowercased()
        return [
            "operation not permitted", "heed's sandbox does not let", "could not resolve host",
            "temporary failure in name resolution", "nodename nor servname", "getaddrinfo",
        ].contains { text.contains($0) }
    }
}
