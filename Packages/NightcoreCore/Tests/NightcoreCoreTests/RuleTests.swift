import Foundation
import NightcoreCore
import XCTest

final class RuleTests: XCTestCase {
    func testLeavingHomeAtTwoUnblocks() {
        var facts = setUpFacts(readAt: at(10, 2))
        XCTAssertEqual(evaluate("night", facts, at(10, 2)).status, .blocking)
        facts.set("home", isInside: false)
        XCTAssertEqual(evaluate("night", facts, at(10, 2)).status, .clear)
    }

    func testArrivingHomeAtOneBlocks() {
        var facts = setUpFacts(readAt: at(10, 1))
        facts.set("home", isInside: false)
        XCTAssertEqual(evaluate("night", facts, at(10, 0, 50)).status, .clear)
        facts.set("home", isInside: true)
        XCTAssertEqual(evaluate("night", facts, at(10, 1)).status, .blocking)
    }

    func testWakingAtAFriendsTriggersMorningButNotNight() {
        var facts = setUpFacts(readAt: at(10, 7, 30))
        facts.recordedWaking = at(10, 7)
        facts.set("home", isInside: false)
        XCTAssertEqual(evaluate("morning", facts, at(10, 7, 30)).status, .blocking)
        XCTAssertEqual(evaluate("night", facts, at(10, 7, 30)).status, .clear)
    }

    func testFocusBlocksOnlyAtAFocusPlaceAtAnyTime() {
        var facts = setUpFacts(readAt: at(10, 14))
        XCTAssertEqual(evaluate("focus", facts, at(10, 14)).status, .clear)
        facts.set("library", isInside: true)
        facts.set("home", isInside: false)
        facts.workout = minutes(60)
        XCTAssertEqual(evaluate("focus", facts, at(10, 14)).status, .blocking)
        XCTAssertEqual(evaluate("focus", facts, at(10, 23)).status, .blocking)
        XCTAssertEqual(evaluate("night", facts, at(10, 23)).status, .clear)
    }

    func testFocusNeedsAFocusPlaceAndBlocksWhileLocationIsUnknown() {
        var facts = setUpFacts(readAt: at(10, 14))
        facts.set("library", isInside: nil)
        XCTAssertEqual(evaluate("focus", facts, at(10, 14)).status, .blocking)
        facts.places.removeLast()
        XCTAssertEqual(evaluate("focus", facts, at(10, 14)).status, .needsSetup)
        XCTAssertEqual(evaluate("focus", facts, at(10, 14)).missingSetup, "Choose a place.")
        XCTAssertEqual(evaluate("night", facts, at(10, 23)).status, .blocking)
    }

    func testFocusModeBlocksOnlyWhileAFocusWithTheFilterIsOn() {
        var facts = setUpFacts(readAt: at(10, 14))
        XCTAssertEqual(evaluate("focusMode", facts, at(10, 14)).status, .clear)
        facts.isFocusModeOn = true
        XCTAssertEqual(evaluate("focusMode", facts, at(10, 14)).status, .blocking)
        XCTAssertEqual(evaluate("focus", facts, at(10, 14)).status, .clear)
        let empty = Setup.standard(nightPlaces: ["home"], focusPlaces: ["library"])
        let missing = evaluate("focusMode", facts, at(10, 14), setup: empty)
        XCTAssertEqual(missing.status, .needsSetup)
        XCTAssertEqual(missing.missingSetup, "Choose the apps in Focus mode apps.")
    }

    func testProgressIsGivenOnlyWhenThereIsAReading() {
        var facts = setUpFacts(readAt: at(10, 12))
        facts.meditation = minutes(4)
        let progress = evaluate("earnFeeds", facts, at(10, 12)).conditions.map(\.progress)
        XCTAssertEqual(progress, [
            ConditionProgress(name: "Workout", value: 0, limit: minutes(30)),
            ConditionProgress(name: "Meditation", value: minutes(4), limit: minutes(10)),
        ])
        facts.meditation = nil
        XCTAssertNil(evaluate("earnFeeds", facts, at(10, 12)).conditions.last?.progress)
    }

    func testNoRedditAtHomeAtAnyTime() {
        var facts = setUpFacts(readAt: at(10, 14))
        for hour in [3, 9, 14, 23] {
            XCTAssertEqual(evaluate("redditAtHome", facts, at(10, hour)).status, .blocking)
        }
        facts.set("home", isInside: false)
        XCTAssertEqual(evaluate("redditAtHome", facts, at(10, 14)).status, .clear)
    }

    func testNoSleepDataRunsMorningFromNineToTen() {
        let facts = setUpFacts(readAt: at(10, 9))
        XCTAssertEqual(evaluate("morning", facts, at(10, 8, 59)).status, .clear)
        XCTAssertEqual(evaluate("morning", facts, at(10, 9)).status, .blocking)
        XCTAssertEqual(evaluate("morning", facts, at(10, 9, 59)).status, .blocking)
        XCTAssertEqual(evaluate("morning", facts, at(10, 10)).status, .clear)
        XCTAssertEqual(evaluate("morning", facts, at(10, 9)).nextChange, at(10, 10))
    }

