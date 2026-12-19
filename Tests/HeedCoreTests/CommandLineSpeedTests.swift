@testable import HeedCore
import Testing

/// `:`'s list is built from indexes made once; these hold them to what building each answer afresh gives. (How long it
/// takes is `CommandLineBench`'s: a suite never asserts a duration.)
struct CommandLineSpeedTests {
    /// The list as it was built before the index: every command through `Commands.complete`, then every short form.
    private func uncached(_ line: String) -> [CommandCompletion] {
        let commands = Commands.complete(line).map { spec in
            CommandCompletion(
                kind: .command, line: spec.name + (spec.arguments == nil ? "" : " "), label: spec.name,
                arguments: spec.arguments, summary: spec.summary
            )
        }
        let aliases = CommandAliases.listed.filter { $0.name.hasPrefix(line) }.map { alias in
            CommandCompletion(
                kind: .alias, line: alias.name + (alias.arguments == nil ? "" : " "), label: alias.name,
                arguments: alias.arguments, summary: "→ :\(alias.runs)"
            )
        }
        return commands + aliases
    }

    private static let lines = [
        "",
        "s",
        "se",
        "ses",
        "sess",
        "goal.",
        "goal.a",
        "g",
        "pilot.",
        "wt",
        "wt ",
        "q",
        "zzz",
        "view.",
        "mode.",
        "command",
        "settings.",
        "Session",
    ]

    @Test func theIndexedListEqualsTheOneBuiltAfreshForEveryLine() {
        for line in Self.lines where !line.contains(" ") {
            #expect(CommandCompletions.candidates(line) == uncached(line), "\(line)")
        }
        // Every command is reachable, in `Commands.all`'s order, but the key-only ones.
        let names = CommandCompletions.candidates("").filter { $0.kind == .command }.map(\.label)
        #expect(names == Commands.all.map(\.name).filter { !Commands.keyOnly.contains($0) })
    }

    @Test func aLongerLineIsTheShorterOnesListNarrowed() {
        var previous = CommandCompletions.candidates("")
        for line in ["s", "se", "ses", "sess", "sessi", "session", "session."] {
            let narrowed = previous.filter { $0.label.hasPrefix(line) }
            #expect(CommandCompletions.candidates(line) == narrowed, "\(line)")
            previous = narrowed
        }
    }

    @Test func keyHintsEqualTheLabelOfEachCommandInEveryScopeAndMode() {
        let built = Keymaps.build()
        // Every sixth command and the first of NORMAL's bound ones: the per-row label call it is held to costs
        // milliseconds a time unoptimized, and a suite over 10 s fails the run.
        let bound = (built.keymaps[.normal]?.bindings ?? []).prefix(40).map(\.command)
        let names = Commands.all.map(\.name).enumerated().filter { $0.offset % 6 == 0 }.map(\.element) + bound + [
            "pin.jump 3",
            "pin.jump",
            "pin.jump 12",
            "nope",
        ]
        var compared = 0
        for scope in [nil, "sessions", "repos"] as [String?] {
            for mode in [Mode.normal, .visual] {
                let hints = CommandKeyHints(keymaps: built.keymaps, scoped: built.scoped, scope: scope, mode: mode)
                for name in names {
                    let expected = KeyLabels.label(
                        for: name, keymaps: built.keymaps, scoped: built.scoped, scope: scope, mode: mode
                    )
                    #expect(hints.label(for: name) == expected, "\(name) in \(scope ?? "-") \(mode)")
                    compared += 1
                }
            }
        }
        #expect(compared == 6 * names.count)
    }

    @Test func theEngineCountsKeymapChangesSoHintsAreRebuiltOnlyThen() {
        let built = Keymaps.build()
        var engine = ModeEngine(keymaps: built.keymaps, scoped: built.scoped)
        let first = engine.keymapsGeneration
        engine.enter(.command)
        #expect(engine.keymapsGeneration == first)
        engine.setKeymaps(built.keymaps, scoped: built.scoped)
        #expect(engine.keymapsGeneration == first + 1)
    }
}
