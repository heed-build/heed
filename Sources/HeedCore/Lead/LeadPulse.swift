import Foundation

/// The four facts a status card carries, as heed counts them: parts done, bars met, when it finishes, what it has
/// cost. The card's deltas come from two of these, never from the lead's words.
public struct LeadPulse: Hashable, Sendable, Codable {
    public var done: Int
    public var total: Int
    public var barsMet: Int
    public var barsTotal: Int
    /// Hours to the finish; nil when there is no plan to finish.
    public var finishHours: Double?
    public var spend: Double

    public init(
        done: Int, total: Int, barsMet: Int = 0, barsTotal: Int = 0, finishHours: Double? = nil, spend: Double = 0
    ) {
        self.done = done
        self.total = total
        self.barsMet = barsMet
        self.barsTotal = barsTotal
        self.finishHours = finishHours
        self.spend = spend
    }

    /// Lines for what moved since `old`, empty when nothing a person would care about did: a report with no deltas is
    /// dropped (a report is for a change, never for a timer). The first report says where things stand.
    public static func deltas(from old: LeadPulse?, to new: LeadPulse) -> [String] {
        guard let old else {
            return ["\(new.done) of \(new.total) parts done"]
        }
        var lines: [String] = []
        if new.done != old.done || new.total != old.total {
            lines.append("parts \(old.done) to \(new.done) of \(new.total)")
        }
        if new.barsMet != old.barsMet || new.barsTotal != old.barsTotal {
            lines.append("bars \(old.barsMet) to \(new.barsMet) of \(new.barsTotal)")
        }
        if let before = old.finishHours, let after = new.finishHours, abs(after - before) >= 0.1 {
            lines.append("finish \(after > before ? "later" : "sooner") by "
                + SplitSchedule.text(abs(after - before)) + ", about \(SplitSchedule.text(after)) away")
        } else if (old.finishHours == nil) != (new.finishHours == nil) {
            lines.append(new.finishHours.map { "finish about \(SplitSchedule.text($0)) away" } ?? "no finish estimate")
        }
        if abs(new.spend - old.spend) >= 0.10 {
            lines.append("spend $\(String(format: "%.2f", old.spend)) to $\(String(format: "%.2f", new.spend))")
        }
        return lines
    }
}

/// Event lines on the Lead page from the steering log: what happened in the work, never from the lead's words.
public enum LeadEvents {
    /// The lines for rows after `high` (a row id), oldest first, each with its row's id. Quiet kinds (questions and
    /// notes have their own cards, plumbing rows have none) give nothing.
    public static func lines(_ rows: [SwarmSteer], after high: Int64?) -> [(row: Int64, text: String)] {
        rows.compactMap { row -> (Int64, String)? in
            guard let id = row.id, id > (high ?? 0), let text = line(row) else { return nil }
            return (id, text)
        }
    }

    static func line(_ row: SwarmSteer) -> String? {
        switch row.kind {
        case .work, .land, .pause, .resume, .limit, .stop, .approve, .swap, .add, .drop, .retarget, .stuck:
            row.text
        default:
            nil
        }
    }

    /// What heed tells the lead from rows after `high`: a worker's note, a question for the lead, a limit reached, the
    /// run landing. Rows the lead wrote itself never come back to it.
    public static func triggers(
        _ rows: [SwarmSteer], after high: Int64?, numbers: [String: String]
    ) -> [(row: Int64, trigger: LeadTrigger)] {
        rows.compactMap { row -> (Int64, LeadTrigger)? in
            guard let id = row.id, id > (high ?? 0), row.actor != .lead else { return nil }
            func who() -> String {
                guard let from = row.from, case let .task(task)? = SwarmAddress(raw: from) else { return "a worker" }
                return "task " + (numbers[task] ?? task)
            }
            switch row.kind {
            case .note where row.actor == .agent: return (id, .workerNote(from: who(), text: row.text))
            case .question where row.to == SwarmAddress.lead.raw && row.state == .pending:
                return (id, .workerNote(from: who(), text: "asks you (question #\(id)): \(row.text)"))
            case .limit where row.actor == .heed: return (id, .limit(row.text))
            case .land: return (id, .finishMoved(row.text))
            default: return nil
            }
        }
    }
}
