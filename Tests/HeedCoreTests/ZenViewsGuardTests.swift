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

    /// Every Zen view file: the page and its rails, and the cards.
    static let viewFiles = ["Sources/HeedApp/Views/ZenColumnsViews.swift", "Sources/HeedApp/Views/ZenCardViews.swift"]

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
        for file in Self.viewFiles {
            let text = Self.source(file)
            #expect(!text.isEmpty, Comment(rawValue: file))
            #expect(Self.strayColours(in: text).isEmpty, "\(file): \(Self.strayColours(in: text))")
        }
    }

    @Test func theGuardSeesAHardCodedColour() {
        #expect(!Self.strayColours(in: "x.foregroundStyle(Color(hex: 0xFF0000))").isEmpty)
        #expect(!Self.strayColours(in: "x.background(Theme.section)").isEmpty)
        #expect(!Self.strayColours(in: "x.foregroundStyle(.white)").isEmpty)
        #expect(Self.strayColours(in: "x.foregroundStyle(Theme.ask).background(Color.clear)").isEmpty)
    }

    // MARK: The forced scheme (`[zen] appearance`)

    /// Zen's colours come from the field tokens and the theme's dynamic colours, which resolve against the scheme in
    /// force: so the one thing that makes a forced scheme reach everything is that the scheme override sits at the root
    /// of the page, and over the window's overlays. A Zen view that read the window's appearance itself would bypass
    /// it.
    @Test func theZenRootAndTheWindowApplyTheSchemeOverride() {
        let page = Self.source("Sources/HeedApp/Views/ZenColumnsViews.swift")
        let start = page.range(of: "struct ZenPage<Center: View>")
        let end = page.range(of: "private extension View")
        #expect(start != nil && end != nil)
        if let start, let end {
            #expect(page[start.lowerBound ..< end.lowerBound].contains(".zenScheme(model.zenScheme)"))
        }
        let window = Self.source("Sources/HeedApp/Views/MainWindow.swift")
        let overlays = window.range(of: ".modifier(WindowOverlays())")
        let scheme = window.range(of: ".zenScheme(model.zenScheme)")
        #expect(overlays != nil && scheme != nil)
        if let overlays, let scheme { #expect(scheme.lowerBound > overlays.upperBound) }
        // The override sets both the environment's scheme (dynamic tokens) and the window's (system controls,
        // popovers).
        let tokens = Self.source("Sources/HeedApp/Theme/ZenTokens.swift")
        #expect(tokens.contains(".environment(\\.colorScheme, forced ?? inherited)"))
        #expect(tokens.contains(".preferredColorScheme(forced)"))
        // Only while Zen is on: the model's scheme is nil outside it, so leaving restores the window's own.
        #expect(Self.source("Sources/HeedApp/Model/AppModel+Zen.swift")
            .contains("zen.quiet ? ColorScheme(zenAppearance) : nil"))
    }

    /// A Zen view takes its scheme from the environment: never from NSApp or the window, which would not follow it.
    @Test func zenViewsNeverReadTheWindowsAppearance() {
        for file in Self.viewFiles {
            let text = Self.source(file)
            for banned in ["effectiveAppearance", "NSApp.appearance", "NSAppearance"] {
                #expect(!text.contains(banned), "\(banned) in \(file)")
            }
        }
    }

    @Test func theFieldIsDefinedOnceFromTheCoreTokens() {
        let tokens = Self.source("Sources/HeedApp/Theme/ZenTokens.swift")
        #expect(tokens.contains("ZenField.hex(dark:"))
        let core = Self.source("Sources/HeedCore/Zen/ZenColumns.swift")
        #expect(core.contains("\"000000\"") && core.contains("\"ffffff\""))
    }

    @Test func zenDrawsNoShadowOrMaterial() {
        for file in Self.viewFiles {
            let text = Self.source(file)
            for banned in [".shadow(", ".glassEffect", "Material", ".island(", ".section(", ".raisedCard(", "accent:"] {
                #expect(!text.contains(banned), "\(banned) in \(file)")
            }
        }
    }

    /// The cards' one shape is a 10 point rounded rectangle, and it only ever draws a hairline outline (a stroke) or
    /// the sunken tint and wash, a share of the text colour: never a coloured fill, a shadow or an accent bar.
    static func strayShapes(in text: String) -> [String] {
        var found: [String] = []
        for line in text.components(separatedBy: "\n") {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") { continue }
            if code.contains("UnevenRoundedRectangle") || code.contains("Capsule(") || code.contains("Circle()") {
                found.append(code)
            }
            guard code.contains("RoundedRectangle(") else { continue }
            let outline = code.contains(".strokeBorder(") || code.contains(".stroke(")
            let tint = code.contains(".fill(Theme.fg.opacity(")
            let shape = code.contains(".contentShape(") || code.contains(".clipShape(")
            let declaration = code.hasPrefix("RoundedRectangle(") || code.contains("// ")
            if !(outline || tint || shape || declaration) { found.append(code) }
        }
        return found
    }

    @Test func cardsAreHairlineOutlinesWithNoFillOrAccentBar() {
        let cards = Self.source("Sources/HeedApp/Views/ZenCardViews.swift")
        #expect(cards.contains("RoundedRectangle(cornerRadius: ZenCard.radius)") && cards
            .contains("static let radius: CGFloat = 10"))
        #expect(Self.strayShapes(in: cards).isEmpty, "\(Self.strayShapes(in: cards))")
        // The page's own file draws no rounded shape at all: only the cards do.
        #expect(!Self.source(Self.viewFiles[0]).contains("RoundedRectangle"))
        // No bar down a card's side: a card's rectangles are the 2 point lines (checks, progress) only.
        for line in cards.components(separatedBy: "\n")
            where line.contains(".frame(width: 2") || line.contains(".frame(width: 3")
        {
            #expect(Bool(false), "an accent bar: \(line)")
        }
    }

    @Test func theGuardSeesAColouredCardFillAndAShadow() {
        #expect(!Self.strayShapes(in: "x.background(RoundedRectangle(cornerRadius: 10).fill(Theme.ask))").isEmpty)
        #expect(Self.strayShapes(in: "x.overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.ask))").isEmpty)
        #expect(Self.strayShapes(in: "x.background(RoundedRectangle(cornerRadius: 10).fill(Theme.fg.opacity(0.06)))")
            .isEmpty)
        #expect(!Self.strayShapes(in: "x.clipShape(Capsule())").isEmpty)
    }

    // MARK: Panes and the context rail

    @Test func aPanesHeaderHeightNeverReadsTheFocus() throws {
        let text = Self.source("Sources/HeedApp/Views/CenterArea.swift")
        let start = try #require(text.range(of: "private func header(active: Bool)"))
        let body = String(text[start.lowerBound...].prefix(4200))
        let frame = try #require(body.components(separatedBy: "\n").first { $0.contains(".frame(height:") })
        #expect(frame.contains("PaneChrome.headerHeight(tabCount:"), "\(frame)")
        #expect(!frame.contains("active") && !frame.contains("carriesTools"), "\(frame)")
        // The weight of a header's text is not the focus's either: the title would shift sideways.
        #expect(!body.contains("weight: active ? .bold"))
    }

    @Test func zenDrawsNoPaneBorderRingOrHeaderRule() {
        let text = Self.source("Sources/HeedApp/Views/CenterArea.swift")
        #expect(text.contains("PaneChrome.inset(flat: zenFlat)"))
        #expect(text.contains("flat: zenFlat)"))
        #expect(text.contains("if !zenFlat { Theme.hairline.frame(height: 1) }"))
    }

    @Test func theZenTerminalIsAPlainRectangle() {
        let text = Self.source("Sources/HeedApp/Views/CenterArea.swift")
        #expect(text.contains("PaneShape(edges: PaneChrome.roundedEdges(edges, flat: zenFlat))"))
        #expect(!text.contains("PaneShape(edges: edges)"))
    }

    @Test func everyContextLineIsAButtonAndTheRunSplitIsInTheStatusLine() {
        let text = Self.viewFiles.map { Self.source($0) }.joined(separator: "\n")
        for command in ["rail.timeline", "pane.plan", "helpers.loose", "rail.pulls", "rail.issues"] {
            #expect(text.contains("\"\(command)\""), Comment(rawValue: command))
        }
        #expect(text.contains("model.open(.pull(ref), browser: true)"))
        #expect(text.contains("model.pullMenu(ref, place: .inspector)"))
        #expect(text.contains("model.toggleRailFold(key)"))
        #expect(text.contains("ToolbarRunSplit(dropWord: false, zen: true)"))
        // The row sits on the composition's edges, not the window's.
        #expect(text.contains("14 + CGFloat(gutter)"))
        #expect(text.contains("ToolbarSlot.content(tab: model.toolbarTab, hasRun: model.runControl != nil) == .run"))
        // Clickable, never required: no tap gesture without a button's keyboard and VoiceOver behaviour.
        #expect(!text.contains(".onTapGesture { model.click") || text.contains("hover-exempt"))
    }
}
