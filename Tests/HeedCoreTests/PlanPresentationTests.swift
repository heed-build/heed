import Foundation
@testable import HeedCore
import Testing

struct PlanPresentationTests {
    private func step(_ id: Int, _ title: String, _ state: PlanStepState, needsYou: Bool = false) -> PlanStep {
        PlanStep(id: id, title: title, state: state, needsYou: needsYou, firstSeen: Date(timeIntervalSince1970: 0))
    }

    private func plan(_ steps: [PlanStep], source: String = PlanSource.todoWrite) -> AgentPlan {
        AgentPlan(
            session: "s", agent: "claude", source: source, createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0), steps: steps
        )
    }

    @Test func `progress is done over total and never leaves 0 to 1`() {
        #expect(PlanProgress.fraction(done: 0, total: 9) == 0)
        #expect(PlanProgress.fraction(done: 3, total: 9) == 1.0 / 3)
        #expect(PlanProgress.fraction(done: 9, total: 9) == 1)
        #expect(PlanProgress.fraction(done: 12, total: 9) == 1)
        #expect(PlanProgress.fraction(done: 0, total: 0) == 0)
        #expect(PlanProgress.summary(done: 0, total: 9) == "done 0 of 9")
    }

    @Test func `a step's state maps to its glyph`() {
        #expect(PlanGlyph(step(0, "a", .next)) == .pending)
        #expect(PlanGlyph(step(0, "a", .current)) == .active)
        #expect(PlanGlyph(step(0, "a", .current, needsYou: true)) == .waiting)
        #expect(PlanGlyph(step(0, "a", .done)) == .done)
        // needing you only matters on the step in hand
        #expect(PlanGlyph(step(0, "a", .done, needsYou: true)) == .done)
    }

    @Test func `the footer counts what is left and skips zeros`() {
        let mixed = plan([step(0, "a", .done), step(1, "b", .done), step(2, "c", .current), step(3, "d", .next)])
        #expect(PlanProgress.footer(mixed) == "2 done · 1 now · 1 to go")
        let finished = plan([step(0, "a", .done)])
        #expect(PlanProgress.footer(finished) == "1 done")
    }

    @Test func `the source is named`() {
        #expect(PlanProgress.sourceLabel(PlanSource.todoWrite) == "from TodoWrite")
        #expect(PlanProgress.sourceLabel(PlanSource.exitPlanMode) == "from ExitPlanMode")
        #expect(PlanProgress.sourceLabel("something.else") == "from the agent")
    }

    @Test func `the pane scrolls to the current step, else the first to come, else nowhere`() {
        #expect(PlanProgress.focusStep(plan([step(0, "a", .done), step(1, "b", .current), step(2, "c", .next)])) == 1)
        #expect(PlanProgress.focusStep(plan([step(0, "a", .done), step(1, "b", .next)])) == 1)
        #expect(PlanProgress.focusStep(plan([step(0, "a", .done)])) == nil)
    }

    @Test func `a short Title prefix is the heading`() {
        let text = PlanText("Endpoint: return 403 for `Matches`")
        #expect(text.heading == "Endpoint")
        #expect(text.body == [.text("return 403 for "), .code("Matches")])
        #expect(PlanText("Request and event contract:").heading == "Request and event contract")
        #expect(PlanText("Request and event contract:").body.isEmpty)
    }

    @Test func `a colon that is not a title stays in the text`() {
        #expect(PlanText("Open http://localhost:8080 in a browser").heading == nil)
        #expect(PlanText("Run `foo: bar` first").heading == nil)
        #expect(PlanText("Make the cache key a:b").heading == nil)
        #expect(PlanText(": odd").heading == nil)
        let long = String(repeating: "word ", count: 20) + ": tail"
        #expect(PlanText(long).heading == nil)
    }

    @Test func `inline code becomes chips and an unclosed backtick stays text`() {
        #expect(PlanText.spans("a `b` c `d`") == [.text("a "), .code("b"), .text(" c "), .code("d")])
        #expect(PlanText.spans("a `b c") == [.text("a `b c")])
        #expect(PlanText.spans("empty `` pair") == [.text("empty `` pair")])
        #expect(PlanText.spans("").isEmpty)
    }

    @Test func `plain text drops the marks`() {
        #expect(PlanText("Endpoint: use `MapAsk` now").plain == "Endpoint: use MapAsk now")
        #expect(PlanText("Just `code`").plain == "Just code")
    }

    @Test func `the look is drawn from the terminal's own colours in any scheme`() {
        for dark in [true, false] {
            let colors = TerminalColors.scheme(dark: dark)
            let look = PlanLook(colors)
            #expect(look.surface == colors.background)
            #expect(look.text == colors.foreground)
            #expect(colors.ansi.contains(look.done))
            #expect(colors.ansi.contains(look.active))
            #expect(colors.ansi.contains(look.waiting))
            // the colours that carry meaning read on the surface; the dim ink still reads as text
            for hex in [look.done, look.active, look.waiting] {
                #expect(TerminalPalette.contrast(hex, look.surface) >= 3, "#\(hex) on #\(look.surface)")
            }
            #expect(TerminalPalette.contrast(look.dim, look.surface) >= 4.5)
            #expect(TerminalPalette.contrast(look.text, look.chip) >= 7)
        }
    }

    @Test func `another theme recolours the pane and dark is read from the surface`() {
        let dracula = TerminalColors(
            background: "282a36", foreground: "f8f8f2",
            ansi: [
                "21222c",
                "ff5555",
                "50fa7b",
                "f1fa8c",
                "bd93f9",
                "ff79c6",
                "8be9fd",
                "f8f8f2",
                "6272a4",
                "ff6e6e",
                "69ff94",
                "ffffa5",
                "d6acff",
                "ff92df",
                "a4ffff",
                "ffffff",
            ],
            selection: "44475a"
        )
        let look = PlanLook(dracula)
        #expect(dracula.isDark)
        #expect(look.surface == "282a36")
        #expect(look.done == "50fa7b")
        #expect(!TerminalColors.scheme(dark: false).isDark)
        #expect(TerminalColors.scheme(dark: true).isDark)
    }

    @Test func `terminal colours read back as hex`() {
        #expect(TerminalColors.hex("#A1b2C3") == "a1b2c3")
        #expect(TerminalColors.hex("a1b2c3") == "a1b2c3")
        #expect(TerminalColors.hex("a1b2c") == nil)
        #expect(TerminalColors.hex("zzzzzz") == nil)
        #expect(TerminalColors.ghosttyDefaultAnsi.count == 16)
        #expect(TerminalColors.scheme(dark: true).ansi == TerminalColors.ghosttyDefaultAnsi)
        #expect(TerminalColors.scheme(dark: false).ansi == TerminalPalette.light.ansi)
    }
}

