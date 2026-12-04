@testable import HeedCore
import Testing

struct KeyDeliveryTests {
    @Test(arguments: [Mode.normal, .visual, .command, .hint])
    func aTerminalGetsNoKeysOutsideInsert(mode: Mode) {
        #expect(!KeyDelivery.mayReach(.terminal, mode: mode))
        #expect(KeyDelivery.shouldRelease(.terminal, mode: mode))
        let answer = KeyDelivery.resolve(.terminal, mode: mode)
        #expect(!answer.passes)
        #expect(answer.disagrees)
    }

    @Test func insertSendsKeysToTheTerminal() {
        #expect(KeyDelivery.mayReach(.terminal, mode: .insert))
        #expect(!KeyDelivery.shouldRelease(.terminal, mode: .insert))
        #expect(KeyDelivery.resolve(.terminal, mode: .insert).passes)
    }

    @Test(arguments: [Mode.normal, .insert, .visual, .command, .hint])
    func textFieldsStillGetTheirKeys(mode: Mode) {
        #expect(KeyDelivery.mayReach(.textField, mode: mode))
        #expect(KeyDelivery.mayReach(.other, mode: mode))
        #expect(!KeyDelivery.shouldRelease(.textField, mode: mode))
    }

    /// The engine and the delivery rule together: the only outcome that sends a key to a terminal is `.terminal`,
    /// and the engine gives it only in INSERT, so no NORMAL key (a bound one, an unbound one) is a terminal's.
    @Test func noNormalKeyIsATerminalOutcome() {
        let built = Keymaps.build()
        var engine = ModeEngine(keymaps: built.keymaps, scoped: built.scoped)
        for notation in ["o", "j", "x", "gw", "z", "<C-w>j", "<esc>", "1", "<D-x>"] {
            for stroke in (try? KeyNotation.parse(notation)) ?? [] {
                #expect(engine.handle(stroke) != .terminal, "\(notation) reached a terminal in NORMAL")
            }
            engine.enter(.normal)
        }
        engine.enter(.insert)
        #expect(engine.handle(KeyStroke("o")) == .terminal)
    }

    /// The chords out of INSERT are the app's in every case: the engine runs `mode.normal` and sends nothing on, and a
    /// key router that honours a stale text-field flag never gets to ask (it ignores the flag over a terminal).
    @Test func insertEscapeChordsLeaveInsertWithoutReachingTheTerminal() throws {
        let built = Keymaps.build()
        for chord in ["<S-Esc>", DefaultKeys.insertEscape] {
            var engine = ModeEngine(keymaps: built.keymaps, scoped: built.scoped)
            engine.enter(.insert)
            let strokes = try KeyNotation.parse(chord)
            #expect(strokes.count == 1)
            let outcome = engine.handle(strokes[0])
            guard case let .run(invocation) = outcome else {
                Issue.record("\(chord) gave \(outcome), not a command")
                continue
            }
            #expect(invocation.name == "mode.normal")
            #expect(outcome != .terminal)
        }
    }

    @Test func aConfiguredEscapeChordLeavesInsertToo() throws {
        let built = Keymaps.build(insertEscape: "<C-g>")
        var engine = ModeEngine(keymaps: built.keymaps, scoped: built.scoped)
        engine.enter(.insert)
        guard case let .run(invocation) = try engine.handle(KeyNotation.parse("<C-g>")[0]) else {
            Issue.record("the configured chord did not run a command")
            return
        }
        #expect(invocation.name == "mode.normal")
    }
}
