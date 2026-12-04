import Foundation
@testable import HeedCore
import Testing

struct FakeFetcher: PortFetching {
    var replies: [String: FetchedResponse]
    func get(_ url: URL, maxBytes _: Int) async -> FetchedResponse? { replies[url.absoluteString] }
}

final class PortBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    var current: T {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

@MainActor
@Suite("Ports: the model")
struct PortsModelTests {
    private nonisolated static func listener(
        _ port: UInt16,
        pid: Int32 = 100,
        session: String = "s1"
    ) -> ListeningPort {
        ListeningPort(
            session: session, pane: "p1", pid: pid, processName: "vite", started: Date(timeIntervalSince1970: 500),
            port: port, address: .loopback, ipv6: false
        )
    }

    private nonisolated static func page(_ title: String) -> FetchedResponse {
        FetchedResponse(status: 200, contentType: "text/html", body: Data("<title>\(title)</title>".utf8))
    }

    @Test("A listener appears with its page title, then disappears when it stops")
    func lifecycle() async {
        let ports = PortBox([Self.listener(5173)])
        let fetcher = FakeFetcher(replies: ["http://127.0.0.1:5173/": Self.page("Fixture")])
        let model = PortsModel(scan: { ports.current }, prober: PortProbe(fetcher: fetcher))
        model.setVisible(["s1"])
        await model.refresh()
        let entry = model.ports(for: "s1").first
        #expect(entry?.port == 5173)
        #expect(entry?.answer?.title?.display == "Fixture")
        #expect(entry?.pid == 100)
        ports.current = []
        await model.refresh()
        #expect(model.ports(for: "s1").isEmpty)
        model.setVisible([])
    }

    @Test("A port that does not speak HTTP is listed, marked, and never shown as a page")
    func plainTCP() async {
        let model = PortsModel(scan: { [Self.listener(5432)] }, prober: PortProbe(fetcher: FakeFetcher(replies: [:])))
        model.setVisible(["s1"])
        await model.refresh()
        let entry = model.ports(for: "s1").first
        #expect(entry?.speaksHTTP == false)
        #expect(entry?.answer == nil)
        model.setVisible([])
    }

    @Test("Only visible sessions are listed, and nothing is scanned while none is")
    func visibility() async {
        let scans = PortBox(0)
        let model = PortsModel(scan: {
            scans.current += 1
            return [Self.listener(3000, session: "s1"), Self.listener(4000, pid: 101, session: "s2")]
        }, prober: PortProbe(fetcher: FakeFetcher(replies: [:])))
        await model.refresh()
        #expect(scans.current == 0)
        model.setVisible(["s2"])
        await model.refresh()
        #expect(model.ports(for: "s1").isEmpty)
        #expect(model.ports(for: "s2").map(\.port) == [4000])
        model.setVisible([])
        #expect(model.bySession.isEmpty)
    }

    @Test("A printed address that answers is listed without a process; one that does not is not")
    func printedURL() async {
        let fetcher = FakeFetcher(replies: ["http://localhost:8000/": Self.page("Docs")])
        let model = PortsModel(scan: { [] }, prober: PortProbe(fetcher: fetcher))
        model.terminalText = { _ in "serving at http://localhost:8000/ and http://localhost:9999/" }
        model.setVisible(["s1"])
        await model.refresh()
        let entries = model.ports(for: "s1")
        #expect(entries.map(\.port) == [8000])
        #expect(entries.first?.source == .printed)
        #expect(entries.first?.pid == nil)
        model.setVisible([])
    }

    @Test("A printed address whose port a pane process holds is one entry, with the printed path")
    func printedHeld() async {
        let fetcher = FakeFetcher(replies: ["http://127.0.0.1:5173/app": Self.page("App")])
        let model = PortsModel(scan: { [Self.listener(5173)] }, prober: PortProbe(fetcher: fetcher))
        model.terminalText = { _ in "http://localhost:5173/app" }
        model.setVisible(["s1"])
        await model.refresh()
        #expect(model.ports(for: "s1").count == 1)
        #expect(model.ports(for: "s1").first?.source == .process)
        #expect(model.ports(for: "s1").first?.url?.absoluteString == "http://localhost:5173/app")
        model.setVisible([])
    }

    @Test("An unchanged scan leaves the published value alone and slows the polling")
    func differential() async {
        let model = PortsModel(scan: { [Self.listener(3000)] }, prober: PortProbe(fetcher: FakeFetcher(replies: [:])))
        model.setVisible(["s1"])
        let first = await model.refresh()
        var last = first
        for _ in 0 ..< 8 {
            last = await model.refresh()
        }
        #expect(last > first)
        model.setVisible([])
    }
}
