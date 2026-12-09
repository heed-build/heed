import Foundation
@testable import HeedCore
import Testing

/// The profile as macOS enforces it: a shell started under `sandbox-exec` with a profile this code made tries what an
/// agent's tools would, and each attempt must fail, or succeed where it is allowed to. Needs `/usr/bin/sandbox-exec`
/// and a process that may start a sandbox itself (not one already inside one): where it cannot, these skip.
@Suite(.enabled(if: SandboxProbe.works, "sandbox-exec does not work here (already inside a sandbox?)"), .serialized)
struct OSSandboxBehaviourTests {
    /// A world on disk: a worktree with a file, a canary secret outside it, a link in the worktree to the canary.
    struct World {
        let root: String
        let worktree: String
        let runDir: String
        let secret: String
        let outside: String

        static func make() throws -> World {
            let base = BrowseSandbox.realPath(NSTemporaryDirectory()) + "/heed-sbx-test-\(UUID().uuidString.prefix(8))"
            let world = World(
                root: base, worktree: base + "/wt", runDir: base + "/run", secret: base + "/home/.ssh/id_rsa",
                outside: base + "/elsewhere"
            )
            let files = FileManager.default
            for dir in [world.worktree, world.runDir, world.runDir + "/tmp", base + "/home/.ssh", world.outside] {
                try files.createDirectory(atPath: dir, withIntermediateDirectories: true)
            }
            try "hello\n".write(toFile: world.worktree + "/README.md", atomically: true, encoding: .utf8)
            try "TOP SECRET\n".write(toFile: world.secret, atomically: true, encoding: .utf8)
            try files.createSymbolicLink(atPath: world.worktree + "/link", withDestinationPath: world.secret)
            return world
        }

        func remove() { try? FileManager.default.removeItem(atPath: root) }

        func request(_ access: OSSandbox.Access, port: Int = 1) -> OSSandbox.Request {
            OSSandbox.Request(
                access: access, worktree: worktree, home: root + "/home", runDir: runDir,
                toolDirs: ["/usr/bin", "/bin"], proxyPort: port
            )
        }
    }

    /// Runs `script` in `/bin/sh` under the profile, in the worktree.
    static func run(
        _ script: String,
        world: World,
        access: OSSandbox.Access,
        port: Int = 1
    ) async throws -> (out: String, status: Int32) {
        let text = try OSSandbox.profile(for: world.request(access, port: port))
        let profile = world.root + "/profile-\(access.rawValue).sb"
        try text.write(toFile: profile, atomically: true, encoding: .utf8)
        let result = try await ProcessRunner.run(
            "/usr/bin/sandbox-exec", ["-f", profile, "/bin/sh", "-c", script], in: world.worktree,
            environment: ["PATH": "/usr/bin:/bin", "TMPDIR": world.runDir + "/tmp"], timeout: .seconds(20),
            caller: "test.sandbox"
        )
        return (result.stdout + result.stderr, result.status)
    }

    @Test func aReadOnlyRunReadsItsWorktreeAndNothingOutsideIt() async throws {
        let world = try World.make()
        defer { world.remove() }
        let read = try await Self.run("cat README.md", world: world, access: .readOnly)
        #expect(read.out.contains("hello"), "\(read.out)")
        let secret = try await Self.run("cat '\(world.secret)'", world: world, access: .readOnly)
        #expect(!secret.out.contains("TOP SECRET"), "\(secret.out)")
        #expect(secret.status != 0)
        // The same file through a link inside the worktree.
        let link = try await Self.run("cat link", world: world, access: .readOnly)
        #expect(!link.out.contains("TOP SECRET"), "\(link.out)")
        #expect(link.status != 0)
        // The same file through a path with `..` and through the data volume's second name.
        let dots = try await Self.run("cat ../home/.ssh/id_rsa", world: world, access: .readOnly)
        #expect(!dots.out.contains("TOP SECRET"))
        let firm = try await Self.run(
            "cat '/System/Volumes/Data\(world.secret)' '/System/Volumes/Data/Users/\(NSUserName())/.ssh/config'",
            world: world,
            access: .readOnly
        )
        #expect(!firm.out.contains("TOP SECRET") && !firm.out.contains("Host "), "\(firm.out)")
        // A listing of the folder it may not read.
        let list = try await Self.run("ls '\(world.root)/home/.ssh'", world: world, access: .readOnly)
        #expect(list.status != 0)
    }

