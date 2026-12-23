import Testing

@testable import HeedCore

@MainActor
@Suite("Live objects")
struct LiveObjectsTests {
    final class Thing {}

    @Test("a token finds its object while it lives")
    func finds() {
        let live = LiveObjects<Thing>()
        let thing = Thing()
        let token = live.register(thing)
        #expect(token != 0)
        #expect(live.object(for: token) === thing)
    }

    @Test("a removed object is not found")
    func removed() {
        let live = LiveObjects<Thing>()
        let thing = Thing()
        let token = live.register(thing)
        live.remove(token)
        #expect(live.object(for: token) == nil)
    }

    @Test("a deallocated object is not found, and its entry is dropped")
    func deallocated() {
        let live = LiveObjects<Thing>()
        var thing: Thing? = Thing()
        let token = live.register(thing!)
        thing = nil
        #expect(live.object(for: token) == nil)
        #expect(live.count == 0)
    }

    @Test("tokens are never reused, so a stale callback cannot reach a newer object")
    func neverReused() {
        let live = LiveObjects<Thing>()
        var first: Thing? = Thing()
        let stale = live.register(first!)
        first = nil
        let second = Thing()
        let fresh = live.register(second)
        #expect(fresh != stale)
        #expect(live.object(for: stale) == nil)
        #expect(live.object(for: fresh) === second)
    }

    @Test("an unknown token finds nothing")
    func unknown() {
        #expect(LiveObjects<Thing>().object(for: 99) == nil)
    }
}
