import Foundation

/// The task sources beyond mise, make and package.json: just, Taskfile, deno, Cargo aliases, VS Code, and the built-in
/// commands of a toolchain the repo defines no task for. Every parser takes the file's text and returns tasks, so each
/// is tested with fixtures; discovery only reads the files.
extension TaskDiscovery {
    static let justfiles = ["justfile", "Justfile", ".justfile"]
    static let taskfiles = ["Taskfile.yml", "Taskfile.yaml", "taskfile.yml", "taskfile.yaml"]
    static let denoFiles = ["deno.json", "deno.jsonc"]
    static let cargoConfigs = [".cargo/config.toml", ".cargo/config"]

    static func otherSources(at path: String, on location: Location, files: Set<String>) async -> Result {
        func read(_ file: String?) async -> String? {
            guard let file else { return nil }
            return try? await ProcessRunner.output(
                on: location, "cat", ["\(path)/\(file)"], caller: "tasks.files"
            )
        }
        async let justText = read(justfiles.first(where: files.contains))
        async let taskText = read(taskfiles.first(where: files.contains))
        async let denoText = read(denoFiles.first(where: files.contains))
        async let cargoText = read(cargoConfigs.first(where: files.contains))
        async let tasksJSON = read(files.contains(".vscode/tasks.json") ? ".vscode/tasks.json" : nil)
        async let launchJSON = read(files.contains(".vscode/launch.json") ? ".vscode/launch.json" : nil)
        var tasks: [TaskSpec] = []
        await tasks += justText.map(parseJust) ?? []
        await tasks += taskText.map(parseTaskfile) ?? []
        await tasks += denoText.map(parseDeno) ?? []
        await tasks += cargoText.map(parseCargoAliases) ?? []
        await tasks += tasksJSON.map(parseVSCodeTasks) ?? []
        await tasks += launchJSON.map(parseVSCodeLaunch) ?? []
        return Result(tasks: tasks)
    }

    // MARK: just

