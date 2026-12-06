import Foundation
@testable import HeedCore
import Testing

struct DomainStoreWriteTests {
    private func file() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("heed-writes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("domain.json")
    }

    /// The store's timers, moved by hand: `advance` runs what has fallen due and returns once it has run, so no test
    /// waits for a timer and none can lose a race with a loaded machine.
    private final class ManualClock: WriteClock, @unchecked Sendable {
        private let lock = NSLock()
        private let base = ContinuousClock.now
        private var elapsed = Duration.zero
        private var pending: [(due: Duration, action: @Sendable () async -> Void)] = []

        var now: ContinuousClock.Instant { lock.withLock { base + elapsed } }

        func after(_ delay: Duration, _ action: @escaping @Sendable () async -> Void) {
            lock.withLock { pending.append((elapsed + delay, action)) }
        }

        func advance(by amount: Duration) async {
            let target = lock.withLock { elapsed + amount }
            while true {
                let next = lock.withLock { () -> (@Sendable () async -> Void)? in
                    guard let index = pending.indices.filter({ pending[$0].due <= target })
                        .min(by: { pending[$0].due < pending[$1].due }) else { return nil }
                    let item = pending.remove(at: index)
                    elapsed = max(elapsed, item.due)
                    return item.action
                }
                guard let next else { break }
                await next()
            }
            lock.withLock { elapsed = target }
        }
    }

    /// What a store writes after the 1 ms delay these tests give it.
    private func settle(_ clock: ManualClock) async { await clock.advance(by: .milliseconds(1)) }

    @Test func aChangeThatLeavesTheDomainAsItWasWritesNothing() async throws {
        let file = try file()
        let clock = ManualClock()
        let session = try #require(Fixtures.main.sessions.first)
        let store = DomainStore(
            domain: Domain.empty.applying([.sessionUpserted(session)]), file: file,
            writeDelay: .milliseconds(1), minimumInterval: .zero, clock: clock
        )
        await store.apply(.sessionUpserted(session))
        await clock.advance(by: .seconds(3600))
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aRealChangeIsWritten() async throws {
        let file = try file()
        let clock = ManualClock()
        let session = try #require(Fixtures.main.sessions.first)
        let store = DomainStore(file: file, writeDelay: .milliseconds(1), minimumInterval: .zero, clock: clock)
        await store.apply(.sessionUpserted(session))
        #expect(!FileManager.default.fileExists(atPath: file.path), "nothing is written before the delay")
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
    }

    @Test func aSecondWriteWaitsOutTheMinimumInterval() async throws {
        let file = try file()
        let clock = ManualClock()
        let sessions = Fixtures.main.sessions
        try #require(sessions.count >= 2)
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .seconds(60), clock: clock
        )
        await store.apply(.sessionUpserted(sessions[0]))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        await store.apply(.sessionUpserted(sessions[1]))
        await clock.advance(by: .seconds(59))
        #expect(await DomainStore.load(from: file).sessions.count == 1, "the second write waited out the interval")
        await clock.advance(by: .seconds(2))
        #expect(await DomainStore.load(from: file).sessions.count == 2, "and came when it had passed")
    }

