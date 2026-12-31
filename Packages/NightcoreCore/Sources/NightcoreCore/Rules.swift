import Foundation

/// The seven rules. This is the file to edit.
///
/// An app is shielded if any rule covering it is blocking. A rule blocks while all of its
/// conditions are true. For "or", write a second rule.
public let nightcoreRules: [Rule] = [
    Rule(
        id: .eyes,
        name: "Eyes",
        coverage: .everythingExcept,
        conditions: [
            // The use counter reads the same setting, so change the number below, not here.
            .usedSinceRest(atLeast: RuleSettings.current.useBeforeBreak),
        ]
    ),
    Rule(
        id: .night,
        name: "Night",
        coverage: .everythingExcept,
        conditions: [
            .night,
            .atPlace(.night),
        ]
    ),
    Rule(
        id: .morning,
        name: "Morning",
        coverage: .only,
        conditions: [
            .awake(lessThan: 60 * 60),
            .daylight(lessThan: 20 * 60),
        ]
    ),
    Rule(
        id: .earnFeeds,
        name: "Earn the feeds",
        coverage: .only,
        conditions: [
            .workout(lessThan: 30 * 60),
            .meditation(lessThan: 10 * 60),
        ]
    ),
    Rule(
        id: .focus,
        name: "Focus",
        coverage: .only,
        conditions: [
            .atPlace(.focus),
        ]
    ),
    Rule(
        id: .focusMode,
        name: "Focus mode",
        coverage: .only,
        conditions: [
            .focusMode,
        ]
    ),
    Rule(
        id: .slowFeeds,
        name: "Slow the feeds",
        coverage: .only,
        conditions: [
            .noVisitInProgress,
        ]
    ),
]

extension RuleSettings {
    /// Every other number in the app. Durations are in seconds.
    public static let current = RuleSettings(
        // Times of day
        bedtime: DateComponents(hour: 22, minute: 30),
        assumedWake: DateComponents(hour: 9, minute: 0), // when there is no sleep data
        healthWindowFloor: DateComponents(hour: 4, minute: 0), // earlier wake-ups don't count

        // Sleep
        minimumSleep: 3 * 60 * 60, // anything shorter is a nap
        sleepGap: 60 * 60, // being up for less than this doesn't end a sleep

        // Eyes
        useBeforeBreak: 30 * 60,
        tick: 5 * 60,
        breakLength: 30,
        naturalRest: 5 * 60,

        // Visits
        waitBeforeVisit: 15,
        visitLength: 5 * 60,

        // Turning a rule off
        pauseLength: 60 * 60
    )
}