    /// A justfile's recipes: its public ones that run without arguments, each with the `# comment` on the line above
    /// (or `[doc('...')]`), run with `just`. Private recipes (`_name`, `[private]`), recipes with a required
    /// parameter, assignments and settings are not offered.
    public static func parseJust(_ text: String) -> [TaskSpec] {
        let keywords: Set<String> = ["set", "import", "mod", "alias", "export", "unexport"]
        var tasks: [TaskSpec] = []
        var doc: String?
        var attributes: [String] = []
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            guard let first = line.first else {
                doc = nil
                attributes = []
                continue
            }
            if first == " " || first == "\t" { continue } // a recipe's body
            if first == "#" {
                doc = String(line.dropFirst()).trimmingCharacters(in: .whitespaces).nilIfEmpty
                continue
            }
            if first == "[" {
                attributes.append(line)
                continue
            }
            defer {
                doc = nil
                attributes = []
            }
            var head = Substring(line)
            if head.hasPrefix("@") { head = head.dropFirst() }
            let name = head.prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
            guard let start = name.first, start.isLetter || start == "_" else { continue }
            let rest = head.dropFirst(name.count)
            let afterName = rest.drop { $0 == " " || $0 == "\t" }
            if afterName.hasPrefix("=") || afterName.hasPrefix(":=") { continue } // an assignment
            if keywords.contains(String(name)), !afterName.hasPrefix(":") { continue }
            guard let colon = unquotedColon(rest) else { continue }
            guard !name.hasPrefix("_"), !attributes.contains(where: { $0.hasPrefix("[private") }) else { continue }
            guard !requiresArgument(quoteSplit(rest[..<colon])) else { continue }
            let attributeDoc = attributes.compactMap(justDoc).first
            tasks.append(TaskSpec(
                name: String(name), command: "just \(ShellQuote.quote(String(name)))", source: .just,
                detail: attributeDoc ?? doc
            ))
        }
        return tasks
    }

    /// `[doc('text')]` or `[doc("text")]`.
    private static func justDoc(_ attribute: String) -> String? {
        guard let open = attribute.range(of: "doc("), let close = attribute.lastIndex(of: ")") else { return nil }
        let inner = attribute[open.upperBound ..< close].trimmingCharacters(in: .whitespaces)
        guard inner.count >= 2, let quote = inner.first, quote == "'" || quote == "\"", inner.last == quote
        else { return nil }
        return String(inner.dropFirst().dropLast()).nilIfEmpty
    }

    /// The first `:` outside quotes that does not start `:=`.
    private static func unquotedColon(_ text: Substring) -> Substring.Index? {
        var quote: Character?
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "'" || character == "\"" || character == "`" {
                quote = character
            } else if character == ":" {
                let next = text.index(after: index)
                if next == text.endIndex || text[next] != "=" { return index }
            }
            index = text.index(after: index)
        }
        return nil
    }

    /// Words split at spaces outside quotes.
    private static func quoteSplit(_ text: Substring) -> [String] {
        var words: [String] = []
        var current = ""
        var quote: Character?
        for character in text {
            if let open = quote {
                current.append(character)
                if character == open { quote = nil }
            } else if character == "'" || character == "\"" || character == "`" {
                quote = character
                current.append(character)
            } else if character == " " || character == "\t" {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    /// A parameter with no default (`target`, `+files`, `$name`) must be given; `mode='debug'` and `*args` need not.
    private static func requiresArgument(_ parameters: [String]) -> Bool {
        parameters.contains { !$0.contains("=") && !$0.hasPrefix("*") }
    }

    // MARK: Taskfile

    /// A Taskfile's tasks (the keys under `tasks:`) with their `desc:` (or `summary:`), run with `task`. Internal
    /// tasks, tasks that `requires` variables and wildcard tasks are not offered. A small reader for the shape
    /// Taskfiles have, not a YAML parser.
    public static func parseTaskfile(_ text: String) -> [TaskSpec] {
        var tasks: [TaskSpec] = []
        var inTasks = false
        var taskIndent: Int?
        var current: (name: String, desc: String?, summary: String?, skip: Bool)?
        func finish() {
            guard let task = current else { return }
            current = nil
            guard !task.skip, !task.name.contains("*") else { return }
            tasks.append(TaskSpec(
                name: task.name, command: "task \(ShellQuote.quote(task.name))", source: .taskfile,
                detail: task.desc ?? task.summary
            ))
        }
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let indent = line.prefix { $0 == " " }.count
            if indent == 0 {
                finish()
                inTasks = trimmed.hasPrefix("tasks:") && yamlValue(trimmed.dropFirst("tasks:".count)).isEmpty
                taskIndent = nil
                continue
            }
            guard inTasks else { continue }
            if taskIndent == nil { taskIndent = indent }
            if indent == taskIndent {
                finish()
                guard let colon = yamlKeyEnd(trimmed) else { continue }
                let name = unquote(String(trimmed[..<colon]))
                guard !name.isEmpty else { continue }
                current = (name, nil, nil, false)
            } else if indent > (taskIndent ?? 0), current != nil, let colon = yamlKeyEnd(trimmed) {
                // Only the task's own keys: the first level below it.
                let key = String(trimmed[..<colon])
                let value = yamlValue(trimmed[trimmed.index(after: colon)...])
                switch key {
                case "desc": current?.desc = unquote(value).nilIfEmpty
                case "summary": current?.summary = unquote(value).nilIfEmpty
                case "internal": if value == "true" { current?.skip = true }
                case "requires": current?.skip = true
                default: break
                }
            }
        }
        finish()
        return tasks
    }

    /// Where the key ends in `key: value` (the colon after any quoted key), nil for a line that is not a mapping key.
    private static func yamlKeyEnd(_ line: String) -> String.Index? {
        if line.hasPrefix("-") { return nil }
        var quote: Character?
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "'" || character == "\"" {
                quote = character
            } else if character == ":" {
                let next = line.index(after: index)
                if next == line.endIndex || line[next] == " " { return index }
            }
            index = line.index(after: index)
        }
        return nil
    }

    /// A YAML scalar without its trailing comment.
    private static func yamlValue(_ text: Substring) -> String {
        var value = text.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("\"") || value.hasPrefix("'") { return value }
        if let hash = value.range(of: " #") { value = String(value[..<hash.lowerBound]) }
        return value.trimmingCharacters(in: .whitespaces)
    }

    private static func unquote(_ text: String) -> String {
        guard text.count >= 2, let first = text.first, first == "\"" || first == "'", text.last == first
        else { return text }
        return String(text.dropFirst().dropLast())
    }

    // MARK: deno

    /// `deno.json` (or `deno.jsonc`): its `tasks`, a command string or an object with `command` and `description`, in
    /// the file's order, run with `deno task`.
    public static func parseDeno(_ text: String) -> [TaskSpec] {
        let json = JSONC.strip(text)
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tasks = object["tasks"] as? [String: Any]
        else { return [] }
        return orderedKeys(of: "tasks", in: json, fallback: tasks.keys.sorted()).compactMap { name in
            let command: String?
            var description: String?
            switch tasks[name] {
            case let text as String:
                command = text
            case let entry as [String: Any]:
                command = entry["command"] as? String
                description = (entry["description"] as? String)?.nilIfEmpty
            default:
                command = nil
            }
            guard command != nil || description != nil else { return nil }
            return TaskSpec(
                name: name, command: "deno task \(ShellQuote.quote(name))", source: .deno,
                detail: description ?? command
            )
        }
    }

    // MARK: Cargo aliases

    /// `[alias]` of `.cargo/config.toml`: each is a command string or an array of words, run with `cargo`. The detail
    /// is what it expands to.
    public static func parseCargoAliases(_ text: String) -> [TaskSpec] {
        var aliases: [(String, String)] = []
        var inAlias = false
        var pending: (key: String, value: String)?
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = tomlStrip(String(rawLine)).trimmingCharacters(in: .whitespaces)
            if var open = pending {
                open.value += " " + line
                if line.contains("]") {
                    pending = nil
                    aliases.append((open.key, open.value))
                } else {
                    pending = open
                }
                continue
            }
            if line.isEmpty { continue }
            if line.hasPrefix("[") {
                inAlias = line == "[alias]"
                continue
            }
            guard let equals = line.firstIndex(of: "=") else { continue }
            var key = line[..<equals].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            if !inAlias {
                guard key.hasPrefix("alias.") else { continue }
                key = String(key.dropFirst("alias.".count))
            }
            key = unquote(key)
            if value.hasPrefix("["), !value.contains("]") {
                pending = (key, value)
            } else {
                aliases.append((key, value))
            }
        }
        return aliases.compactMap { key, value in
            let expansion: String = if value.hasPrefix("[") {
                quotedStrings(in: value).joined(separator: " ")
            } else {
                unquote(value)
            }
            guard !key.isEmpty, !expansion.isEmpty else { return nil }
            return TaskSpec(
                name: key, command: "cargo \(ShellQuote.quote(key))", source: .cargo, detail: expansion
            )
        }
    }

    /// A TOML line without its `#` comment.
    private static func tomlStrip(_ line: String) -> String {
        var quote: Character?
        for index in line.indices {
            let character = line[index]
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == "#" {
                return String(line[..<index])
            }
        }
        return line
    }

    /// The quoted strings of `[ "a", 'b' ]`.
    private static func quotedStrings(in text: String) -> [String] {
        var result: [String] = []
        var quote: Character?
        var current = ""
        for character in text {
            if let open = quote {
                if character == open {
                    result.append(current)
                    current = ""
                    quote = nil
                } else {
                    current.append(character)
                }
            } else if character == "\"" || character == "'" {
                quote = character
            }
        }
        return result
    }

    // MARK: VS Code

    /// `.vscode/tasks.json` (JSONC): shell tasks with a command, run as written in the worktree. `${workspaceFolder}`
    /// is the worktree; a task that needs any other variable (`${file}`, `${input:x}`) cannot run without the editor
    /// and is not offered. Arguments are quoted; `options.cwd` becomes a `cd`. A task that only depends on others,
    /// and a hidden one, is not offered.
    public static func parseVSCodeTasks(_ text: String) -> [TaskSpec] {
        guard let object = jsoncObject(text), let entries = object["tasks"] as? [[String: Any]] else { return [] }
        return entries.compactMap { entry in
            var entry = entry
            if let mac = entry["osx"] as? [String: Any] { entry.merge(mac) { _, new in new } }
            guard let label = (entry["label"] as? String)?.nilIfEmpty,
                  (entry["type"] as? String ?? "shell") == "shell",
                  entry["hide"] as? Bool != true,
                  let program = entry["command"] as? String ?? (entry["command"] as? [String])?.joined(separator: " "),
                  let command = vscodeSubstitute(program)
            else { return nil }
            var words = [command]
            for argument in entry["args"] as? [Any] ?? [] {
                let value = (argument as? String) ?? ((argument as? [String: Any])?["value"] as? String)
                guard let value, let filled = vscodeSubstitute(value) else { return nil }
                words.append(ShellQuote.quote(filled))
            }
            var line = words.joined(separator: " ")
            if let options = entry["options"] as? [String: Any], let cwd = options["cwd"] as? String {
                guard let directory = vscodeSubstitute(cwd) else { return nil }
                if directory != "." { line = "cd \(ShellQuote.quote(directory)) && \(line)" }
            }
            return TaskSpec(name: label, command: line, source: .vscode, detail: line)
        }
    }

    /// `.vscode/launch.json` (JSONC): a launch configuration that is a plain program with arguments, of node or
    /// python, runs; anything else (an attach, a compound, another debug adapter, a pre-launch task, a variable heed
    /// cannot fill) is offered as one that opens in VS Code.
    public static func parseVSCodeLaunch(_ text: String) -> [TaskSpec] {
        guard let object = jsoncObject(text) else { return [] }
        var tasks: [TaskSpec] = []
        for entry in object["configurations"] as? [[String: Any]] ?? [] {
            guard let name = (entry["name"] as? String)?.nilIfEmpty else { continue }
            let type = entry["type"] as? String ?? "other"
            if let command = launchCommand(entry) {
                tasks.append(TaskSpec(
                    name: name, command: command, source: .vscode, detail: "launch.json · \(launchKind(type))"
                ))
            } else {
                tasks.append(TaskSpec(
                    name: name, command: "code .", source: .vscode, detail: "launch.json · \(launchKind(type))",
                    opensInEditor: true
                ))
            }
        }
        for compound in object["compounds"] as? [[String: Any]] ?? [] {
            guard let name = (compound["name"] as? String)?.nilIfEmpty else { continue }
            tasks.append(TaskSpec(
                name: name, command: "code .", source: .vscode, detail: "launch.json · compound",
                opensInEditor: true
            ))
        }
        return tasks
    }

    private static func launchKind(_ type: String) -> String {
        switch type {
        case "node", "pwa-node": "node"
        case "python", "debugpy": "python"
        default: type
        }
    }

    /// The command line for a node or python launch of a program with arguments, nil for any other.
    private static func launchCommand(_ entry: [String: Any]) -> String? {
        guard entry["request"] as? String == "launch" else { return nil }
        let unsupported = ["preLaunchTask", "envFile", "runtimeExecutable", "python", "pythonPath", "postDebugTask"]
        guard !unsupported.contains(where: { entry[$0] != nil }) else { return nil }
        var words: [String]
        switch entry["type"] as? String {
        case "node", "pwa-node":
            guard let program = entry["program"] as? String, let filled = vscodeSubstitute(program) else { return nil }
            guard let runtimeArgs = launchWords(entry["runtimeArgs"]) else { return nil }
            words = ["node"] + runtimeArgs + [ShellQuote.quote(filled)]
        case "python", "debugpy":
            if let program = entry["program"] as? String {
                guard let filled = vscodeSubstitute(program) else { return nil }
                words = ["python3", ShellQuote.quote(filled)]
            } else if let module = entry["module"] as? String, let filled = vscodeSubstitute(module) {
                words = ["python3", "-m", ShellQuote.quote(filled)]
            } else {
                return nil
            }
        default:
            return nil
        }
        guard let arguments = launchWords(entry["args"]) else { return nil }
        words += arguments
        var line = words.joined(separator: " ")
        if let environment = entry["env"] as? [String: Any], !environment.isEmpty {
            var assignments: [String] = []
            for key in environment.keys.sorted() {
                guard key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
                      let value = environment[key] as? String, let filled = vscodeSubstitute(value)
                else { return nil }
                assignments.append("\(key)=\(ShellQuote.quote(filled))")
            }
            line = "env \(assignments.joined(separator: " ")) \(line)"
        }
        if let cwd = entry["cwd"] as? String {
            guard let directory = vscodeSubstitute(cwd) else { return nil }
            if directory != "." { line = "cd \(ShellQuote.quote(directory)) && \(line)" }
        }
        return line
    }

    /// A JSON array of strings as quoted shell words; nil when it holds anything else or an unfillable variable. A
    /// missing value is no words.
    private static func launchWords(_ value: Any?) -> [String]? {
        guard let value else { return [] }
        guard let strings = value as? [String] else { return nil }
        var words: [String] = []
        for string in strings {
            guard let filled = vscodeSubstitute(string) else { return nil }
            words.append(ShellQuote.quote(filled))
        }
        return words
    }

    /// `${workspaceFolder}` is where the task runs (the worktree's root); text with any other variable is nil.
    static func vscodeSubstitute(_ text: String) -> String? {
        var result = text
        // The folder alone is `.`; before a path it is `.`, giving `./src/app.js`.
        result = result.replacingOccurrences(of: "${workspaceFolder}", with: ".")
        return result.contains("${") ? nil : result
    }

    private static func jsoncObject(_ text: String) -> [String: Any]? {
        guard let data = JSONC.strip(text).data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    // MARK: Built in

    /// The conventional commands of a toolchain the checkout has (`Cargo.toml`, `go.mod`, a solution or project
    /// file), marked built in, and only for a verb (`test`, `build`) that nothing in `defined` already covers: a task
    /// named for it (`test`, `test:unit`, `build-docs`), from any source, hides the built-in one, since the repo has
    /// its own way to do it.
    public static func builtInTasks(files: Set<String>, defined: [TaskSpec]) -> [TaskSpec] {
        func covers(_ verb: String) -> Bool {
            defined.contains { task in
                guard !task.builtIn else { return false }
                let name = task.name.lowercased()
                return name == verb || [":", "-", "_", ".", "/"].contains { name.hasPrefix(verb + $0) }
            }
        }
        var toolchains: [(source: TaskSource, commands: [(verb: String, command: String)])] = []
        if files.contains("Cargo.toml") {
            toolchains.append((.cargo, [("test", "cargo test"), ("build", "cargo build")]))
        }
        if files.contains("go.mod") {
            toolchains.append((.go, [("test", "go test ./..."), ("build", "go build ./...")]))
        }
        let dotnetFiles: Set<String> = ["sln", "slnx", "csproj", "fsproj"]
        if files.contains(where: { !$0.contains("/") && dotnetFiles.contains(($0 as NSString).pathExtension) }) {
            toolchains.append((.dotnet, [("test", "dotnet test"), ("build", "dotnet build")]))
        }
        return toolchains.flatMap { toolchain in
            toolchain.commands.filter { !covers($0.verb) }.map {
                TaskSpec(name: $0.command, command: $0.command, source: toolchain.source, builtIn: true)
            }
        }
    }
}

