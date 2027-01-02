import Foundation

public typealias RuleID = String
public typealias ListID = String
public typealias PlaceID = String

public enum Coverage: String, Codable, Hashable, Sendable {
    /// Blocks all apps apart from the ones in the rule's lists.
    case everythingExcept
    /// Blocks only the apps in the rule's lists.
    case only
}

/// A way past a shield while the conditions still hold.
public enum Opening: Codable, Hashable, Sendable {
    case none
    /// Waiting on the shield opens that one app for a while.
    case visit(wait: TimeInterval, length: TimeInterval)
}

/// Blocks while all of its conditions are true. For "or", make a second rule.
public struct Rule: Codable, Identifiable, Hashable, Sendable {
    public var id: RuleID
    public var name: String
    /// An SF Symbol.
    public var symbol: String
    public var coverage: Coverage
    public var lists: [ListID]
    /// None means always.
    public var clauses: [Clause]
    public var opening: Opening

    public init(
        id: RuleID,
        name: String,
        symbol: String,
        coverage: Coverage,
        lists: [ListID],
        clauses: [Clause],
        opening: Opening = .none
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.coverage = coverage
        self.lists = lists
        self.clauses = clauses
        self.opening = opening
    }

    public var useLimit: UseLimit? {
        for clause in clauses {
            if case let .used(limit) = clause.condition {
                return limit
            }
        }
        return nil
    }

    public var usesHealth: Bool {
        clauses.contains { clause in
            switch clause.condition {
            case .health, .awake: return true
            default: return false
            }
        }
    }

    /// Waiting can't open anything while a break is due. Nor can it when everything is blocked, because
    /// iOS then reports the whole category an app is in, and never says which app was tapped.
    public var isVisitable: Bool { canBeVisitable && opening != .none }

    public var canBeVisitable: Bool { useLimit == nil && coverage == .only }

    /// Which rule a shield shows when several block the same app: the hardest to get past first.
    public var difficulty: Int {
        if useLimit != nil { return 2 }
        if isVisitable { return 3 }
        return usesHealth ? 1 : 0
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
    /// When a clear rule will start blocking if nothing else changes.
    public let startsAt: Date?
    /// What to do about `needsSetup`.
    public let missingSetup: String?

    /// Whether everything apart from the use limit holds, which is when use counts towards it.
    public var countsUse: Bool {
        guard status == .blocking || status == .clear else {
            return false
        }
        return conditions.allSatisfy { result in
            if case .used = result.condition {
                return true
            }
            return result.check != .notMet
        }
    }
}

/// The values live in `RuleSettings.current`, in Rules.swift.
public struct RuleSettings: Sendable {
    public var bedtime: DateComponents
    public var assumedWake: DateComponents
    public var healthWindowFloor: DateComponents
    public var minimumSleep: TimeInterval
    public var sleepGap: TimeInterval
    /// This and `breakLength` come from the rule that has a use limit, if there is one.
    public var useBeforeBreak: TimeInterval
    public var breakLength: TimeInterval
    public var tick: TimeInterval
    public var naturalRest: TimeInterval
    public var pauseLength: TimeInterval
}
