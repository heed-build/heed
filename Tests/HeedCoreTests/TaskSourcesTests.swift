import Foundation
@testable import HeedCore
import Testing

struct TaskSourcesTests {
    // MARK: just

    private let justfile = """
    set shell := ["bash", "-cu"]
    import 'ci.just'

    version := "1.2"
    export MODE = "debug"

    # Build the docs
    build:
        mkdocs build

    [private]
    helper:
        true

    _hidden:
        true

    [doc('Serve it locally')]
    serve port='8000' *flags:
        mkdocs serve

    test target: build
        pytest {{target}}

    @quiet: build
        echo quiet

    alias b := build

    # Not attached: a blank line follows

    lint:
        ruff .
    """

    @Test func justRecipesRunWithoutArguments() {
        let tasks = TaskDiscovery.parseJust(justfile)
        #expect(tasks.map(\.name) == ["build", "serve", "quiet", "lint"])
        #expect(tasks.map(\.detail) == ["Build the docs", "Serve it locally", nil, nil])
        #expect(tasks[0] == TaskSpec(name: "build", command: "just build", source: .just, detail: "Build the docs"))
    }

    // MARK: Taskfile

    private let taskfile = """
    version: '3'

    vars:
      GREETING: hello

    tasks:
      default:
        cmds:
          - task: build
      build:
        desc: Build the site # trailing comment
        cmds:
          - hugo
      "docs:serve":
        summary: Serve the docs
        cmds:
          - hugo server
      private-step:
        internal: true
        cmds:
          - echo
      deploy:
        desc: Needs a stage
        requires:
          vars: [STAGE]
        cmds:
          - echo
      "release-*":
        cmds:
          - echo
      short: echo hi

    includes:
      other: ./other
    """

