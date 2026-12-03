import Foundation

/// `heed memory search`, from the words to the lines it prints.
public enum RecallQuery {
    /// Search across every org (public-origin rows of the others) rather than this one only.
    public static let everywhereFlag = "--all-orgs"

    /// The words to search for, and whether `--all-orgs` was given. The flag carries no org name: which org is asking
    /// is the session's, never the request's.
    public static func parse(_ words: [String]) -> (text: String, everywhere: Bool) {
        (words.filter { $0 != everywhereFlag }.joined(separator: " "), words.contains(everywhereFlag))
    }

    /// One line per hit: `ledger: Title: the text around the match`. A row from another org says which, and a row of
    /// somebody else's text says so.
    public static func lines(_ hits: [RecallHit], caller: String) -> [String] {
        hits.map { hit in
            var line = "\(hit.kind.rawValue): \(hit.title)"
            let snippet = hit.snippet.replacingOccurrences(of: "\n", with: " ")
            if !snippet.isEmpty, snippet != hit.title { line += ": \(snippet)" }
            if hit.org != caller { line += " [\(MindmapInstance.title(hit.org)), public]" }
            if hit.external { line += " (written by others)" }
            return line
        }
    }
}
