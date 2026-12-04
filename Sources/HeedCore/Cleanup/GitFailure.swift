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
}
