import Darwin
import Foundation
@testable import HeedCore
import Testing

struct FakeTable: ProcessTable {
    var records: [Int32: ProcessRecord] = [:]
    var sockets: [Int32: [ListeningSocket]] = [:]
    var environments: [Int32: [String: String]] = [:]

    func allPIDs() -> [Int32] { Array(records.keys) }
    func record(_ pid: Int32) -> ProcessRecord? { records[pid] }
    func listeningSockets(_ pid: Int32) -> [ListeningSocket] { sockets[pid] ?? [] }
    func environment(_ pid: Int32, names: Set<String>) -> [String: String]? {
        environments[pid].map { $0.filter { names.contains($0.key) } }
    }

    static func process(_ pid: Int32, parent: Int32 = 1, uid: UInt32 = 501, name: String = "node") -> ProcessRecord {
        ProcessRecord(
            pid: pid,
            parent: parent,
            uid: uid,
            name: name,
            started: Date(timeIntervalSince1970: 1000 + Double(pid))
        )
    }
}

@Suite("Ports: finding listeners")
struct PortFinderTests {
    private let owned = [HeedEnvironment.sessionID: "s1", HeedEnvironment.pane: "p1"]

    @Test("A listener under a pane belongs to its session, through an ancestor's environment")
    func ancestor() {
        var table = FakeTable()
        table.records = [
            10: FakeTable.process(10, name: "fish"),
            11: FakeTable.process(11, parent: 10, name: "npm"),
            12: FakeTable.process(12, parent: 11, name: "vite"),
        ]
        table.environments = [10: owned]
        table.sockets = [12: [ListeningSocket(port: 5173, address: .loopback, ipv6: false)]]
        let found = PortFinder(table: table, ownPID: 1, uid: 501).scan()
        #expect(found.count == 1)
        #expect(found.first?.session == "s1")
        #expect(found.first?.pane == "p1")
        #expect(found.first?.port == 5173)
        #expect(found.first?.processName == "vite")
    }

    @Test("A listener outside heed's panes, another user's, and heed's own are left out")
    func leftOut() {
        var table = FakeTable()
        table.records = [20: FakeTable.process(20), 21: FakeTable.process(21, uid: 0), 22: FakeTable.process(22)]
        table.environments = [21: owned, 22: owned]
        let socket = [ListeningSocket(port: 8080, address: .any, ipv6: false)]
        table.sockets = [20: socket, 21: socket, 22: socket]
        #expect(PortFinder(table: table, ownPID: 22, uid: 501).scan().isEmpty)
    }

    @Test("Two sockets of one process, and an IPv4 and IPv6 pair on one port, list once each")
    func dedupe() {
        var table = FakeTable()
        table.records = [30: FakeTable.process(30)]
        table.environments = [30: owned]
        table.sockets = [30: [
            ListeningSocket(port: 3000, address: .any, ipv6: true), ListeningSocket(
                port: 3000,
                address: .any,
                ipv6: false
            ),
            ListeningSocket(port: 9229, address: .loopback, ipv6: false),
        ]]
        let found = PortFinder(table: table, ownPID: 1, uid: 501).scan()
        #expect(found.map(\.port) == [3000, 9229])
        #expect(found.first?.ipv6 == false)
    }

    @Test("A port disappears from the next scan when its process stops")
    func lifecycle() {
        var table = FakeTable()
        table.records = [40: FakeTable.process(40)]
        table.environments = [40: owned]
        table.sockets = [40: [ListeningSocket(port: 4000, address: .loopback, ipv6: false)]]
        let before = PortFinder(table: table, ownPID: 1, uid: 501).scan()
        table.records = [:]
        let after = PortFinder(table: table, ownPID: 1, uid: 501).scan()
        #expect(before.count == 1)
        #expect(after.isEmpty)
    }

    @Test("A listener bound to one other address is not probed on loopback")
    func otherAddress() {
        let port = ListeningPort(
            session: "s", pane: nil, pid: 1, processName: "x", started: Date(), port: 80,
            address: .other("192.168.1.5"),
            ipv6: false
        )
        #expect(port.loopbackHost == nil)
    }

    @Test("The environment of a process is read from KERN_PROCARGS2 layout")
    func procargs() {
        var bytes: [UInt8] = [2, 0, 0, 0]
        for part in [
            "/bin/node",
            "",
            "",
            "node",
            "app.js",
            "HOME=/x",
            "HEED_SESSION_ID=abc",
            "HEED_PANE_ID=p9",
            "OTHER=1",
        ] {
            bytes += Array(part.utf8) + [0]
        }
        let found = LibprocTable.parseEnvironment(bytes, names: [HeedEnvironment.sessionID, HeedEnvironment.pane])
        #expect(found == [HeedEnvironment.sessionID: "abc", HeedEnvironment.pane: "p9"])
    }

    @Test("libproc finds a real listener of this process, and its environment and process record")
    func realListener() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        #expect(fd >= 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        address.sin_port = 0
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(
                fd,
                $0,
                socklen_t(MemoryLayout<sockaddr_in>.size)
            ) }
        }
        #expect(bound == 0)
        #expect(listen(fd, 4) == 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(fd, $0, &length) }
        }
        let port = UInt16(bigEndian: address.sin_port)
        let table = LibprocTable()
        let sockets = table.listeningSockets(getpid())
        let mine = try #require(sockets.first { $0.port == port })
        #expect(mine.address == .loopback)
        #expect(mine.ipv6 == false)
        let record = try #require(table.record(getpid()))
        #expect(record.uid == getuid())
        #expect(record.started < Date())
        #expect(table.allPIDs().contains(getpid()))
        // The test process carries no heed environment unless started from a pane; either way the read must work.
        #expect(table.environment(getpid(), names: ["PATH"])?["PATH"] != nil)
    }
}
