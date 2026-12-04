import Foundation
@testable import HeedCore
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Ports: pages, printed addresses, polling")
struct PortPageTests {
    @Test("A title is read, decoded, flattened and cut; the escape codes in it are stripped")
    func title() throws {
        let html = "<html><head><TITLE lang=en>  My &amp; app\n\u{1B}[31mred\u{1B}[0m \u{202E}evil&#33;  </Title></head>"
        let title = try #require(PageSniffer.title(in: html))
        #expect(title.display == "My & app red evil!")
        #expect(title.source == .pageTitle)
        #expect(title.author.trust == .stranger)
        let long = "<title>" + String(repeating: "a", count: 500) + "</title>"
        #expect(PageSniffer.title(in: long)?.display.count == PageSniffer.titleLimit)
        #expect(PageSniffer.title(in: "<p>no title</p>") == nil)
        #expect(PageSniffer.title(in: "<title>   </title>") == nil)
    }

    @Test("Icon links come best first, and an SVG is skipped")
    func icons() {
        let html = """
        <link rel="apple-touch-icon" href="/touch.png">
        <link rel="icon" type="image/svg+xml" href="/a.svg">
        <link rel='shortcut icon' href=/fav.png?v=2>
        <link rel="stylesheet" href="/x.css"><link rel="mask-icon" href="/m.svg">
        """
        #expect(PageSniffer.iconLinks(in: html) == ["/fav.png?v=2", "/touch.png"])
    }

    @Test("A favicon is decoded as a bitmap and kept as a small PNG; junk, svg and oversize are refused")
    func favicon() throws {
        let png = try makePNG(side: 64)
        let kept = try #require(Favicon.sanitized(png))
        let source = try #require(CGImageSourceCreateWithData(kept as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect((props[kProperty("PixelWidth")] as? Int ?? 99) <= Favicon.side)
        #expect(Favicon
            .sanitized(Data("<svg xmlns='http://www.w3.org/2000/svg'><script>alert(1)</script></svg>".utf8)) == nil)
        #expect(Favicon.sanitized(Data(repeating: 7, count: 100)) == nil)
        #expect(Favicon.sanitized(png + Data(repeating: 0, count: Favicon.byteLimit)) == nil)
        #expect(try Favicon.sanitized(makePNG(side: Favicon.sourceLimit + 1)) == nil)
    }

    private func kProperty(_ name: String) -> CFString {
        name == "PixelWidth" ? kCGImagePropertyPixelWidth : kCGImagePropertyPixelHeight
    }

    @Test("Printed loopback addresses are found once per port, newest last; other hosts are not")
    func printed() {
        let text = """
        \u{1B}[32m  Local:\u{1B}[0m   http://localhost:5173/app,
        Network: http://192.168.1.4:5173/
        also https://127.0.0.1:8443 and http://example.com:9000 and http://0.0.0.0:3000/x?y=1.
        http://localhost:5173/new
        """
        let urls = PrintedURLs.extract(from: text)
        #expect(urls == [
            PrintedURL(scheme: "https", port: 8443, path: "/"),
            PrintedURL(scheme: "http", port: 3000, path: "/x?y=1"),
            PrintedURL(scheme: "http", port: 5173, path: "/new"),
        ])
        #expect(PrintedURLs.extract(from: "http://localhost:99999/ http://localhost:0/").isEmpty)
        #expect(PrintedURLs.extract(from: "see http://localhost/ ").first?.port == 80)
    }

    @Test("Polling starts short, doubles while nothing changes up to a ceiling, and a change resets it")
    func polling() {
        var policy = PortPolling(base: .seconds(3), ceiling: .seconds(12), patience: 2)
        #expect(policy.scanned(changed: false) == .seconds(3))
        #expect(policy.scanned(changed: false) == .seconds(6))
        _ = policy.scanned(changed: false)
        #expect(policy.scanned(changed: false) == .seconds(12))
        _ = policy.scanned(changed: false)
        #expect(policy.scanned(changed: false) == .seconds(12))
        #expect(policy.scanned(changed: true) == .seconds(3))
    }

    private func makePNG(side: Int) throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
