import Foundation

/// Transitions on `EyesState`. Each returns the new state and what the caller should do.
///
/// iOS reports use as thresholds since monitoring started (`countingSince`), and has no
/// "screen went off" event, so rests are inferred from gaps.
public enum EyesTracker {
    public enum Effect: Hashable, Sendable {
        case none
        /// Start usage monitoring from now. `remaining` is the use left before a break.
        case restart(remaining: TimeInterval)
        /// iOS reported use that can't have happened. Start again at `restartAt`, not now:
        /// starting again straight away tends to bring more false reports.
        case retry
        /// A break is due.
        case shield
        /// The break is over. Lift the shield and restart monitoring with the full amount.
        case clear
    }

    public typealias Transition = (state: EyesState, effect: Effect)

    /// The most use one run of monitoring reports. More than a break needs, so that a rest
    /// doesn't mean starting again.
    public static let longestCount: TimeInterval = 60 * 60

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
        return restarted(carrying: counted, misfires: state.misfires, now: now, settings: settings)
    }

    /// `use` is the threshold iOS reports as reached, measured from `countingSince`. It starts the
    /// count again at nothing if `counts` is false, for when the rule's other conditions don't hold.
    public static func tick(
        _ state: EyesState,
        use: TimeInterval,
        now: Date,
        counts: Bool = true,
        settings: RuleSettings = .current
    ) -> Transition {
        if state.dueAt != nil {
            return isRested(state, now: now, settings: settings) ? cleared(now: now) : (state, .none)
        }
        guard let since = state.countingSince, state.restartAt == nil else {
            return (state, .none)
        }
        var next = state
        // iOS sometimes reports every threshold as soon as monitoring starts. Real use can be up
        // to twice the time passed, because apps side by side on an iPad both count.
        if now.timeIntervalSince(since) < use / 2 - tickTolerance {
            let misfires = (state.misfires ?? 0) + 1
            next.misfires = misfires
            next.restartAt = now.addingTimeInterval(60 * pow(2, Double(min(misfires, 4))))
            return (next, .retry)
        }
        // A repeat of a tick already counted.
        if use <= state.lastTickUse {
            return (state, .none)
        }

        let useBetween = use - state.lastTickUse
        let gap = now.timeIntervalSince(state.lastTickAt ?? since)
        if gap - useBetween >= settings.naturalRest {
            next.carried = useBetween - use
        }
        if !counts {
            next.carried = -use
        }
        next.lastTickUse = use
        next.lastTickAt = now
        next.misfires = nil

        if next.carried + use >= settings.useBeforeBreak {
            next.dueAt = now
            return (next, .shield)
        }
        if use >= longestCount {
            next.restartAt = now.addingTimeInterval(60)
        }
        return (next, .none)
    }

    /// Makes a break due if the use so far is already enough, for when the limit has been lowered.
    public static func limitCheck(_ state: EyesState, now: Date, settings: RuleSettings = .current) -> EyesState {
        guard state.dueAt == nil, state.carried + state.lastTickUse >= settings.useBeforeBreak else {
            return state
        }
        var next = state
        if let last = state.lastTickAt, now.timeIntervalSince(last) >= settings.tick + settings.naturalRest {
            // There has been a rest since.
            next.carried = -state.lastTickUse
        } else {
            next.dueAt = now
        }
        return next
    }

    /// Drops a break that is due, because the rule doesn't block any more.
    public static func reset(now: Date) -> EyesState {
        cleared(now: now).state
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

    private static func restarted(
        carrying: TimeInterval,
        misfires: Int?,
        now: Date,
        settings: RuleSettings
    ) -> Transition {
        var next = EyesState(countingSince: now, carried: carrying, misfires: misfires)
        if carrying >= settings.useBeforeBreak {
            next.dueAt = now
            return (next, .shield)
        }
        return (next, .restart(remaining: settings.useBeforeBreak - carrying))
    }
}
