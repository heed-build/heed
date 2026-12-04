import Foundation

/// A review comment as GitHub stores it (markdown, with HTML comments, `<details>`, images and suggestion fences)
/// turned
/// into what a reader wants under a line of code: paragraphs of plain text, and code kept as code. Nothing here is
/// rendered by a web view; the modal draws the blocks in its own type.
public enum ReadableComment {
    public enum Block: Hashable, Sendable {
        case text(String)
        /// A fenced block. `suggestion` is GitHub's "suggested change".
        case code(String, suggestion: Bool)
    }

    public static func blocks(_ markdown: String) -> [Block] {
        let source = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        let visible = replace(source, #"<!--[\s\S]*?-->"#, with: "")
        var blocks: [Block] = []
        var paragraph: [String] = []
        var code: [String] = []
        var fence: (marker: String, suggestion: Bool)?

        func flushParagraph() {
            let text = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { blocks.append(.text(text)) }
            paragraph = []
        }
        func flushCode() {
            if let open = fence { blocks.append(.code(code.joined(separator: "\n"), suggestion: open.suggestion)) }
            code = []
            fence = nil
        }

        for raw in visible.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                if trimmed.hasPrefix(open.marker) { flushCode() } else { code.append(line) }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flushParagraph()
                let marker = String(trimmed.prefix(3))
                let info = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased()
                fence = (marker, info.hasPrefix("suggestion"))
                continue
            }
            if trimmed.isEmpty {
                flushParagraph()
            } else if let readable = inline(line) {
                paragraph.append(readable)
            }
        }
        // An unclosed fence is still code: the comment was cut off, not the reader's problem.
        flushCode()
        flushParagraph()
        return blocks
    }

    /// The comment as one plain string: blocks separated by a blank line, a suggestion introduced as such.
    public static func plain(_ markdown: String) -> String {
        blocks(markdown).map { block in
            switch block {
            case let .text(text): text
            case let .code(code, suggestion): (suggestion ? "Suggested change:\n" : "") + code
            }
        }.joined(separator: "\n\n")
    }

    /// One line of prose without its markup; nil when nothing is left (a rule, an empty tag).
    private static func inline(_ line: String) -> String? {
        var text = line
        text = replace(text, #"^\s{0,3}#{1,6}\s+"#, with: "")
        text = replace(text, #"^\s*>\s?"#, with: "")
        text = replace(text, #"^(\s*)[-*+]\s+(\[[ xX]\]\s+)?"#, with: "$1• ")
        text = replace(text, #"<br\s*/?>"#, with: "\n")
        text = replace(text, #"</?[A-Za-z][^>]*>"#, with: "")
        text = replace(text, #"!\[([^\]]*)\]\([^)]*\)"#, with: "$1")
        text = replace(text, #"\[([^\]]+)\]\([^)]*\)"#, with: "$1")
        text = replace(text, #"(\*\*|__)(.+?)\1"#, with: "$2")
        text = replace(text, #"(?<![\w*])\*(?!\s)([^*]+?)\*(?![\w*])"#, with: "$1")
        text = replace(text, #"`([^`]+)`"#, with: "$1")
        text = text.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&nbsp;", with: " ")
        let rule = text.trimmingCharacters(in: .whitespaces)
        if rule.isEmpty || rule.allSatisfy({ "-*_=".contains($0) }) && rule.count >= 3 { return nil }
        return text
    }

    private static func replace(_ text: String, _ pattern: String, with template: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return expression.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
