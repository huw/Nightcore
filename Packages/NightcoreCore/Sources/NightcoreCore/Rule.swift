import Foundation

public enum RuleID: String, Codable, CaseIterable, Sendable {
    case eyes, night, morning, earnFeeds, focus, slowFeeds
}

public enum Coverage: Hashable, Sendable {
    /// Blocks all apps apart from the rule's selection.
    case everythingExcept
    /// Blocks only the rule's selection.
    case only
}

public struct Rule: Identifiable, Hashable, Sendable {
    public let id: RuleID
    public let name: String
    public let coverage: Coverage
    public let conditions: [Condition]

    public init(id: RuleID, name: String, coverage: Coverage, conditions: [Condition]) {
        self.id = id
        self.name = name
        self.coverage = coverage
        self.conditions = conditions
    }
}

public enum RuleStatus: Hashable, Sendable {
    case blocking
    case clear
    case paused(until: Date)
    case needsSetup
}

public struct RuleResult: Hashable, Sendable {
    public let rule: Rule
    public let status: RuleStatus
    public let conditions: [ConditionResult]
    /// The next moment at which time alone could change this result.
    public let nextChange: Date?

    public init(rule: Rule, status: RuleStatus, conditions: [ConditionResult], nextChange: Date?) {
        self.rule = rule
        self.status = status
        self.conditions = conditions
        self.nextChange = nextChange
    }
}

/// The values live in `RuleSettings.current`, in Rules.swift.
public struct RuleSettings: Sendable {
    public var bedtime: DateComponents
    public var assumedWake: DateComponents
    public var healthWindowFloor: DateComponents
    public var minimumSleep: TimeInterval
    public var sleepGap: TimeInterval
    public var useBeforeBreak: TimeInterval
    public var tick: TimeInterval
    public var breakLength: TimeInterval
    public var naturalRest: TimeInterval
    public var waitBeforeVisit: TimeInterval
    public var visitLength: TimeInterval
    /// How long after a wait ends it can still be used to open the app.
    public var waitExpiry: TimeInterval
    public var pauseLength: TimeInterval

    public init(
        bedtime: DateComponents,
        assumedWake: DateComponents,
        healthWindowFloor: DateComponents,
        minimumSleep: TimeInterval,
        sleepGap: TimeInterval,
        useBeforeBreak: TimeInterval,
        tick: TimeInterval,
        breakLength: TimeInterval,
        naturalRest: TimeInterval,
        waitBeforeVisit: TimeInterval,
        visitLength: TimeInterval,
        waitExpiry: TimeInterval,
        pauseLength: TimeInterval
    ) {
        self.bedtime = bedtime
        self.assumedWake = assumedWake
        self.healthWindowFloor = healthWindowFloor
        self.minimumSleep = minimumSleep
        self.sleepGap = sleepGap
        self.useBeforeBreak = useBeforeBreak
        self.tick = tick
        self.breakLength = breakLength
        self.naturalRest = naturalRest
        self.waitBeforeVisit = waitBeforeVisit
        self.visitLength = visitLength
        self.waitExpiry = waitExpiry
        self.pauseLength = pauseLength
    }
}
