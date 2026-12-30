import Foundation

public enum Condition: Hashable, Sendable {
    case usedSinceRest(atLeast: TimeInterval)
    case night
    case atSavedPlace
    case awake(lessThan: TimeInterval)
    case daylight(lessThan: TimeInterval)
    case workout(lessThan: TimeInterval)
    case meditation(lessThan: TimeInterval)
    case noVisitInProgress
}

public enum Check: Hashable, Sendable {
    case met
    case notMet
    /// Counts as met, so that a rule fails closed.
    case unknown
}

public struct ConditionResult: Hashable, Sendable {
    public let condition: Condition
    public let check: Check
    public let explanation: String

    public init(condition: Condition, check: Check, explanation: String) {
        self.condition = condition
        self.check = check
        self.explanation = explanation
    }
}
