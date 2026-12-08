import Foundation

extension BrowsePolicy {
    /// What an agent is told when it asks to run code from an external contributor's work. heed's own words, so the
    /// agent reads instead of retrying.
    public static func externalRefusal(_ kind: BrowseItem.Kind) -> String {
        "This \(kind == .pull ? "pull request" : "issue") is from an external contributor; running its code is how "
            + "installs and builds get attacked. Read it instead (cat, grep, git diff, git log)."
    }

    /// Programs that run code the repository controls: installs and restores (their lifecycle scripts and build
    /// hooks), builds, test runners, task runners, interpreters, environment loaders, containers and infrastructure
    /// tools. For an external item none of them runs in any verb, whatever its subcommand.
    static let runsRepositoryCode: Set<String> = [
        // JavaScript
        "npm", "pnpm", "yarn", "bun", "bunx", "npx", "pnpx", "node", "deno", "tsx", "ts-node", "tsc", "jest",
        "vitest", "mocha", "corepack",
        // Python
        "pip", "pip3", "pipx", "uv", "uvx", "poetry", "pdm", "pytest", "python", "python2", "python3", "py",
        "tox", "nox", "hatch", "conda", "mamba",
        // Ruby, PHP, Perl, Lua, Elixir
        "bundle", "bundler", "gem", "ruby", "irb", "rake", "composer", "php", "perl", "lua", "mix", "elixir",
        // Rust, Go, .NET, Swift, Java and friends
        "cargo", "rustc", "rustup", "go", "dotnet", "msbuild", "nuget", "swift", "xcodebuild", "mvn", "mvnw",
        "gradle", "gradlew", "ant", "java", "javac", "sbt", "kotlinc", "scala", "dart", "flutter", "cabal", "stack",
        "dune", "opam", "nimble", "zig",
        // Build and task runners, environments, hooks
        "make", "gmake", "cmake", "ninja", "meson", "bazel", "just", "task", "mise", "asdf", "direnv", "nix",
        "pre-commit", "lefthook", "husky",
        // Containers and infrastructure
        "docker", "docker-compose", "podman", "terraform", "tofu", "pulumi", "ansible", "vagrant", "helm",
    ]

    /// The git commands that run hooks, filters or the repository's own helpers: they run code the contributor wrote.
    static let gitRunsRepositoryCode: Set<String> = [
        "commit", "checkout", "switch", "merge", "rebase", "pull", "am", "cherry-pick", "revert", "push", "gc",
        "maintenance", "submodule", "lfs", "difftool", "mergetool", "bisect",
    ]

    /// The refusal for a command an external item never runs, or nil when it is not one.
    static func externalRefusal(name: String, args: [String], _ context: Context) -> String? {
        guard !context.trusted else { return nil }
        if runsRepositoryCode.contains(name) { return externalRefusal(context.itemKind) }
        if name == "git", let sub = args.first(where: { !$0.hasPrefix("-") }), gitRunsRepositoryCode.contains(sub) {
            return externalRefusal(context.itemKind)
        }
        if name == "xargs", let first = args.first(where: { !$0.hasPrefix("-") }), runsRepositoryCode.contains(first) {
            return externalRefusal(context.itemKind)
        }
        return nil
    }
}
