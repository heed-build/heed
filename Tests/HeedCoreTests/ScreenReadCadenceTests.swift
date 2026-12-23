import Testing

@testable import HeedCore

@Suite("Screen read cadence")
struct ScreenReadCadenceTests {
    @Test("a session on screen or working is read on every tick")
    func busyEveryTick() {
        for tick in 0 ..< 20 {
            #expect(ScreenReadCadence.isDue(tick: tick, offset: 3, onScreen: true, working: false))
            #expect(ScreenReadCadence.isDue(tick: tick, offset: 3, onScreen: false, working: true))
        }
    }

    @Test("an idle hidden session is read once every five ticks")
    func hiddenEveryFifth() {
        let due = (0 ..< 50).filter { ScreenReadCadence.isDue(tick: $0, offset: 2, onScreen: false, working: false) }
        #expect(due.count == 10)
        #expect(zip(due, due.dropFirst()).allSatisfy { $1 - $0 == ScreenReadCadence.hiddenEvery })
    }

    @Test("sessions with different ids are spread over the ticks")
    func spread() {
        let offsets = ["a", "b", "c", "d", "e"].map(ScreenReadCadence.offset(for:))
        #expect(Set(offsets.map { $0 % ScreenReadCadence.hiddenEvery }).count > 1)
        #expect(ScreenReadCadence.offset(for: "a") == ScreenReadCadence.offset(for: "a"))
    }

    @Test("every hidden session is read within hiddenEvery ticks, whatever its phase")
    func neverStarved() {
        for offset in 0 ..< 40 {
            let first = (0 ..< ScreenReadCadence.hiddenEvery).first {
                ScreenReadCadence.isDue(tick: $0, offset: offset, onScreen: false, working: false)
            }
            #expect(first != nil)
        }
    }
}
