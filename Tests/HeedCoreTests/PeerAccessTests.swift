import Foundation
@testable import HeedCore
import Testing

/// Who gets in, and where Connect listens: made-up tailnet, made-up users.
struct PeerAccessTests {
    private static let me: Int64 = 1001
    private static let peers = [
        "mini": PeerConfig(name: "mini", level: .approveEdits),
        "pixel": PeerConfig(name: "pixel", tailscale: "pixel-9", level: .approveReads),
    ]

    private static func identity(
        _ machine: String, user: Int64 = me, dns: String? = nil
    ) -> PeerIdentity {
        PeerIdentity(machine: machine, dnsName: dns ?? "\(machine).example-tailnet.ts.net", userID: user)
    }

    @Test func aMachineOfYoursThatIsListedGetsIn() {
        #expect(PeerAccess.admit(Self.identity("mini"), selfUser: Self.me, peers: Self.peers)?.name == "mini")
        #expect(PeerAccess.admit(Self.identity("pixel-9"), selfUser: Self.me, peers: Self.peers)?.name == "pixel")
        #expect(PeerAccess.admit(Self.identity("MINI"), selfUser: Self.me, peers: Self.peers)?.name == "mini")
    }

    @Test func aPeerCanBeListedByItsFullDnsName() {
        let listed = ["m": PeerConfig(name: "m", tailscale: "Mini.Example-Tailnet.ts.net.")]
        #expect(PeerAccess.admit(Self.identity("mini"), selfUser: Self.me, peers: listed)?.name == "m")
    }

    @Test func aMachineOfAnotherUserNeverGetsIn() {
        #expect(PeerAccess.admit(Self.identity("mini", user: 2002), selfUser: Self.me, peers: Self.peers) == nil)
    }

    @Test func aMachineNobodyListedNeverGetsIn() {
        #expect(PeerAccess.admit(Self.identity("laptop"), selfUser: Self.me, peers: Self.peers) == nil)
        #expect(PeerAccess.admit(Self.identity("mini"), selfUser: Self.me, peers: [:]) == nil)
        // A name that merely starts like a listed one is not it.
        #expect(PeerAccess.admit(Self.identity("mini2"), selfUser: Self.me, peers: Self.peers) == nil)
        #expect(PeerAccess.admit(Self.identity("min"), selfUser: Self.me, peers: Self.peers) == nil)
    }

    @Test func withoutKnowingWhoYouAreNobodyGetsIn() {
        #expect(PeerAccess.admit(Self.identity("mini"), selfUser: nil, peers: Self.peers) == nil)
        // Two unknowns are not a match.
        #expect(PeerAccess.admit(Self.identity("mini", user: 0), selfUser: 0, peers: [:]) == nil)
    }

    @Test func anEmptyMachineNameInConfigMatchesNothing() {
        let blank = ["x": PeerConfig(name: "x", tailscale: ".")]
        #expect(PeerAccess.admit(Self.identity("x", dns: ""), selfUser: Self.me, peers: blank) == nil)
    }

    @Test func connectListensOnTheTailnetIPv4AddressOnly() {
        let running = Tailnet(state: .running, selfAddresses: ["fd7a:115c:a1e0::7", "100.64.0.7"])
        #expect(PeerAccess.bindAddress(running) == "100.64.0.7")
        #expect(PeerAccess.bindAddress(Tailnet(state: .running, selfAddresses: ["fd7a:115c:a1e0::7"])) == nil)
        #expect(PeerAccess.bindAddress(Tailnet(state: .running)) == nil)
        for state in [Tailnet.State.off, .notInstalled, .starting, .needsLogin(authURL: nil)] {
            #expect(PeerAccess.bindAddress(Tailnet(state: state, selfAddresses: ["100.64.0.7"])) == nil, "\(state)")
        }
        // Never every interface, and never an address that is not the tailnet's.
        for other in [
            "0.0.0.0",
            "192.168.1.5",
            "127.0.0.1",
            "10.0.0.2",
            "192.64.0.1",
            "10.100.0.1",
            "101.64.0.1",
            "99.64.0.1",
            "100.63.255.255",
            "100.128.0.1",
            "100.64.0",
            "100.64.0.1.1",
            "",
        ] {
            #expect(PeerAccess.bindAddress(Tailnet(state: .running, selfAddresses: [other])) == nil, "\(other)")
        }
        for edge in ["100.64.0.0", "100.127.255.255"] {
            #expect(PeerAccess.bindAddress(Tailnet(state: .running, selfAddresses: [edge])) == edge)
        }
    }

    @Test func whoisIsReadIntoWhoItIs() throws {
        let json = #"""
        {"Node": {"Name": "mini.example-tailnet.ts.net.", "ComputedName": "mini", "User": 1001,
                  "Addresses": ["100.64.0.12/32"]},
         "UserProfile": {"ID": 1001, "LoginName": "you@example.com"}, "CapMap": {}}
        """#
        let who = try #require(TailscaleWhois.parse(Data(json.utf8)))
        #expect(who == PeerIdentity(machine: "mini", dnsName: "mini.example-tailnet.ts.net", userID: 1001))
        // No computed name: the first label of the DNS name.
        let bare = #"{"Node": {"Name": "gpu-box.example-tailnet.ts.net.", "User": 7}, "UserProfile": {"ID": 7}}"#
        #expect(TailscaleWhois.parse(Data(bare.utf8))?.machine == "gpu-box")
        for junk in ["peer not found", "", "{}", #"{"Node": {"Name": "x.y."}}"#, #"{"UserProfile": {"ID": 1}}"#] {
            #expect(TailscaleWhois.parse(Data(junk.utf8)) == nil, "\(junk)")
        }
    }

    @Test func statusSaysWhoThisMacIsAndWhereItIs() throws {
        let json = #"""
        {"BackendState": "Running",
         "Self": {"HostName": "laptop", "DNSName": "laptop.example-tailnet.ts.net.", "UserID": 1001,
                  "TailscaleIPs": ["100.64.0.2", "fd7a:115c:a1e0::2"]},
         "Peer": {}}
        """#
        let tailnet = try #require(TailscaleStatus.parse(Data(json.utf8)))
        #expect(tailnet.selfUserID == 1001)
        #expect(tailnet.selfAddresses == ["100.64.0.2", "fd7a:115c:a1e0::2"])
        #expect(PeerAccess.bindAddress(tailnet) == "100.64.0.2")
        let without = try #require(TailscaleStatus.parse(Data(#"{"BackendState": "Running"}"#.utf8)))
        #expect(without.selfUserID == nil && without.selfAddresses.isEmpty)
    }
}