/// JSON with comments and trailing commas (`.vscode/*.json`, `deno.jsonc`) as plain JSON, string contents untouched.
enum JSONC {
    static func strip(_ text: String) -> String {
        let bytes = Array(text.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == UInt8(ascii: "\"") {
                let end = JSONText.skipString(bytes, index) ?? bytes.count
                out += bytes[index ..< min(end, bytes.count)]
                index = end
            } else if byte == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "/") {
                while index < bytes.count, bytes[index] != 10 {
                    index += 1
                }
            } else if byte == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "*") {
                index += 2
                while index + 1 < bytes.count,
                      !(bytes[index] == UInt8(ascii: "*") && bytes[index + 1] == UInt8(ascii: "/"))
                {
                    index += 1
                }
                index += 2
            } else {
                out.append(byte)
                index += 1
            }
        }
        return dropTrailingCommas(out)
    }

    /// A comma followed (past spaces) by `}` or `]` goes.
    private static func dropTrailingCommas(_ bytes: [UInt8]) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == UInt8(ascii: "\"") {
                let end = min(JSONText.skipString(bytes, index) ?? bytes.count, bytes.count)
                out += bytes[index ..< end]
                index = end
                continue
            }
            if byte == UInt8(ascii: ",") {
                let next = JSONText.skipSpace(bytes, index + 1)
                if next < bytes.count, bytes[next] == UInt8(ascii: "}") || bytes[next] == UInt8(ascii: "]") {
                    index += 1
                    continue
                }
            }
            out.append(byte)
            index += 1
        }
        return String(decoding: out, as: UTF8.self)
    }
}