    func testEarlyWorkoutWithNoSleepDataCounts() {
        var facts = setUpFacts(readAt: at(10, 9, 30))
        let clock = WakingClock(recordedWaking: nil, now: at(10, 9, 30), calendar: london)
        XCTAssertEqual(clock.healthWindowStart, at(10, 4))
        facts.workout = minutes(30)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(10, 9, 30)).status, .clear)
    }

    func testWorkoutsAddUp() {
        var facts = setUpFacts(readAt: at(10, 12))
        facts.workout = minutes(15)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(10, 12)).status, .blocking)
        facts.workout = minutes(15) + minutes(15)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(10, 12)).status, .clear)
    }

    func testMeditationAloneClearsEarnTheFeeds() {
        var facts = setUpFacts(readAt: at(10, 12))
        facts.meditation = minutes(10)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(10, 12)).status, .clear)
    }

    func testDaylightOrAnHourClearsMorning() {
        var facts = setUpFacts(readAt: at(10, 9, 30))
        XCTAssertEqual(evaluate("morning", facts, at(10, 9, 30)).status, .blocking)
        XCTAssertEqual(evaluate("morning", facts, at(10, 10)).status, .clear)
        facts.daylight = minutes(20)
        XCTAssertEqual(evaluate("morning", facts, at(10, 9, 30)).status, .clear)
    }

    func testYesterdaysWorkoutStopsCountingAfterWaking() {
        var facts = setUpFacts(readAt: at(10, 20))
        facts.recordedWaking = at(10, 7)
        facts.workout = minutes(45)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(10, 23)).status, .clear)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(11, 1)).status, .clear)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(11, 9)).status, .blocking)
        facts.recordedWaking = at(11, 7)
        XCTAssertEqual(evaluate("earnFeeds", facts, at(11, 7, 1)).status, .blocking)
    }

    func testTotalsReadBeforeTheAssumedWakingGoStale() {
        var facts = setUpFacts(readAt: at(11, 8))
        facts.workout = minutes(45)
        let result = evaluate("earnFeeds", facts, at(11, 9))
        XCTAssertEqual(result.status, .blocking)
        XCTAssertEqual(result.conditions.first?.check, .unknown)
    }

    func testUnknownHealthDataBlocks() {
        var facts = setUpFacts(readAt: at(10, 12))
        facts.workout = nil
        facts.meditation = nil
        facts.healthReadAt = nil
        let result = evaluate("earnFeeds", facts, at(10, 12))
        XCTAssertEqual(result.status, .blocking)
        XCTAssertEqual(result.conditions.map { $0.check }, [.unknown, .unknown])
        XCTAssertEqual(result.conditions.first?.explanation, "No workout data yet")
    }

    func testExplanations() {
        let facts = setUpFacts(readAt: at(10, 9, 42))
        let result = evaluate("morning", facts, at(10, 9, 42))
        XCTAssertEqual(result.conditions.first?.explanation, "Awake for 42 min of 1 h")
    }

    func testMissingSetUpDoesNotBlockAndPauseWins() {
        var facts = setUpFacts(readAt: at(10, 23))
        facts.places = []
        XCTAssertEqual(evaluate("night", facts, at(10, 23)).status, .needsSetup)
        let empty = Setup.standard(nightPlaces: ["home"], focusPlaces: ["library"])
        XCTAssertEqual(evaluate("slowFeeds", facts, at(10, 23), setup: empty).status, .needsSetup)
        facts.pausedUntil["night"] = at(11, 0)
        XCTAssertEqual(evaluate("night", facts, at(10, 23)).status, .paused(until: at(11, 0)))
    }

    func testPauseLastsOneHour() {
        var facts = setUpFacts(readAt: at(10, 23))
        let until = at(10, 23).addingTimeInterval(RuleSettings.current.pauseLength)
        facts.pausedUntil["night"] = until
        let paused = evaluate("night", facts, at(10, 23, 59))
        XCTAssertEqual(paused.status, .paused(until: at(11, 0)))
        XCTAssertEqual(paused.nextChange, at(11, 0))
        XCTAssertEqual(evaluate("night", facts, at(11, 0)).status, .blocking)
    }

    func testFactsSurviveEncodingAndMissingKeys() throws {
        var facts = setUpFacts(readAt: at(10, 23))
        facts.pausedUntil["night"] = at(11, 0)
        let decoded = try JSONDecoder().decode(Facts.self, from: JSONEncoder().encode(facts))
        XCTAssertEqual(decoded, facts)
        XCTAssertEqual(try JSONDecoder().decode(Facts.self, from: Data("{}".utf8)), Facts())
    }
}
