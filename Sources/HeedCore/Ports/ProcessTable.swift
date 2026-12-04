import Darwin
import Foundation

/// One process, as the process table tells it.
public struct ProcessRecord: Hashable, Sendable {
    public var pid: Int32
    public var parent: Int32
    public var uid: UInt32
    /// The executable's short name (`node`, `python3.13`).
    public var name: String
    /// When it started: with the pid it names one process, so a reused pid never inherits a cached answer.
    public var started: Date

    public init(pid: Int32, parent: Int32, uid: UInt32, name: String, started: Date) {
        self.pid = pid
        self.parent = parent
        self.uid = uid
        self.name = name
        self.started = started
    }
}

/// Where a TCP listener is bound.
public enum ListenAddress: Hashable, Sendable {
    /// `127.0.0.1` or `::1`: only this Mac.
    case loopback
    /// `0.0.0.0` or `::`: every interface, so loopback reaches it too.
    case any
    /// One other address: a probe on loopback would not reach it.
    case other(String)
}

/// A TCP socket in LISTEN state.
public struct ListeningSocket: Hashable, Sendable {
    public var port: UInt16
    public var address: ListenAddress
    public var ipv6: Bool

    public init(port: UInt16, address: ListenAddress, ipv6: Bool) {
        self.port = port
        self.address = address
        self.ipv6 = ipv6
    }
}

/// What the ports finder reads from the machine: the process table, a process's listening sockets and its
/// environment. A protocol so tests run it against a made-up table; `LibprocTable` is the real one.
public protocol ProcessTable: Sendable {
    func allPIDs() -> [Int32]
    func record(_ pid: Int32) -> ProcessRecord?
    /// The TCP sockets in LISTEN state the process holds (empty when it holds none, or may not be read).
    func listeningSockets(_ pid: Int32) -> [ListeningSocket]
    /// The value of each of `names` in the process's environment, for those it has (nil when it cannot be read).
    func environment(_ pid: Int32, names: Set<String>) -> [String: String]?
}

/// The process table through libproc and sysctl: no subprocess, no lsof. A process of another user cannot be
/// read, and is skipped.
public struct LibprocTable: ProcessTable {
    public init() {}

    public func allPIDs() -> [Int32] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        // Room for a few more processes than the first call counted: one may start in between.
        var pids = [Int32](repeating: 0, count: Int(count) + 64)
        let bytes = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        guard bytes > 0 else { return [] }
        return pids.prefix(Int(bytes) / MemoryLayout<Int32>.size).filter { $0 > 0 }
    }

    public func record(_ pid: Int32) -> ProcessRecord? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        let name = withUnsafeBytes(of: info.pbi_name) { Self.string($0) }
        let short = name.isEmpty ? withUnsafeBytes(of: info.pbi_comm) { Self.string($0) } : name
        return ProcessRecord(
            pid: pid, parent: Int32(bitPattern: info.pbi_ppid), uid: info.pbi_uid, name: short,
            started: Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec))
        )
    }

    private static func string(_ bytes: UnsafeRawBufferPointer) -> String {
        let end = bytes.firstIndex(of: 0) ?? bytes.endIndex
        return String(decoding: bytes[bytes.startIndex ..< end], as: UTF8.self)
    }

    public func listeningSockets(_ pid: Int32) -> [ListeningSocket] {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.size
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 8)
        let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * stride))
        guard got > 0 else { return [] }
        var found: [ListeningSocket] = []
        for fd in fds.prefix(Int(got) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var socket = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &socket, size) == size,
                  socket.psi.soi_kind == Int32(SOCKINFO_TCP),
                  socket.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN)
            else { continue }
            let ini = socket.psi.soi_proto.pri_tcp.tcpsi_ini
            // The port is kept in network byte order, in an Int32.
            let port = UInt16(truncatingIfNeeded: ini.insi_lport).bigEndian
            guard port != 0 else { continue }
            let isV6 = (ini.insi_vflag & UInt8(INI_IPV6)) != 0 && (ini.insi_vflag & UInt8(INI_IPV4)) == 0
            found.append(ListeningSocket(port: port, address: Self.address(ini, ipv6: isV6), ipv6: isV6))
        }
        return found
    }

    private static func address(_ ini: in_sockinfo, ipv6: Bool) -> ListenAddress {
        if ipv6 {
            let bytes = withUnsafeBytes(of: ini.insi_laddr.ina_6) { Array($0) }
            if bytes.allSatisfy({ $0 == 0 }) { return .any }
            if bytes.dropLast().allSatisfy({ $0 == 0 }), bytes.last == 1 { return .loopback }
            var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            var address = ini.insi_laddr.ina_6
            inet_ntop(AF_INET6, &address, &buffer, socklen_t(buffer.count))
            return .other(String(cString: buffer))
        }
        let raw = ini.insi_laddr.ina_46.i46a_addr4.s_addr
        let host = UInt32(bigEndian: raw)
        if host == 0 { return .any }
        if host >> 24 == 127 { return .loopback }
        return .other("\(host >> 24).\((host >> 16) & 255).\((host >> 8) & 255).\(host & 255)")
    }

    public func environment(_ pid: Int32, names: Set<String>) -> [String: String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 8 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > 8 else { return nil }
        return Self.parseEnvironment(Array(buffer.prefix(size)), names: names)
    }

    /// `KERN_PROCARGS2`: argc (Int32), the executable path, NUL padding, argc arguments, then the environment, all
    /// NUL separated.
    static func parseEnvironment(_ bytes: [UInt8], names: Set<String>) -> [String: String]? {
        guard bytes.count > 4 else { return nil }
        let argc = Int(bytes[0]) | Int(bytes[1]) << 8 | Int(bytes[2]) << 16 | Int(bytes[3]) << 24
        var index = 4
        while index < bytes.count, bytes[index] != 0 {
            index += 1
        } // the executable path
        while index < bytes.count, bytes[index] == 0 {
            index += 1
        } // its padding
        var skipped = 0
        while skipped < argc, index < bytes.count {
            while index < bytes.count, bytes[index] != 0 {
                index += 1
            }
            index += 1
            skipped += 1
        }
        var found: [String: String] = [:]
        while index < bytes.count, found.count < names.count {
            var end = index
            while end < bytes.count, bytes[end] != 0 {
                end += 1
            }
            if end == index { break }
            if let equals = bytes[index ..< end].firstIndex(of: UInt8(ascii: "=")) {
                let key = String(decoding: bytes[index ..< equals], as: UTF8.self)
                if names.contains(key) { found[key] = String(decoding: bytes[(equals + 1) ..< end], as: UTF8.self) }
            }
            index = end + 1
        }
        return found
    }
}
