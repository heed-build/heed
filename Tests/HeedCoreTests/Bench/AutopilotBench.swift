import Foundation
@testable import HeedCore
import Testing

/// A synthetic world for Autopilot: 60 repos, 400 sessions with a full timeline, 2,000 ledger versions, a long pilot
/// log and 600 PR details. Synthetic: it is not the owner's data.
enum AutopilotWorld {
    static let repos = (0 ..< 60).map { Repo(org: "acme", name: "repo\($0)") }

    /// What each PR's detail says of its repo's auto-merge: most repos answer on a late PR, as a real cache does.
    static let details: [(repo: Repo, allows: Bool?)] = (0 ..< 600).map { index in
        (repos[index % repos.count], index < 300 ? nil : index % 7 != 0)
    }

    static func record() -> AutopilotRecord {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var log: [PilotEvent] = []
        for index in 0 ..< 5000 {
            let ref = PullRef(repo: repos[index % repos.count], number: index % 600)
            let kinds: [PilotEvent.Kind] = [.sent, .addressed, .merged, .autoMerge, .copilot, .review, .items]
            log.append(PilotEvent(
                at: start.addingTimeInterval(Double(-index * 90)), ref: ref, kind: kinds[index % kinds.count],
                text: "sent \(index % 5) items"
            ))
        }
        var sessions: [Session] = []
        for index in 0 ..< 400 {
            var session = Session(
                id: "s\(index)", title: "Session \(index)", prompt: "p", repos: [repos[index % repos.count]],
                branch: "b\(index)", agent: "claude", state: ObservedState(.idle), lastActivity: start
            )
            session.timeline = (0 ..< Session.timelineLimit).map {
                TimelineEvent(
                    at: start.addingTimeInterval(Double(-$0 * 600)),
                    text: $0 % 9 == 0 ? "sent “carry on”" : "note \($0)"
                )
            }
            sessions.append(session)
        }
        let versions = (0 ..< 2000).map { index in
            LedgerVersion(
                session: "s\(index % 400)", writtenAt: start.addingTimeInterval(Double(-index * 300)),
                trigger: index % 5 == 0 ? "edited" : "idle",
                entry: LedgerEntry(
                    id: "s\(index % 400)",
                    title: "Entry \(index)",
                    repos: ["acme/repo\(index % 60)"],
                    startedAt: start
                )
            )
        }
        return AutopilotRecord(
            pilotLog: log, titles: [:], summaries: AutopilotSummary.written(versions), sessions: sessions,
            continuePrompt: "carry on"
        )
    }

    /// The facts as the app built them before: for every repo, a scan of every PR detail.
    static func legacyFacts() -> [String: AutopilotRepoFacts] {
        var facts: [String: AutopilotRepoFacts] = [:]
        for repo in repos {
            let allows = details.first { $0.repo == repo && $0.allows != nil }?.allows
            facts[repo.slug] = AutopilotRepoFacts(allowsAutoMerge: allows, copilotAvailable: true)
        }
        return facts
    }
}

@Suite(.enabled(if: Bench.enabled), .serialized)
struct AutopilotBench {
    private static func ms(_ seconds: Double) -> String { String(format: "%.2f", seconds * 1000) }

    /// Where's matrix, one body: a cell per repo and capability. Before, each cell rebuilt every repo's facts.
    @Test func theWhereMatrixBefore() {
        let config = HeedConfig.default
        let (median, slowest) = Bench.time(runs: 5) {
            for repo in AutopilotWorld.repos {
                for capability in Capability.allCases {
                    let facts = AutopilotWorld.legacyFacts()
                    _ = AutopilotCoverage.cell(
                        capability,
                        repo: repo,
                        config: config,
                        facts: facts[repo.slug] ?? .init()
                    )
                }
            }
        }
        print(
            "autopilot where body, facts rebuilt per cell (before): median \(Self.ms(median)) ms, slowest \(Self.ms(slowest)) ms"
        )
    }

    @Test func theWhereMatrixAfter() {
        let config = HeedConfig.default
        let (median, slowest) = Bench.time(runs: 20) {
            let facts = AutopilotRepoFacts.build(
                repos: AutopilotWorld.repos, autoMerge: AutopilotWorld.details, copilot: { _ in true }
            )
            for repo in AutopilotWorld.repos {
                for capability in Capability.allCases {
                    _ = AutopilotCoverage.cell(
                        capability,
                        repo: repo,
                        config: config,
                        facts: facts[repo.slug] ?? .init()
                    )
                }
            }
        }
        print(
            "autopilot where body, facts built once (after): median \(Self.ms(median)) ms, slowest \(Self.ms(slowest)) ms"
        )
    }

    /// Done's entries: built once per change now, once per ask before (the can-do body asked three times).
    @Test func theDoneEntries() {
        let record = AutopilotWorld.record()
        let (median, slowest) = Bench.time(runs: 10) { _ = AutopilotDone.entries(record) }
        print("autopilot done entries (one build): median \(Self.ms(median)) ms, slowest \(Self.ms(slowest)) ms")
    }
}
