import Foundation
@testable import HeedCore
import Testing

/// What Autopilot does on a pull request from an external contributor: it watches, and starts nothing.
struct AutopilotExternalTests {
    private let trusted = ExternalGate.Outcome.trusted
    private let external = ExternalGate.Outcome(
        kind: .external, externals: [:], unresolved: [], recorded: ExternalWork(logins: ["@mara"])
    )
    private let unknown = ExternalGate.Outcome(
        kind: .unknown, externals: [:], unresolved: ["acme/docs#3"], recorded: nil
    )

    private func outcome(_ kind: ExternalGate.Outcome.Kind) -> ExternalGate.Outcome {
        switch kind {
        case .trusted: trusted
        case .external: external
        case .unknown: unknown
        }
    }

    /// The refusal table: every action, every kind of author, both settings, pressed or not.
    @Test func theTable() {
        let kinds: [ExternalGate.Outcome.Kind] = [.trusted, .external, .unknown]
        for kind in kinds {
            for policy in AutopilotExternal.Policy.allCases {
                for explicit in [false, true] {
                    let label = "\(kind) \(policy) explicit \(explicit)"
                    let feedback = AutopilotExternal.decide(
                        .sendFeedback, outcome: outcome(kind), policy: policy, explicit: explicit
                    )
                    let merge = AutopilotExternal.decide(
                        .autoMerge, outcome: outcome(kind), policy: policy, explicit: explicit
                    )
                    let byHand = AutopilotExternal.decide(
                        .mergeByHand, outcome: outcome(kind), policy: policy, explicit: explicit
                    )
                    #expect(byHand == .go, "merging by hand is GitHub's, nothing runs here: \(label)")
                    if kind == .trusted {
                        #expect(feedback == .go && merge == .go, Comment(rawValue: label))
                        continue
                    }
                    #expect(merge.isRefusal, "heed never merges it on its own: \(label)")
                    switch (policy, explicit) {
                    case (.watch, _):
                        #expect(feedback.isRefusal, "watch starts nothing, pressed or not: \(label)")
                    case (.ask, false):
                        #expect(feedback.isRefusal, "ask acts only when you press the button: \(label)")
                    case (.ask, true):
                        guard case let .confirm(_, lines) = feedback else {
                            Issue.record("ask asks when you press: \(label)")
                            continue
                        }
                        #expect(lines.joined().contains("installs, setup or copied files"), Comment(rawValue: label))
                        #expect(lines.joined().contains("worktree of its branch"), "names what runs: \(label)")
                    }
                }
            }
        }
    }

    @Test func theRefusalSaysWhyInPlainWords() {
        let watch = AutopilotExternal.decide(.sendFeedback, outcome: external, policy: .watch, explicit: false)
        #expect(watch == .refuse("external contributor: heed only watches this one"))
        let pressed = AutopilotExternal.decide(.sendFeedback, outcome: external, policy: .watch, explicit: true)
        guard case let .refuse(text) = pressed else { Issue.record("pressed on watch refuses")
            return
        }
        #expect(text.hasPrefix(AutopilotExternal.watchReason) && text.contains("external = \"ask\""))
    }

    @Test func anAuthorHeedCannotReadIsNamedAsSuchInTheQuestion() {
        let pressed = AutopilotExternal.decide(.sendFeedback, outcome: unknown, policy: .ask, explicit: true)
        guard case let .confirm(_, lines) = pressed else {
            Issue.record("asks")
            return
        }
        #expect(lines[0].contains("could not tell who wrote"))
        guard case let .confirm(_, named) = AutopilotExternal.decide(
            .sendFeedback, outcome: external, policy: .ask, explicit: true
        ) else {
            Issue.record("asks")
            return
        }
        #expect(named[0].contains("@mara"))
    }

    @Test func theCardSaysNoRoundIsComingForARoundThatWouldWorkInTheBranch() {
        let round = PilotPlan.Round(goal: .green, agent: "claude", model: nil, timeout: 1800, instructions: 0)
        for step in [PilotPlan.Step.helper(round), .background(round)] {
            #expect(AutopilotExternal.step(step, outcome: external, policy: .watch) == .nothing(
                AutopilotExternal.watchReason
            ))
            #expect(AutopilotExternal.step(step, outcome: trusted, policy: .watch) == step)
        }
        #expect(AutopilotExternal.step(.paused(until: nil), outcome: external, policy: .watch) == .paused(until: nil))
        #expect(AutopilotExternal.step(.nothing("merged"), outcome: external, policy: .ask) == .nothing("merged"))
    }

    // MARK: [pilot] external

    @Test func theSettingDefaultsToWatchAndResolvesPerRepo() throws {
        let (decoded, problems) = ConfigLoader.decode("""
        [pilot]
        external = "ask"
        [orgs.globex]
        external = "watch"
        [repos."globex/site"]
        external = "ask"
        [repos."globex/bad"]
        external = "always"
        """)
        let config = try #require(decoded)
        #expect(PilotSettings().external == .watch)
        #expect(config.pilot.defaults.external == .ask)
        #expect(config.pilot.resolve(Repo(org: "globex", name: "other")).external == .watch)
        #expect(config.pilot.resolve(Repo(org: "globex", name: "site")).external == .ask)
        #expect(config.pilot.resolve(Repo(org: "initech", name: "x")).external == .ask)
        #expect(problems.map(\.path) == ["repos.globex/bad.external"])
        let (none, _) = ConfigLoader.decode("[pilot]\nmerge = \"off\"\n")
        #expect(try #require(none).pilot.defaults.external == .watch)
    }

    @Test func theKeyIsOnOrgsAndReposAndInTheSettingsCatalog() {
        #expect(Overrides.keys(for: .org("globex")).map(\.id).contains("external"))
        #expect(Overrides.keys(for: .repo(Repo(org: "globex", name: "site"))).map(\.id).contains("external"))
        #expect(SettingsCatalog.entries.contains { $0.id == "pilot.external" })
        #expect(SettingsCatalog.entries.contains { $0.id == "override.external" })
    }

    @Test func theShippedTemplateSaysWatchAndParsesCleanly() {
        let (decoded, problems) = ConfigLoader.decode(ConfigLoader.defaultSource)
        #expect(problems.isEmpty)
        #expect(decoded?.pilot.defaults.external == .watch)
        #expect(ConfigLoader.defaultSource.contains("external = \"watch\""))
    }
}
