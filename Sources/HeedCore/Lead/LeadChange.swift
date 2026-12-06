import Foundation

/// A change to the plan the lead proposes in chat. Only these: heed applies them through the plan ops after you
/// confirm, and never to a task that has started.
public enum LeadChange: Hashable, Sendable, Codable {
    case addTask(title: String, minutes: Int, after: [String])
    case skipTask(String)
    case resizeTask(String, minutes: Int)
    case pause
    case resume

    /// The change an MCP call's arguments name, or why they do not.
    public static func parse(_ arguments: JSONValue?) -> Result<LeadChange, LeadChangeError> {
        guard let kind = arguments?["kind"]?.string else { return .failure(.init("a change needs a kind")) }
        let task = arguments?["task"]?.string.flatMap { $0.isEmpty ? nil : $0 }
        let minutes = arguments?["minutes"]?.int
        switch kind {
        case "add_task":
            guard let title = arguments?["title"]?.string, !title.trimmingCharacters(in: .whitespaces).isEmpty else {
                return .failure(.init("add_task needs a title"))
            }
            guard let minutes, minutes > 0 else { return .failure(.init("add_task needs minutes (an estimate)")) }
            let after = arguments?["after"]?.array?.compactMap(\.string) ?? []
            return .success(.addTask(title: title, minutes: minutes, after: after))
        case "skip_task":
            guard let task else { return .failure(.init("skip_task needs a task")) }
            return .success(.skipTask(task))
        case "resize_task":
            guard let task, let minutes, minutes > 0 else {
                return .failure(.init("resize_task needs a task and minutes"))
            }
            return .success(.resizeTask(task, minutes: minutes))
        case "pause": return .success(.pause)
        case "resume": return .success(.resume)
        default: return .failure(.init("no change called \(kind)"))
        }
    }

    /// One line for a chip.
    public var line: String {
        switch self {
        case let .addTask(title, minutes, _): "add \"\(title)\" (\(SplitSchedule.text(Double(minutes) / 60)))"
        case let .skipTask(task): "skip task \(task)"
        case let .resizeTask(task, minutes): "make task \(task) \(SplitSchedule.text(Double(minutes) / 60))"
        case .pause: "pause the goal"
        case .resume: "resume the goal"
        }
    }
}

public struct LeadChangeError: Error, Equatable, Sendable, CustomStringConvertible {
    public var description: String
    public init(_ description: String) { self.description = description }
}

/// What a change would do, in heed's numbers: `SplitSchedule` re-run over what has not finished, and the spend at the
/// goal's own rate so far (`SwarmUsageRollup`). The lead may add words around it; the numbers are not its.
public struct ImpactPreview: Hashable, Sendable, Codable {
    /// Why the change cannot be made, when it cannot (a task already running is never touched).
    public var refusal: String?
    /// Hours to the finish of what is left, before and after.
    public var hoursBefore: Double
    public var hoursAfter: Double
    /// Dollars the change adds (negative: saves), at the rate agents have spent so far; nil when there is no rate yet.
    public var spendDelta: Double?
    /// What heed would ask you about if you confirm.
    public var asksYou: [String]

    public init(
        refusal: String? = nil, hoursBefore: Double, hoursAfter: Double, spendDelta: Double?, asksYou: [String]
    ) {
        self.refusal = refusal
        self.hoursBefore = hoursBefore
        self.hoursAfter = hoursAfter
        self.spendDelta = spendDelta
        self.asksYou = asksYou
    }

    public var hoursDelta: Double { hoursAfter - hoursBefore }

    /// The lines on the confirm chips.
    public var lines: [String] {
        if let refusal { return [refusal] }
        var lines: [String] = []
        let delta = hoursDelta
        if abs(delta) < 0.05 {
            lines.append("finish stays \(SplitSchedule.text(hoursAfter)) away")
        } else {
            lines.append("finish \(delta > 0 ? "+" : "-")\(SplitSchedule.text(abs(delta))), "
                + "\(SplitSchedule.text(hoursBefore)) to \(SplitSchedule.text(hoursAfter))")
        }
        if let spendDelta, abs(spendDelta) >= 0.005 {
            lines.append("spend \(spendDelta > 0 ? "+" : "-")$\(String(format: "%.2f", abs(spendDelta)))")
        }
        lines.append(contentsOf: asksYou.isEmpty ? ["asks you nothing"] : asksYou.map { "asks you: \($0)" })
        return lines
    }
}

