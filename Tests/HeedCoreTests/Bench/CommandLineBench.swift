import Foundation
@testable import HeedCore
import Testing

/// What opening `:` and typing into it costs in HeedCore: the list for an empty line and for some prefixes, and the
/// key each listed command shows (a row's hint), per stage. Ceilings are about ten times what each took when written.
@Suite(.enabled(if: Bench.enabled), .serialized)
struct CommandLineBench {
    static func micros(_ body: () -> Void) -> (median: Int, slowest: Int) {
        let (median, slowest) = Bench.time(runs: 20, body)
        return (Int(median * 1_000_000), Int(slowest * 1_000_000))
    }

    @Test func theCounts() {
        let listed = CommandCompletions.candidates("")
        print("commands \(Commands.all.count), aliases \(CommandAliases.listed.count), listed for ':' \(listed.count)")
    }

    @Test func theListPerLine() {
        for line in ["", "s", "ses", "goal."] {
            var count = 0
            let (median, slowest) = Self.micros { count = CommandCompletions.candidates(line).count }
            print("candidates(\"\(line)\"): \(count) rows, median \(median) µs, slowest \(slowest) µs")
            #expect(median < 50000)
        }
    }

    /// The hint of every row of the empty line, as the list shows them.
    @Test func theKeyHintsOfTheEmptyLine() {
        let built = Keymaps.build()
        let rows = CommandCompletions.candidates("").filter { $0.kind == .command }
        let (median, slowest) = Self.micros {
            let hints = CommandKeyHints(keymaps: built.keymaps, scoped: built.scoped, scope: "sessions", mode: .normal)
            for row in rows {
                _ = hints.label(for: row.label)
            }
        }
        print("key hints, \(rows.count) rows (index built each time): median \(median) µs, slowest \(slowest) µs")
        #expect(median < 100_000)
    }

    /// What each row cost before the index: a `KeyLabels.label` call per row.
    @Test func theKeyHintsOneLabelCallPerRow() {
        let built = Keymaps.build()
        let rows = CommandCompletions.candidates("").filter { $0.kind == .command }
        let (median, slowest) = Self.micros {
            for row in rows {
                _ = KeyLabels.label(for: row.label, keymaps: built.keymaps, scoped: built.scoped, scope: "sessions")
            }
        }
        print("key hints, \(rows.count) rows (a label call per row): median \(median) µs, slowest \(slowest) µs")
    }
}
