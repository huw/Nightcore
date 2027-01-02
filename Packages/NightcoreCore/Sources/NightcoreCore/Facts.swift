import Foundation

public struct PlaceFact: Codable, Identifiable, Hashable, Sendable {
    public var id: PlaceID
    public var name: String
    /// Nil means not known yet.
    public var isInside: Bool?

    public init(id: PlaceID, name: String, isInside: Bool? = nil) {
        self.id = id
        self.name = name
        self.isInside = isInside
    }
}

/// Everything the rules remember. Rules themselves hold no state.
public struct Facts: Codable, Hashable, Sendable {
    public var recordedWaking: Date?
    /// Time since the health window started. Nil means never read.
    public var daylight: TimeInterval?
    public var workout: TimeInterval?
    public var meditation: TimeInterval?
    /// When the three totals above were read.
    public var healthReadAt: Date?
    /// The saved places, without where they are.
    public var places: [PlaceFact]
    public var placeReadAt: Date?
    /// Whether a Focus with Nightcore's filter is on. False until iOS first says so.
    public var isFocusModeOn: Bool
    public var eyes: EyesState
    /// Keyed by a stable string for an app or website token.
    public var visits: [String: Visit]
    public var pausedUntil: [RuleID: Date]

    public init(
        recordedWaking: Date? = nil,
        daylight: TimeInterval? = nil,
        workout: TimeInterval? = nil,
        meditation: TimeInterval? = nil,
        healthReadAt: Date? = nil,
        places: [PlaceFact] = [],
        placeReadAt: Date? = nil,
        isFocusModeOn: Bool = false,
        eyes: EyesState = EyesState(),
        visits: [String: Visit] = [:],
        pausedUntil: [RuleID: Date] = [:]
    ) {
        self.recordedWaking = recordedWaking
        self.daylight = daylight
        self.workout = workout
        self.meditation = meditation
        self.healthReadAt = healthReadAt
        self.places = places
        self.placeReadAt = placeReadAt
        self.isFocusModeOn = isFocusModeOn
        self.eyes = eyes
        self.visits = visits
        self.pausedUntil = pausedUntil
    }

    public func total(_ measure: Measure) -> TimeInterval? {
        switch measure {
        case .daylight: return daylight
        case .workout: return workout
        case .meditation: return meditation
        }
    }

    /// Inside any of them counts. Away needs every one to say so. Nil means not known yet.
    public func isAtAny(_ ids: Set<PlaceID>) -> Bool? {
        let answers = places.filter { ids.contains($0.id) }.map(\.isInside)
        if answers.contains(true) {
            return true
        }
        return !answers.isEmpty && answers.allSatisfy { $0 == false } ? false : nil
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
            places: try values.decodeIfPresent([PlaceFact].self, forKey: .places) ?? [],
            placeReadAt: try values.decodeIfPresent(Date.self, forKey: .placeReadAt),
            isFocusModeOn: try values.decodeIfPresent(Bool.self, forKey: .isFocusModeOn) ?? false,
            eyes: try values.decodeIfPresent(EyesState.self, forKey: .eyes) ?? EyesState(),
            visits: try values.decodeIfPresent([String: Visit].self, forKey: .visits) ?? [:],
            pausedUntil: try values.decodeIfPresent([RuleID: Date].self, forKey: .pausedUntil) ?? [:]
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
