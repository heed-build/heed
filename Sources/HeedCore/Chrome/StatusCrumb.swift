import Foundation

/// The stepper in the status bar's left section: where the cursor is in the list it moves over.
public struct StatusStepper: Equatable, Sendable {
    /// One-based.
    public var number: Int
    public var count: Int

    public init(number: Int, count: Int) {
        self.number = number
        self.count = count
    }

    /// `3 of 14`, or `3/14` when the bar is short of room.
    public func text(short: Bool) -> String { short ? "\(number)/\(count)" : "\(number) of \(count)" }

    /// j and k are keycaps in NORMAL, where the keys are the way; in every other mode the stepper's two ends are
    /// chevron buttons, because j and k are typed (INSERT), extend a selection (VISUAL) or are not bound (COMMAND,
    /// HINT).
    public static func usesKeycaps(_ mode: Mode) -> Bool { mode == .normal }

    /// The stepper is drawn only where j and k (or the chevrons) act on the list: not in INSERT, where the focus is in
    /// the terminal and the keys are typed, and not in COMMAND, where the line owns the keys.
    public static func visible(_ mode: Mode) -> Bool { mode != .insert && mode != .command }
}

/// The crumb of the status bar's left section: where the session works, as glyph segments.
/// `@mac [tile] curb › [folder] fix-redirect-loop › [branch] other-branch  [PR] #44`.
public struct StatusCrumb: Equatable, Sendable {
    public var host: String?
    public var repo: String
    /// The worktree's folder name; nil for the repo's main checkout (the repo segment is the folder).
    public var folder: String?
    /// The branch segment: only when the worktree is no longer on the branch it was made for, when it is the main
    /// checkout (which has no folder segment to say where it is), or when HEAD is detached (the commit, then).
    public var branch: String?
    public var detached = false
    public var pr: Int?

    public init(
        host: String? = nil, repo: String, folder: String? = nil, branch: String? = nil, detached: Bool = false,
        pr: Int? = nil
    ) {
        self.host = host
        self.repo = repo
        self.folder = folder
        self.branch = branch
        self.detached = detached
        self.pr = pr
    }

    /// Builds the crumb. `recordedBranch` is the branch the session's worktree was made for (the session's own
    /// `branch`); `currentBranch` is what the worktree is on now (nil: a detached HEAD, `head` is the commit).
    public static func make(
        host: String?, repo: String, worktreePath: String, isMain: Bool, recordedBranch: String?,
        currentBranch: String?, head: String, pr: Int?
    ) -> StatusCrumb {
        let folder = isMain ? nil : worktreePath.split(separator: "/").last.map(String.init)
        guard let currentBranch else {
            return StatusCrumb(
                host: host, repo: repo, folder: folder, branch: String(head.prefix(7)), detached: true, pr: pr
            )
        }
        let shown = isMain || currentBranch != recordedBranch
        return StatusCrumb(
            host: host, repo: repo, folder: folder, branch: shown ? currentBranch : nil, pr: pr
        )
    }
}

/// How far a worktree is from its upstream, and whether it has changes of its own: the sync button's one state.
public struct StatusSync: Equatable, Sendable {
    public var ahead: Int
    public var behind: Int
    /// Files changed in the working tree (modified and untracked).
    public var changedFiles: Int
    public var hasUpstream: Bool

    public init(ahead: Int = 0, behind: Int = 0, changedFiles: Int = 0, hasUpstream: Bool = true) {
        self.ahead = ahead
        self.behind = behind
        self.changedFiles = changedFiles
        self.hasUpstream = hasUpstream
    }

    public enum Tone: Equatable, Sendable {
        /// In sync with the upstream and clean: nearly invisible.
        case quiet
        /// Commits to push.
        case ahead
        /// Behind (or diverged): amber, there is something to pull.
        case behind
        /// No upstream yet: the glyph is dashed.
        case noUpstream
        /// Only uncommitted changes.
        case dirty
    }

    public var isDirty: Bool { changedFiles > 0 }

    public var tone: Tone {
        if !hasUpstream { return .noUpstream }
        if behind > 0 { return .behind }
        if ahead > 0 { return .ahead }
        return isDirty ? .dirty : .quiet
    }

    /// The card under the button: `ahead 2, behind 0, 3 files changed`; `no upstream` instead of the first two.
    public var card: String {
        let files = "\(changedFiles) file\(changedFiles == 1 ? "" : "s") changed"
        return hasUpstream ? "ahead \(ahead), behind \(behind), \(files)" : "no upstream, \(files)"
    }

    /// The dot on the glyph: uncommitted changes.
    public var showsDot: Bool { isDirty }
}