    @Test func aSecondWriteComesOnceTheIntervalHasPassed() async throws {
        let file = try file()
        let clock = ManualClock()
        let sessions = Fixtures.main.sessions
        try #require(sessions.count >= 2)
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .milliseconds(500), clock: clock
        )
        await store.apply(.sessionUpserted(sessions[0]))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        await store.apply(.sessionUpserted(sessions[1]))
        await clock.advance(by: .milliseconds(498))
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        await clock.advance(by: .milliseconds(5))
        #expect(await DomainStore.load(from: file).sessions.count == 2)
    }

    @Test func flushAllWritesAtOnceDespiteTheInterval() async throws {
        let file = try file()
        let clock = ManualClock()
        let sessions = Fixtures.main.sessions
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .seconds(60), clock: clock
        )
        await store.apply(.sessionUpserted(sessions[0]))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        await store.apply(.sessionUpserted(sessions[1]))
        await store.flushAll()
        #expect(await DomainStore.load(from: file).sessions.count == 2)
    }

    @Test func aQuietChangeWaitsOutTheQuietInterval() async throws {
        let file = try file()
        let clock = ManualClock()
        let sessions = Fixtures.main.sessions
        try #require(sessions.count >= 2)
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .zero, quietInterval: .seconds(60),
            clock: clock
        )
        await store.apply(.sessionUpserted(sessions[0]))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        await store.apply(.sessionUpserted(sessions[1]), quiet: true)
        await clock.advance(by: .seconds(59))
        #expect(await DomainStore.load(from: file).sessions.count == 1, "the quiet change was not written yet")
        let stats = await store.takeStats()
        #expect(stats.writes == 1)
        await clock.advance(by: .seconds(2))
        #expect(await DomainStore.load(from: file).sessions.count == 2, "it is written once the quiet interval passed")
    }

    @Test func aChangeThatCannotWaitBringsTheQuietOneAlong() async throws {
        let file = try file()
        let clock = ManualClock()
        let sessions = Fixtures.main.sessions
        try #require(sessions.count >= 3)
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .zero, quietInterval: .seconds(60),
            clock: clock
        )
        await store.apply(.sessionUpserted(sessions[0]))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        await store.apply(.sessionUpserted(sessions[1]), quiet: true)
        await store.apply(.sessionUpserted(sessions[2]))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 3)
    }

    @Test func aThousandQuietChangesCostOneWriteAtQuit() async throws {
        let file = try file()
        let clock = ManualClock()
        let session = try #require(Fixtures.main.sessions.first)
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .zero, quietInterval: .seconds(60),
            clock: clock
        )
        await store.apply(.sessionUpserted(session))
        await settle(clock)
        #expect(await DomainStore.load(from: file).sessions.count == 1)
        _ = await store.takeStats()
        for tick in 0 ..< 1000 {
            var ticking = session
            ticking.lastActivity = Date(timeIntervalSince1970: 1_800_000_000 + Double(tick))
            await store.apply(.sessionUpserted(ticking), quiet: true)
        }
        await clock.advance(by: .seconds(59))
        #expect(await store.takeStats().writes == 0, "ticks of activity write nothing while the app runs")
        await store.flushAll()
        #expect(await store.takeStats().writes == 1)
    }

    // MARK: The background file

    private func github(_ viewer: String) -> GitHubState {
        var state = Fixtures.main.github
        state.viewer = viewer
        return state
    }

    @Test func theCacheGoesToItsOwnFileAndTheCoreKeepsSessions() async throws {
        let file = try file()
        let store = DomainStore(domain: Fixtures.main, file: file)
        await store.flush()
        let data = try Data(contentsOf: file)
        let core = try DomainStore.decode(data).get()
        #expect(core.sessions.count == Fixtures.main.sessions.count)
        #expect(core.github == GitHubState(), "the cache is not in the core file")
        #expect(core.pullDetails.isEmpty)
        #expect(FileManager.default.fileExists(atPath: DomainStore.backgroundFile(of: file).path))
        let loaded = await DomainStore.load(from: file)
        #expect(loaded == Fixtures.main, "both files read back as the one domain")
    }

    @Test func aSessionChangeDoesNotRewriteTheBackgroundFile() async throws {
        let file = try file()
        let sessions = Fixtures.main.sessions
        try #require(sessions.count >= 2)
        let clock = ManualClock()
        let store = DomainStore(
            domain: Domain.empty.applying([.githubSynced(github("first"))]), file: file,
            writeDelay: .milliseconds(1), minimumInterval: .zero, clock: clock
        )
        await store.flush()
        let background = DomainStore.backgroundFile(of: file)
        try Data("sentinel".utf8).write(to: background)
        await store.apply(.sessionUpserted(sessions[1]))
        // The core file is read directly: `load` would take the sentinel for an unreadable background file.
        await settle(clock)
        #expect(try DomainStore.decode(Data(contentsOf: file)).get().sessions.count == 1)
        #expect(try Data(contentsOf: background) == Data("sentinel".utf8), "only the core was written")
    }

    @Test func aSyncWaitsOutTheBackgroundIntervalAndQuitWritesIt() async throws {
        let file = try file()
        let clock = ManualClock()
        let store = DomainStore(
            file: file, writeDelay: .milliseconds(1), minimumInterval: .zero, backgroundInterval: .seconds(60),
            clock: clock
        )
        await store.apply(.githubSynced(github("first")))
        await settle(clock)
        #expect(await DomainStore.load(from: file).github.viewer == "first")
        await store.apply(.githubSynced(github("second")))
        await clock.advance(by: .seconds(30))
        #expect(await DomainStore.load(from: file).github.viewer == "first", "the second sync waits")
        await clock.advance(by: .seconds(31))
        #expect(await DomainStore.load(from: file).github.viewer == "second", "and is written when the interval is up")
        await store.apply(.githubSynced(github("third")))
        await clock.advance(by: .seconds(1))
        await store.flushAll()
        #expect(await DomainStore.load(from: file).github.viewer == "third", "quit writes it at once")
    }

    @Test func aCacheWrittenBeforeTheSplitStillLoadsWhole() async throws {
        let file = try file()
        let old = CachedDomain(version: CachedDomain.currentVersion, domain: Fixtures.main.leavingLog)
        try JSONEncoder.heed.encode(old).write(to: file)
        let loaded = await DomainStore.load(from: file)
        #expect(loaded.github == Fixtures.main.github)
        #expect(loaded.pullDetails == Fixtures.main.pullDetails)
    }

    @Test func aBackgroundFileThatDoesNotReadIsMovedAsideAndTheCoreStillLoads() async throws {
        let file = try file()
        let store = DomainStore(domain: Fixtures.main, file: file)
        await store.flush()
        try Data("not json".utf8).write(to: DomainStore.backgroundFile(of: file))
        let loaded = await DomainStore.load(from: file)
        #expect(loaded.sessions.count == Fixtures.main.sessions.count)
        #expect(loaded.github == GitHubState())
        let dir = file.deletingLastPathComponent().path
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir)
            .contains { $0.hasPrefix("domain.background.unreadable-") })
    }
}
