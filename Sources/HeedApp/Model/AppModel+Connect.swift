import Foundation
import HeedCore
import Observation
import Synchronization

/// Connect's running parts: what listens, and the service that decides who gets what.
final class ConnectRuntime: Sendable {
    let service: PeerService
    let listener: PeerListener
    let address: String
    let port: UInt16

    init(service: PeerService, listener: PeerListener, address: String, port: UInt16) {
        self.service = service
        self.listener = listener
        self.address = address
        self.port = port
    }
}

/// `[peers.*]`, readable from the service's threads: it asks for a peer's level at every request, so lowering one
/// reaches an open connection at once.
final class PeerConfigBox: Sendable {
    private let value = Mutex<[String: PeerConfig]>([:])

    var peers: [String: PeerConfig] {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

/// This Mac as Connect shows it to a peer: its sessions and open asks, and the answers a peer gives.
final class AppPeerHost: PeerHost, @unchecked Sendable {
    let machine: String
    private weak var model: AppModel?

    init(model: AppModel, machine: String) {
        self.model = model
        self.machine = machine
    }

    func state() async -> PeerState {
        await MainActor.run { model?.peerState() ?? PeerState() }
    }

    func answer(ask: String, allow: Bool, by peer: String) async -> PeerAnswer {
        await MainActor.run { model?.answerFromPeer(ask: ask, allow: allow, peer: peer) ?? .alreadyResolved }
    }
}

/// Connect (experimental, off by default): another heed or a phone on your tailnet sees these sessions and answers
/// the asks its level allows. Nothing listens unless `[connect] enabled`, and only on this Mac's tailnet address.
extension AppModel {
    /// What a peer sees now.
    func peerState() -> PeerState {
        PeerState(
            sessions: controlSessions.map { PeerSession($0) },
            asks: approvalGroups.flatMap(\.asks).map { PeerAsk($0) }
        )
    }

    /// A peer's answer to one ask, through the same path as yours; the level was checked by the service. Only that
    /// ask is answered, not the others the approvals show under it as ×N.
    func answerFromPeer(ask id: String, allow: Bool, peer: String) -> PeerAnswer {
        guard let group = approvalGroups.first(where: { $0.asks.contains { $0.id == id } }),
              let ask = group.asks.first(where: { $0.id == id })
        else { return .alreadyResolved }
        let level = config.peers[peer]?.level.word ?? "unknown level"
        let alone = ApprovalGroup(asks: [ask], tags: group.tags, deniedBefore: group.deniedBefore)
        let done = answer(
            alone, PermissionAnswer(allow ? .allow : .deny), openUnanswerable: false, by: .peer,
            peer: "\(peer) (\(level))"
        )
        return done ? .answered : .alreadyResolved
    }

    /// Makes Connect match `[connect]` and the tailnet: starts, restarts, stops or waits. Called when config changes
    /// and when the tailnet does, and every 20 seconds while it waits on Tailscale.
    func reconcileConnect() {
        guard !isFixture else { return }
        // Always: a peer's level reaches the connections already open.
        peerConfig.peers = config.peers
        switch ConnectPlan.decide(config.connect, tailnet: tailnet) {
        case .off:
            connectRetry?.cancel()
            stopConnect()
            connectStatus = .off
        case let .wait(reason):
            stopConnect()
            connectStatus = .waiting(reason)
            scheduleConnectRetry()
        case let .listen(address, port):
            connectRetry?.cancel()
            if let runtime = connectRuntime, runtime.address == address, runtime.port == port { return }
            stopConnect()
            startConnect(address: address, port: port)
        }
    }

    private func scheduleConnectRetry() {
        connectRetry?.cancel()
        connectRetry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, let self else { return }
            await refreshTailnet(fresh: true)
            // Unchanged, so refreshTailnet did not reconcile: look again, and keep waiting.
            reconcileConnect()
        }
    }

    private func startConnect(address: String, port: UInt16) {
        let host = AppPeerHost(model: self, machine: Self.machineName())
        let service = PeerService(
            host: host, identifier: TailscaleIdentifier(), peers: { [box = peerConfig] in box.peers },
            record: { note in CallLog.record(note.logged(at: Date())) }
        )
        let listener: PeerListener
        do {
            listener = try PeerListener(address: address, port: port, service: service)
        } catch {
            connectStatus = .failed("\(error)")
            flash = "connect: \(error)"
            return
        }
        let runtime = ConnectRuntime(service: service, listener: listener, address: address, port: port)
        connectRuntime = runtime
        connectStatus = .waiting("starting")
        Task { [weak self] in
            do {
                let bound = try await listener.start()
                guard let self, connectRuntime === runtime else { return listener.stop() }
                connectStatus = .listening(address: address, port: bound)
                observePeers(runtime)
            } catch {
                guard let self, connectRuntime === runtime else { return }
                connectRuntime = nil
                connectStatus = .failed("\(error)")
                flash = "connect: \(error)"
            }
        }
    }

    private func stopConnect() {
        guard let runtime = connectRuntime else { return }
        connectRuntime = nil
        runtime.listener.stop()
        Task { await runtime.service.closeAll() }
    }

    /// Tells the service whenever what a peer would see changes: the sessions, the open asks, a helper's. It reads
    /// the same state a peer is sent, so whatever it reads and that changes is what wakes it.
    private func observePeers(_ runtime: ConnectRuntime) {
        guard connectRuntime === runtime else { return }
        withObservationTracking {
            _ = peerState()
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.connectRuntime === runtime else { return }
                await runtime.service.stateChanged()
                self.observePeers(runtime)
            }
        }
    }

    /// This Mac's name, as `hostname` says it, without `.local`.
    private static func machineName() -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        guard gethostname(&buffer, buffer.count - 1) == 0 else { return "mac" }
        let name = String(cString: buffer)
        return name.hasSuffix(".local") ? String(name.dropLast(6)) : name
    }
}
