import Foundation
import Testing

/// Every clickable control in the app wears the one shared affordance (`Sources/HeedApp/Theme/Hover.swift`: a wash
/// under the pointer and the pointing hand, neither while disabled), so a control cannot ship that looks dead. The app
/// target cannot be linked here, so this reads its source, as `ClicksTests` does for the sidebar.
///
/// - A bare `.onTapGesture` is a click target with no affordance: use `.tap { }` (or `.clickable()` before
///   `clickRuns`). Where the click is not a button (a backdrop that dismisses, a text field that starts typing, the
///   terminal surface) write `// hover-exempt: <why>` on the line above; the reason is required.
/// - `.buttonStyle(.plain)` and `.menuStyle(.borderlessButton)` draw a control with no hover and no hand: use
///   `HoverButtonStyle`, `.calm(...)` or `DialogButtonStyle` (a menu is `.menuStyle(.button)` with one of them).
enum HoverAffordanceLint {
    struct Finding: CustomStringConvertible, Equatable {
        let file: String
        let line: Int
        let problem: String
        var description: String { "\(file):\(line): \(problem)" }
    }

    static let exemptMarker = "hover-exempt:"
    static let rules: [(needle: String, problem: String)] = [
        (".onTapGesture", "a click with no hover or hand: use `.tap { }`, or mark `// hover-exempt: <why>` above it"),
        (".buttonStyle(.plain)", "a plain button has no hover or hand: use `HoverButtonStyle`"),
        (
            ".menuStyle(.borderlessButton)",
            "a borderless menu has no hover or hand: `.menuStyle(.button)` with `HoverButtonStyle`"
        ),
    ]

    static func findings(file: String, text: String) -> [Finding] {
        let lines = text.components(separatedBy: "\n")
        var found: [Finding] = []
        for (index, line) in lines.enumerated() {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") { continue }
            for rule in rules where code.contains(rule.needle) {
                if hasReason(lines, index) { continue }
                found.append(Finding(file: file, line: index + 1, problem: rule.problem))
            }
        }
        return found
    }

    /// An exemption sits on the line above, or at the end of the line; and says why.
    private static func hasReason(_ lines: [String], _ index: Int) -> Bool {
        for candidate in [lines[index], index > 0 ? lines[index - 1] : ""] {
            guard let range = candidate.range(of: exemptMarker) else { continue }
            let tail = candidate[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if tail.count >= 8 { return true }
        }
        return false
    }
}

struct HoverAffordanceGuardTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func appSources() throws -> [(path: String, text: String)] {
        let base = root.appendingPathComponent("Sources/HeedApp")
        let walker = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        var out: [(String, String)] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            try out.append((String(url.path.dropFirst(root.path.count + 1)), String(contentsOf: url, encoding: .utf8)))
        }
        #expect(out.count > 50)
        return out
    }

    @Test func everyClickableControlWearsTheSharedAffordance() throws {
        let findings = try appSources().flatMap { HoverAffordanceLint.findings(file: $0.path, text: $0.text) }
        #expect(findings.isEmpty, "\(findings.map(\.description).joined(separator: "\n"))")
    }

    @Test func theBuildingBlocksAllUseIt() throws {
        func source(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }
        let components = try source("Sources/HeedApp/Theme/Components.swift")
        // `tap`, `clickable`, and the glyph button style are built on `heedHover`; the calm and dialog buttons too.
        #expect(components.components(separatedBy: ".heedHover(").count - 1 >= 3)
        #expect(try source("Sources/HeedApp/Theme/Calm.swift").contains(".heedHover("))
        #expect(try source("Sources/HeedApp/Views/Settings/ConfigureView.swift").contains(".heedHover("))
        let hover = try source("Sources/HeedApp/Theme/Hover.swift")
        #expect(hover.contains(".pointerStyle(live ? .link : nil)"))
        #expect(hover.contains("enabled && environmentEnabled"))
    }

    // The guard's own mutation check: each way of shipping a dead control must be caught, and each exemption
    // must be honoured only with a reason.

    @Test func aBareTapGestureFails() {
        let bad = "        Text(\"x\")\n            .onTapGesture { run() }\n"
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: bad).count == 1)
    }

    @Test func aPlainButtonOrBorderlessMenuFails() {
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: "Button {} label: {}.buttonStyle(.plain)")
            .count == 1)
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: "Menu {} label: {}.menuStyle(.borderlessButton)")
            .count == 1)
    }

    @Test func theSharedAffordanceAndAReasonedExemptionPass() {
        let ok = """
        Text("x").tap { run() }
        Button {} label: {}.buttonStyle(HoverButtonStyle())
        // hover-exempt: backdrop: a click away dismisses
        Color.clear.onTapGesture { dismiss() }
        // .onTapGesture in a comment is not code
        """
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: ok).isEmpty)
    }

    @Test func anExemptionWithoutAReasonFails() {
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: "// hover-exempt:\nx.onTapGesture {}").count == 1)
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: "// hover-exempt: ok\nx.onTapGesture {}")
            .count == 1)
    }

    @Test func anExemptionFarAboveDoesNotCarryDown() {
        let text = "// hover-exempt: a long enough reason\nlet a = 1\nx.onTapGesture {}"
        #expect(HoverAffordanceLint.findings(file: "V.swift", text: text).count == 1)
    }
}
