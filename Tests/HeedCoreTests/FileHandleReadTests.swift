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
        let pipe = Pipe()
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        try pipe.fileHandleForReading.close()
        #expect(readAvailable(descriptor: descriptor).isEmpty)
    }

    @Test func closingTheHandleWhileALoopReadsEndsTheLoop() throws {
        let pipe = Pipe()
        let reader = pipe.fileHandleForReading
        let descriptor = reader.fileDescriptor
        let started = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            started.signal()
            while !readAvailable(descriptor: descriptor).isEmpty {}
            finished.signal()
        }
        started.wait()
        try pipe.fileHandleForWriting.write(contentsOf: Data("one".utf8))
        // Close the reading end under the loop, then the writing end so a blocked read is released either way.
        try reader.close()
        try pipe.fileHandleForWriting.close()
        #expect(finished.wait(timeout: .now() + 10) == .success)
    }
}
