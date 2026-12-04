import Foundation

/// What heed takes from a page a local server sent: its title and where its icon is. The page is someone else's
/// text, so it is only ever read, never rendered or run: the title becomes `ExternalText`, the icon link is checked
/// against the page's own host and port by `PortProbe` before anything fetches it.
public enum PageSniffer {
    /// The longest title kept, in characters.
    public static let titleLimit = 120
    /// How much of a page is read (the head is all that is needed).
    public static let pageByteLimit = 64 * 1024

    /// The page's title, as external text; nil when there is none.
    public static func title(in html: String) -> ExternalText? {
        guard let range = html.range(of: "<title", options: [.caseInsensitive]),
              let open = html[range.upperBound...].firstIndex(of: ">")
        else { return nil }
        let rest = html[html.index(after: open)...]
        guard let close = rest.range(of: "</title", options: [.caseInsensitive]) else { return nil }
        let raw = decodeEntities(String(rest[..<close.lowerBound]))
        let text = ExternalText(raw, source: .pageTitle, author: .unknown).oneLine
        let trimmed = ExternalText(
            text.display.split(whereSeparator: { $0.isWhitespace }).joined(separator: " "),
            source: .pageTitle, author: .unknown
        )
        return trimmed.isEmpty ? nil : trimmed.firstLine(limit: titleLimit)
    }

    /// The icon links of a page, best first: `rel` icon or shortcut icon, then apple-touch-icon. An SVG is skipped
    /// (it can carry script, and the decoder reads bitmaps only).
    public static func iconLinks(in html: String) -> [String] {
        var icons: [String] = []
        var touch: [String] = []
        var search = html[...]
        while let start = search.range(of: "<link", options: [.caseInsensitive]) {
            let after = search[start.upperBound...]
            guard let end = after.firstIndex(of: ">") else { break }
            let attributes = parseAttributes(String(after[..<end]))
            search = after[after.index(after: end)...]
            guard let href = attributes["href"], !href.isEmpty, href.count < 2048 else { continue }
            let rel = Set((attributes["rel"] ?? "").lowercased().split(whereSeparator: { $0.isWhitespace })
                .map(String.init))
            let type = attributes["type"]?.lowercased() ?? ""
            if type.contains("svg") || href.lowercased().split(separator: "?").first?
                .hasSuffix(".svg") == true { continue }
            if rel.contains("icon") {
                icons.append(href)
            } else if rel.contains("apple-touch-icon") {
                touch.append(href)
            }
        }
        return icons + touch
    }

    static func parseAttributes(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        let scalars = Array(text.unicodeScalars)
        var index = 0
        func skipSpace() { while index < scalars.count,
                                 CharacterSet.whitespacesAndNewlines.contains(scalars[index])
            {
                index += 1
            }
        }
        while index < scalars.count {
            skipSpace()
            var name = ""
            while index < scalars.count, !CharacterSet.whitespacesAndNewlines.contains(scalars[index]),
                  scalars[index] != "=", scalars[index] != "/"
            {
                name.unicodeScalars.append(scalars[index])
                index += 1
            }
            if name.isEmpty { index += 1; continue }
            skipSpace()
            var value = ""
            if index < scalars.count, scalars[index] == "=" {
                index += 1
                skipSpace()
                if index < scalars.count, scalars[index] == "\"" || scalars[index] == "'" {
                    let quote = scalars[index]
                    index += 1
                    while index < scalars.count, scalars[index] != quote {
                        value.unicodeScalars.append(scalars[index])
                        index += 1
                    }
                    index += 1
                } else {
                    while index < scalars.count, !CharacterSet.whitespacesAndNewlines.contains(scalars[index]) {
                        value.unicodeScalars.append(scalars[index])
                        index += 1
                    }
                }
            }
            result[name.lowercased()] = decodeEntities(value)
        }
        return result
    }

    /// The few entities a title uses, and numeric ones; anything else stays as written.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        var rest = text[...]
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let tail = rest[amp...]
            if let semi = tail.prefix(10).firstIndex(of: ";") {
                let name = String(tail[tail.index(after: tail.startIndex) ..< semi])
                if let decoded = entity(name) {
                    out += decoded
                    rest = tail[tail.index(after: semi)...]
                    continue
                }
            }
            out.append("&")
            rest = tail.dropFirst()
        }
        return out + rest
    }

    private static func entity(_ name: String) -> String? {
        switch name {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        case "nbsp": return " "
        default:
            var digits = Substring(name)
            guard digits.hasPrefix("#") else { return nil }
            digits = digits.dropFirst()
            let value = digits.hasPrefix("x") || digits.hasPrefix("X")
                ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            return value.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
    }
}
