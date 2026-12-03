import Foundation
@testable import HeedCore
import Testing

struct LegacyFilesTests {
    private func folder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("heed-legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func removesAttentionsStoreAndNothingElse() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let doomed = ["attention.sqlite", "attention.sqlite-wal", "attention.sqlite-shm"]
        // Decoys: other stores, near names, a folder of the same name's neighbours, and a file in a subfolder.
        let decoys = [
            "browse.sqlite", "browse.sqlite-wal", "goals.sqlite", "heed.sqlite", "domain.json", "attention.sqlite.bak",
            "attention.sqlite-journal", "attention.json", "old-attention.sqlite", "Attention.sqlite.txt",
        ]
        for name in doomed + decoys {
            try Data(name.utf8).write(to: dir.appendingPathComponent(name))
        }
        let sub = dir.appendingPathComponent("goals")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: sub.appendingPathComponent("attention.sqlite"))
        let domain = dir.appendingPathComponent("domain.json")

        let removed = LegacyFiles.removeAttentionStore(beside: domain)
        #expect(removed == doomed)
        for name in doomed {
            #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path))
        }
        for name in decoys {
            #expect(
                FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path),
                "\(name)"
            )
        }
        #expect(FileManager.default.fileExists(atPath: sub.appendingPathComponent("attention.sqlite").path))
        // A second run finds nothing and says so.
        #expect(LegacyFiles.removeAttentionStore(beside: domain).isEmpty)
    }

    @Test func aMissingFolderOrFileIsNoTrouble() throws {
        let gone = FileManager.default.temporaryDirectory
            .appendingPathComponent("heed-gone-\(UUID().uuidString)/domain.json")
        #expect(LegacyFiles.removeAttentionStore(beside: gone).isEmpty)
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("x".utf8).write(to: dir.appendingPathComponent("attention.sqlite-wal"))
        #expect(LegacyFiles
            .removeAttentionStore(beside: dir.appendingPathComponent("domain.json")) == ["attention.sqlite-wal"])
    }

    @Test func aFolderNamedLikeTheStoreIsLeftAlone() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let impostor = dir.appendingPathComponent("attention.sqlite")
        try FileManager.default.createDirectory(at: impostor, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: impostor.appendingPathComponent("inside"))
        #expect(LegacyFiles.removeAttentionStore(beside: dir.appendingPathComponent("domain.json")).isEmpty)
        #expect(FileManager.default.fileExists(atPath: impostor.appendingPathComponent("inside").path))
    }

    @Test func aLinkIsNotFollowedOrRemoved() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let target = dir.appendingPathComponent("precious.sqlite")
        try Data("kept".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(
            at: dir.appendingPathComponent("attention.sqlite"), withDestinationURL: target
        )
        #expect(LegacyFiles.removeAttentionStore(beside: dir.appendingPathComponent("domain.json")).isEmpty)
        #expect(FileManager.default.fileExists(atPath: target.path))
    }
}
