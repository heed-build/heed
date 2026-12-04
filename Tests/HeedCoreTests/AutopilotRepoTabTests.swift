import Foundation
@testable import HeedCore
import Testing

/// A repo's Autopilot tab: a row per capability with its level, the week's count, and whether the repo differs from
/// the default; and the click on a matrix cell, which moves it to the next level.
struct AutopilotRepoTabTests {
    private let docs = Repo(org: "acme", name: "docs")
    private let site = Repo(org: "acme", name: "site")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private var config: HeedConfig {
        var config = HeedConfig.default
        config.pilot = PilotRules(repos: [
            docs.slug: PilotOverrides(green: .auto, merge: .heed), site.slug: PilotOverrides(green: .ask),
        ])
        return config
    }

    private func entry(_ capability: Capability, _ repo: Repo) -> AutopilotEntry {
        AutopilotEntry(id: UUID().uuidString, at: now, capability: capability, text: "did", repo: repo.slug)
    }

    private func rows(_ repo: Repo, week: [AutopilotEntry] = []) -> [AutopilotRepoTab.Row] {
        AutopilotRepoTab.rows(repo: repo, config: config, facts: AutopilotRepoFacts(), week: week)
    }

    @Test func aRowForEveryCapabilityWhereHasAColumnFor() {
        #expect(rows(docs).map(\.capability) == AutopilotRepoTab.capabilities)
        #expect(Set(AutopilotRepoTab.capabilities) == Set(Capability.allCases).subtracting([.resume, .names]))
    }

    @Test func eachRowCarriesTheLevelTheRepoHas() {
        let docsRows = rows(docs)
        #expect(docsRows.first { $0.capability == .green }?.cell.state == .on)
        #expect(docsRows.first { $0.capability == .merge }?.cell.state == .on)
        #expect(docsRows.first { $0.capability == .copilot }?.cell.state == .off)
        #expect(rows(site).first { $0.capability == .green }?.cell.state == .ask)
    }

    @Test func aRepoThatSetsItselfAwayFromTheDefaultIsAnOverride() {
        let green = rows(docs).first { $0.capability == .green }
        #expect(green?.isOverride == true)
        // The default is ask: a repo that says ask is the default, not an override.
        #expect(rows(site).first { $0.capability == .green }?.isOverride == false)
        // Nothing set: inherited.
        let copilot = rows(docs).first { $0.capability == .copilot }
        #expect(copilot?.isOverride == false)
        #expect(copilot?.inherited == "inherited · off")
    }

    @Test func aGlobalCapabilityIsNeverAnOverrideOrInherited() {
        for row in rows(docs) where row.capability.scope == .everywhere {
            #expect(!row.isOverride && row.inherited == nil)
        }
    }

    @Test func theWeekIsCountedForThisRepoOnly() {
        let week = [entry(.green, docs), entry(.green, docs), entry(.merge, docs), entry(.green, site)]
        let docsRows = rows(docs, week: week)
        #expect(docsRows.first { $0.capability == .green }?.thisWeek == 2)
        #expect(docsRows.first { $0.capability == .green }?.status == "2 this week")
        #expect(docsRows.first { $0.capability == .merge }?.thisWeek == 1)
        #expect(rows(site, week: week).first { $0.capability == .green }?.thisWeek == 1)
        #expect(rows(site, week: week).first { $0.capability == .merge }?.thisWeek == 0)
    }

    @Test func onlyAutoCarriesTheBolt() {
        #expect(AutopilotRepoTab.glyph(.on) == .bolt)
        #expect(AutopilotRepoTab.glyph(.ask) == .pointer)
        #expect(AutopilotRepoTab.glyph(.off) == .pointer)
    }

    @Test func mergeCopilotAndReviewersHaveNoAskFirst() {
        for capability in [Capability.merge, .copilot, .reviewers, .goals, .summaries] {
            #expect(AutopilotRepoTab.choices(capability) == [.off, .on])
        }
        #expect(AutopilotRepoTab.choices(.green) == [.off, .ask, .on])
        // Every level offered is one the switch can write.
        for capability in AutopilotRepoTab.capabilities {
            for choice in AutopilotRepoTab.choices(capability) {
                #expect((try? AutopilotSwitch.writes(capability, choice, repo: nil, config: config)) != nil)
            }
        }
    }

    @Test func aClickMovesTheCellToTheNextLevelAndRoundToOff() {
        #expect(AutopilotRepoTab.next(after: .off, .green) == .ask)
        #expect(AutopilotRepoTab.next(after: .ask, .green) == .on)
        #expect(AutopilotRepoTab.next(after: .on, .green) == .off)
        #expect(AutopilotRepoTab.next(after: .off, .merge) == .on)
        #expect(AutopilotRepoTab.next(after: .on, .merge) == .off)
    }

    @Test func aHeldAutoMergeCountsAsOn() {
        let held = AutopilotCell(.ask, "held", note: "auto-merge off on GitHub", warning: true)
        #expect(AutopilotRepoTab.level(of: held, .merge) == .on)
        #expect(AutopilotRepoTab.level(of: AutopilotCell(.ask, "ask"), .green) == .ask)
    }

    @Test func theTabFollowsTheOthersRoundTheCircle() {
        #expect(BrowseTab.issues.other == .worktrees)
        #expect(BrowseTab.worktrees.other == .autopilot)
        #expect(BrowseTab.autopilot.other == .notes)
        #expect(BrowseTab.notes.other == .issues)
        #expect(BrowseTab.autopilot.title == "Autopilot")
    }

    @Test func theStripNamesTheReposItWasDoneIn() {
        let strip = AutopilotRepoTab.strip(done: 53, repos: 5)
        #expect(strip.lead + strip.figure + strip.tail == "This week heed took 53 things off your hands, in 5 repos.")
        #expect(AutopilotRepoTab.strip(done: 1, repos: 1).tail == " off your hands, in 1 repo.")
        #expect(AutopilotRepoTab.strip(done: 0, repos: 0).figure.isEmpty)
    }
}

/// The rail's Running now and Stalled: what they hold, and that nothing is in both.
struct AutopilotFacetTests {
    private func pull(_ number: Int, _ status: PilotStatus, merge: MergeMode = .off) -> AutopilotPull {
        AutopilotPull(ref: PullRef(repo: Repo(org: "acme", name: "docs"), number: number), status: status, merge: merge)
    }

    @Test func runningIsWhatHeedWorksOnAndStalledWhatItStoppedOn() {
        let pulls = [
            pull(1, .feeding), pull(2, .stalled(rounds: 3)), pull(3, .unwatched), pull(4, .green, merge: .heed),
            pull(5, .closed(merged: true)), pull(6, .passing),
        ]
        #expect(pulls.filter(AutopilotNow.Facet.running.matches).map(\.ref.number) == [1, 4])
        #expect(pulls.filter(AutopilotNow.Facet.stalled.matches).map(\.ref.number) == [2])
        for pull in pulls {
            #expect(!(AutopilotNow.Facet.running.matches(pull) && AutopilotNow.Facet.stalled.matches(pull)))
        }
        // Now's tab count is both together.
        #expect(AutopilotNow.activeCount(pulls) == 3)
        #expect(AutopilotNow.count(.running, pulls) == 2 && AutopilotNow.count(.stalled, pulls) == 1)
    }
}
