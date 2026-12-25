import Foundation
import Testing

/// Zen's views are flat: one field (`Theme.zenField`, from `ZenField`), the theme's two text tones and its state
/// colours, and nothing else. The app target cannot be linked here, so this reads the source, as the other guards do.
struct ZenViewsGuardTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func source(_ path: String) -> String {
        (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    static let allowedTheme: Set<String> = [
        "fg", "fg3", "ask", "err", "busy", "done", "block", "zenField", "modeColor", "mono",
    ]

    /// What a Zen view draws a colour with, other than the allowed tokens.
    static func strayColours(in text: String) -> [String] {
        var found: [String] = []
        for line in text.components(separatedBy: "\n") {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") { continue }
            // `Color(` as a call, not the end of a name such as `modeColor(`.
            if code.contains(/(^|[^A-Za-z])Color\(/) { found.append(code) }
            for needle in [
                "Color.black",
                "Color.white",
                ".black",
                ".white",
                "NSColor",
                "UIColor",
                "Color.gray",
            ]
                where code.contains(needle)
            {
                found.append(code)
            }
            var rest = Substring(code)
            while let range = rest.range(of: "Theme.") {
                let name = rest[range.upperBound...].prefix { $0.isLetter || $0.isNumber }
                if !allowedTheme.contains(String(name)) { found.append("Theme.\(name): \(code)") }
                rest = rest[range.upperBound...]
            }
        }
        return found
    }

    @Test func zenViewsUseOnlyTheFieldTheTwoTonesAndStateColours() {
        let text = Self.source("Sources/HeedApp/Views/ZenColumnsViews.swift")
        #expect(!text.isEmpty)
        #expect(Self.strayColours(in: text).isEmpty, "\(Self.strayColours(in: text))")
    }

    @Test func theGuardSeesAHardCodedColour() {
        #expect(!Self.strayColours(in: "x.foregroundStyle(Color(hex: 0xFF0000))").isEmpty)
        #expect(!Self.strayColours(in: "x.background(Theme.section)").isEmpty)
        #expect(!Self.strayColours(in: "x.foregroundStyle(.white)").isEmpty)
        #expect(Self.strayColours(in: "x.foregroundStyle(Theme.ask).background(Color.clear)").isEmpty)
    }

    @Test func theFieldIsDefinedOnceFromTheCoreTokens() {
        let tokens = Self.source("Sources/HeedApp/Theme/ZenTokens.swift")
        #expect(tokens.contains("ZenField.hex(dark:"))
        let core = Self.source("Sources/HeedCore/Zen/ZenColumns.swift")
        #expect(core.contains("\"000000\"") && core.contains("\"ffffff\""))
    }

    @Test func zenDrawsNoShadowOrMaterial() {
        let text = Self.source("Sources/HeedApp/Views/ZenColumnsViews.swift")
        for banned in [
            ".shadow(",
            ".glassEffect",
            "Material",
            ".island(",
            ".section(",
            ".raisedCard(",
            "RoundedRectangle",
        ] {
            #expect(!text.contains(banned), "\(banned) in Zen's views")
        }
    }
}
