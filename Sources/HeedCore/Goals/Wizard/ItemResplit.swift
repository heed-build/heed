import Foundation

/// Editing a plan item on a running goal splits it again: the parts that carry it out and have not started are
/// replaced by new ones, and the parts that have started (or finished) are never touched. Pure: the split call that
/// makes the new parts is `WizardCalls.resplit`, the change is recorded through `GoalOps.changePlan`, and the numbers
/// the confirm line shows are the board's (`SplitSchedule`), the same ones an added task shows (`LeadImpact`).
public enum ItemResplit {
    public struct Refusal: Error, Hashable, Sendable, CustomStringConvertible {
        public var description: String
        public init(_ description: String) { self.description = description }
    }

    /// What the change comes to.
    public struct Outcome: Hashable, Sendable {
        /// The whole plan after: the new parts where the first replaced one was, everything else as it was.
        public var tasks: [SwarmTask]
        public var replaced: [String]
        public var added: [String]
        /// Finish and spend of what is left, before and after.
        public var preview: ImpactPreview
        /// The steering row's words.
        public var text: String
    }

    /// The parts that carry `item` out, in plan order.
    public static func parts(of item: String, in tasks: [SwarmTask]) -> [SwarmTask] {
        tasks.filter { $0.item == item }
    }

    /// The parts of `item` that have not started: the ones a change may replace.
    public static func unstarted(of item: String, in tasks: [SwarmTask], started: Set<String>) -> [SwarmTask] {
        parts(of: item, in: tasks).filter { !started.contains($0.id) }
    }

    /// Where the item stands, for its row: `3 parts · 1 started`, `not split into parts`.
    public static func line(of item: String, in tasks: [SwarmTask], started: Set<String>, done: Set<String>) -> String {
        let mine = parts(of: item, in: tasks)
        guard !mine.isEmpty else { return "not split into parts you can change" }
        let finished = mine.count { done.contains($0.id) }
        let going = mine.count { started.contains($0.id) && !done.contains($0.id) }
        var words = ["\(mine.count) part\(mine.count == 1 ? "" : "s")"]
        if finished > 0 { words.append("\(finished) done") }
        if going > 0 { words.append("\(going) started") }
        return words.joined(separator: " · ")
    }

    /// Why `item` cannot be split again, or nil when some part of it has not started.
    public static func check(item: String, title: String, tasks: [SwarmTask], started: Set<String>) -> Refusal? {
        let mine = parts(of: item, in: tasks)
        guard !mine.isEmpty else {
            return Refusal("no part carries out \(title): it was not split into parts heed can change")
        }
        guard mine.contains(where: { !started.contains($0.id) }) else {
            return Refusal("every part of \(title) has started: a started part is never changed")
        }
        return nil
    }

    /// The plan with `item`'s unstarted parts replaced by `new`. `started` includes `done`. Refused when no part
    /// carries
    /// the item out, or every one of them has started.
    public static func apply(
        item: String, title: String, new: [SwarmTask], to tasks: [SwarmTask], done: Set<String>, started: Set<String>,
        autonomy: SwarmSettings.Autonomy, dollarsPerHour: Double?
    ) -> Result<Outcome, Refusal> {
        guard !new.isEmpty else { return .failure(Refusal("the split made no parts for \(title)")) }
        if let refusal = check(item: item, title: title, tasks: tasks, started: started) { return .failure(refusal) }
        let replaced = unstarted(of: item, in: tasks, started: started)
        guard let first = replaced.first else { return .failure(Refusal("nothing to replace")) }
        let removed = Set(replaced.map(\.id))
        let kept = tasks.filter { !removed.contains($0.id) }
        // New ids that clash with a part that stays get a number after them.
        var taken = Set(kept.map(\.id))
        var added: [SwarmTask] = []
        var renamed: [String: String] = [:]
        for var task in new {
            let original = task.id
            var id = original
            var number = 2
            while taken.contains(id) {
                id = "\(original)-\(number)"
                number += 1
            }
            taken.insert(id)
            renamed[original] = id
            task.id = id
            added.append(task)
        }
        // What the replaced parts waited for outside themselves is what the new ones that wait for nothing wait for.
        var outside: [String] = []
        for task in replaced {
            for id in task.after where !removed.contains(id) && !outside.contains(id) {
                outside.append(id)
            }
        }
        let newIDs = Set(added.map(\.id))
        for index in added.indices {
            added[index].after = added[index].after.compactMap { renamed[$0] }.filter { $0 != added[index].id }
            added[index].item = item
            added[index].phase = first.phase
            if added[index].owner == nil { added[index].owner = first.owner }
            if added[index].host == nil { added[index].host = first.host }
            if !added[index].after.contains(where: newIDs.contains) { added[index].after = outside }
        }
        // What waited for a replaced part waits for the new parts nothing else of them waits for.
        let waited = Set(added.flatMap(\.after))
        let sinks = added.map(\.id).filter { !waited.contains($0) }
        var result: [SwarmTask] = []
        var placed = false
        for task in tasks {
            if removed.contains(task.id) {
                if !placed {
                    result.append(contentsOf: added)
                    placed = true
                }
                continue
            }
            var task = task
            if task.after.contains(where: removed.contains) {
                var after: [String] = []
                for id in task.after {
                    for next in removed.contains(id) ? sinks : [id] where !after.contains(next) {
                        after.append(next)
                    }
                }
                task.after = after
            }
            result.append(task)
        }
        let before = SplitSchedule.make(LeadImpact.remaining(tasks, done: done).map { SplitPart(task: $0) })
        let later = SplitSchedule.make(LeadImpact.remaining(result, done: done).map { SplitPart(task: $0) })
        var preview = ImpactPreview(
            refusal: nil, hoursBefore: before.makespan, hoursAfter: later.makespan, spendDelta: nil, asksYou: []
        )
        if let dollarsPerHour { preview.spendDelta = (later.alone - before.alone) * dollarsPerHour }
        if autonomy != .toTheEnd { preview.asksYou = ["approve the plan change"] }
        return .success(Outcome(
            tasks: result, replaced: replaced.map(\.id), added: added.map(\.id), preview: preview,
            text: "split \(title) again: \(replaced.count) part\(replaced.count == 1 ? "" : "s") became \(added.count)"
        ))
    }
}
