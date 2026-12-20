import Foundation

/// A child row under a session in the rail (design round 2, helper option D "one-line tree"): a helper or a get it
/// green run, drawn on one line: the kind's glyph, the verb and its target (`getting #412 green`), a time pill and its
/// state. Who runs it and its latest line of output live in the tooltip. Under the row a 1 pt hairline shows how far it
/// is, from what exists and nothing invented: a helper's plan steps, a run's PR checks, else a moving line while it
/// works. Pure, so the mapping is tested apart from the view.
public struct HelperChild: Equatable, Sendable, Identifiable {
    public enum Source: Equatable, Sendable {
        case helper, run
    }

    public enum State: String, CaseIterable, Sendable {
        case working, waiting, succeeded, failed, stopped
    }

    /// How far along it is.
    public enum Progress: Equatable, Sendable {
        /// Plan steps done, or checks passed, of all of them.
        case fraction(Double, step: String)
        /// It works and nothing says how far: a moving hairline.
        case indeterminate
        /// Nothing to draw: it waits, or it is over.
        case none
    }

    public var id: String
    public var source: Source
    public var state: State
    public var kindSymbol: String
    /// `getting #412 green`.
    public var title: String
    /// `3m 00s`.
    public var time: String
    public var progress: Progress
    public var tooltip: String
    /// It can be stopped (it is live).
    public var canStop: Bool

    /// `3m 00s`, `48s`, `12m`, `1h 05m`.
    public static func elapsed(_ seconds: Double) -> String {
        let total = max(Int(seconds), 0)
        if total < 60 { return "\(total)s" }
        if total < 600 { return "\(total / 60)m " + String(format: "%02d", total % 60) + "s" }
        if total < 3600 { return "\(total / 60)m" }
        return "\(total / 3600)h " + String(format: "%02d", total % 3600 / 60) + "m"
    }

    static func lowered(_ text: String) -> String { text.prefix(1).lowercased() + text.dropFirst() }

    public static func symbol(_ kind: HelperKind) -> String {
        switch kind {
        case .green: "checkmark.circle"
        case .conflict: "arrow.triangle.merge"
        case .review: "text.bubble"
        case .part: "square.stack.3d.up"
        }
    }

    public static func state(of phase: HelperRun.Phase, asking: Bool) -> State {
        switch phase {
        case .starting, .working: asking ? .waiting : .working
        case .asking: .waiting
        case .paused: .waiting
        case let .done(reason): reason == .endTurn ? .succeeded : .stopped
        case .stopped: .stopped
        case .failed: .failed
        case .closed: .succeeded
        }
    }

    public static func of(_ helper: HelperRun, now: Date) -> HelperChild {
        let state = state(of: helper.phase, asking: helper.permission != nil)
        let progress: Progress
        switch state {
        case .working, .waiting:
            if case .paused = helper.phase {
                progress = .none
            } else if state == .waiting {
                progress = .none
            } else if let plan = helper.planProgress {
                let done = helper.plan.count { $0.status == .completed }
                progress = .fraction(Double(done) / Double(plan.of), step: "step \(plan.step) of \(plan.of)")
            } else {
                progress = .indeterminate
            }
        case .succeeded, .failed, .stopped: progress = .none
        }
        var lines = [helper.headline, helper.adapter, helper.phase.text]
        if let now = helper.now { lines.append(now) }
        if case let .fraction(_, step) = progress { lines.append(step) }
        return HelperChild(
            id: helper.id, source: .helper, state: state, kindSymbol: symbol(helper.kind),
            title: lowered(helper.headline), time: elapsed((helper.endedAt ?? now).timeIntervalSince(helper.startedAt)),
            progress: progress, tooltip: lines.joined(separator: "\n"), canStop: helper.phase.isLive
        )
    }

    /// A get it green or get it merged run working: its progress is its PR's checks when heed knows them.
    public static func of(_ run: PilotRun, lastLine: String?, checks: CheckSummary?, now: Date) -> HelperChild {
        let progress: Progress
        if let checks, checks.passed + checks.failed + checks.pending > 0 {
            let total = checks.passed + checks.failed + checks.pending
            progress = .fraction(
                Double(checks.passed) / Double(total),
                step: "\(checks.passed) of \(total) checks passed"
            )
        } else {
            progress = .indeterminate
        }
        let who = run.model.map { "\(run.agent) \($0)" } ?? run.agent
        var lines = [
            "\(run.goal.rawValue.prefix(1).uppercased())\(run.goal.rawValue.dropFirst()) #\(run.ref.number)",
            who,
        ]
        if let lastLine { lines.append(lastLine) }
        if case let .fraction(_, step) = progress { lines.append(step) }
        lines.append("Go to the run's tab")
        let title = run.goal == .green ? "getting #\(run.ref.number) green" : "getting #\(run.ref.number) merged"
        return HelperChild(
            id: run.id, source: .run, state: .working, kindSymbol: "terminal", title: title,
            time: elapsed(now.timeIntervalSince(run.startedAt)), progress: progress,
            tooltip: lines.joined(separator: "\n"), canStop: true
        )
    }
}
