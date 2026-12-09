import Foundation
import HeedCore

/// What the entry points beyond Browse share (`ExternalGate`): read who wrote the work a run or session is about, and
/// say what heed's own bootstrap holds back. The decision is `HeedCore`'s; this asks `gh` (through its caches) and
/// hands the answer on. Nothing is asked in the fake world, where what is not known is left out.
extension AppModel {
    /// The gate's answer for `subjects`: what is not known is read first, for a few seconds at most.
    func gate(_ subjects: [ExternalGate.Subject], entry: ExternalGate.Entry) async -> ExternalGate.Outcome {
        let context = externalGateContext
        guard !(isFixture || tutor != nil) else {
            return ExternalGate.decide(subjects.filter { $0.facts != nil }, entry: entry, context: context)
        }
        let resolved = await ExternalGate.resolve(subjects, context: context)
        return ExternalGate.decide(resolved, entry: entry, context: context)
    }

    /// The pull requests and issues a goal item is about (its links), ready for the gate.
    func gateSubjects(of item: GoalItem) -> [ExternalGate.Subject] {
        let linked = item.links.filter { $0.kind == .pr || $0.kind == .issue }
            .map { ExternalGate.Subject.link($0.kind, $0.target) }
        // An item typed in by hand may name a pull request or issue only in its words: a URL in its title or reason, or
        // `org/repo#12`, `repo#12`, `PR 12`, `#12` (a mention that names no one repo counts as unknown: it holds back).
        let words = item.title + " " + (item.reason ?? "")
        let named = PromptLink.links(in: words).map(ExternalGate.Subject.link)
        let siblings = goals.snapshot.items(of: item.goal)
        let mentions = ItemMentions.find(
            in: words, repos: ItemMentions.repos(of: siblings, tracker: goals.snapshot.goal(item.goal)?.tracker?.repo)
        ).map(\.subject)
        var seen = Set(linked.map(\.id))
        return linked + (named + mentions).filter { seen.insert($0.id).inserted }
    }

    /// Whether a goal item is about work from an external contributor, as far as heed has read it (nothing is asked
    /// here: a row draws from what `linkFacts` and Browse's items already hold).
    func goalItemExternal(_ item: GoalItem) -> ExternalWork? {
        let subjects = gateSubjects(of: item).map { subject -> ExternalGate.Subject in
            if let known = linkFacts[subject.id] { return known }
            if let found = browse.items.first(where: { $0.id == subject.id }) { return .item(found) }
            return subject
        }
        // Only what was read counts for a row: an item nobody has read yet shows nothing (the worker's start reads it).
        let read = subjects.filter { $0.facts != nil }
        guard !read.isEmpty else { return nil }
        return ExternalGate.decide(read, entry: .goalWorker, context: externalGateContext).work
    }

    /// Reads who wrote the work of a goal's items, once, so its rows can say (`goalItemExternal`).
    func readGoalItemAuthors(_ goal: String) {
        guard !(isFixture || tutor != nil) else { return }
        let subjects = goals.snapshot.items(of: goal).flatMap(gateSubjects(of:))
            .filter { linkFacts[$0.id] == nil && !authorLookups.contains($0.id) }
        guard !subjects.isEmpty else { return }
        authorLookups.formUnion(subjects.map(\.id))
        let context = externalGateContext
        Task { [weak self] in
            let resolved = await ExternalGate.resolve(subjects, context: context, seconds: 20)
            guard let self else { return }
            for subject in resolved where subject.facts != nil {
                linkFacts[subject.id] = subject
            }
        }
    }

    /// A goal's task (its item's id) when its work is an external contributor's, as far as heed has read it.
    func goalTaskExternal(_ id: String) -> ExternalWork? {
        goals.snapshot.items.first { $0.id == id }.flatMap(goalItemExternal)
    }
}
