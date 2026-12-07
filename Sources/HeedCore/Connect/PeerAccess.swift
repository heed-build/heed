import Foundation

/// Who is on the other end of a connection, as the tailnet says (never as the peer says).
public struct PeerIdentity: Hashable, Sendable {
    /// The machine name: the first label of its DNS name (`mini`).
    public var machine: String
    /// `mini.example-tailnet.ts.net`, without the trailing dot.
    public var dnsName: String
    /// The tailnet user that owns the machine.
    public var userID: Int64

    public init(machine: String, dnsName: String, userID: Int64) {
        self.machine = machine
        self.dnsName = dnsName
        self.userID = userID
    }
}

/// Asks the tailnet who an address is, and who this Mac is signed in as. Tailscale's, in the app; a fake in tests.
public protocol PeerIdentifying: Sendable {
    func identify(address: String) async -> PeerIdentity?
    /// The user this Mac is signed in as; nil when Tailscale is not running.
    func selfUser() async -> Int64?
}

/// The tailnet itself: `tailscale whois` for an address, `tailscale status` for this Mac's user.
public struct TailscaleIdentifier: PeerIdentifying {
    public init() {}

    public func identify(address: String) async -> PeerIdentity? {
        await TailscaleCLI.shared.whois(address)
    }

    public func selfUser() async -> Int64? {
        await TailscaleCLI.shared.status(fresh: true).selfUserID
    }
}

public enum PeerAccess {
    /// The peer in `peers` that `identity` is, or nil when none: it has to be a machine of yours (the same tailnet
    /// user as this Mac) and one `[peers.<name>]` names, by its machine name or DNS name, ignoring case. Anything
    /// else, a machine of another user, a tagged node, a machine nobody listed, gets nothing.
    public static func admit(_ identity: PeerIdentity, selfUser: Int64?, peers: [String: PeerConfig]) -> PeerConfig? {
        guard let selfUser, identity.userID == selfUser else { return nil }
        let machine = identity.machine.lowercased()
        let dns = identity.dnsName.lowercased()
        return peers.values.sorted { $0.name < $1.name }.first { peer in
            let wanted = peer.tailscale.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return !wanted.isEmpty && (wanted == machine || wanted == dns)
        }
    }

    /// The address Connect listens on: this Mac's own IPv4 tailnet address, one in Tailscale's 100.64.0.0/10. Nil when
    /// Tailscale is not running or has none, and then Connect does not start: it never falls back to every interface,
    /// and never binds an address that is not the tailnet's.
    public static func bindAddress(_ tailnet: Tailnet) -> String? {
        guard tailnet.isRunning else { return nil }
        return tailnet.selfAddresses.first { address in
            let parts = address.split(separator: ".").compactMap { UInt8($0) }
            return parts.count == 4 && address.split(separator: ".").count == 4 && parts[0] == 100
                && (64 ... 127).contains(parts[1])
        }
    }
}
