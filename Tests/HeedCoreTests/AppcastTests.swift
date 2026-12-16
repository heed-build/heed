import Foundation
import Testing

/// `scripts/appcast.sh` writes two items: the release being made for macOS 26 and up, then the pinned last release for
/// macOS 15. Sparkle offers each Mac the newest item it can run, so a Mac on macOS 15 stays on the pin.
struct AppcastTests {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func appcast(environment extra: [String: String] = [:]) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("heed-appcast-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = folder.appendingPathComponent("notes.html")
        try Data("<p>notes</p>".utf8).write(to: notes)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [
            root.appendingPathComponent("scripts/appcast.sh").path,
            "9.9.9",
            "900",
            "SIG",
            "123",
            notes.path,
        ]
        var environment = ProcessInfo.processInfo.environment
        for (key, value) in extra {
            environment[key] = value
        }
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return String(decoding: data, as: UTF8.self)
    }

    private func items(_ xml: String) -> [String] {
        xml.components(separatedBy: "<item>").dropFirst().map { $0.components(separatedBy: "</item>")[0] }
    }

    @Test func theLatestReleaseNeedsMacOS26AndTheLastMacOS15ReleaseIsPinnedAfterIt() throws {
        let found = try items(appcast())
        #expect(found.count == 2)
        #expect(found[0].contains("<sparkle:shortVersionString>9.9.9</sparkle:shortVersionString>"))
        #expect(found[0].contains("<sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>"))
        #expect(found[0].contains("/v9.9.9/Heed-arm64.zip"))
        #expect(found[1].contains("<sparkle:shortVersionString>0.54.18</sparkle:shortVersionString>"))
        #expect(found[1].contains("<sparkle:version>543</sparkle:version>"))
        #expect(found[1].contains("<sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>"))
        #expect(found[1].contains("/v0.54.18/Heed-arm64.zip"))
        #expect(found[1].contains(#"length="52440751""#))
        #expect(found[1].contains(#"sparkle:edSignature="+tZcMmAqXsb9Huf2ijqSBQh0RX0uSh068f3AlxjGrPtI2K/"#))
    }

    @Test func thePinCanBeLeftOut() throws {
        #expect(try items(appcast(environment: ["HEED_APPCAST_NO_MACOS15_PIN": "1"])).count == 1)
    }
}
