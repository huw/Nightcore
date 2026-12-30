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
        isAtNightPlace: true,
        isAtFocusPlace: false,
        nightPlaceCount: 1,
        focusPlaceCount: 1,
        rulesWithSelection: Set(RuleID.allCases)
    )
}

func evaluate(_ id: RuleID, _ facts: Facts, _ now: Date) -> RuleResult {
    let rule = nightcoreRules.first { $0.id == id }!
    return Evaluator.evaluate(rule, facts: facts, now: now, calendar: london)
}
