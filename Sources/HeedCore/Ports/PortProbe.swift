import Foundation

/// What answered on a port.
public struct PortAnswer: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        /// An HTML page: it has a title, perhaps an icon.
        case page
        /// A reply that is not a page: an API, a file, a redirect.
        case api
    }

    public var scheme: String
    public var status: Int
    public var kind: Kind
    /// The page's `<title>`: someone else's text.
    public var title: ExternalText?
    /// The page's favicon as a small PNG (`Favicon.sanitized`), when it had one.
    public var favicon: Data?

    public init(scheme: String, status: Int, kind: Kind, title: ExternalText? = nil, favicon: Data? = nil) {
        self.scheme = scheme
        self.status = status
        self.kind = kind
        self.title = title
        self.favicon = favicon
    }
}

/// One reply, as far as it was read.
public struct FetchedResponse: Sendable {
    public var status: Int
    public var contentType: String?
    public var body: Data

    public init(status: Int, contentType: String?, body: Data) {
        self.status = status
        self.contentType = contentType
        self.body = body
    }
}

/// Fetches a loopback URL. A protocol so tests probe without a network; `LoopbackFetcher` is the real one.
public protocol PortFetching: Sendable {
    /// The reply, its body cut at `maxBytes`; nil when nothing answered in time or the reply was refused.
    func get(_ url: URL, maxBytes: Int) async -> FetchedResponse?
}

/// Asks a local port what it serves: one GET (the title needs the body, so not a HEAD), a one-second timeout, loopback
/// only, and an icon fetched only from the same host and port as the page. Everything the server sends is untrusted:
/// bodies are cut, the title goes through `ExternalText`, the icon through `Favicon.sanitized`.
public struct PortProbe: Sendable {
    private let fetcher: any PortFetching

    public init(fetcher: any PortFetching = LoopbackFetcher()) {
        self.fetcher = fetcher
    }

    /// The hosts a probe and a page's icon may use.
    static let loopbackHosts: Set<String> = ["127.0.0.1", "localhost", "[::1]", "::1"]

    /// What answers on `port` at `host` (a loopback host), over http then https; nil when nothing speaks HTTP there.
    /// `wantsIcon` is false when an icon for this port and pid is already kept.
    public func probe(host: String, port: UInt16, path: String = "/", wantsIcon: Bool = true) async -> PortAnswer? {
        let perf = Perf.begin("ports.probe")
        defer { perf.end() }
        guard Self.loopbackHosts.contains(host.lowercased()) else { return nil }
        for scheme in ["http", "https"] {
            guard let url = URL(string: "\(scheme)://\(host):\(port)\(path.hasPrefix("/") ? path : "/")")
            else { continue }
            guard let response = await fetcher.get(url, maxBytes: PageSniffer.pageByteLimit) else { continue }
            return await answer(scheme: scheme, page: url, response: response, wantsIcon: wantsIcon)
        }
        return nil
    }

    private func answer(scheme: String, page: URL, response: FetchedResponse, wantsIcon: Bool) async -> PortAnswer {
        let type = response.contentType?.lowercased() ?? ""
        let isPage = type.contains("html")
        guard isPage else { return PortAnswer(scheme: scheme, status: response.status, kind: .api) }
        let html = String(decoding: response.body, as: UTF8.self)
        let favicon = wantsIcon ? await icon(for: page, html: html) : nil
        return PortAnswer(
            scheme: scheme, status: response.status, kind: .page, title: PageSniffer.title(in: html), favicon: favicon
        )
    }

    private func icon(for page: URL, html: String) async -> Data? {
        var candidates = PageSniffer.iconLinks(in: html).prefix(3).compactMap { link in
            URL(string: link, relativeTo: page)?.absoluteURL
        }
        if let fallback = URL(string: "/favicon.ico", relativeTo: page)?.absoluteURL { candidates.append(fallback) }
        var tried = Set<URL>()
        for url in candidates where Self.sameOrigin(url, page) && tried.insert(url).inserted {
            guard let response = await fetcher.get(url, maxBytes: Favicon.byteLimit + 1),
                  (200 ..< 300).contains(response.status),
                  let png = Favicon.sanitized(response.body)
            else { continue }
            return png
        }
        return nil
    }

    /// The same scheme, host and port, with no credentials: an icon link never leads off the page's own server.
    static func sameOrigin(_ url: URL, _ page: URL) -> Bool {
        url.scheme == page.scheme && url.host == page.host && url.port == page.port && url.user == nil
    }
}

/// The real fetcher: an ephemeral URLSession with no cookies, cache, credentials or proxy, a redirect followed only
/// within the same loopback host and port (at most three), a self-signed certificate accepted only for a loopback
/// host, and the whole exchange cut at a deadline.
public struct LoopbackFetcher: PortFetching {
    public var timeout: TimeInterval

    public init(timeout: TimeInterval = 1) {
        self.timeout = timeout
    }

    public func get(_ url: URL, maxBytes: Int) async -> FetchedResponse? {
        guard let host = url.host,
              PortProbe.loopbackHosts.contains(host.lowercased()) || host == "::1" else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.connectionProxyDictionary = [:]
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 2
        configuration.waitsForConnectivity = false
        let delegate = Delegate(port: url.port, host: host)
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpShouldHandleCookies = false
        request.setValue("text/html,*/*;q=0.5", forHTTPHeaderField: "Accept")
        request.setValue("Heed-ports/1", forHTTPHeaderField: "User-Agent")
        let deadline = timeout * 2
        let work = Task { await Self.read(session, request, maxBytes: maxBytes) }
        let timer = Task {
            try? await Task.sleep(for: .seconds(deadline))
            work.cancel()
        }
        let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        timer.cancel()
        return result
    }

    private static func read(_ session: URLSession, _ request: URLRequest, maxBytes: Int) async -> FetchedResponse? {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { return nil }
            var body = Data()
            for try await byte in bytes {
                body.append(byte)
                if body.count >= maxBytes { break }
            }
            return FetchedResponse(
                status: http.statusCode,
                contentType: http.value(forHTTPHeaderField: "Content-Type"),
                body: body
            )
        } catch {
            return nil
        }
    }

    /// Keeps a request on its own loopback host and port.
    private final class Delegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        let port: Int?
        let host: String
        private let lock = NSLock()
        private var redirects = 0

        init(port: Int?, host: String) {
            self.port = port
            self.host = host
        }

        func urlSession(
            _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            let count = lock.withLock { () -> Int in
                redirects += 1
                return redirects
            }
            guard count <= 3, let url = request.url, url.host == host, url.port == port, url.user == nil else {
                // Not followed: the redirect itself is the answer.
                completionHandler(nil)
                return
            }
            var next = request
            next.httpShouldHandleCookies = false
            completionHandler(next)
        }

        func urlSession(
            _: URLSession, task _: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            let space = challenge.protectionSpace
            guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
                  PortProbe.loopbackHosts.contains(space.host.lowercased()), let trust = space.serverTrust
            else {
                completionHandler(.cancelAuthenticationChallenge, nil)
                return
            }
            completionHandler(.useCredential, URLCredential(trust: trust))
        }
    }
}
