import Foundation

/// Something that is counted from when you wake.
public enum Measure: String, Codable, CaseIterable, Hashable, Sendable {
    case daylight, workout, meditation
}

/// Use since the last rest. Nightcore has one use counter, so only one rule can have this.
public struct UseLimit: Codable, Hashable, Sendable {
    public var limit: TimeInterval
    public var breakLength: TimeInterval
    /// The apps whose use counts. Nil, or an empty list, counts everything.
    public var counting: ListID?

    public init(limit: TimeInterval, breakLength: TimeInterval, counting: ListID?) {
        self.limit = limit
        self.breakLength = breakLength
        self.counting = counting
    }
}

/// Hours of the day, on some days of the week.
public struct Hours: Codable, Hashable, Sendable {
    public static let everyDay = Set(1...7)
    public static let weekdays = Set(2...6)

    /// Minutes after midnight.
    public var start: Int
    /// At or before `start` means the next day.
    public var end: Int
    /// The days it starts on. 1 is Sunday, as in `Calendar`.
    public var days: Set<Int>

    public init(start: Int, end: Int, days: Set<Int> = everyDay) {
        self.start = start
        self.end = end
        self.days = days
    }
}

public enum Condition: Codable, Hashable, Sendable {
    case used(UseLimit)
    /// From bedtime until waking.
    case night
    case hours(Hours)
    /// At any one of these places.
    case atPlace(Set<PlaceID>)
    case awake(lessThan: TimeInterval)
    case health(Measure, lessThan: TimeInterval)
    /// A Focus that has Nightcore's filter is on, such as Work or Do Not Disturb.
    case focusMode
}

/// A condition, or its opposite.
public struct Clause: Codable, Hashable, Sendable {
    public var condition: Condition
    public var isNegated: Bool

    public init(_ condition: Condition, isNegated: Bool = false) {
        self.condition = condition
        self.isNegated = isNegated
    }

    public static func not(_ condition: Condition) -> Clause {
        Clause(condition, isNegated: true)
    }
}

public enum Check: Hashable, Sendable {
    case met
    case notMet
    /// Counts as met, so that a rule fails closed.
    case unknown
}

/// How far along a condition that counts up to a limit is.
public struct ConditionProgress: Hashable, Sendable {
    public let name: String
    public let value: TimeInterval
    public let limit: TimeInterval

    public var fraction: Double { limit > 0 ? min(1, max(0, value / limit)) : 1 }

    public init(name: String, value: TimeInterval, limit: TimeInterval) {
        self.name = name
        self.value = value
        self.limit = limit
    }
}

public struct ConditionResult: Hashable, Sendable {
    public let clause: Clause
    public let check: Check
    /// How things are now, such as "Awake for 42 min of 1 h".
    public let explanation: String
    /// What would change it, to follow "Opens", such as "when you leave Home".
    public let change: String
    /// When the clock alone will change it, if that is certain.
    public let changesAt: Date?
    /// Nil if there is nothing to count, or no reading yet.
    public let progress: ConditionProgress?

    public var condition: Condition { clause.condition }
}
