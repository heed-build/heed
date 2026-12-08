import Foundation

/// What Connect is doing, as the app shows it.
public enum ConnectStatus: Hashable, Sendable {
    /// `[connect] enabled` is off: nothing listens.
    case off
    /// On, but it cannot listen yet, and why ("Tailscale is off").
    case waiting(String)
    case listening(address: String, port: UInt16)
    /// On, and listening failed.
    case failed(String)
}

/// What Connect should be doing, from `[connect]` and the tailnet.
public enum ConnectPlan: Hashable, Sendable {
    case off
    case wait(String)
    case listen(address: String, port: UInt16)

    public static func decide(_ settings: ConnectSettings, tailnet: Tailnet?) -> ConnectPlan {
        guard settings.enabled else { return .off }
        guard let tailnet else { return .wait("checking Tailscale") }
        switch tailnet.state {
        case .notInstalled: return .wait("Tailscale is not installed")
        case .off: return .wait("Tailscale is off")
        case .needsLogin: return .wait("Sign in to Tailscale")
        case .starting: return .wait("Tailscale is starting")
        case .running:
            guard let address = PeerAccess.bindAddress(tailnet) else {
                return .wait("Tailscale has no IPv4 address for this Mac")
            }
            return .listen(address: address, port: UInt16(settings.port))
        }
    }
}