    @Test func taskfileTasksWithTheirDescriptions() {
        let tasks = TaskDiscovery.parseTaskfile(taskfile)
        #expect(tasks.map(\.name) == ["default", "build", "docs:serve", "short"])
        #expect(tasks.map(\.detail) == [nil, "Build the site", "Serve the docs", nil])
        #expect(tasks[2] == TaskSpec(
            name: "docs:serve", command: "task docs:serve", source: .taskfile, detail: "Serve the docs"
        ))
    }

    // MARK: deno

    private let denoJSONC = """
    {
      // formatting
      "fmt": {"lineWidth": 100},
      "tasks": {
        "dev": "deno run --watch main.ts", /* watch */
        "check": {"command": "deno check main.ts", "description": "Type check"},
        "url": "echo // not a comment",
      },
    }
    """

    @Test func denoTasksInFileOrderWithComments() {
        let tasks = TaskDiscovery.parseDeno(denoJSONC)
        #expect(tasks.map(\.name) == ["dev", "check", "url"])
        #expect(tasks.map(\.detail) == ["deno run --watch main.ts", "Type check", "echo // not a comment"])
        #expect(tasks[0].command == "deno task dev")
        #expect(tasks.allSatisfy { $0.source == .deno })
        #expect(TaskDiscovery.parseDeno("{\"name\": \"x\"}").isEmpty)
        #expect(TaskDiscovery.parseDeno("not json").isEmpty)
    }

    // MARK: Cargo

    private let cargoConfig = """
    [build]
    target-dir = "out"

    [alias]
    b = "build"
    t = ["test", "--workspace"]  # everything
    xtask = "run --package xtask --"
    long = [
      "clippy",
      "--all-targets",
    ]
    empty = ""

    [env]
    b = "not an alias"
    """

    @Test func cargoAliasesWithTheirExpansion() {
        let tasks = TaskDiscovery.parseCargoAliases(cargoConfig)
        #expect(tasks.map(\.name) == ["b", "t", "xtask", "long"])
        #expect(tasks.map(\.detail) == ["build", "test --workspace", "run --package xtask --", "clippy --all-targets"])
        #expect(tasks[0] == TaskSpec(name: "b", command: "cargo b", source: .cargo, detail: "build"))
        #expect(TaskDiscovery.parseCargoAliases("alias.q = \"check\"\n").map(\.name) == ["q"])
        #expect(TaskDiscovery.parseCargoAliases("[build]\njobs = 2\n").isEmpty)
    }

    // MARK: VS Code tasks

    private let tasksJSON = """
    {
      // See https://go.microsoft.com/fwlink/?LinkId=733558
      "version": "2.0.0",
      "tasks": [
        {"label": "Build docs", "type": "shell", "command": "mkdocs build"},
        {"label": "Serve", "type": "shell", "command": "mkdocs",
         "args": ["serve", "--dev-addr", "${workspaceFolder}/site", "a b"],
         "options": {"cwd": "${workspaceFolder}/docs"}},
        {"label": "Current file", "type": "shell", "command": "cat ${file}"},
        {"label": "Typecheck", "type": "npm", "script": "tsc"},
        {"label": "All", "dependsOn": ["Build docs", "Serve"]},
        {"label": "Hidden", "type": "shell", "command": "true", "hide": true},
        {"label": "Mac only", "type": "shell", "command": "make win", "osx": {"command": "make mac"}},
        {"label": "Root", "type": "shell", "command": "ls", "options": {"cwd": "${workspaceFolder}"}},
      ],
    }
    """

    @Test func vscodeShellTasksRunAsWritten() {
        let tasks = TaskDiscovery.parseVSCodeTasks(tasksJSON)
        #expect(tasks.map(\.name) == ["Build docs", "Serve", "Mac only", "Root"])
        #expect(tasks[0] == TaskSpec(
            name: "Build docs", command: "mkdocs build", source: .vscode, detail: "mkdocs build"
        ))
        #expect(tasks[1].command == "cd ./docs && mkdocs serve --dev-addr ./site 'a b'")
        #expect(tasks[2].command == "make mac")
        #expect(tasks[3].command == "ls")
        #expect(tasks.allSatisfy { !$0.opensInEditor && !$0.builtIn })
    }

    // MARK: VS Code launch

    private let launchJSON = """
    {
      "version": "0.2.0",
      "configurations": [
        {"name": "Docs server", "type": "node", "request": "launch",
         "program": "${workspaceFolder}/server.js", "args": ["--port", "3000"],
         "cwd": "${workspaceFolder}/site", "env": {"NODE_ENV": "development"}},
        {"name": "Script", "type": "python", "request": "launch", "program": "${workspaceFolder}/tools/run.py"},
        {"name": "Module", "type": "debugpy", "request": "launch", "module": "docs.build", "args": ["-v"]},
        {"name": "Attach", "type": "node", "request": "attach", "port": 9229},
        {"name": "Current file", "type": "node", "request": "launch", "program": "${file}"},
        {"name": "With build", "type": "node", "request": "launch", "program": "main.js", "preLaunchTask": "build"},
        {"name": "Other adapter", "type": "coreclr", "request": "launch", "program": "bin/app.dll"},
      ],
      "compounds": [{"name": "Both", "configurations": ["Docs server", "Script"]}]
    }
    """

    @Test func vscodeLaunchRunsOnlyAPlainProgram() {
        let tasks = TaskDiscovery.parseVSCodeLaunch(launchJSON)
        #expect(tasks.map(\.name) == [
            "Docs server", "Script", "Module", "Attach", "Current file", "With build", "Other adapter", "Both",
        ])
        #expect(tasks[0].command == "cd ./site && env NODE_ENV=development node ./server.js --port 3000")
        #expect(tasks[0].detail == "launch.json · node")
        #expect(tasks[1].command == "python3 ./tools/run.py")
        #expect(tasks[2].command == "python3 -m docs.build -v")
        #expect(tasks.map(\.opensInEditor) == [false, false, false, true, true, true, true, true])
        #expect(tasks[3].command == "code .")
        #expect(tasks[6].detail == "launch.json · coreclr")
        #expect(tasks[7].detail == "launch.json · compound")
        #expect(tasks.allSatisfy { $0.source == .vscode })
    }

    // MARK: built in

    private func names(_ tasks: [TaskSpec]) -> [String] { tasks.map(\.command) }

    @Test func builtInCommandsForAToolchainWithNoTask() {
        let rust = TaskDiscovery.builtInTasks(files: ["Cargo.toml", "Cargo.lock"], defined: [])
        #expect(names(rust) == ["cargo test", "cargo build"])
        #expect(rust.allSatisfy { $0.builtIn && $0.source == .cargo })
        #expect(names(TaskDiscovery.builtInTasks(files: ["go.mod"], defined: [])) == [
            "go test ./...",
            "go build ./...",
        ])
        #expect(names(TaskDiscovery.builtInTasks(files: ["docs-toolkit.sln"], defined: []))
            == ["dotnet test", "dotnet build"])
        #expect(TaskDiscovery.builtInTasks(files: ["src/app.csproj", "README.md"], defined: []).isEmpty)
        #expect(TaskDiscovery.builtInTasks(files: [], defined: []).isEmpty)
    }

    @Test func aTaskForAVerbHidesTheBuiltInOne() {
        let defined = [
            TaskSpec(name: "test:unit", command: "mise run test:unit", source: .mise),
            TaskSpec(name: "lint", command: "make lint", source: .make),
        ]
        #expect(names(TaskDiscovery.builtInTasks(files: ["go.mod"], defined: defined)) == ["go build ./..."])
        let both = defined + [TaskSpec(name: "build", command: "just build", source: .just)]
        #expect(TaskDiscovery.builtInTasks(files: ["go.mod"], defined: both).isEmpty)
        // A look-alike name does not count, and a built-in task never hides another.
        let near = [TaskSpec(name: "testing", command: "make testing", source: .make)]
        #expect(names(TaskDiscovery.builtInTasks(files: ["Cargo.toml"], defined: near)) == [
            "cargo test",
            "cargo build",
        ])
    }

    // MARK: discovery

    @Test func discoversEverySourceInAWorktree() async throws {
        let repo = try TempRepo()
        try repo.write("justfile", "# Build it\nbuild:\n    true\n")
        try repo.write("Taskfile.yml", "version: '3'\ntasks:\n  docs:\n    desc: Docs\n")
        try repo.write("deno.jsonc", "{\n  // c\n  \"tasks\": {\"dev\": \"deno run x.ts\"},\n}\n")
        try repo.write(".cargo/config.toml", "[alias]\nb = \"build\"\n")
        try repo.write(
            ".vscode/tasks.json",
            "{\"tasks\": [{\"label\": \"Serve\", \"type\": \"shell\", \"command\": \"x\"}]}"
        )
        try repo.write(
            ".vscode/launch.json",
            "{\"configurations\": [{\"name\": \"Go\", \"type\": \"node\", \"request\": \"launch\", \"program\": \"a.js\"}]}"
        )
        try repo.write("Cargo.toml", "[package]\n")
        try repo.write("go.mod", "module x\n")
        // The justfile defines `build`, so neither built-in build is offered.
        let result = await TaskDiscovery.discover(at: repo.path)
        #expect(result.tasks.map(\.name) == [
            "build", "docs", "dev", "b", "Serve", "Go", "cargo test", "go test ./...",
        ])
        #expect(result.tasks.map(\.source) == [
            .just, .taskfile, .deno, .cargo, .vscode, .vscode, .cargo, .go,
        ])
    }

    @Test func aWorktreeTaskTestHidesTheBuiltInTest() async throws {
        let repo = try TempRepo()
        try repo.write("justfile", "test:\n    true\n")
        try repo.write("go.mod", "module x\n")
        let result = await TaskDiscovery.discover(at: repo.path)
        #expect(result.tasks.map(\.command) == ["just test", "go build ./..."])
    }

    @Test func taskSpecsKeepTheirFlagsThroughCoding() throws {
        let task = TaskSpec(name: "Attach", command: "code .", source: .vscode, opensInEditor: true)
        let built = TaskSpec(name: "go test", command: "go test ./...", source: .go, builtIn: true)
        for spec in [task, built] {
            let data = try JSONEncoder().encode(spec)
            #expect(try JSONDecoder().decode(TaskSpec.self, from: data) == spec)
        }
    }

    @Test func theCheckoutListingIncludesCargoAndVSCodeFiles() async throws {
        let repo = try TempRepo()
        try repo.write(".cargo/config.toml", "")
        try repo.write(".vscode/tasks.json", "{}")
        let files = await SetupDetection.files(at: repo.path)
        #expect(files.contains(".cargo/config.toml"))
        #expect(files.contains(".vscode/tasks.json"))
    }
}
