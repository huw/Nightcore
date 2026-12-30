import Foundation
import NightcoreCore
import XCTest

final class WakingTests: XCTestCase {
    private func waking(_ samples: [(Date, Date)], now: Date) -> Date? {
        SleepAnalyser.latestWaking(
            in: samples.map { DateInterval(start: $0.0, end: $0.1) },
            now: now,
            calendar: london
        )
    }

    func testNapsAndEarlyWakeUpsDoNotCount() {
        XCTAssertNil(waking([(at(10, 14), at(10, 15, 30))], now: at(10, 16)))
        XCTAssertNil(waking([(at(9, 21), at(10, 2))], now: at(10, 3)))
    }

    func testBreaksUpToAnHourAreJoined() {
        let samples = [(at(9, 23), at(10, 2)), (at(10, 3), at(10, 7))]
        XCTAssertEqual(waking(samples, now: at(10, 8)), at(10, 7))
    }

    func testOverlappingSourcesAreNotAddedTwice() {
        let samples = [(at(10, 5), at(10, 7)), (at(10, 5), at(10, 7))]
        XCTAssertNil(waking(samples, now: at(10, 8)))
    }

    func testStillYesterdayAtOne() {
        let clock = WakingClock(recordedWaking: at(9, 7), now: at(10, 1), calendar: london)
        XCTAssertEqual(clock.wakeTime, at(9, 7))
        XCTAssertTrue(clock.isRecorded)
        XCTAssertTrue(clock.isNight)
        XCTAssertEqual(clock.nightEnds(for: at(10, 1)), at(10, 9))
    }

    func testRecordedWakingBeatsTheAssumedOne() {
        let assumed = WakingClock(recordedWaking: at(9, 7), now: at(10, 10), calendar: london)
        XCTAssertEqual(assumed.wakeTime, at(10, 9))
        XCTAssertFalse(assumed.isRecorded)
        let later = WakingClock(recordedWaking: at(10, 10, 30), now: at(10, 11), calendar: london)
        XCTAssertEqual(later.wakeTime, at(10, 10, 30))
        XCTAssertEqual(later.healthWindowStart, at(10, 10, 30))
    }

    func testDaylightSavingChange() {
        let early = WakingClock(recordedWaking: nil, now: at(29, 8, 30), calendar: london)
        XCTAssertTrue(early.isNight)
        XCTAssertEqual(early.nightEnds(for: at(29, 8, 30)), at(29, 9))
        // Ten and a half hours on the clock, but one of them is skipped.
        XCTAssertEqual(at(29, 9).timeIntervalSince(at(28, 22, 30)), minutes(9.5 * 60))
        let after = WakingClock(recordedWaking: nil, now: at(29, 9), calendar: london)
        XCTAssertFalse(after.isNight)
        XCTAssertEqual(after.wakeTime, at(29, 9))
        XCTAssertEqual(after.healthWindowStart, at(29, 4))
    }
}