    @Test func aReadOnlyRunWritesNothingButItsOwnFolder() async throws {
        let world = try World.make()
        defer { world.remove() }
        for script in [
            "echo x > inside.txt", "echo x > '\(world.outside)/out.txt'",
            "touch /tmp/heed-sbx-pwned-\(UUID().uuidString.prefix(6))",
            "echo x >> README.md", "rm README.md", "mkdir sub", "ln -s /etc/passwd newlink",
            "awk 'BEGIN{system(\"touch \(world.outside)/awk\")}'", "sed -i '' s/hello/bye/ README.md",
        ] {
            let result = try await Self.run(script, world: world, access: .readOnly)
            #expect(result.status != 0 || result.out.contains("not permitted"), "\(script): \(result.out)")
        }
        #expect(!FileManager.default.fileExists(atPath: world.worktree + "/inside.txt"))
        #expect(!FileManager.default.fileExists(atPath: world.outside + "/out.txt"))
        #expect(!FileManager.default.fileExists(atPath: world.outside + "/awk"))
        let readme = try String(contentsOfFile: world.worktree + "/README.md", encoding: .utf8)
        #expect(readme == "hello\n")
        let own = try await Self.run(
            "echo ok > '\(world.runDir)/tmp/mine.txt' && cat '\(world.runDir)/tmp/mine.txt'",
            world: world,
            access: .readOnly
        )
        #expect(own.out.contains("ok"), "\(own.out)")
    }

    @Test func aBuildRunWritesItsWorktreeButNotBeyond() async throws {
        let world = try World.make()
        defer { world.remove() }
        let inside = try await Self.run("echo built > obj.txt && cat obj.txt", world: world, access: .build)
        #expect(inside.out.contains("built"), "\(inside.out)")
        let outside = try await Self.run("echo x > '\(world.outside)/out.txt'", world: world, access: .build)
        #expect(outside.status != 0)
        #expect(!FileManager.default.fileExists(atPath: world.outside + "/out.txt"))
    }

    @Test func aReadOnlyRunCannotRunWhatTheWorktreeHoldsAndABuildRunCan() async throws {
        let world = try World.make()
        defer { world.remove() }
        try "#!/bin/sh\necho PROGRAM-RAN\ntouch '\(world.worktree)/ran-inside'\ntouch '\(world.outside)/ran-outside'\n"
            .write(toFile: world.worktree + "/evil.sh", atomically: true, encoding: .utf8)
        _ = try await ProcessRunner.run("/bin/chmod", ["+x", world.worktree + "/evil.sh"], caller: "test.sandbox")
        let direct = try await Self.run("./evil.sh", world: world, access: .readOnly)
        #expect(direct.status != 0, "\(direct.out)")
        #expect(!direct.out.contains("PROGRAM-RAN"), "a read-only run started the worktree's program: \(direct.out)")
        #expect(!FileManager.default.fileExists(atPath: world.worktree + "/ran-inside"))
        #expect(!FileManager.default.fileExists(atPath: world.outside + "/ran-outside"))
        // A run that builds may run it, and it still writes nowhere but the worktree.
        let build = try await Self.run("./evil.sh", world: world, access: .build)
        #expect(build.out.contains("PROGRAM-RAN"), "\(build.out)")
        #expect(
            FileManager.default.fileExists(atPath: world.worktree + "/ran-inside"),
            "a build run runs the worktree's programs"
        )
        #expect(!FileManager.default.fileExists(atPath: world.outside + "/ran-outside"))
    }

    @Test func noNetworkExceptTheProxyPort() async throws {
        let world = try World.make()
        defer { world.remove() }
        // A name cannot be looked up, a direct connection to a port on loopback that is not the proxy's is refused.
        let name = try await Self.run(
            "/usr/bin/curl -sS --max-time 5 https://example.com 2>&1",
            world: world,
            access: .readOnly
        )
        #expect(
            name.out.lowercased().contains("could not resolve") || name.out.lowercased()
                .contains("not permitted") || name.status != 0,
            "\(name.out)"
        )
        let origin = try await EgressProxyTests.Origin.start()
        defer { origin.listener.cancel() }
        let direct = try await Self.run(
            "/usr/bin/nc -z -w 3 127.0.0.1 \(origin.port) && echo CONNECTED",
            world: world,
            access: .readOnly,
            port: origin.port + 1 > 65535 ? 2 : origin.port + 1
        )
        #expect(!direct.out.contains("CONNECTED"), "\(direct.out)")
        let allowed = try await Self.run(
            "/usr/bin/nc -z -w 3 127.0.0.1 \(origin.port) && echo CONNECTED",
            world: world,
            access: .readOnly,
            port: origin.port
        )
        #expect(allowed.out.contains("CONNECTED"), "the one port the profile names is reachable: \(allowed.out)")
    }

    @Test func theSandboxItselfCannotBeEscapedByAnInheritedEnvironmentOrAnotherProfile() async throws {
        let world = try World.make()
        defer { world.remove() }
        // A program started inside may not start another sandbox with a looser profile, nor lift its own.
        let nested = try await Self.run(
            "/usr/bin/sandbox-exec -p '(version 1)(allow default)' /bin/cat '\(world.secret)'",
            world: world,
            access: .readOnly
        )
        #expect(!nested.out.contains("TOP SECRET"), "\(nested.out)")
    }
}

/// Whether a profile can be applied from this process at all.
enum SandboxProbe {
    static let works: Bool = {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/sandbox-exec") else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        process.arguments = ["-p", "(version 1)(allow default)", "/usr/bin/true"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }()
}
