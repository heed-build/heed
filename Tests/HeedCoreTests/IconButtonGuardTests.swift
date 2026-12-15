import Foundation
import Testing

/// A control whose face is only a glyph is an `IconButton` or an `IconMenu` (`Sources/HeedApp/Theme/IconButton.swift`),
/// so size, weight, radius, hover, press and the tooltip come from one place. This reads the app's source (it cannot be
/// linked here) and fails an `Image(systemName:)` that is itself clicked: a `.tap`, `.clickRuns` or `.onTapGesture` in
/// its modifier chain, or the whole label of a `Button` or `Menu`. A justified exception goes in
/// `scripts/icon-button.allow` as `path | text on the Image line | reason`; the reason is required.
enum IconButtonLint {
    struct Finding: CustomStringConvertible, Equatable {
        let file: String
        let line: Int
        let text: String
        var description: String { "\(file):\(line): a bare clickable glyph, use IconButton/IconMenu: \(text)" }
    }

    static let clicks = [".tap(", ".tap {", ".clickRuns(", ".onTapGesture", ".simultaneousGesture(TapGesture"]

    static func findings(file: String, text: String) -> [Finding] {
        if file.hasSuffix("Theme/IconButton.swift") { return [] }
        let lines = text.components(separatedBy: "\n")
        var found: [Finding] = []
        for (index, line) in lines.enumerated() where line.contains("Image(systemName:") {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") { continue }
            let indent = line.prefix { $0 == " " }.count
            var chain = [line]
            var next = index + 1
            while next < lines.count, next < index + 14 {
                let candidate = lines[next]
                let body = candidate.trimmingCharacters(in: .whitespaces)
                let depth = candidate.prefix { $0 == " " }.count
                if body.isEmpty { break }
                guard depth > indent || (depth == indent && body.hasPrefix(".")) else { break }
                chain.append(candidate)
                next += 1
            }
            let joined = chain.joined(separator: "\n")
            let clicked = clicks.contains { joined.contains($0) }
            let before = index > 0 ? lines[index - 1].trimmingCharacters(in: .whitespaces) : ""
            let after = next < lines.count ? lines[next].trimmingCharacters(in: .whitespaces) : ""
            let opens = before.hasSuffix("label: {") || (before.hasPrefix("Button") && before.hasSuffix("{"))
                || (before.hasPrefix("Menu") && before.hasSuffix("{"))
            if clicked || (opens && after.hasPrefix("}")) {
                found.append(Finding(file: file, line: index + 1, text: String(code.prefix(80))))
            }
        }
        return found
    }

    /// The allowlist: `path | needle | reason`, one per line; `#` starts a comment.
    static func allowed(_ allow: String) -> (entries: [(path: String, needle: String)], missingReason: [String]) {
        var entries: [(String, String)] = []
        var bad: [String] = []
        for raw in allow.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count < 3 || parts[2].count < 8 { bad.append(line); continue }
            entries.append((parts[0], parts[1]))
        }
        return (entries, bad)
    }
}

struct IconButtonGuardTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @Test func noBareClickableGlyphOutsideIconButton() throws {
        let base = root.appendingPathComponent("Sources/HeedApp")
        let walker = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        let allow = try IconButtonLint.allowed(String(
            contentsOf: root.appendingPathComponent("scripts/icon-button.allow"), encoding: .utf8
        ))
        #expect(allow.missingReason.isEmpty, "each allowlist line needs a reason: \(allow.missingReason)")
        var findings: [IconButtonLint.Finding] = []
        var seen = 0
        for case let url as URL in walker where url.pathExtension == "swift" {
            seen += 1
            let path = String(url.path.dropFirst(root.path.count + 1))
            let text = try String(contentsOf: url, encoding: .utf8)
            findings += IconButtonLint.findings(file: path, text: text).filter { finding in
                !allow.entries.contains { $0.path == path && finding.text.contains($0.needle) }
            }
        }
        #expect(seen > 50)
        #expect(findings.isEmpty, "\(findings.map(\.description).joined(separator: "\n"))")
    }

    @Test func theLintSeesATapAButtonLabelAndLeavesLabelledButtons() {
        let tap = "Image(systemName: \"xmark\")\n    .font(.system(size: 9))\n    .tap { close() }\n"
        #expect(IconButtonLint.findings(file: "A.swift", text: tap).count == 1)
        let button = "Button(action: go) {\n    Image(systemName: \"plus\")\n}\n"
        #expect(IconButtonLint.findings(file: "A.swift", text: button).count == 1)
        let labelled = "Button(action: go) {\n    HStack {\n        Image(systemName: \"plus\")\n        Text(\"Add\")\n    }\n}\n"
        #expect(IconButtonLint.findings(file: "A.swift", text: labelled).isEmpty)
        let decoration = "Image(systemName: \"circle\")\n    .font(.system(size: 9))\nText(\"x\").tap { go() }\n"
        #expect(IconButtonLint.findings(file: "A.swift", text: decoration).isEmpty)
        #expect(IconButtonLint.findings(file: "Theme/IconButton.swift", text: tap).isEmpty)
    }

    @Test func theAllowlistNeedsAReasonForEveryLine() {
        let parsed = IconButtonLint
            .allowed("# c\nA.swift | checkbox | a checkbox is not an icon button\nB.swift | x |\n")
        #expect(parsed.entries.count == 1)
        #expect(parsed.missingReason == ["B.swift | x |"])
    }
}
