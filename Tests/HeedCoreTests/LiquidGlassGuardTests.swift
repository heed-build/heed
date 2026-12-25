import Foundation
import Testing

/// Liquid Glass is chrome only (design round 3, `r3-glass-*`; Apple's "use sparingly", "never in the content layer",
/// "no
/// glass on glass"). The app target cannot be linked here, so this reads its source, as `IconButtonGuardTests` does:
///   - `glassEffect` and `GlassEffectContainer` appear only in the few files that own glass, never in a row, a content
///     island, a page or a list cell;
///   - each of those files gates it on `insideGlass`, so glass never sits inside other glass;
///   - `railIsland` (real glass) is called only from the rails.
enum LiquidGlassLint {
    struct Finding: CustomStringConvertible, Equatable {
        let file: String
        let line: Int
        let text: String
        var description: String { "\(file):\(line): glass outside the files that own it: \(text)" }
    }

    /// The files that may draw glass, and why.
    static let owners: Set<String> = [
        "Sources/HeedApp/Theme/LiquidGlass.swift", // chromeGlass, GlassGroup, the composer
        "Sources/HeedApp/Theme/Surfaces.swift", // the rail island
        "Sources/HeedApp/Theme/SegmentedTabs.swift", // the selection thumb
    ]

    /// The files that may call `railIsland`: the rails.
    static let railCallers: Set<String> = [
        "Sources/HeedApp/Views/MainWindow.swift", // Sessions' rail and sidebar
        "Sources/HeedApp/Theme/Wayfinding.swift", // CollapsibleRail: Browse, Goals, Recall
        "Sources/HeedApp/Theme/LiquidGlass.swift",
        "Sources/HeedApp/Views/ZenViews.swift", // the queue as a strip (Side, Slim)
        "Sources/HeedApp/Views/InspectorStrip.swift", // the right rail as a strip of glyphs
        "Sources/HeedApp/Views/NarrowRailViews.swift", // the right rail as a drawer under 720
    ]

    static let tokens = [".glassEffect(", "GlassEffectContainer(", ".glassEffectID(", ".glassEffectUnion("]

    static func findings(file: String, text: String, owners: Set<String> = owners) -> [Finding] {
        if owners.contains(file) { return [] }
        var found: [Finding] = []
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") { continue }
            if tokens.contains(where: { code.contains($0) }) {
                found.append(Finding(file: file, line: index + 1, text: String(code.prefix(80))))
            }
        }
        return found
    }

    static func railCallsOutsideRails(file: String, text: String) -> [Finding] {
        guard !railCallers.contains(file) else { return [] }
        return text.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let code = line.trimmingCharacters(in: .whitespaces)
            guard !code.hasPrefix("//"), code.contains(".railIsland(") else { return nil }
            return Finding(file: file, line: index + 1, text: String(code.prefix(80)))
        }
    }
}

struct LiquidGlassGuardTests {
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
        return out
    }

    @Test func glassIsDrawnOnlyWhereGlassIsOwned() throws {
        let sources = try appSources()
        #expect(sources.count > 50)
        let found = sources.flatMap { LiquidGlassLint.findings(file: $0.path, text: $0.text) }
        #expect(found.isEmpty, "\(found.map(\.description).joined(separator: "\n"))")
        // The owners exist and really do hold glass, so the allowlist cannot rot into a vacuous pass.
        for owner in LiquidGlassLint.owners {
            let text = try #require(sources.first { $0.path == owner }?.text, "\(owner) is gone")
            #expect(LiquidGlassLint.tokens.contains { text.contains($0) }, "\(owner) holds no glass any more")
        }
    }

    @Test func everyOwnerKeepsGlassOffGlass() throws {
        let sources = try appSources()
        func text(_ suffix: String) throws -> String {
            try #require(sources.first { $0.path.hasSuffix(suffix) }).text
        }
        // The rail sets insideGlass for what is under it; chrome and the thumb read it and draw solid inside glass.
        let surfaces = try text("Theme/Surfaces.swift")
        #expect(surfaces.contains("\\.insideGlass, true"))
        #expect(surfaces.contains("GlassPlan.fill("))
        let chrome = try text("Theme/LiquidGlass.swift")
        #expect(chrome.contains("insideGlass: insideGlass"))
        let tabs = try text("Theme/SegmentedTabs.swift")
        #expect(tabs.contains("insideGlass: insideGlass"))
        // A rail glass is a glassEffect with exactly one site in Surfaces: the .liquidGlass case, nowhere else.
        #expect(surfaces.components(separatedBy: ".glassEffect(").count == 2)
        let caseRange = try #require(surfaces.range(of: "case .liquidGlass:"))
        let glass = try #require(surfaces.range(of: ".glassEffect("))
        let next = try #require(surfaces.range(of: "case .materialGlass:"))
        #expect(caseRange.upperBound < glass.lowerBound && glass.lowerBound < next.lowerBound)
        // A content island and a section never reach for glass: their fill is the plan's solid.
        let calm = try text("Theme/Calm.swift")
        #expect(calm.contains("live == .glass ? .reduceTransparency : live"))
    }

    @Test func onlyTheRailsCallRailIsland() throws {
        let found = try appSources().flatMap { LiquidGlassLint.railCallsOutsideRails(file: $0.path, text: $0.text) }
        #expect(found.isEmpty, "\(found.map(\.description).joined(separator: "\n"))")
    }

    @Test func theLintSeesGlassInARowAndLeavesTheOwners() {
        let row = "struct SessionRow: View {\n    var body: some View {\n        Text(\"x\").glassEffect(.regular, in: .capsule)\n    }\n}\n"
        #expect(LiquidGlassLint.findings(file: "Sources/HeedApp/Views/SessionRow.swift", text: row).count == 1)
        #expect(LiquidGlassLint.findings(
            file: "Sources/HeedApp/Views/Page.swift",
            text: "GlassEffectContainer(spacing: 4) {"
        ).count == 1)
        #expect(LiquidGlassLint.findings(
            file: "Sources/HeedApp/Views/Page.swift",
            text: "// .glassEffect( is not allowed"
        ).isEmpty)
        #expect(LiquidGlassLint.findings(file: "Sources/HeedApp/Theme/LiquidGlass.swift", text: row).isEmpty)
        let rail = "SessionRail().railIsland()"
        #expect(LiquidGlassLint.railCallsOutsideRails(file: "Sources/HeedApp/Views/BrowseView.swift", text: rail)
            .count == 1)
        #expect(LiquidGlassLint.railCallsOutsideRails(file: "Sources/HeedApp/Views/MainWindow.swift", text: rail)
            .isEmpty)
    }
}
