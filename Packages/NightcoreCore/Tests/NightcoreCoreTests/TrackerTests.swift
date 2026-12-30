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

    func testEarlyTickIsRejected() {
        let next = EyesTracker.tick(used(2), use: minutes(30), now: at(10, 12, 11))
        XCTAssertEqual(next.effect, .restart(remaining: minutes(20)))
        XCTAssertNil(next.state.dueAt)
        XCTAssertEqual(next.state.carried, minutes(10))
        // The count carries on after the restart.
        let later = EyesTracker.tick(next.state, use: minutes(5), now: at(10, 12, 16))
        XCTAssertEqual(later.effect, .none)
        XCTAssertEqual(later.state.carried + later.state.lastTickUse, minutes(15))
    }

    func testNaturalRestResetsTheCount() {
        let next = EyesTracker.tick(used(4), use: minutes(25), now: at(10, 12, 40))
        XCTAssertEqual(next.effect, .restart(remaining: minutes(25)))
        XCTAssertEqual(next.state.carried, minutes(5))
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
        let facts = Facts(eyes: due, rulesWithSelection: [.eyes])
        XCTAssertEqual(EyesTracker.startBreak(due, now: at(10, 12, 35)).effect, .clear)
        XCTAssertEqual(evaluate(.eyes, facts, at(10, 12, 34)).status, .blocking)
        XCTAssertEqual(evaluate(.eyes, facts, at(10, 12, 35)).status, .clear)
    }

    func testVisitStartsByItselfAfterTheWait() {
        let visit = VisitTracker.tap(on: nil, now: at(10, 12))
        XCTAssertFalse(VisitTracker.isInProgress(visit, now: at(10, 12, 0, 14)))
        XCTAssertTrue(VisitTracker.isInProgress(visit, now: at(10, 12, 0, 15)))
        XCTAssertTrue(VisitTracker.isInProgress(visit, now: at(10, 12, 5, 14)))
        XCTAssertFalse(VisitTracker.isInProgress(visit, now: at(10, 12, 5, 15)))
        XCTAssertEqual(VisitTracker.nextChange(visit, now: at(10, 12)), at(10, 12, 0, 15))
        XCTAssertEqual(VisitTracker.nextChange(visit, now: at(10, 12, 0, 15)), at(10, 12, 5, 15))
        XCTAssertNil(VisitTracker.nextChange(visit, now: at(10, 12, 5, 15)))
    }

    func testTappingAgainKeepsTheWaitAndTheVisit() {
        let visit = VisitTracker.tap(on: nil, now: at(10, 12))
        XCTAssertEqual(VisitTracker.tap(on: visit, now: at(10, 12, 0, 10)), visit)
        XCTAssertEqual(VisitTracker.tap(on: visit, now: at(10, 12, 4)), visit)
        XCTAssertEqual(VisitTracker.tap(on: visit, now: at(10, 12, 6)).waitEndsAt, at(10, 12, 6, 15))
    }

    func testWaitSavedByAnOlderVersionStartsAgain() {
        let old = Visit(waitEndsAt: at(10, 12))
        XCTAssertFalse(VisitTracker.isInProgress(old, now: at(10, 12, 1)))
        XCTAssertEqual(VisitTracker.tap(on: old, now: at(10, 12, 1)).waitEndsAt, at(10, 12, 1, 15))
    }
}
