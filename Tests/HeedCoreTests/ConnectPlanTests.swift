import Foundation
@testable import HeedCore
import Testing

/// Whether Connect listens, waits or stays off: from `[connect]` and the tailnet, nothing else.
struct ConnectPlanTests {
    private static let running = Tailnet(state: .running, selfAddresses: ["fd7a:115c:a1e0::2", "100.64.0.2"])

    @Test func offStaysOffWhateverTheTailnetSays() {
        for tailnet in [nil, Self.running, Tailnet(state: .off)] {
            #expect(ConnectPlan.decide(ConnectSettings(enabled: false), tailnet: tailnet) == .off)
        }
    }

    @Test func onWithARunningTailnetListensOnItsAddressAndThePort() {
        #expect(ConnectPlan.decide(ConnectSettings(enabled: true, port: 5000), tailnet: Self.running)
            == .listen(address: "100.64.0.2", port: 5000))
        #expect(ConnectPlan.decide(ConnectSettings(enabled: true), tailnet: Self.running)
            == .listen(address: "100.64.0.2", port: 4333))
    }

    @Test func onWithoutARunningTailnetWaitsAndSaysWhy() {
        let on = ConnectSettings(enabled: true)
        let expected: [(Tailnet?, String)] = [
            (nil, "checking Tailscale"),
            (Tailnet(state: .notInstalled), "Tailscale is not installed"),
            (Tailnet(state: .off), "Tailscale is off"),
            (Tailnet(state: .needsLogin(authURL: nil)), "Sign in to Tailscale"),
            (Tailnet(state: .starting), "Tailscale is starting"),
            (Tailnet(state: .running), "Tailscale has no IPv4 address for this Mac"),
            (Tailnet(state: .running, selfAddresses: ["192.168.1.5"]), "Tailscale has no IPv4 address for this Mac"),
        ]
        for (tailnet, reason) in expected {
            #expect(ConnectPlan.decide(on, tailnet: tailnet) == .wait(reason), "\(reason)")
        }
    }

    @Test func aStoppedTailnetNeverListensEvenWithAnAddressKnown() {
        // `selfAddresses` outlives Tailscale being switched off in a cached status: it still does not listen.
        let stale = Tailnet(state: .off, selfAddresses: ["100.64.0.2"])
        #expect(ConnectPlan.decide(ConnectSettings(enabled: true), tailnet: stale) == .wait("Tailscale is off"))
    }

    @Test func aPeersAnswerIsRecordedAsFromThePeerAtItsLevel() {
        let approval = AuditAction.Approval(by: .peer, detail: "allowed once", peer: "mini (approve-edits)")
        #expect(approval.text == "Allowed once by mini (approve-edits) over Connect")
        #expect(AuditAction.Approval(by: .peer, detail: "denied").text == "Denied by a peer over Connect")
    }

    @Test func anOldAuditRecordWithoutAPeerStillDecodesAndANewOneRoundTrips() throws {
        let old = #"{"by":"you","detail":"allowed once"}"#
        let decoded = try JSONDecoder().decode(AuditAction.Approval.self, from: Data(old.utf8))
        #expect(decoded.by == .you && decoded.peer == nil)
        // A record that is not a peer's encodes exactly as it did before the field existed.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(try String(decoding: encoder.encode(decoded), as: UTF8.self) ==
            #"{"by":"you","detail":"allowed once"}"#)
        let peer = AuditAction.Approval(by: .peer, detail: "denied", peer: "pixel (approve-reads)")
        #expect(try JSONDecoder().decode(AuditAction.Approval.self, from: encoder.encode(peer)) == peer)
    }
}
