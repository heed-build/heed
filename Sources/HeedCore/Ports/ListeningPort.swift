import Foundation

/// A TCP port in LISTEN state, held by a process under one of a session's panes.
public struct ListeningPort: Hashable, Sendable, Identifiable {
    public var session: String
    /// The pane whose environment the process (or an ancestor) carries.
    public var pane: String?
    public var pid: Int32
    public var processName: String
    public var started: Date
    public var port: UInt16
    public var address: ListenAddress
    public var ipv6: Bool

    /// One listener: a pid and a port, stable while the process runs.
    public var id: String { "\(pid):\(port)" }

    public init(
        session: String, pane: String?, pid: Int32, processName: String, started: Date, port: UInt16,
        address: ListenAddress, ipv6: Bool
    ) {
        self.session = session
        self.pane = pane
        self.pid = pid
        self.processName = processName
        self.started = started
        self.port = port
        self.address = address
        self.ipv6 = ipv6
    }

    /// The host a probe or Open should use: loopback for what loopback reaches, nil for a listener bound to one
    /// other address.
    public var loopbackHost: String? {
        switch address {
        case .loopback, .any: ipv6 && address == .loopback ? "[::1]" : "127.0.0.1"
        case .other: nil
        }
    }
}

/// Finds the listening ports under a session's panes. Every pane's process carries `HEED_SESSION_ID` and
/// `HEED_PANE_ID` in its environment, and every process it starts inherits them, so a listener belongs to a session
/// when it or one of its ancestors carries them. That holds under zmx too, where the pane's processes are children
/// of the zmx daemon, not of heed.
///
/// One scan reads the process table once. It looks at sockets first and at environments only for the few processes
/// that listen, and remembers each answer per pid and start time.
public final class PortFinder: @unchecked Sendable {
    private let table: any ProcessTable
    private let ownPID: Int32
    private let uid: UInt32
    private let lock = NSLock()
    /// What a process's environment said, keyed by pid and start: nil for "carries nothing of heed's".
    private var owners: [Key: Owner?] = [:]

    private struct Key: Hashable {
        var pid: Int32
        var started: Date
    }

    private struct Owner {
        var session: String
        var pane: String?
    }

    /// How many ancestors are read for an owner before giving up.
    static let ancestorLimit = 12

    public init(table: any ProcessTable = LibprocTable(), ownPID: Int32 = getpid(), uid: UInt32 = getuid()) {
        self.table = table
        self.ownPID = ownPID
        self.uid = uid
    }

    /// Every listener owned by a session's pane, ordered by port.
    public func scan() -> [ListeningPort] {
        let perf = Perf.begin("ports.scan")
        defer { perf.end() }
        var records: [Int32: ProcessRecord] = [:]
        var listeners: [(ProcessRecord, [ListeningSocket])] = []
        for pid in table.allPIDs() {
            guard let record = table.record(pid), record.uid == uid else { continue }
            records[pid] = record
            guard pid != ownPID else { continue }
            let sockets = table.listeningSockets(pid)
            if !sockets.isEmpty { listeners.append((record, sockets)) }
        }
        var found: [ListeningPort] = []
        var live = Set<Key>()
        for (record, sockets) in listeners {
            guard let owner = owner(of: record, records: records, live: &live) else { continue }
            for socket in sockets {
                found.append(ListeningPort(
                    session: owner.session, pane: owner.pane, pid: record.pid, processName: record.name,
                    started: record.started, port: socket.port, address: socket.address, ipv6: socket.ipv6
                ))
            }
        }
        lock.withLock { owners = owners.filter { live.contains($0.key) } }
        // One socket can show twice (an IPv4 and an IPv6 listener on one port): keep one per pid and port, the one
        // loopback reaches best.
        var byID: [String: ListeningPort] = [:]
        for port in found where byID[port.id] == nil || (byID[port.id]?.ipv6 == true && !port.ipv6) {
            byID[port.id] = port
        }
        return byID.values.sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }

    private func owner(of record: ProcessRecord, records: [Int32: ProcessRecord], live: inout Set<Key>) -> Owner? {
        var current: ProcessRecord? = record
        var depth = 0
        while let process = current, depth < Self.ancestorLimit, process.pid > 1, process.pid != ownPID {
            let key = Key(pid: process.pid, started: process.started)
            live.insert(key)
            if let owner = ownerOfProcess(process, key: key) { return owner }
            current = records[process.parent]
            depth += 1
        }
        return nil
    }

    private func ownerOfProcess(_ process: ProcessRecord, key: Key) -> Owner? {
        if let known = lock.withLock({ owners[key] }) { return known }
        let names: Set<String> = [HeedEnvironment.sessionID, HeedEnvironment.pane]
        var owner: Owner?
        if let environment = table.environment(process.pid, names: names),
           let session = environment[HeedEnvironment.sessionID], !session.isEmpty
        {
            owner = Owner(session: session, pane: environment[HeedEnvironment.pane].flatMap { $0.isEmpty ? nil : $0 })
        }
        lock.withLock { owners[key] = .some(owner) }
        return owner
    }
}
