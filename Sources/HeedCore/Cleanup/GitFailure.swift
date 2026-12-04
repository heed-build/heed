import Foundation

/// What a failed git call means in plain words, for the places that tell you why something was skipped. The raw
/// stderr stays available as the detail; this is the one-line reason that identical failures group under.
public enum GitFailure {
    /// "the folder is gone", "git is busy in that repository", and so on; `git failed (exit 128)` when nothing is
    /// recognised, and the error's own text for what is not a git failure.
    public static func reason(_ error: Error) -> String {
        guard let failure = error as? ProcessError else { return "\(error)" }
        let text = (failure.result?.stderr ?? "").lowercased()
        func has(_ needles: String...) -> Bool { needles.contains { text.contains($0) } }
        if has("cannot change to", "not a git repository", "is not a working tree", "no such file or directory") {
            return "the folder is gone"
        }
        if has("cannot lock ref", "exists; cannot create", "there is a directory", "is a directory") {
            return "its saved-work name clashes with another saved name"
        }
        if has("unable to auto-detect email", "please tell me who you are", "empty ident", "author identity unknown") {
            return "git has no name or email configured"
        }
        if has(".lock", "another git process", "unable to lock") { return "git is busy in that repository" }
        if has("permission denied", "operation not permitted", "read-only file system") {
            return "no permission to write there"
        }
        if let status = failure.result?.status { return "git failed (exit \(status))" }
        return failure.reason
    }

    /// The command that ran, as typed; nil for an error that is not a process.
    public static func command(_ error: Error) -> String? { (error as? ProcessError)?.command }

    /// How it ended and the end of what it printed: `exit 128 · fatal: cannot lock ref ...`.
    public static func output(_ error: Error) -> String? {
        guard let failure = error as? ProcessError else { return nil }
        let printed = Diagnostic.tail((failure.result?.stderr ?? "") + "\n" + (failure.result?.stdout ?? ""))
            .replacingOccurrences(of: "\n", with: " · ")
        let how = failure.result.map { "exit \($0.status)" } ?? failure.reason
        return printed.isEmpty ? how : "\(how) · \(printed)"
    }

    /// The reason in a sentence a person reads, for the log's Why line; nil when the reason says it all.
    public static func why(_ error: Error) -> String? {
        if let ref = clashingRef(error) {
            return "git could not create the saved-work ref: a ref named \(ref) is already in the way."
        }
        switch reason(error) {
        case "the folder is gone": return "The worktree folder no longer exists, so git could not read it."
        case "git has no name or email configured": return "git needs a name and email to save work, and none is set."
        case "git is busy in that repository": return "Another git process holds a lock on the repository."
        case "no permission to write there": return "The system refused to let git write there."
        default: return nil
        }
    }

    /// The ref git names as already existing when it cannot create a ref under it (`'refs/heed/archive' exists; cannot
    /// create ...`).
    static func clashingRef(_ error: Error) -> String? {
        guard let text = (error as? ProcessError)?.result?.stderr,
              let end = text.range(of: "' exists; cannot create"),
              let start = text[..<end.lowerBound].lastIndex(of: "'") else { return nil }
        let ref = String(text[text.index(after: start) ..< end.lowerBound])
        return ref.hasPrefix("refs/") ? ref : nil
    }

    /// The fix heed may make for this failure in `repo`: nothing unless the clash is a ref that is never an archive.
    public static func fix(_ error: Error, in repo: RepoRecord) -> DiagnosticFix? {
        guard let ref = clashingRef(error), DiagnosticFix.clearable(ref) else { return nil }
        return .clearArchiveNameClash(repo: repo, ref: ref)
    }
}
