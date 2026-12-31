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
    public var isAtNightPlace: Bool?
    public var isAtFocusPlace: Bool?
    public var placeReadAt: Date?
    public var nightPlaceCount: Int
    public var focusPlaceCount: Int
    /// Whether a Focus with Nightcore's filter is on. False until iOS first says so.
    public var isFocusModeOn: Bool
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
        isAtNightPlace: Bool? = nil,
        isAtFocusPlace: Bool? = nil,
        placeReadAt: Date? = nil,
        nightPlaceCount: Int = 0,
        focusPlaceCount: Int = 0,
        isFocusModeOn: Bool = false,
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
        self.isAtNightPlace = isAtNightPlace
        self.isAtFocusPlace = isAtFocusPlace
        self.placeReadAt = placeReadAt
        self.nightPlaceCount = nightPlaceCount
        self.focusPlaceCount = focusPlaceCount
        self.isFocusModeOn = isFocusModeOn
        self.eyes = eyes
        self.visits = visits
        self.pausedUntil = pausedUntil
        self.rulesWithSelection = rulesWithSelection
    }

    private enum CodingKeys: String, CodingKey {
        case recordedWaking, daylight, workout, meditation, healthReadAt
        // The names these had before focus places existed.
        case isAtNightPlace = "isAtSavedPlace"
        case nightPlaceCount = "savedPlaceCount"
        case isAtFocusPlace, focusPlaceCount, placeReadAt
        case isFocusModeOn, eyes, visits, pausedUntil, rulesWithSelection
    }

    public func placeCount(_ kind: PlaceKind) -> Int {
        switch kind {
        case .night: return nightPlaceCount
        case .focus: return focusPlaceCount
        }
    }

    /// Nil means not known yet.
    public func isAtPlace(_ kind: PlaceKind) -> Bool? {
        switch kind {
        case .night: return isAtNightPlace
        case .focus: return isAtFocusPlace
        }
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
            isAtNightPlace: try values.decodeIfPresent(Bool.self, forKey: .isAtNightPlace),
            isAtFocusPlace: try values.decodeIfPresent(Bool.self, forKey: .isAtFocusPlace),
            placeReadAt: try values.decodeIfPresent(Date.self, forKey: .placeReadAt),
            nightPlaceCount: try values.decodeIfPresent(Int.self, forKey: .nightPlaceCount) ?? 0,
            focusPlaceCount: try values.decodeIfPresent(Int.self, forKey: .focusPlaceCount) ?? 0,
            isFocusModeOn: try values.decodeIfPresent(Bool.self, forKey: .isFocusModeOn) ?? false,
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
    /// Negative after a rest, to cancel out use from before it.
    public var carried: TimeInterval
    public var lastTickAt: Date?
    /// Use reported by the last believable tick, measured from `countingSince`.
    public var lastTickUse: TimeInterval
    /// When a break became due, which is when the shield went up.
    public var dueAt: Date?
    public var breakEndsAt: Date?
    /// When to start counting afresh, because iOS's own count can't be used any more.
    public var restartAt: Date?
    /// False reports from iOS in a row. Optional so that older saved states still load.
    public var misfires: Int?

    public init(
        countingSince: Date? = nil,
        carried: TimeInterval = 0,
        lastTickAt: Date? = nil,
        lastTickUse: TimeInterval = 0,
        dueAt: Date? = nil,
        breakEndsAt: Date? = nil,
        restartAt: Date? = nil,
        misfires: Int? = nil
    ) {
        self.countingSince = countingSince
        self.carried = carried
        self.lastTickAt = lastTickAt
        self.lastTickUse = lastTickUse
        self.dueAt = dueAt
        self.breakEndsAt = breakEndsAt
        self.restartAt = restartAt
        self.misfires = misfires
    }
}

public struct Visit: Codable, Hashable, Sendable {
    public var waitEndsAt: Date
    /// Set from the start. Optional only so that visits saved by older versions still load.
    public var endsAt: Date?

    public init(waitEndsAt: Date, endsAt: Date? = nil) {
        self.waitEndsAt = waitEndsAt
        self.endsAt = endsAt
    }
}
