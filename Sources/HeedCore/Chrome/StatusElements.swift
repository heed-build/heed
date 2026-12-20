import Foundation

/// The two elements the status card carries before its hints: where the session works, and what it changed.
public enum StatusElements {
    /// A path cut from the left to fit `columns`, keeping whole folders: `../wt/docs-builder/work-53441`. The home
    /// folder is `~`. A path that fits is returned as it is.
    public static func shorten(_ path: String, home: String = Paths.home, columns: Int) -> String {
        let tilde = path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
        guard tilde.count > columns else { return tilde }
        let parts = tilde.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        var kept: [String] = []
        var length = 3
        for part in parts.reversed() {
            let added = part.count + 1
            if length + added > columns, !kept.isEmpty { break }
            kept.insert(part, at: 0)
            length += added
        }
        return "../" + kept.joined(separator: "/")
    }

    /// The worktree element: its path, shortened, and how far it is from its upstream. nil counts show as `↑0 ↓0`.
    public struct Worktree: Equatable, Sendable {
        public var path: String
        public var ahead: Int
        public var behind: Int

        public init(path: String, ahead: Int = 0, behind: Int = 0) {
            self.path = path
            self.ahead = ahead
            self.behind = behind
        }

        public var counts: String { "↑\(ahead) ↓\(behind)" }
        public func shown(columns: Int, home: String = Paths.home) -> String {
            StatusElements.shorten(path, home: home, columns: columns)
        }
    }

    /// The diff element: files changed against the base, lines added and removed.
    public struct Diff: Equatable, Sendable {
        public var files: Int
        public var added: Int
        public var removed: Int

        public init(files: Int, added: Int, removed: Int) {
            self.files = files
            self.added = added
            self.removed = removed
        }

        public var filesText: String { "\(files) file\(files == 1 ? "" : "s")" }
        public var addedText: String { "+\(added)" }
        public var removedText: String { "−\(removed)" }
        /// For a tooltip and for VoiceOver.
        public var text: String { "\(filesText) \(addedText) \(removedText)" }
    }
}

/// The worktree element's menu: where the worktree is to go, and the two actions that change it, each one safe by
/// construction (an update only fast-forwards, a push only sends the session's own branch, never forced).
public enum WorktreeMenu {
    public struct Entry: Equatable, Sendable {
        public var command: String
        public var title: String
        /// What is shown beside the title, when the action has a number to name.
        public var detail: String?
        public var enabled: Bool
        /// A line between this and the entry before it.
        public var separated: Bool
    }

    public static func entries(
        ahead: Int, behind: Int, hasUpstream: Bool, isBranchOwn: Bool, base: String?
    ) -> [Entry] {
        let basis = base ?? "its upstream"
        return [
            Entry(command: "worktree.reveal", title: "Reveal in Finder", enabled: true, separated: false),
            Entry(command: "worktree.copy", title: "Copy path", enabled: true, separated: false),
            Entry(command: "worktree.shell", title: "Open a shell here", enabled: true, separated: false),
            Entry(command: "worktree.editor", title: "Open in editor", enabled: true, separated: false),
            Entry(
                command: "worktree.update", title: "Update from \(basis)",
                detail: behind > 0 ? "\(behind) behind" : nil,
                enabled: canUpdate(behind: behind, hasUpstream: hasUpstream), separated: true
            ),
            Entry(
                command: "worktree.push", title: "Push",
                detail: ahead > 0 ? "\(ahead) to push" : (hasUpstream ? "nothing to push" : "not pushed yet"),
                enabled: canPush(ahead: ahead, hasUpstream: hasUpstream, isBranchOwn: isBranchOwn), separated: false
            ),
        ]
    }

    /// Where the menu's cursor starts when the sync button opens it: the first of update and push that can run, else
    /// the
    /// top.
    public static func syncCursor(_ entries: [Entry]) -> Int {
        entries.firstIndex { ($0.command == "worktree.update" || $0.command == "worktree.push") && $0.enabled } ?? 0
    }

    /// An update needs an upstream and something behind it.
    public static func canUpdate(behind: Int, hasUpstream: Bool) -> Bool { hasUpstream && behind > 0 }

    /// A push needs something to send, or a branch with no upstream yet; and the branch must be the session's own
    /// (never the repo's default branch, never a detached HEAD).
    public static func canPush(ahead: Int, hasUpstream: Bool, isBranchOwn: Bool) -> Bool {
        isBranchOwn && (ahead > 0 || !hasUpstream)
    }

    /// The git arguments of the push: the branch to its own name on the remote, no force. `-u` makes the first push
    /// set the upstream.
    public static func pushArguments(path: String, branch: String, hasUpstream: Bool) -> [String] {
        ["-C", path, "push"] + (hasUpstream ? [] : ["-u"]) + ["origin", "\(branch):refs/heads/\(branch)"]
    }

    /// The git arguments of the update: a fast-forward and nothing else, so a diverged branch is refused, not merged.
    public static func updateArguments(path: String) -> [String] {
        ["-C", path, "merge", "--ff-only", "@{u}"]
    }
}
