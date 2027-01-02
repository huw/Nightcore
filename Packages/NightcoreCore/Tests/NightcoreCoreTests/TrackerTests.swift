import Foundation
import NightcoreCore
import XCTest

final class TrackerTests: XCTestCase {
    /// Ticks every five minutes of continuous use from 12:00.
    private func used(_ count: Int) -> EyesState {
        var state = EyesTracker.start(EyesState(), now: at(10, 12)).state
        for index in 1...count {
            let use = minutes(Double(index * 5))
            state = EyesTracker.tick(state, use: use, now: at(10, 12, index * 5)).state
        }
        return state
    }

    func testThirtyMinutesRaisesTheShield() {
        let next = EyesTracker.tick(used(5), use: minutes(30), now: at(10, 12, 30))
        XCTAssertEqual(next.effect, .shield)
        XCTAssertEqual(next.state.dueAt, at(10, 12, 30))
    }

    func testFalseTicksAreIgnoredUntilCountingStartsAgain() {
        let next = EyesTracker.tick(used(2), use: minutes(30), now: at(10, 12, 11))
        XCTAssertEqual(next.effect, .retry)
        XCTAssertNil(next.state.dueAt)
        XCTAssertEqual(next.state.restartAt, at(10, 12, 13))
        // The rest of the burst changes nothing.
        XCTAssertEqual(EyesTracker.tick(next.state, use: minutes(15), now: at(10, 12, 11)).state, next.state)

        let again = EyesTracker.start(next.state, now: at(10, 12, 13))
        XCTAssertEqual(again.effect, .restart(remaining: minutes(20)))
        XCTAssertNil(again.state.restartAt)
        let later = EyesTracker.tick(again.state, use: minutes(5), now: at(10, 12, 18))
        XCTAssertEqual(later.state.carried + later.state.lastTickUse, minutes(15))
        XCTAssertNil(later.state.misfires)
    }

    func testRepeatedFalseTicksWaitLonger() {
        let started = EyesTracker.start(EyesState(), now: at(10, 12)).state
        let first = EyesTracker.tick(started, use: minutes(5), now: at(10, 12))
        let second = EyesTracker.tick(
            EyesTracker.start(first.state, now: at(10, 12, 2)).state,
            use: minutes(5),
            now: at(10, 12, 2)
        )
        XCTAssertEqual(second.state.restartAt, at(10, 12, 6))
    }

    func testAppsSideBySideCanCountFasterThanTheClock() {
        let next = EyesTracker.tick(used(3), use: minutes(20), now: at(10, 12, 17))
        XCTAssertEqual(next.effect, .none)
        XCTAssertEqual(next.state.lastTickUse, minutes(20))
    }

    func testNaturalRestResetsTheCountWithoutStartingAgain() {
        let rested = EyesTracker.tick(used(4), use: minutes(25), now: at(10, 12, 40))
        XCTAssertEqual(rested.effect, .none)
        XCTAssertEqual(rested.state.carried + rested.state.lastTickUse, minutes(5))
        var state = rested.state
        for index in 1...4 {
            state = EyesTracker.tick(state, use: minutes(Double(25 + index * 5)), now: at(10, 12, 40 + index * 5)).state
            XCTAssertNil(state.dueAt)
        }
        XCTAssertEqual(EyesTracker.tick(state, use: minutes(50), now: at(10, 13, 5)).effect, .shield)
    }

    func testStateSavedByAnOlderVersionStillLoads() throws {
        let saved = Data(#"{"carried": 600, "lastTickUse": 300}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(EyesState.self, from: saved), EyesState(carried: 600, lastTickUse: 300))
    }

    func testUseWhileTheOtherConditionsDontHoldStartsTheCountAgain() {
        let away = EyesTracker.tick(used(5), use: minutes(30), now: at(10, 12, 30), counts: false)
        XCTAssertEqual(away.effect, .none)
        XCTAssertNil(away.state.dueAt)
        XCTAssertEqual(away.state.carried + away.state.lastTickUse, 0)
        let back = EyesTracker.tick(away.state, use: minutes(35), now: at(10, 12, 35))
        XCTAssertEqual(back.state.carried + back.state.lastTickUse, minutes(5))
    }

    func testRepeatedTickIsIgnored() {
        let state = used(2)
        let next = EyesTracker.tick(state, use: minutes(10), now: at(10, 12, 20))
        XCTAssertEqual(next.effect, .none)
        XCTAssertEqual(next.state, state)
    }

    func testBreak() {
        let due = used(6)
        let started = EyesTracker.startBreak(due, now: at(10, 12, 31))
        XCTAssertEqual(started.effect, .none)
        XCTAssertEqual(started.state.breakEndsAt, at(10, 12, 31, 30))
        XCTAssertEqual(EyesTracker.checkBreak(started.state, now: at(10, 12, 31, 10)).effect, .none)
        XCTAssertEqual(EyesTracker.checkBreak(started.state, now: at(10, 12, 31, 30)).effect, .clear)
    }

    func testStartBreakClearsAtOnceAfterFiveMinutes() {
        let due = used(6)
        let facts = Facts(eyes: due)
        XCTAssertEqual(EyesTracker.startBreak(due, now: at(10, 12, 35)).effect, .clear)
        XCTAssertEqual(evaluate("eyes", facts, at(10, 12, 34)).status, .blocking)
        XCTAssertEqual(evaluate("eyes", facts, at(10, 12, 35)).status, .clear)
    }

    func testVisitStartsByItselfAfterTheWait() {
        let visit = tap(on: nil, now: at(10, 12))
        XCTAssertFalse(VisitTracker.isInProgress(visit, now: at(10, 12, 0, 14)))
        XCTAssertTrue(VisitTracker.isInProgress(visit, now: at(10, 12, 0, 15)))
        XCTAssertTrue(VisitTracker.isInProgress(visit, now: at(10, 12, 5, 14)))
        XCTAssertFalse(VisitTracker.isInProgress(visit, now: at(10, 12, 5, 15)))
        XCTAssertEqual(VisitTracker.nextChange(visit, now: at(10, 12)), at(10, 12, 0, 15))
        XCTAssertEqual(VisitTracker.nextChange(visit, now: at(10, 12, 0, 15)), at(10, 12, 5, 15))
        XCTAssertNil(VisitTracker.nextChange(visit, now: at(10, 12, 5, 15)))
    }

    func testTappingAgainKeepsTheWaitAndTheVisit() {
        let visit = tap(on: nil, now: at(10, 12))
        XCTAssertEqual(tap(on: visit, now: at(10, 12, 0, 10)), visit)
        XCTAssertEqual(tap(on: visit, now: at(10, 12, 4)), visit)
        XCTAssertEqual(tap(on: visit, now: at(10, 12, 6)).waitEndsAt, at(10, 12, 6, 15))
    }

    func testWaitSavedByAnOlderVersionStartsAgain() {
        let old = Visit(waitEndsAt: at(10, 12))
        XCTAssertFalse(VisitTracker.isInProgress(old, now: at(10, 12, 1)))
        XCTAssertEqual(tap(on: old, now: at(10, 12, 1)).waitEndsAt, at(10, 12, 1, 15))
    }

    private func tap(on visit: Visit?, now: Date) -> Visit {
        VisitTracker.tap(on: visit, now: now, wait: 15, length: minutes(5))
    }
}
