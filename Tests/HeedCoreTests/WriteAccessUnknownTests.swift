import Foundation
@testable import HeedCore
import Synchronization
import Testing

/// A viewer without push access cannot read anyone's permission: every lookup is a 403. That is "unknown", kept for
/// the book's lifetime, not "cannot write" asked again for each member on every refresh.
@Suite(.scratch)
struct WriteAccessUnknownTests {
    private let repo = Repo(org: "globex", name: "api")
    private let refused = "gh: Must have push access to view collaborator permission. (HTTP 403)"

    @Test func aRefusalForWantOfPushAccessIsKeptAsUnknownAndAskedOncePerLifetime() async {
        let clock = Mutex(Date(timeIntervalSince1970: 0))
        let book = WriteAccessBook(ttl: 600) { clock.withLock { $0 } }
        let asked = Mutex<[String]>([])
        @Sendable func fetch(_: Repo, _ login: String) async throws -> Bool {
            asked.withLock { $0.append(login) }
            throw WriteAccessUnknown(description: "Must have push access")
        }
        #expect(await book.writers(among: ["ann", "bo", "cy"], in: repo, fetch: fetch).isEmpty)
        #expect(await book.writers(among: ["ann", "bo", "cy"], in: repo, fetch: fetch).isEmpty)
        #expect(asked.withLock { $0 }.count == 3)
        #expect(book.isUnknown(repo, "ANN") && book.canWrite(repo, "ann") == nil)
        clock.withLock { $0 += 601 }
        #expect(!book.isUnknown(repo, "ann"))
        _ = await book.resolve(repo, "ann", fetch: fetch)
        #expect(asked.withLock { $0 }.count == 4)
    }

    @Test func anOrdinaryFailureIsStillNotKept() async {
        let book = WriteAccessBook()
        let asked = Mutex(0)
        @Sendable func fetch(_: Repo, _: String) async throws -> Bool {
            asked.withLock { $0 += 1 }
            throw GitHub.Failure(description: "offline")
        }
        _ = await book.resolve(repo, "ann", fetch: fetch)
        _ = await book.resolve(repo, "ann", fetch: fetch)
        #expect(asked.withLock { $0 } == 2 && !book.isUnknown(repo, "ann"))
    }

    @Test func ghsPushAccessRefusalIsClassifiedUnknownAndAnythingElseIsAFailure() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "collaborators/ann/", stderr: refused, code: 1),
            .init(match: "collaborators/bo/", stderr: "gh: Server Error (HTTP 500)", code: 1),
            .init(match: "collaborators/cy/", stdout: #"{"permission":"write","role_name":"write"}"#),
        ])
        try await GitHub.$executable.withValue(gh.path) {
            await #expect(throws: WriteAccessUnknown.self) { try await GitHub.canWrite(repo, login: "ann", caller: "t")
            }
            do {
                _ = try await GitHub.canWrite(repo, login: "bo", caller: "t")
                Issue.record("a 500 was read as an answer")
            } catch is WriteAccessUnknown {
                Issue.record("a 500 was read as unknown")
            } catch {}
            let allowed = try await GitHub.canWrite(repo, login: "cy", caller: "t")
            #expect(allowed)
        }
    }

    @Test func aReadOnlyViewerAsksOncePerMemberHoweverOftenItRefreshes() async throws {
        let gh = try ScriptedGh(rules: [.init(match: "collaborators/", stderr: refused, code: 1)])
        let book = WriteAccessBook()
        try await GitHub.$executable.withValue(gh.path) {
            for _ in 0 ..< 3 {
                let writers = await book.writers(among: ["ann", "bo"], in: repo) { repo, login in
                    try await GitHub.canWrite(repo, login: login, caller: "t")
                }
                #expect(writers.isEmpty)
            }
        }
        #expect(gh.count("collaborators/") == 2)
    }
}
