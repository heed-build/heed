import Foundation
@testable import HeedCore
import Testing

/// `[connect]` and `[peers.<name>]`: off by default, and a peer never gets more than it was given.
struct ConnectConfigTests {
    @Test func connectIsOffAndHasNoPeersByDefault() throws {
        let (decoded, problems) = ConfigLoader.decode("")
        let config = try #require(decoded)
        #expect(!config.connect.enabled)
        #expect(config.peers.isEmpty)
        #expect(problems.isEmpty)
        #expect(!HeedConfig.default.connect.enabled)
    }

    @Test func theShippedConfigLeavesConnectOff() throws {
        let config = try #require(ConfigLoader.decode(ConfigLoader.defaultSource).config)
        #expect(!config.connect.enabled)
        #expect(config.peers.isEmpty)
    }

    @Test func thePortIsReadAndAnOutOfRangeOneIsReported() throws {
        #expect(HeedConfig.default.connect.port == 4333)
        #expect(try #require(ConfigLoader.decode("[connect]\nport = 5000").config).connect.port == 5000)
        for bad in ["80", "70000", "\"4333\"", "0"] {
            let (decoded, problems) = ConfigLoader.decode("[connect]\nport = \(bad)")
            #expect(try #require(decoded).connect.port == 4333, "\(bad)")
            #expect(problems.map(\.path) == ["connect.port"], "\(bad)")
        }
    }

    @Test func connectAndItsPeersAreReadFromConfig() throws {
        let (decoded, problems) = ConfigLoader.decode("""
        [connect]
        enabled = true
        [peers.mini]
        level = "approve-edits"
        [peers.pixel]
        tailscale = "pixel-9"
        level = "approve-reads"
        [peers.laptop]
        """)
        let config = try #require(decoded)
        #expect(problems.isEmpty)
        #expect(config.connect.enabled)
        #expect(config.peers["mini"] == PeerConfig(name: "mini", level: .approveEdits))
        #expect(config.peers["mini"]?.tailscale == "mini")
        #expect(config.peers["pixel"]?.tailscale == "pixel-9")
        #expect(config.peers["pixel"]?.level == .approveReads)
        // No level said: watch, never more.
        #expect(config.peers["laptop"]?.level == .watch)
    }

    @Test func aMisspeltLevelIsReportedAndLeavesThePeerWatching() throws {
        let (decoded, problems) = ConfigLoader.decode("""
        [peers.mini]
        level = "approve_all"
        [peers.pixel]
        level = 3
        """)
        let config = try #require(decoded)
        #expect(config.peers["mini"]?.level == .watch)
        #expect(config.peers["pixel"]?.level == .watch)
        #expect(problems.map(\.path) == ["peers.mini.level", "peers.pixel.level"])
        #expect(problems.allSatisfy { $0.message.contains("approve-all") })
    }

    @Test func aBadMachineNameOrFlagIsReportedAndKeepsTheDefault() throws {
        let (decoded, problems) = ConfigLoader.decode("""
        [connect]
        enabled = "yes"
        [peers.mini]
        tailscale = "my mini"
        [peers.empty]
        tailscale = ""
        """)
        let config = try #require(decoded)
        #expect(!config.connect.enabled)
        #expect(config.peers["mini"]?.tailscale == "mini")
        #expect(config.peers["empty"]?.tailscale == "empty")
        #expect(Set(problems.map(\.path)) == ["connect.enabled", "peers.mini.tailscale", "peers.empty.tailscale"])
    }

    @Test func connectAndPeersTakePartInConfigEquality() throws {
        var a = HeedConfig.default
        var b = HeedConfig.default
        #expect(a == b)
        a.connect.enabled = true
        #expect(a != b)
        b.connect.enabled = true
        b.peers["mini"] = PeerConfig(name: "mini")
        #expect(a != b)
    }
}
