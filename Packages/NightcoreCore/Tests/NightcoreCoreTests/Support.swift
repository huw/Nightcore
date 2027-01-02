import Foundation
import NightcoreCore
import XCTest

let london: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/London")!
    return calendar
}()

/// A time in March 2026. The clocks go forward in London on the 29th.
func at(_ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
    london.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute, second: second))!
}

func minutes(_ count: Double) -> TimeInterval {
    count * 60
}

/// Everything set up, at home, away from the library, with health data read as zero at `readAt`.
func setUpFacts(readAt: Date) -> Facts {
    Facts(
        daylight: 0,
        workout: 0,
        meditation: 0,
        healthReadAt: readAt,
        places: [
            PlaceFact(id: "home", name: "Home", isInside: true),
            PlaceFact(id: "library", name: "Library", isInside: false),
        ]
    )
}

extension Facts {
    mutating func set(_ place: PlaceID, isInside: Bool?) {
        places[places.firstIndex { $0.id == place }!].isInside = isInside
    }
}

/// The rules Nightcore starts with, with something in every list.
let standardSetup: Setup = {
    var setup = Setup.standard(nightPlaces: ["home"], focusPlaces: ["library"])
    for index in setup.lists.indices {
        setup.lists[index].count = 1
    }
    return setup
}()

func evaluate(_ id: RuleID, _ facts: Facts, _ now: Date, setup: Setup = standardSetup) -> RuleResult {
    Evaluator.evaluate(setup.rule(id)!, setup: setup, facts: facts, now: now, calendar: london)
}

/// A rule on its own, with these conditions.
func evaluate(_ clauses: [Clause], _ facts: Facts, _ now: Date) -> RuleResult {
    let rule = Rule(id: "test", name: "Test", symbol: "star", coverage: .only, lists: ["earnFeeds"], clauses: clauses)
    var setup = standardSetup
    setup.rules = [rule]
    return evaluate("test", facts, now, setup: setup)
}
