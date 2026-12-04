import Foundation
import Observation

/// The ports of the sessions on screen, for the rail to bind. It scans the process table on a timer while a session
/// is visible (`PortPolling`), probes what it finds, and publishes only what changed. It reads nothing on a
/// keystroke and never blocks the main actor: the scan runs off it, the probes are async.
///
/// A session on a host lists nothing: its panes run ssh here, and what listens is on the host. Listing those would need
/// the host's process table and a forward to open them.
@MainActor
@Observable
public final class PortsModel {
    /// Each visible session's ports, ordered by port.
    public private(set) var bySession: [String: [PortEntry]] = [:]

    @ObservationIgnored private let scan: @Sendable () -> [ListeningPort]
    @ObservationIgnored private let prober: PortProbe
    @ObservationIgnored private let now: @Sendable () -> Date
    /// A session's recent terminal text, for the addresses it printed. Read on each poll, never per keystroke.
    @ObservationIgnored public var terminalText: (@MainActor (_ session: String) -> String?)?
    @ObservationIgnored private var visible: Set<String> = []
    @ObservationIgnored private var polling = PortPolling()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var probes: [String: ProbeRecord] = [:]
    @ObservationIgnored private var printed: [String: [UInt16: PrintedState]] = [:]

    /// How long an answer, or a silence, is trusted before asking again.
    static let answerTTL: TimeInterval = 30
    static let silenceTTL: TimeInterval = 60
    /// How long a printed address that no longer answers is left alone before it is tried again.
    static let deadTTL: TimeInterval = 300

    private struct ProbeRecord {
        var started: Date
        var at: Date
        var answer: PortAnswer?
        var iconTried: Bool
        var icon: Data?
    }

    private struct PrintedState {
        var url: PrintedURL
        var firstSeen: Date
        var misses = 0
        var ignoredUntil: Date?
    }

