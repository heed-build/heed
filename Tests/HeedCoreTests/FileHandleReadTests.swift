import Foundation
@testable import HeedCore
import Testing

/// A read loop on a pipe that is closed under it ends; it does not raise the Objective-C exception that
/// `availableData` does for a bad descriptor, which kills the whole process.
@Suite struct FileHandleReadTests {
    @Test func readsWhatIsThereThenEmptyAtTheEnd() throws {
        let pipe = Pipe()
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        try pipe.fileHandleForWriting.write(contentsOf: Data("hello".utf8))
        try pipe.fileHandleForWriting.close()
        #expect(readAvailable(descriptor: descriptor) == Data("hello".utf8))
        #expect(readAvailable(descriptor: descriptor).isEmpty)
    }

    @Test func aHandleClosedBeforeTheReadIsTheEnd() throws {
        // The number of a descriptor that was just closed is handed to the next file any parallel test opens, and
        // a read of it then succeeds or blocks. A number no process holds is a bad descriptor every time.
        #expect(readAvailable(descriptor: Int32.max).isEmpty)
    }

    /// The end of a stream under a running loop ends the loop. The descriptor is never actually closed while the loop
    /// can
    /// still read it: a number that was just closed is handed to the next file any parallel test opens, and the loop
    /// then
    /// read that test's pipe, took its data (`readsWhatIsThereThenEmptyAtTheEnd` failed) or blocked on it until the
    /// wait
    /// ran out. `dup2` points the number at an ended pipe in one step, so it is never free; the closed-descriptor case
    /// (EBADF) is `aHandleClosedBeforeTheReadIsTheEnd`, on a number no process can hold.
    @Test func theStreamEndingUnderALoopEndsTheLoop() throws {
        let pipe = Pipe()
        let reader = pipe.fileHandleForReading
        let descriptor = reader.fileDescriptor
        let ended = Pipe()
        try ended.fileHandleForWriting.close()
        let started = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            started.signal()
            while !readAvailable(descriptor: descriptor).isEmpty {}
            finished.signal()
        }
        started.wait()
        try pipe.fileHandleForWriting.write(contentsOf: Data("one".utf8))
        // Under the loop the number now is the end of a stream; the writer closing releases a read already blocked.
        #expect(dup2(ended.fileHandleForReading.fileDescriptor, descriptor) == descriptor)
        try pipe.fileHandleForWriting.close()
        #expect(finished.wait(timeout: .now() + 10) == .success)
        try reader.close()
    }
}
