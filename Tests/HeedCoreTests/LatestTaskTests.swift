import Foundation
@testable import HeedCore
import Testing

@MainActor
struct LatestTaskTests {
    @Test func startingAnotherCancelsTheOneBefore() async {
        let latest = LatestTask()
        var finished: [Int] = []
        for number in 1 ... 3 {
            latest.run {
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled else { return }
                finished.append(number)
            }
        }
        try? await Task.sleep(for: .milliseconds(250))
        #expect(finished == [3])
    }

    @Test func cancelStopsTheRunningOne() async {
        let latest = LatestTask()
        var finished = false
        latest.run {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            finished = true
        }
        latest.cancel()
        try? await Task.sleep(for: .milliseconds(120))
        #expect(!finished)
    }
}

struct VisualAnchorTests {
    @Test func anAnchorIsOnlyReadInTheViewItWasSetIn() {
        let anchor = VisualAnchor(view: "browse", index: 12)
        #expect(anchor.index(in: "browse") == 12)
        #expect(anchor.index(in: "repos") == nil)
        #expect(anchor.index(in: "prs") == nil)
    }

    @Test func changingViewEndsVisualUnlessTheAnchorIsOfThatView() {
        let anchor = VisualAnchor(view: "browse", index: 3)
        #expect(!VisualAnchor.endsOnEntering("browse", anchor: anchor))
        #expect(VisualAnchor.endsOnEntering("repos", anchor: anchor))
        #expect(VisualAnchor.endsOnEntering("sessions", anchor: nil))
    }
}
