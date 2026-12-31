import Foundation

/// What a saved place is for.
public enum PlaceKind: String, Codable, CaseIterable, Sendable {
    /// Somewhere to sleep, such as home.
    case night
    /// Somewhere to concentrate, such as a library.
    case focus
}

public enum Condition: Hashable, Sendable {
    case usedSinceRest(atLeast: TimeInterval)
    case night
    case atPlace(PlaceKind)
    case awake(lessThan: TimeInterval)
    case daylight(lessThan: TimeInterval)
    case workout(lessThan: TimeInterval)
    case meditation(lessThan: TimeInterval)
    case noVisitInProgress
    /// A Focus that has Nightcore's filter is on, such as Work or Do Not Disturb.
    case focusMode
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
    public let condition: Condition
    public let check: Check
    public let explanation: String
    /// Nil if there is nothing to count, or no reading yet.
    public let progress: ConditionProgress?

    public init(
        condition: Condition,
        check: Check,
        explanation: String,
        progress: ConditionProgress? = nil
    ) {
        self.condition = condition
        self.check = check
        self.explanation = explanation
        self.progress = progress
    }
}
