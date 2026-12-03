import Foundation
import HeedCore

/// The caret's popover on a PR card's Make it green and Get it merged: which setting, for which PR, and whether a
/// level applies to this repo or to every repo.
struct PilotQuick: Equatable {
    var setting: PullActions.Setting
    var ref: PullRef
    var everywhere = false
}

/// The inspector's PR buttons and what they run: the domain (`PullActions`) decides which button shows and what it
/// does;
/// this reads the facts, runs the commands and writes the settings the popover changes.
extension AppModel {
    /// The button on a PR's card: Make it green, Get it merged, Request review, Stop, or none.
    func pullButton(_ pull: PullRequest) -> PullActions.Button {
        let effective = pilot(for: pull.ref)
        let mergeable = swarmPulls[pull.ref.description]?.hold == nil
            && (mergeCandidate(for: pull.ref)?.isCandidate ?? false)
        return PullActions.button(.init(
            pull, mergeable: mergeable, working: isWorking(on: pull.ref), green: effective.green,
            merge: effective.merge
        ))
    }

    /// A run or a helper of heed's is working on the PR now.
    func isWorking(on ref: PullRef) -> Bool {
        workingRun(for: ref) != nil || helpers.runs.contains { $0.ref == ref && $0.phase.isLive }
    }

    /// What heed's work on the PR says while it runs: the helper's headline, or the run's goal and round.
    func workText(for ref: PullRef) -> String? {
        if let helper = helpers.runs.first(where: { $0.ref == ref && $0.phase.isLive }) {
            return helper.headline.prefix(1).lowercased() + helper.headline.dropFirst()
        }
        return workingRun(for: ref).map { "\($0.goal.rawValue) · \($0.agent)" }
    }

    /// `pilot.green.now` (`zf`, Make it green): everything new on the PR goes to the agent now, whatever get it green
    /// is
    /// set to. The setting decides what heed does on its own; this is you.
    func makeGreenNow() {
        let refs = pilotTargets
        guard !refs.isEmpty else { return flash = noOpenPR }
        for ref in refs {
            guard feedback[ref.description] != nil else {
                fetchDetail(ref)
                flash = "#\(ref.number): reading it first, then \(keyText(for: "pilot.green.now")) again"
                continue
            }
            editPilot([ref]) { $0.queueNew() }
            logPilot(ref, .green, "made it green now (by you)")
            deliver(ref, explicit: true)
        }
    }

    /// `pilot.run.stop` on a PR a helper works on stops the helper; otherwise its run.
    func stopHelperWork(for ref: PullRef) -> Bool {
        guard let helper = helpers.runs.first(where: { $0.ref == ref && $0.phase.isLive }) else { return false }
        stopHelper(helper.id, why: "you stopped it")
        return true
    }

    // MARK: Quick settings

    func toggleQuickSettings(_ setting: PullActions.Setting) {
        guard let ref = pilotTargets.first else { return flash = noOpenPR }
        if pilotQuick?.setting == setting, pilotQuick?.ref == ref {
            pilotQuick = nil
        } else {
            pilotQuick = PilotQuick(setting: setting, ref: ref)
        }
    }

    func setQuickLevel(_ choice: AutopilotSwitch.Choice) {
        guard let quick = pilotQuick else { return }
        do {
            let writes = try PullActions.writes(
                quick.setting, choice, repo: quick.ref.repo, everywhere: quick.everywhere, config: config
            )
            writeAutopilot(writes)
            let word = quick.setting == .green ? "get it green" : "get it merged"
            flash = "\(word): \(choice.rawValue == "on" ? "auto" : choice.rawValue) for "
                + (quick.everywhere ? "every repo" : quick.ref.repo.name)
        } catch {
            if case let .noChoice(why) = error { flash = why }
        }
    }

    func setQuickRounds(by delta: Int) {
        guard let quick = pilotQuick else { return }
        let rounds = min(20, max(1, pilotSettings(for: quick.ref).maxRounds + delta))
        writeAutopilot([PullActions.roundsWrite(rounds, repo: quick.ref.repo, everywhere: quick.everywhere)])
    }

    func setQuickEverywhere(_ everywhere: Bool) { pilotQuick?.everywhere = everywhere }
}
