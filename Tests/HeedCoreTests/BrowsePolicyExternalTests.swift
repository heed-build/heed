import Foundation
@testable import HeedCore
import Testing

/// Work from an external contributor: nothing that runs the repository's own code, in any verb, with a refusal that
/// says why and what to do instead. Every row is one command that installs, builds, tests or runs a script.
struct BrowsePolicyExternalTests {
    static let verbs: [BrowseVerb] = [.chat, .review, .fix, .implement]

    /// The commands the owner named (2026-12-08) and the ways they are spelled.
    static let codeRunners: [String] = [
        // package installs and restores
        "npm install", "npm i left-pad", "npm ci", "npm add x", "pnpm install", "pnpm i", "yarn install", "yarn add x",
        "bun install", "bun add x", "pip install -r requirements.txt", "pip3 install .", "python -m pip install x",
        "uv sync", "uv pip install x", "poetry install", "bundle install", "gem install rake", "composer install",
        "dotnet restore", "nuget restore",
        // builds and tests
        "cargo build", "cargo test", "cargo run", "cargo check", "go generate ./...", "go test ./...", "go run .",
        "go build ./...", "dotnet build", "dotnet test", "dotnet run", "dotnet pack", "dotnet msbuild", "msbuild x.sln",
        "mvn test", "mvn package", "gradle build", "./gradlew test", "ant", "make", "make test", "cmake .", "ninja",
        "pytest", "python -m pytest", "jest", "vitest run", "mocha", "swift build", "swift test", "xcodebuild test",
        "npm test", "npm run build", "npm run test", "npx jest", "pnpm dlx x", "yarn dlx x", "bunx x",
        // scripts and interpreters
        "./script", "./scripts/test.sh", "scripts/test.sh", "bash script.sh", "sh script.sh", "zsh script.sh",
        "python script.py", "python3 script.py", "node script.js", "ruby x.rb", "perl x.pl", "php x.php",
        // hooks, task runners, environments
        "git commit -m x", "git checkout main", "git merge x", "git rebase main", "git pull", "git am x.patch",
        "mise run test", "mise install", "mise exec -- ls", "direnv allow", "just test", "pre-commit run",
        "docker build .", "docker run x", "docker compose up", "terraform init", "terraform plan",
        // wrapped
        "time npm install", "timeout 60 npm test", "env CI=1 npm test", "command make", "nice make",
        "/usr/bin/make", "xargs npm install",
    ]

    static let readers: [String] = [
        "cat README.md", "grep -rn foo .", "git diff", "git log --oneline -5", "git show HEAD", "ls -la",
        "head -20 a.md",
        "git status", "rg foo", "find . -name '*.md'",
    ]

    static func context(_ verb: BrowseVerb, kind: BrowseItem.Kind = .pull, trusted: Bool = false) -> BrowsePolicy
        .Context
    {
        var context = BrowsePolicyHardeningTests.context(verb, trusted: trusted)
        context.itemKind = kind
        return context
    }

    struct Row: Sendable, CustomTestStringConvertible {
        var verb: BrowseVerb
        var command: String
        var testDescription: String { "\(verb): \(command)" }
    }

    static let rows: [Row] = verbs.flatMap { verb in codeRunners.map { Row(verb: verb, command: $0) } }

    @Test(arguments: rows)
    func anExternalItemNeverRunsItsCode(_ row: Row) {
        let call = ACPToolCall(id: "1", kind: .execute, command: row.command)
        let verdict = BrowsePolicy.decide(call, Self.context(row.verb))
        #expect(!verdict.allowed, "\(row.command) should be refused")
        #expect(verdict.reason?.isEmpty == false)
    }

    /// In Chat (the one run an external item gets), each is refused in heed's words about what happened and what to do.
    @Test(arguments: codeRunners)
    func chatSaysWhyAndWhatToDoInstead(_ command: String) throws {
        let call = ACPToolCall(id: "1", kind: .execute, command: command)
        let verdict = BrowsePolicy.decide(call, Self.context(.chat))
        let reason = try #require(verdict.reason)
        #expect(reason.contains("from an external contributor"), "\(command): \(reason)")
        #expect(reason.contains("Read it instead (cat, grep, git diff, git log)"), "\(command): \(reason)")
    }

    @Test func theMessageNamesWhatItIs() {
        let call = ACPToolCall(id: "1", kind: .execute, command: "npm install")
        #expect(
            BrowsePolicy.decide(call, Self.context(.chat, kind: .pull)).reason
                == "This pull request is from an external contributor; running its code is how installs and builds get "
                + "attacked. Read it instead (cat, grep, git diff, git log)."
        )
        #expect(BrowsePolicy.decide(call, Self.context(.chat, kind: .issue)).reason?.hasPrefix("This issue is") == true)
    }

    @Test(arguments: readers)
    func readingStillWorks(_ command: String) {
        let call = ACPToolCall(id: "1", kind: .execute, command: command)
        #expect(BrowsePolicy.decide(call, Self.context(.chat)).allowed, "\(command)")
    }

    /// The same commands are not given this message on a trusted item (the policy's other rules decide there).
    @Test func aTrustedItemIsNotToldItIsExternal() {
        let call = ACPToolCall(id: "1", kind: .execute, command: "npm test")
        let verdict = BrowsePolicy.decide(call, Self.context(.review, trusted: true))
        #expect(verdict.allowed || verdict.reason?.contains("external contributor") == false)
    }
}
