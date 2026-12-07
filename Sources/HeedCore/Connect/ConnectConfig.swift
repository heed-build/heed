import Foundation

/// `[connect]`: whether this heed talks to other heeds over your tailnet at all. Off until you turn it on, and while it
/// is off nothing listens and nothing connects. Connect is experimental.
public struct ConnectSettings: Hashable, Sendable {
    public var enabled = false
    /// The port it listens on, on this Mac's tailnet address only.
    public var port = 4333

    public static let ports = 1024 ... 65535

    public init(enabled: Bool = false, port: Int = 4333) {
        self.enabled = enabled
        self.port = port
    }
}

/// A heed (or phone) on your tailnet, as `[peers.<name>]` describes it: which machine it is, and how far it may go
/// here. The level is what that peer may do on this Mac, so it is set here and nowhere else.
public struct PeerConfig: Hashable, Sendable {
    public var name: String
    /// The machine on your tailnet; the name by default.
    public var tailscale: String
    /// What the peer may do on this Mac. `watch` until you say more: a missing or misspelled level never widens it.
    public var level: PeerLevel

    public init(name: String, tailscale: String? = nil, level: PeerLevel = .watch) {
        self.name = name
        self.tailscale = tailscale ?? name
        self.level = level
    }
}

extension ConnectSettings {
    /// `[connect]` and `[peers.<name>]` from a config's TOML, problems reported against their paths.
    static func decode(
        _ root: TOMLTable, into config: inout HeedConfig, problems: inout [ConfigProblem]
    ) {
        if let value = root.value(at: ["connect", "enabled"]) {
            if let flag = value.bool {
                config.connect.enabled = flag
            } else {
                problems.append(ConfigProblem(path: "connect.enabled", message: "expected true or false"))
            }
        }
        if let value = root.value(at: ["connect", "port"]) {
            if let number = value.integer, ConnectSettings.ports.contains(number) {
                config.connect.port = number
            } else {
                problems.append(ConfigProblem(
                    path: "connect.port",
                    message: "expected a port from \(ConnectSettings.ports.lowerBound) to \(ConnectSettings.ports.upperBound)"
                ))
            }
        }
        guard let peers = root.value(at: ["peers"])?.table else { return }
        for name in peers.keys.sorted() {
            var peer = PeerConfig(name: name)
            if let value = root.value(at: ["peers", name, "tailscale"]) {
                if let machine = value.string, !machine.isEmpty, !machine.contains(where: \.isWhitespace) {
                    peer.tailscale = machine
                } else {
                    problems.append(ConfigProblem(
                        path: "peers.\(name).tailscale",
                        message: "expected a machine name on your tailnet, like \"mini\""
                    ))
                }
            }
            if let value = root.value(at: ["peers", name, "level"]) {
                if let word = value.string, let level = PeerLevel(word: word) {
                    peer.level = level
                } else {
                    problems.append(ConfigProblem(
                        path: "peers.\(name).level",
                        message: "expected \(PeerLevel.allCases.map(\.word).joined(separator: ", "))"
                    ))
                }
            }
            config.peers[name] = peer
        }
    }
}
