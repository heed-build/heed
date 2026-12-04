import Foundation

/// What can be done about a failure besides trying again: a change heed may make by itself, safely, before the retry.
public enum DiagnosticFix: Equatable, Sendable {
    /// A ref named `refs/heed` or `refs/heed/archive` is in the way of the archive refs under it. Archives live one
    /// level deeper, so deleting that ref never loses saved work.
    case clearArchiveNameClash(repo: RepoRecord, ref: String)

    public static let label = "Fix and retry all"

    /// The ref names heed may delete to make room: the two that are never an archive.
    public static func clearable(_ ref: String) -> Bool { ref == "refs/heed" || ref == "refs/heed/archive" }

    public func apply() async throws {
        switch self {
        case let .clearArchiveNameClash(repo, ref):
            guard Self.clearable(ref) else { return }
            _ = try await ProcessRunner.output(
                on: repo.location, "git", ["-C", repo.path, "update-ref", "-d", ref],
                timeout: .seconds(30), caller: "diagnostic.fix"
            )
        }
    }
}

/// What runs again when you press Retry: the app maps it to the producer.
public enum DiagnosticRetry: Equatable, Sendable {
    case cleanup
    case toolchain(paneID: String)
}

/// A failure told the way the message log shows it: a short headline, then what happened, why in plain words, the exact
/// command, its real output, the actions, and the items it touched folded underneath. Built by the producer (cleanup,
/// the first-run steps); the notice model only carries it.
public struct Diagnostic: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        /// What it was about: a worktree's path, an archive's name.
        public var subject: String
        /// Its own reason; the log says "same reason" when it equals the diagnostic's lead reason.
        public var reason: String
        /// A folder a shell may open in; nil when it is gone or on another machine.
        public var shellPath: String?

        public init(subject: String, reason: String, shellPath: String? = nil) {
            self.subject = subject
            self.reason = reason
            self.shellPath = shellPath
        }

        /// The path cut to its last two folders, so a row never needs the whole path (the full one is the tooltip).
        public var label: String {
            guard subject.hasPrefix("/") else { return subject }
            return subject.split(separator: "/").suffix(2).joined(separator: "/")
        }
    }

    /// The log's title: `Cleanup skipped 11 worktrees`.
    public var headline: String
    /// The status bar's line, short, with the cause when it fits: `Cleanup skipped 11 worktrees · work could not be
    /// saved`.
    public var summary: String
    public var what: String
    public var why: String?
    /// The exact command that ran, as typed.
    public var command: String?
    /// How it ended and what it printed (the end of it).
    public var output: String?
    public var fix: DiagnosticFix?
    public var retry: DiagnosticRetry?
    /// The reason the lead group shares.
    public var leadReason: String
    public var items: [Item]

    /// Items shown before "and N more".
    public static let shownItems = 3
    /// Lines of output kept: the end of it, where the cause is.
    public static let outputLines = 6

    public init(
        headline: String, summary: String, what: String, why: String? = nil, command: String? = nil,
        output: String? = nil, fix: DiagnosticFix? = nil, retry: DiagnosticRetry? = nil, leadReason: String = "",
        items: [Item] = []
    ) {
        self.headline = headline
        self.summary = summary
        self.what = what
        self.why = why
        self.command = command
        self.output = output
        self.fix = fix
        self.retry = retry
        self.leadReason = leadReason
        self.items = items
    }

    /// The items the log lists, all of them or the first few.
    public func shown(expanded: Bool) -> [Item] { expanded ? items : Array(items.prefix(Self.shownItems)) }

    public var hiddenCount: Int { max(0, items.count - Self.shownItems) }

    /// What an item says beside its name.
    public func note(_ item: Item) -> String { item.reason == leadReason ? "same reason" : item.reason }

    /// The first item a shell can open in, for the key.
    public var firstShellPath: String? { items.lazy.compactMap(\.shellPath).first }

    /// The end of some output: a banner or blank lines never push the cause out, and a long dump is cut to its tail.
    public static func tail(_ text: String, lines: Int = outputLines) -> String {
        let kept = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return kept.suffix(lines).joined(separator: "\n")
    }

    /// Copy diagnostics: everything the entry shows, as plain text for a bug report. Paths and commands only; the
    /// output is what the command printed.
    public var copyText: String {
        var lines = [headline, "", "What happened: \(what)"]
        if let why { lines.append("Why: \(why)") }
        if let command { lines.append("What ran: \(command)") }
        if let output { lines.append("Output: \(output)") }
        if !items.isEmpty {
            lines.append("")
            lines.append("Items (\(items.count)):")
            for item in items {
                lines.append("- \(item.subject) · \(note(item))")
            }
        }
        return lines.joined(separator: "\n")
    }
}

public extension Diagnostic {
    /// A first-run step that did not pass, told for the log: the command, how it ended, the end of its output.
    static func toolchain(
        step: ToolchainStep, failure: ToolchainFailure, repo: String, worktree: String, paneID: String
    ) -> Diagnostic {
        let why: String? = switch failure.kind {
        case .offline: "The network did not answer."
        case .notFound: "\(failure.command.split(separator: " ").first.map(String.init) ?? "The command") is not installed, or not on the path heed uses."
        case .permission: "The system refused to let it write there."
        case .auth: "The registry wants a login and refused this one."
        case .diskFull: "There is no space left on the disk."
        case .other: failure.firstLine
        }
        let how = failure.status.map { "exit \($0)" } ?? failure.reason
        let tail = tail(failure.output)
        let title = step.title
        return Diagnostic(
            headline: "\(repo): \(title)",
            summary: "\(repo): \(title)",
            what: "The agent started anyway and was told this did not run.",
            why: why,
            command: failure.command,
            output: tail.isEmpty ? how : "\(how) · \(tail.replacingOccurrences(of: "\n", with: " · "))",
            retry: .toolchain(paneID: paneID),
            leadReason: title,
            items: [Item(subject: worktree, reason: title, shellPath: worktree)]
        )
    }
}
