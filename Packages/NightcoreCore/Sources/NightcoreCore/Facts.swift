import Foundation

/// Everything the rules remember. Rules themselves hold no state.
public struct Facts: Codable, Hashable, Sendable {
    public var recordedWaking: Date?
    /// Time since the health window started. Nil means never read.
    public var daylight: TimeInterval?
    public var workout: TimeInterval?
    public var meditation: TimeInterval?
    /// When the three totals above were read.
    public var healthReadAt: Date?
    public var isAtSavedPlace: Bool?
    public var placeReadAt: Date?
    public var savedPlaceCount: Int
    public var eyes: EyesState
    /// Keyed by a stable string for an app or website token.
    public var visits: [String: Visit]
    public var pausedUntil: [RuleID: Date]
    public var rulesWithSelection: Set<RuleID>

    public init(
        recordedWaking: Date? = nil,
        daylight: TimeInterval? = nil,
        workout: TimeInterval? = nil,
        meditation: TimeInterval? = nil,
        healthReadAt: Date? = nil,
        isAtSavedPlace: Bool? = nil,
        placeReadAt: Date? = nil,
        savedPlaceCount: Int = 0,
        eyes: EyesState = EyesState(),
        visits: [String: Visit] = [:],
        pausedUntil: [RuleID: Date] = [:],
        rulesWithSelection: Set<RuleID> = []
    ) {
        self.recordedWaking = recordedWaking
        self.daylight = daylight
        self.workout = workout
        self.meditation = meditation
        self.healthReadAt = healthReadAt
        self.isAtSavedPlace = isAtSavedPlace
        self.placeReadAt = placeReadAt
        self.savedPlaceCount = savedPlaceCount
        self.eyes = eyes
        self.visits = visits
        self.pausedUntil = pausedUntil
        self.rulesWithSelection = rulesWithSelection
    }

    /// Missing keys take their defaults, so that adding a fact doesn't discard the saved ones.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            recordedWaking: try values.decodeIfPresent(Date.self, forKey: .recordedWaking),
            daylight: try values.decodeIfPresent(TimeInterval.self, forKey: .daylight),
            workout: try values.decodeIfPresent(TimeInterval.self, forKey: .workout),
            meditation: try values.decodeIfPresent(TimeInterval.self, forKey: .meditation),
            healthReadAt: try values.decodeIfPresent(Date.self, forKey: .healthReadAt),
            isAtSavedPlace: try values.decodeIfPresent(Bool.self, forKey: .isAtSavedPlace),
            placeReadAt: try values.decodeIfPresent(Date.self, forKey: .placeReadAt),
            savedPlaceCount: try values.decodeIfPresent(Int.self, forKey: .savedPlaceCount) ?? 0,
            eyes: try values.decodeIfPresent(EyesState.self, forKey: .eyes) ?? EyesState(),
            visits: try values.decodeIfPresent([String: Visit].self, forKey: .visits) ?? [:],
            pausedUntil: try values.decodeIfPresent([RuleID: Date].self, forKey: .pausedUntil) ?? [:],
            rulesWithSelection: try values.decodeIfPresent(Set<RuleID>.self, forKey: .rulesWithSelection) ?? []
        )
    }
}

public struct EyesState: Codable, Hashable, Sendable {
    /// When the current run of usage ticks started being counted.
    public var countingSince: Date?
    /// Use counted before `countingSince`.
    public var carried: TimeInterval
    public var lastTickAt: Date?
    /// Use reported by the last believable tick, measured from `countingSince`.
    public var lastTickUse: TimeInterval
    /// When a break became due, which is when the shield went up.
    public var dueAt: Date?
    public var breakEndsAt: Date?

    public init(
        countingSince: Date? = nil,
        carried: TimeInterval = 0,
        lastTickAt: Date? = nil,
        lastTickUse: TimeInterval = 0,
        dueAt: Date? = nil,
        breakEndsAt: Date? = nil
    ) {
        self.countingSince = countingSince
        self.carried = carried
        self.lastTickAt = lastTickAt
        self.lastTickUse = lastTickUse
        self.dueAt = dueAt
        self.breakEndsAt = breakEndsAt
    }
}

public struct Visit: Codable, Hashable, Sendable {
    public var waitEndsAt: Date
    /// Nil while still waiting.
    public var endsAt: Date?

    public init(waitEndsAt: Date, endsAt: Date? = nil) {
        self.waitEndsAt = waitEndsAt
        self.endsAt = endsAt
    }
}
