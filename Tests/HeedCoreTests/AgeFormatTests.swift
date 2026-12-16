import Foundation
@testable import HeedCore
import Testing

struct AgeFormatTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func age(_ seconds: Double) -> String { AgeFormat.compact(from: now.addingTimeInterval(-seconds), to: now) }

    @Test func minutesHoursDaysWeeksAndMonthsAreOneToTwoLettersWithoutASpace() {
        #expect(age(0) == "0m")
        #expect(age(59 * 60) == "59m")
        #expect(age(3600) == "1h")
        #expect(age(23 * 3600 + 3599) == "23h")
        #expect(age(86400) == "1d")
        #expect(age(13 * 86400) == "13d")
        #expect(age(14 * 86400) == "2w")
        #expect(age(59 * 86400) == "8w")
        #expect(age(60 * 86400) == "2mo")
        #expect(age(400 * 86400) == "13mo")
    }

    @Test func aDateInTheFutureReadsAsNow() {
        #expect(AgeFormat.compact(from: now.addingTimeInterval(500), to: now) == "0m")
    }
}
