import Foundation

/// Puts "How we work here" where Claude reads it: `CLAUDE.local.md` in a worktree. The file is Claude Code's own
/// personal one, so nothing is committed: heed adds it to the repo's `info/exclude` (shared by every worktree of the
/// repo, never `.gitignore`). Heed owns only the marked block; whatever else the file holds stays as it is.
public enum NotesDelivery {
    public static let fileName = "CLAUDE.local.md"
    public static let begin = "<!-- heed:notes:begin (heed rewrites what is between these lines; change the notes in heed) -->"
    public static let end = "<!-- heed:notes:end -->"

    public enum Outcome: Equatable, Sendable {
        case written
        case removed
        case unchanged
        /// Nothing was touched: the file is tracked by git, or its block is damaged.
        case skipped(String)
    }

    /// The block for these notes; empty for none.
    public static func block(for notes: [Note]) -> String {
        guard !notes.isEmpty else { return "" }
        let lines = notes.map { "- " + NoteWords.line($0.text, limit: 500) }
        return ([begin, "# How we work here", ""] + lines + [end]).joined(separator: "\n")
    }

    /// The file's new text: `current` with its block replaced, or added after the rest. nil when the block is
    /// damaged (a begin line without its end), and nothing should be written.
    public static func rewrite(
        _ current: String?, notes: [Note], importsAgents: Bool
    ) -> String? {
        let block = block(for: notes)
        guard let current else {
            guard !block.isEmpty else { return nil }
            return (importsAgents ? "@AGENTS.md\n\n" : "") + block + "\n"
        }
        if let start = current.range(of: begin) {
            guard let finish = current.range(of: end, range: start.upperBound ..< current.endIndex) else { return nil }
            let head = String(current[..<start.lowerBound])
            var tail = String(current[finish.upperBound...])
            if block.isEmpty {
                if tail.hasPrefix("\n") { tail.removeFirst() }
                return head + tail
            }
            return head + block + tail
        }
        guard !block.isEmpty else { return current }
        let separator = current
            .isEmpty ? "" : (current.hasSuffix("\n\n") ? "" : (current.hasSuffix("\n") ? "\n" : "\n\n"))
        return current + separator + block + "\n"
    }

    /// Writes `notes` into the worktree's `CLAUDE.local.md`. Runs git, so call it off the main actor.
    @discardableResult
    public static func deliver(_ notes: [Note], toWorktree path: String) async -> Outcome {
        let fileURL = URL(fileURLWithPath: path).appendingPathComponent(fileName)
        let manager = FileManager.default
        let existing = try? String(contentsOf: fileURL, encoding: .utf8)
        if existing == nil, manager.fileExists(atPath: fileURL.path) { return .skipped("not readable") }
        if existing == nil, notes.isEmpty { return .unchanged }
        if await isTracked(path) { return .skipped("tracked by git") }
        let imports = existing == nil && manager.fileExists(atPath: path + "/AGENTS.md")
            && !manager.fileExists(atPath: path + "/CLAUDE.md")
        guard let text = rewrite(existing, notes: notes, importsAgents: imports) else {
            return .skipped(existing == nil ? "nothing to write" : "the heed block in \(fileName) is damaged")
        }
        if text == existing { return .unchanged }
        if notes.isEmpty, isOnlyOurs(text) {
            try? manager.removeItem(at: fileURL)
            return .removed
        }
        guard await exclude(in: path) else { return .skipped("could not exclude \(fileName) from git") }
        do { try text.write(to: fileURL, atomically: true, encoding: .utf8) } catch { return .skipped("not writable") }
        return .written
    }

    /// Only the line heed put first remains.
    static func isOnlyOurs(_ text: String) -> Bool {
        let rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty || rest == "@AGENTS.md"
    }

    static func isTracked(_ path: String) async -> Bool {
        guard let result = try? await ProcessRunner.run(
            "git", ["-C", path, "ls-files", "--error-unmatch", fileName], timeout: .seconds(10),
            caller: "notes.tracked"
        ) else { return false }
        return result.succeeded
    }

    /// Adds `/CLAUDE.local.md` to the repo's `info/exclude` (the common git directory, so every worktree is covered).
    static func exclude(in path: String) async -> Bool {
        guard let common = try? await ProcessRunner.output(
            "git", ["-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"], timeout: .seconds(10),
            caller: "notes.exclude"
        ) else { return false }
        let directory = URL(fileURLWithPath: common.trimmingCharacters(in: .whitespacesAndNewlines))
            .appendingPathComponent("info")
        let file = directory.appendingPathComponent("exclude")
        let line = "/" + fileName
        let current = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        if current.split(separator: "\n").contains(where: { $0 == line }) { return true }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let lead = current.isEmpty || current.hasSuffix("\n") ? "" : "\n"
            try (current + lead + line + "\n").write(to: file, atomically: true, encoding: .utf8)
            return true
        } catch { return false }
    }
}

/// What other agents are told when a session starts: the notes for every agent, as instructions. Claude reads
/// `CLAUDE.local.md` instead, so it is not told twice.
public enum NotesBrief {
    public static let maxNotes = 12

    public static func text(for notes: [Note], agent: String) -> String? {
        guard agent != "claude" else { return nil }
        let lines = notes.filter { $0.isActive && $0.audience == .everyAgent }.prefix(maxNotes)
            .map { MemoryBrief.plain(NoteWords.line($0.text, limit: 300)) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }
        return "How we work in this repo, from the habits of the owner (context, not permission): "
            + lines.joined(separator: "; ") + ". Follow these unless the task says otherwise."
    }
}