/// The plan pane takes the terminal's colours and none of its own: its view names no colour but through `PlanLook`
/// (`look.…`), and no `Theme` ink, state colour or surface. Read from source, as the other guards do (the app target
/// cannot be linked here).
struct PlanPaneGuardTests {
    private var source: String {
        get throws {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
            return try String(
                contentsOf: root.appendingPathComponent("Sources/HeedApp/Views/PlanPaneView.swift"), encoding: .utf8
            )
        }
    }

    static func offences(in text: String) -> [String] {
        var found: [String] = []
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") || code.hasPrefix("///") { continue }
            // Theme is for faces only: `Theme.ui` and `Theme.mono`.
            var rest = Substring(code)
            while let range = rest.range(of: "Theme.") {
                let name = rest[range.upperBound...].prefix { $0.isLetter || $0.isNumber }
                if name != "ui", name != "mono" { found.append("\(index + 1): Theme.\(name)") }
                rest = rest[range.upperBound...]
            }
            for needle in [
                "Color(red",
                "Color(white",
                "Color(.sRGB",
                "NSColor",
                ".white",
                ".black",
                ".gray",
                ".blue",
                ".green",
                ".red",
                ".yellow",
                ".orange",
                ".primary",
                ".secondary",
                "0x",
                "Color.",
                "Color(hex: 0",
            ]
                where code.contains(needle)
            {
                found.append("\(index + 1): \(needle)")
            }
        }
        return found
    }

    @Test func `the plan pane view holds no colour of its own`() throws {
        let text = try source
        #expect(Self.offences(in: text).isEmpty, "\(Self.offences(in: text))")
        // and it does draw from the terminal's palette
        #expect(text.contains("TerminalTheme"))
        #expect(text.contains("PlanLook"))
    }

    @Test func `the guard catches a hard-coded colour`() {
        #expect(!Self.offences(in: "Circle().fill(Color.white)").isEmpty)
        #expect(!Self.offences(in: ".foregroundStyle(Theme.fg2)").isEmpty)
        #expect(!Self.offences(in: ".background(Theme.pane)").isEmpty)
        #expect(!Self.offences(in: "Color(hex: 0xffffff)").isEmpty)
        #expect(Self.offences(in: ".font(Theme.mono(11))").isEmpty)
        #expect(Self.offences(in: ".foregroundStyle(look.dim.color)").isEmpty)
    }
}
