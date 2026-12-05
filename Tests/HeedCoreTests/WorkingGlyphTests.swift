@testable import HeedCore
import Testing

struct WorkingGlyphTests {
    @Test func `a bar draws linearly, holds, then fades and resets`() {
        #expect(WorkingGlyph.bar(atPhase: 0) == .init(fill: 0, opacity: 1))
        #expect(WorkingGlyph.bar(atPhase: 0.2) == .init(fill: 0.5, opacity: 1))
        #expect(WorkingGlyph.bar(atPhase: 0.4) == .init(fill: 1, opacity: 1))
        #expect(WorkingGlyph.bar(atPhase: 0.7) == .init(fill: 1, opacity: 1))
        let fading = WorkingGlyph.bar(atPhase: 0.925)
        #expect(fading.fill == 1 && abs(fading.opacity - 0.5) < 1e-9)
        #expect(WorkingGlyph.bar(atPhase: 0.999).opacity < 0.01)
    }

    @Test func `each bar starts half a second after the one before`() {
        // At 0.5 s the second bar is where the first was at 0.
        #expect(WorkingGlyph.phase(of: 0, at: 0) == 0)
        #expect(WorkingGlyph.phase(of: 1, at: 0.5) == 0)
        #expect(abs(WorkingGlyph.phase(of: 2, at: 1.0)) < 1e-9)
        #expect(abs(WorkingGlyph.phase(of: 1, at: 0.5 + 0.6) - WorkingGlyph.phase(of: 0, at: 0.6)) < 1e-9)
    }

    @Test func `the loop is 2 4 seconds and wraps cleanly, also before the first start`() {
        let a = WorkingGlyph.frame(at: 0.7)
        let b = WorkingGlyph.frame(at: 0.7 + WorkingGlyph.loop * 5)
        for (x, y) in zip(a.bars, b.bars) {
            #expect(abs(x.fill - y.fill) < 1e-9 && abs(x.opacity - y.opacity) < 1e-9)
        }
        let early = WorkingGlyph.phase(of: 2, at: 0.2)
        #expect(early >= 0 && early < 1)
    }

    @Test func `the last bar carries the cursor and it follows that bar`() {
        let frame = WorkingGlyph.frame(at: WorkingGlyph.shotTime)
        #expect(frame.cursor == frame.bars[2].opacity)
        #expect(frame.bars.count == 3)
    }

    @Test func `reduced motion is one still frame at 80 percent whatever the time`() {
        let first = WorkingGlyph.frame(at: 0, reducedMotion: true)
        #expect(first == WorkingGlyph.frame(at: 1.3, reducedMotion: true))
        #expect(first.bars.allSatisfy { $0.fill == 0.8 && $0.opacity == 1 })
        #expect(first.cursor == 1)
    }

    @Test func `the shot frame shows all three bars, the last half drawn`() {
        let frame = WorkingGlyph.frame(at: WorkingGlyph.shotTime)
        #expect(frame.bars[0].fill == 1 && frame.bars[1].fill == 1)
        #expect(frame.bars[2].fill > 0.3 && frame.bars[2].fill < 1)
        #expect(frame.bars.allSatisfy { $0.opacity == 1 })
    }
}
