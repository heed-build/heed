import Foundation

/// How granular the split is, from few big parts to many small ones. The split call runs once, at the finest level,
/// each part naming the coarser part it belongs to (`SplitPart.group`); a coarser notch is made from it here, by
/// merging
/// parts the same way every time, so dragging the slider never calls a model and the same notch of the same split is
/// always the same parts.
public enum SplitGranularity {
    /// Notches on the slider.
    public static let notches = 5
    public static let middle = 3

    /// What share of the finest parts a notch keeps: 5 notches (from the board: 4, 6, 8, 11 and 15 of 15), or the 3 a
    /// first version ships; any other count spreads evenly from a quarter to all.
    public static func share(notch: Int, of notches: Int = SplitGranularity.notches) -> Double {
        let notch = min(max(notch, 1), notches)
        switch notches {
        case 5: return [0.27, 0.4, 0.53, 0.73, 1.0][notch - 1]
        case 3: return [0.4, 0.7, 1.0][notch - 1]
        case ...1: return 1
        default: return 0.25 + 0.75 * Double(notch - 1) / Double(notches - 1)
        }
    }

    /// How many parts a notch comes to out of `finest`: at least one, at most all.
    public static func target(finest: Int, notch: Int, of notches: Int = SplitGranularity.notches) -> Int {
        guard finest > 0 else { return 0 }
        return min(max(Int((Double(finest) * share(notch: notch, of: notches)).rounded()), 1), finest)
    }

    /// The parts after merging, and which of the finest parts each is made of (by id).
    public struct Merged: Hashable, Sendable {
        public var parts: [SplitPart]
        public var members: [String: [String]]

        /// The finest parts a part stands for: itself when it was not merged.
        public func originals(of id: String) -> [String] { members[id] ?? [id] }
    }

    /// `parts` merged down to `count` active parts (parts put off with Later are kept as they are). Each step merges
    /// the
    /// pair that is cheapest to lose: first two parts of one group, then a part with the part it waits for, then
    /// independent parts of one repo, last parts of different repos; among those the smallest together, then the
    /// earliest in plan order. A pair is never merged when another part sits between them (that would make the plan
    /// wait for itself). Stops early when no pair can be.
    public static func merge(_ parts: [SplitPart], to count: Int) -> Merged {
        var parts = parts
        var members = Dictionary(uniqueKeysWithValues: parts.map { ($0.id, [$0.id]) })
        let target = max(count, 1)
        while parts.count(where: { !$0.later }) > target, let (a, b) = cheapest(parts) {
            let kept = combine(parts[a], parts[b], members: (members[parts[a].id] ?? [], members[parts[b].id] ?? []))
            let gone = parts[b].id
            members[kept.id] = (members[parts[a].id] ?? [parts[a].id]) + (members[gone] ?? [gone])
            members[gone] = nil
            parts[a] = kept
            parts.remove(at: b)
            for index in parts.indices {
                var after = parts[index].task.after.map { $0 == gone ? kept.id : $0 }
                after = after.filter { $0 != parts[index].id }
                var unique: [String] = []
                for id in after where !unique.contains(id) {
                    unique.append(id)
                }
                parts[index].task.after = unique
            }
        }
        return Merged(parts: parts, members: members.filter { $0.value.count > 1 })
    }

    /// The pair to merge next, as indexes into `parts` (the earlier first).
    static func cheapest(_ parts: [SplitPart]) -> (Int, Int)? {
        var best: (key: [Int], pair: (Int, Int))?
        let succ = successors(parts)
        for a in parts.indices where !parts[a].later {
            for b in parts.indices where b > a && !parts[b].later {
                guard !blocked(parts[a].id, parts[b].id, succ) else { continue }
                let key = [
                    tier(parts[a], parts[b]), parts[a].minutes + parts[b].minutes, a, b,
                ]
                if best == nil || key.lexicographicallyPrecedes(best!.key) { best = (key, (a, b)) }
            }
        }
        return best?.pair
    }

    /// 0 one group, 1 one waits for the other, 2 one repo, 3 anything else, 4 different repos.
    static func tier(_ a: SplitPart, _ b: SplitPart) -> Int {
        if let group = a.group, group == b.group { return 0 }
        if a.task.after.contains(b.id) || b.task.after.contains(a.id) { return a.repo == b.repo ? 1 : 4 }
        if a.repo != nil, a.repo == b.repo { return 2 }
        return a.repo == nil || b.repo == nil ? 3 : 4
    }

    /// Part id -> the parts that wait for it.
    static func successors(_ parts: [SplitPart]) -> [String: [String]] {
        var succ: [String: [String]] = [:]
        for part in parts {
            for id in part.task.after {
                succ[id, default: []].append(part.id)
            }
        }
        return succ
    }

    /// Another part sits on a path between the two, either way round: merging would close a circle.
    static func blocked(_ a: String, _ b: String, _ succ: [String: [String]]) -> Bool {
        func reaches(_ from: String, _ target: String) -> Bool {
            var seen: Set<String> = []
            var stack = (succ[from] ?? []).filter { $0 != target }
            while let next = stack.popLast() {
                if next == target { return true }
                guard seen.insert(next).inserted else { continue }
                stack += succ[next] ?? []
            }
            return false
        }
        return reaches(a, b) || reaches(b, a)
    }

    /// Two parts as one: the first's place and id, both done-when lines and context, the estimates summed, waiting for
    /// what either waited for.
    static func combine(_ a: SplitPart, _ b: SplitPart, members: ([String], [String])) -> SplitPart {
        var part = a
        func union(_ x: [String], _ y: [String]) -> [String] {
            var out = x
            for item in y where !out.contains(item) {
                out.append(item)
            }
            return out
        }
        part.task.estimate = a.minutes + b.minutes
        part.size = PartSize(minutes: a.minutes + b.minutes)
        part.task.doneWhen = union(a.task.doneWhen, b.task.doneWhen)
        part.task.after = union(a.task.after, b.task.after).filter { $0 != a.id && $0 != b.id }
        part.context = union(a.context, b.context)
        // A part you placed keeps its agent when it is merged into one you did not.
        if b.pinned, !a.pinned { part.task.owner = b.task.owner }
        part.pinned = a.pinned || b.pinned
        let notes: [String] = [a.note, b.note].compactMap(\.self)
        part.note = notes.isEmpty ? nil : notes.joined(separator: " ")
        if a.group != b.group { part.group = nil }
        if a.repo != b.repo { part.repo = a.repo ?? b.repo }
        let together: Int = max(members.0.count, 1) + max(members.1.count, 1)
        if let group = part.group {
            part.task.title = group
        } else {
            let joined = "\(a.title) and \(b.title)"
            part.task.title = joined.count <= 56 ? joined : "\(a.title) and \(together - 1) more"
        }
        return part
    }
}

public extension SplitDraft {
    /// The draft at a notch of granularity: the finest draft's parts merged to the notch's count. The finest draft is
    /// what is stored; this is what shows and what goes.
    func coarsened(
        notch: Int,
        of notches: Int = SplitGranularity.notches
    ) -> (draft: SplitDraft, merged: SplitGranularity.Merged) {
        let target = SplitGranularity.target(finest: active.count, notch: notch, of: notches)
        let merged = SplitGranularity.merge(parts, to: target)
        var draft = self
        draft.parts = merged.parts
        return (draft, merged)
    }
}