    public init(
        scan: @escaping @Sendable () -> [ListeningPort] = { PortFinder().scan() }, prober: PortProbe = PortProbe(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.scan = scan
        self.prober = prober
        self.now = now
    }

    deinit { loop?.cancel() }

    public func ports(for session: String) -> [PortEntry] { bySession[session] ?? [] }

    /// A fake world's ports, for docs shots and previews: nothing is scanned or probed.
    public func showFixture(_ entries: [String: [PortEntry]]) { bySession = entries }

    /// Tells the model which sessions are on screen. Polling runs while any is, and a newly visible one is looked at
    /// at once.
    public func setVisible(_ sessions: Set<String>) {
        guard sessions != visible else { return }
        let added = !sessions.isSubset(of: visible)
        visible = sessions
        for gone in bySession.keys where !sessions.contains(gone) {
            bySession[gone] = nil
        }
        if sessions.isEmpty {
            loop?.cancel()
            loop = nil
            return
        }
        if added { polling.reset() }
        if loop == nil || added { start() }
    }

    private func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let wait = await refresh()
                guard !Task.isCancelled else { return }
                try? await Task.sleep(for: wait)
            }
        }
    }

    /// One pass: scan, read printed addresses, probe what is due, publish what changed. Returns how long to wait.
    @discardableResult
    public func refresh() async -> Duration {
        guard !visible.isEmpty else { return polling.interval }
        let wanted = visible
        let scan = scan
        let found = await Task.detached(priority: .utility) { scan() }.value
        let listening = found.filter { wanted.contains($0.session) }
        let date = now()
        notePrinted(sessions: wanted, at: date)
        let candidates = candidates(listening: listening, sessions: wanted, at: date)
        await probeDue(candidates, at: date)
        let next = assemble(candidates, sessions: wanted)
        let changed = next != bySession
        if changed { bySession = next }
        return polling.scanned(changed: changed)
    }

    // MARK: Candidates

    private struct Candidate {
        var id: String
        var session: String
        var pane: String?
        var port: UInt16
        var pid: Int32?
        var processName: String?
        var since: Date
        var started: Date
        var source: PortEntry.Source
        var host: String?
        var path: String
    }

    private func notePrinted(sessions: Set<String>, at date: Date) {
        guard let terminalText else { return }
        for session in sessions {
            guard let text = terminalText(session) else { continue }
            var states = printed[session] ?? [:]
            for url in PrintedURLs.extract(from: text) {
                if var state = states[url.port] {
                    state.url = url
                    states[url.port] = state
                } else {
                    states[url.port] = PrintedState(url: url, firstSeen: date)
                }
            }
            printed[session] = states
        }
        for session in printed.keys where !sessions.contains(session) {
            printed[session] = nil
        }
    }

    private func candidates(listening: [ListeningPort], sessions: Set<String>, at date: Date) -> [Candidate] {
        var result: [Candidate] = []
        for port in listening {
            let path = printed[port.session]?[port.port]?.url.path ?? "/"
            result.append(Candidate(
                id: port.id, session: port.session, pane: port.pane, port: port.port, pid: port.pid,
                processName: port.processName, since: port.started, started: port.started, source: .process,
                host: port.loopbackHost, path: path
            ))
        }
        let held = Set(listening.map { "\($0.session)/\($0.port)" })
        for session in sessions {
            for (port, state) in printed[session] ?? [:] where !held.contains("\(session)/\(port)") {
                if let until = state.ignoredUntil, until > date { continue }
                result.append(Candidate(
                    id: "url:\(session):\(port)", session: session, pane: nil, port: port, pid: nil, processName: nil,
                    since: state.firstSeen, started: state.firstSeen, source: .printed, host: "localhost",
                    path: state.url.path
                ))
            }
        }
        return result
    }

    // MARK: Probing

    private func probeDue(_ candidates: [Candidate], at date: Date) async {
        var live = Set<String>()
        var due: [Candidate] = []
        for candidate in candidates {
            live.insert(candidate.id)
            guard candidate.host != nil else { continue }
            if let record = probes[candidate.id], record.started == candidate.started {
                let ttl = record.answer == nil ? Self.silenceTTL : Self.answerTTL
                if date.timeIntervalSince(record.at) < ttl { continue }
            }
            due.append(candidate)
        }
        probes = probes.filter { live.contains($0.key) }
        let prober = prober
        let icons = Dictionary(uniqueKeysWithValues: due.map { ($0.id, probes[$0.id]?.iconTried ?? false) })
        // A few at a time: each is one second at most, and a page is small.
        for chunk in stride(from: 0, to: due.count, by: 8).map({ Array(due[$0 ..< min($0 + 8, due.count)]) }) {
            let answers = await withTaskGroup(of: (String, PortAnswer?).self) { group in
                for candidate in chunk {
                    let wantsIcon = icons[candidate.id] == false
                    group.addTask {
                        let answer = await prober.probe(
                            host: candidate.host ?? "localhost", port: candidate.port, path: candidate.path,
                            wantsIcon: wantsIcon
                        )
                        return (candidate.id, answer)
                    }
                }
                var all: [String: PortAnswer?] = [:]
                for await (id, answer) in group {
                    all[id] = .some(answer)
                }
                return all
            }
            for candidate in chunk {
                guard let outcome = answers[candidate.id] else { continue }
                record(outcome, for: candidate, at: date)
            }
        }
    }

    private func record(_ answer: PortAnswer?, for candidate: Candidate, at date: Date) {
        var record = probes[candidate.id].flatMap { $0.started == candidate.started ? $0 : nil }
            ?? ProbeRecord(started: candidate.started, at: date, answer: nil, iconTried: false, icon: nil)
        record.at = date
        if var answer {
            if !record.iconTried {
                record.iconTried = true
                record.icon = answer.favicon
            }
            answer.favicon = record.icon
            record.answer = answer
        } else {
            record.answer = nil
        }
        probes[candidate.id] = record
        if candidate.source == .printed {
            guard var state = printed[candidate.session]?[candidate.port] else { return }
            if answer == nil {
                state.misses += 1
                if state.misses >= 2 {
                    state.ignoredUntil = date.addingTimeInterval(Self.deadTTL)
                    state.misses = 0
                    probes[candidate.id] = nil
                }
            } else {
                state.misses = 0
                state.ignoredUntil = nil
            }
            printed[candidate.session]?[candidate.port] = state
        }
    }

    // MARK: Publishing

    private func assemble(_ candidates: [Candidate], sessions: Set<String>) -> [String: [PortEntry]] {
        var result: [String: [PortEntry]] = [:]
        for session in sessions {
            result[session] = []
        }
        for candidate in candidates {
            let record = probes[candidate.id]
            // A printed address that does not answer is not a port yet.
            if candidate.source == .printed, record?.answer == nil { continue }
            let probed = record != nil
            result[candidate.session, default: []].append(PortEntry(
                id: candidate.id, session: candidate.session, pane: candidate.pane, port: candidate.port,
                pid: candidate.pid, processName: candidate.processName, since: candidate.since,
                source: candidate.source, answer: record?.answer,
                speaksHTTP: probed ? record?.answer != nil : candidate.host != nil, path: candidate.path
            ))
        }
        return result.mapValues { $0.sorted { ($0.port, $0.id) < ($1.port, $1.id) } }
    }
}
