import Foundation

/// What is there to read on `descriptor` now (blocking until there is something), or empty at the end of the stream,
/// or when the descriptor is no longer valid.
///
/// A read loop takes the descriptor once, when it starts, and reads that. `availableData` raises an Objective-C
/// exception (`NSFileHandleOperationException`, "Bad file descriptor") when the handle is closed while a reader is
/// blocked or about to read, and so does `fileDescriptor` on a closed handle; Swift cannot catch either. A `read(2)`
/// on a closed descriptor fails with EBADF, which is the end: a closed pipe has nothing more to say. It is one read
/// rather than `read(upToCount:)`, which waits to fill its buffer, so what has arrived is returned as it arrives.
public func readAvailable(descriptor: Int32) -> Data {
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    while true {
        let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, $0.count) }
        if count >= 0 { return Data(buffer[0 ..< count]) }
        if errno != EINTR { return Data() }
    }
}
