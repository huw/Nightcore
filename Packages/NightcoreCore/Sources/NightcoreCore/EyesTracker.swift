import Foundation

/// Transitions on `EyesState`. Each returns the new state and what the caller should do.
///
/// iOS reports use as thresholds since monitoring started (`countingSince`), and has no
/// "screen went off" event, so rests are inferred from gaps.
public enum EyesTracker {
    public enum Effect: Hashable, Sendable {
        case none
        /// Restart usage monitoring from now. `remaining` is the use left before a break.
        case restart(remaining: TimeInterval)
        /// A break is due.
        case shield
        /// The break is over. Lift the shield and restart monitoring with the full amount.
        case clear
    }

    public typealias Transition = (state: EyesState, effect: Effect)

    /// Allowance for a tick or a timer arriving slightly before its time.
    private static let tickTolerance: TimeInterval = 30
    private static let timerTolerance: TimeInterval = 1

    /// Call whenever usage monitoring is (re)started. Use counted so far is kept, unless
    /// there has been a long enough silence since the last tick to have been a rest.
    public static func start(_ state: EyesState, now: Date, settings: RuleSettings = .current) -> Transition {
        if state.dueAt != nil {
            return isRested(state, now: now, settings: settings) ? cleared(now: now) : (state, .shield)
        }
        var counted = state.carried + state.lastTickUse
        // Without another tick, less than one tick of use can have happened since the last.
        if let last = state.lastTickAt, now.timeIntervalSince(last) >= settings.tick + settings.naturalRest {
            counted = 0
        }
        return restarted(carrying: counted, now: now, settings: settings)
    }

    /// `use` is the threshold iOS reports as reached, measured from `countingSince`.
    public static func tick(
        _ state: EyesState,
        use: TimeInterval,
        now: Date,
        settings: RuleSettings = .current
    ) -> Transition {
        if state.dueAt != nil {
            return isRested(state, now: now, settings: settings) ? cleared(now: now) : (state, .none)
        }
        guard let since = state.countingSince else {
            return restarted(carrying: state.carried, now: now, settings: settings)
        }
        // iOS sometimes reports a threshold long before that much use can have happened.
        if now.timeIntervalSince(since) < use - tickTolerance {
            return restarted(carrying: state.carried + state.lastTickUse, now: now, settings: settings)
        }
        // A repeat of a tick already counted.
        if use <= state.lastTickUse {
            return (state, .none)
        }

        let useBetween = use - state.lastTickUse
        let gap = now.timeIntervalSince(state.lastTickAt ?? since)
        let rested = gap - useBetween >= settings.naturalRest
        let total = rested ? useBetween : state.carried + use

        if total >= settings.useBeforeBreak {
            var next = state
            next.carried = rested ? 0 : state.carried
            next.lastTickUse = rested ? useBetween : use
            next.lastTickAt = now
            next.dueAt = now
            return (next, .shield)
        }
        if rested {
            return restarted(carrying: useBetween, now: now, settings: settings)
        }
        var next = state
        next.lastTickUse = use
        next.lastTickAt = now
        return (next, .none)
    }

    /// The shield's "Start break" button. Clears at once if the break has already happened.
    public static func startBreak(_ state: EyesState, now: Date, settings: RuleSettings = .current) -> Transition {
        guard state.dueAt != nil else {
            return (state, .none)
        }
        if isRested(state, now: now, settings: settings) {
            return cleared(now: now)
        }
        var next = state
        if next.breakEndsAt == nil {
            next.breakEndsAt = now.addingTimeInterval(settings.breakLength)
        }
        return (next, .none)
    }

    /// Call when a break may have finished.
    public static func checkBreak(_ state: EyesState, now: Date, settings: RuleSettings = .current) -> Transition {
        if let end = state.breakEndsAt, now >= end.addingTimeInterval(-timerTolerance) {
            return cleared(now: now)
        }
        return naturalRestCheck(state, now: now, settings: settings)
    }

    /// Everything has been blocked since `dueAt`, so enough time passing is a break.
    public static func naturalRestCheck(
        _ state: EyesState,
        now: Date,
        settings: RuleSettings = .current
    ) -> Transition {
        isRested(state, now: now, settings: settings) ? cleared(now: now) : (state, .none)
    }

    static func isRested(_ state: EyesState, now: Date, settings: RuleSettings) -> Bool {
        guard let due = state.dueAt else {
            return false
        }
        if let end = state.breakEndsAt, now >= end.addingTimeInterval(-timerTolerance) {
            return true
        }
        return now.timeIntervalSince(due) >= settings.naturalRest - timerTolerance
    }

    private static func cleared(now: Date) -> Transition {
        (EyesState(countingSince: now), .clear)
    }

    private static func restarted(carrying: TimeInterval, now: Date, settings: RuleSettings) -> Transition {
        var next = EyesState(countingSince: now, carried: carrying)
        if carrying >= settings.useBeforeBreak {
            next.dueAt = now
            return (next, .shield)
        }
        return (next, .restart(remaining: settings.useBeforeBreak - carrying))
    }
}
