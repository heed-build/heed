import Foundation
@testable import HeedCore
import Testing

struct ControlServerTeardownTests {
    /// A request in flight holds the server from a block on its own queue, so the last release can land there. The
    /// server's `deinit` used to `queue.sync` onto that queue and trapped (a test helper "exited with signal 5"). Many
    /// short-lived servers with a request each make that last release land on the queue, which is how it showed up on
    /// a loaded runner; here it is made to happen on purpose.
    @Test func aServerReleasedByItsOwnQueueTearsDownInsteadOfTrapping() throws {
        for round in 0 ..< 300 {
            let path = "/tmp/heed-teardown-\(round % 5)-\(UUID().uuidString.prefix(6)).sock"
            let server = ControlServer(path: path) { _ in ControlReply() }
            try server.start()
            var clients: [ControlClient] = []
            for _ in 0 ..< 4 {
                guard let client = try? ControlClient(path: path) else { continue }
                _ = try? client.send(ControlRequest(method: .sessions))
                clients.append(client)
            }
            server.stop()
            clients = []
        }
    }
}