public enum LeadImpact {
    /// The preview of `change` on `tasks`. `done` and `started` are task ids (started includes done): a task that
    /// has started is never touched. `dollarsPerHour`: what an agent hour has cost on this goal so far.
    public static func preview(
        _ change: LeadChange, tasks: [SwarmTask], done: Set<String>, started: Set<String>,
        autonomy: SwarmSettings.Autonomy, dollarsPerHour: Double?
    ) -> ImpactPreview {
        let remaining = remaining(tasks, done: done)
        let before = SplitSchedule.make(remaining.map { SplitPart(task: $0) })
        var preview = ImpactPreview(
            refusal: nil, hoursBefore: before.makespan, hoursAfter: before.makespan, spendDelta: nil, asksYou: []
        )
        var changed = remaining
        switch change {
        case .pause, .resume:
            return preview
        case let .addTask(title, minutes, after):
            var waits: [String] = []
            for word in after {
                guard case let .task(id)? = SwarmAddress.parse(word, tasks: tasks) else {
                    preview.refusal = "no task \(word) to wait for"
                    return preview
                }
                if !done.contains(id) { waits.append(id) }
            }
            changed.append(SwarmTask(
                id: "new/" + UUID().uuidString.prefix(6).lowercased(), title: title, phase: tasks.last?.phase ?? "",
                estimate: minutes, after: waits
            ))
        case let .skipTask(word):
            guard let id = resolve(word, tasks, started: started, refusal: &preview.refusal) else { return preview }
            changed.removeAll { $0.id == id }
            changed = changed.map { var task = $0; task.after.removeAll { $0 == id }; return task }
        case let .resizeTask(word, minutes):
            guard let id = resolve(word, tasks, started: started, refusal: &preview.refusal) else { return preview }
            changed = changed.map { var task = $0; if task.id == id { task.estimate = minutes }; return task }
        }
        let after = SplitSchedule.make(changed.map { SplitPart(task: $0) })
        preview.hoursAfter = after.makespan
        if let dollarsPerHour {
            let delta = SplitSchedule.make(changed.map { SplitPart(task: $0) }).alone
                - before.alone
            preview.spendDelta = delta * dollarsPerHour
        }
        if autonomy != .toTheEnd {
            preview.asksYou = ["approve the plan change"]
        }
        return preview
    }

    /// The tasks that have not finished, with what they wait for cut down to what has not finished either.
    static func remaining(_ tasks: [SwarmTask], done: Set<String>) -> [SwarmTask] {
        tasks.filter { !done.contains($0.id) }.map {
            var task = $0
            task.after.removeAll { done.contains($0) }
            return task
        }
    }

    private static func resolve(
        _ word: String, _ tasks: [SwarmTask], started: Set<String>, refusal: inout String?
    ) -> String? {
        guard case let .task(id)? = SwarmAddress.parse(word, tasks: tasks) else {
            refusal = "no task \(word) in the plan"
            return nil
        }
        guard !started.contains(id) else {
            refusal = "task \(word) has started: a running or finished task is never changed"
            return nil
        }
        return id
    }

    /// The plan after `change`, for the op that records it (`GoalOps.changePlan`), with the kind of steering row it is.
    public static func apply(
        _ change: LeadChange, to tasks: [SwarmTask]
    ) -> (tasks: [SwarmTask], kind: SwarmSteer.Kind, text: String)? {
        switch change {
        case .pause, .resume:
            return nil
        case let .addTask(title, minutes, after):
            let waits = after.compactMap { word -> String? in
                if case let .task(id)? = SwarmAddress.parse(word, tasks: tasks) { id } else { nil }
            }
            let slug = title.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
                .split(separator: "-").joined(separator: "-")
            let prefix = tasks.first?.id.split(separator: "/").first.map(String.init) ?? "goal"
            var task = SwarmTask(
                id: "\(prefix)/\(slug.isEmpty ? "task" : slug)", title: title, phase: tasks.last?.phase ?? "",
                estimate: minutes, after: waits
            )
            task.owner = nil
            return (tasks + [task], .add, "added \(title)")
        case let .skipTask(word):
            guard case let .task(id)? = SwarmAddress.parse(word, tasks: tasks),
                  let task = tasks.first(where: { $0.id == id }) else { return nil }
            let rest = tasks.filter { $0.id != id }
                .map { var other = $0; other.after.removeAll { $0 == id }; return other }
            return (rest, .drop, "dropped \(task.title)")
        case let .resizeTask(word, minutes):
            guard case let .task(id)? = SwarmAddress.parse(word, tasks: tasks) else { return nil }
            let title = tasks.first { $0.id == id }?.title ?? word
            return (
                tasks.map { var task = $0; if task.id == id { task.estimate = minutes }; return task },
                .edit,
                "changed the estimate of \(title) to \(minutes) minutes"
            )
        }
    }
}
