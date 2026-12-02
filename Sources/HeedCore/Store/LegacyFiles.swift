import Foundation

/// Files an earlier heed left that nothing reads any more. Each is named here, exactly, and nothing else is touched.
public enum LegacyFiles {
    /// What Attention kept (`attention.sqlite` and its write-ahead log and shared memory), beside the domain file.
    /// Removed once Attention was gone, with the owner's say-so.
    public static let attentionStore = ["attention.sqlite", "attention.sqlite-wal", "attention.sqlite-shm"]

    /// Removes Attention's store from the folder `file` is in; the names it removes are in `attentionStore`, and only
    /// where they are regular files (a folder, a link or any other name is left alone). A file that is missing, locked
    /// or refuses to go is left, without an error. Returns the names it removed. Blocking: call it off the main actor.
    @discardableResult
    public static func removeAttentionStore(beside file: URL, fileManager: FileManager = .default) -> [String] {
        let folder = file.deletingLastPathComponent()
        var removed: [String] = []
        for name in attentionStore {
            let path = folder.appendingPathComponent(name)
            guard let attributes = try? fileManager.attributesOfItem(atPath: path.path),
                  attributes[.type] as? FileAttributeType == .typeRegular
            else { continue }
            if (try? fileManager.removeItem(at: path)) != nil { removed.append(name) }
        }
        return removed
    }
}
