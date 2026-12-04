import Foundation

/// One port the rail lists: what listens, and what answered when heed asked.
public struct PortEntry: Hashable, Sendable, Identifiable {
    /// Where heed learned of it.
    public enum Source: String, Hashable, Sendable {
        /// A process under one of the session's panes holds the socket.
        case process
        /// A terminal printed its address, and it answers; no process under the panes holds it (a container, a tunnel).
        case printed
    }

    public var id: String
    public var session: String
    public var pane: String?
    public var port: UInt16
    public var pid: Int32?
    public var processName: String?
    /// When the process started (its age), for a process; when heed first saw it, for a printed address.
    public var since: Date
    public var source: Source
    /// What answered; nil while the first probe is out, or when nothing speaks HTTP on it.
    public var answer: PortAnswer?
    /// False once a probe found nothing speaking HTTP: a database or another plain TCP port. Still listed.
    public var speaksHTTP: Bool
    /// The path a terminal printed for it, if any.
    public var path: String

    public init(
        id: String, session: String, pane: String?, port: UInt16, pid: Int32?, processName: String?, since: Date,
        source: Source, answer: PortAnswer? = nil, speaksHTTP: Bool = true, path: String = "/"
    ) {
        self.id = id
        self.session = session
        self.pane = pane
        self.port = port
        self.pid = pid
        self.processName = processName
        self.since = since
        self.source = source
        self.answer = answer
        self.speaksHTTP = speaksHTTP
        self.path = path
    }

    /// The address Open uses: `localhost`, the scheme that answered (http until one has), the printed path.
    public var url: URL? {
        URL(string: "\(answer?.scheme ?? "http")://localhost:\(port)\(path)")
    }

    /// `:5173`.
    public var label: String { ":\(port)" }

    /// The page title when there is one, else the process name: what a chip says beside the port.
    public var caption: String {
        answer?.title.map(\.display) ?? processName ?? ""
    }
}
