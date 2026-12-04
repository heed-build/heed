import Foundation

/// A `http(s)://localhost:…` address a terminal printed, as a dev server does when it starts.
public struct PrintedURL: Hashable, Sendable {
    public var scheme: String
    public var port: UInt16
    /// The path and query it printed, starting with `/` (`/` when none).
    public var path: String

    public init(scheme: String, port: UInt16, path: String = "/") {
        self.scheme = scheme
        self.port = port
        self.path = path
    }
}

/// Reads loopback addresses out of terminal text. Only `localhost`, `127.0.0.1`, `[::1]` and `0.0.0.0` count (the
/// last is what a server prints when it listens everywhere, and opens on loopback): anything printed about another
/// host is not heed's to open.
public enum PrintedURLs {
    /// The most of the text read, counted from its end: the newest output.
    public static let textLimit = 64 * 1024
    /// The most addresses kept from one reading.
    public static let limit = 16

    private static let pattern = try? NSRegularExpression(
        pattern: #"\b(https?)://(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])(?::(\d{1,5}))?(/[^\s"'<>)\]]{0,200})?"#,
        options: [.caseInsensitive]
    )

    /// The addresses in `text`, one per port (the last one printed wins), the newest last.
    public static func extract(from text: String) -> [PrintedURL] {
        guard let pattern else { return [] }
        // Terminal output carries colour and cursor codes: read it as the UI would.
        let clean = ExternalText.strip(String(text.suffix(textLimit)))
        let nsText = clean as NSString
        var byPort: [UInt16: (index: Int, url: PrintedURL)] = [:]
        for (index, match) in pattern.matches(in: clean, range: NSRange(location: 0, length: nsText.length))
            .enumerated()
        {
            let scheme = nsText.substring(with: match.range(at: 1)).lowercased()
            let portRange = match.range(at: 3)
            let port: UInt16
            if portRange.location != NSNotFound {
                guard let value = UInt16(nsText.substring(with: portRange)), value > 0 else { continue }
                port = value
            } else {
                port = scheme == "https" ? 443 : 80
            }
            let pathRange = match.range(at: 4)
            let path = pathRange.location == NSNotFound ? "/" : trimmed(nsText.substring(with: pathRange))
            byPort[port] = (index, PrintedURL(scheme: scheme, port: port, path: path))
        }
        return Array(byPort.values.sorted { $0.index < $1.index }.suffix(limit).map(\.url))
    }

    /// A path without the punctuation a sentence puts after an address.
    private static func trimmed(_ path: String) -> String {
        var path = path
        while let last = path.last, ".,;:!?".contains(last) {
            path.removeLast()
        }
        return path.isEmpty ? "/" : path
    }
}
