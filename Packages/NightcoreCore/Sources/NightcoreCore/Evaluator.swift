import Foundation

public enum Evaluator {
    public static func evaluate(_ rule: Rule, facts: Facts, now: Date, calendar: Calendar) -> RuleResult {
        let context = Context(
            facts: facts,
            now: now,
            calendar: calendar,
            clock: WakingClock(recordedWaking: facts.recordedWaking, now: now, calendar: calendar)
        )
        let evaluated = rule.conditions.map { context.evaluate($0) }
        let results = evaluated.map { $0.result }

        if let until = facts.pausedUntil[rule.id], until > now {
            return RuleResult(rule: rule, status: .paused(until: until), conditions: results, nextChange: until)
        }
        if needsSetup(rule, facts: facts) {
            return RuleResult(rule: rule, status: .needsSetup, conditions: results, nextChange: nil)
        }
        let isBlocking = results.allSatisfy { $0.check != .notMet }
        return RuleResult(
            rule: rule,
            status: isBlocking ? .blocking : .clear,
            conditions: results,
            nextChange: evaluated.flatMap { $0.changes }.filter { $0 > now }.min()
        )
    }

    private static func needsSetup(_ rule: Rule, facts: Facts) -> Bool {
        // An unconfirmed allowlist is empty, and would shield nearly everything.
        if !facts.rulesWithSelection.contains(rule.id) {
            return true
        }
        return rule.conditions.contains { condition in
            guard case let .atPlace(kind) = condition else {
                return false
            }
            return facts.placeCount(kind) == 0
        }
    }
}

private struct Context {
    let facts: Facts
    let now: Date
    let calendar: Calendar
    let clock: WakingClock
    var settings: RuleSettings { .current }

    typealias Evaluated = (result: ConditionResult, changes: [Date])

    func evaluate(_ condition: Condition) -> Evaluated {
        switch condition {
        case let .usedSinceRest(limit):
            return eyes(condition, limit: limit)
        case .night:
            return night(condition)
        case let .atPlace(kind):
            return place(condition, kind: kind)
        case let .awake(limit):
            return awake(condition, limit: limit)
        case let .daylight(limit):
            return health(condition, name: "daylight", total: facts.daylight, limit: limit)
        case let .workout(limit):
            return health(condition, name: "workout", total: facts.workout, limit: limit)
        case let .meditation(limit):
            return health(condition, name: "meditation", total: facts.meditation, limit: limit)
        case .noVisitInProgress:
            // Visits are per app, so the shield layer takes out the apps being visited.
            let wait = NightcoreFormat.duration(settings.waitBeforeVisit)
            let visit = NightcoreFormat.duration(settings.visitLength)
            return answer(condition, .met, "Wait \(wait) before each \(visit) visit")
        case .focusMode:
            return facts.isFocusModeOn
                ? answer(condition, .met, "A Focus with Nightcore's filter is on")
                : answer(condition, .notMet, "No Focus with Nightcore's filter is on")
        }
    }

    private func answer(
        _ condition: Condition,
        _ check: Check,
        _ text: String,
        progress: ConditionProgress? = nil,
        changes: [Date] = []
    ) -> Evaluated {
        (ConditionResult(condition: condition, check: check, explanation: text, progress: progress), changes)
    }

    private func eyes(_ condition: Condition, limit: TimeInterval) -> Evaluated {
        let state = facts.eyes
        if EyesTracker.isRested(state, now: now, settings: settings) {
            return answer(condition, .notMet, "You have had your break")
        }
        if let due = state.dueAt {
            let end = state.breakEndsAt ?? due.addingTimeInterval(settings.naturalRest)
            let used = NightcoreFormat.duration(limit)
            return answer(condition, .met, "\(used) of use since your last break", changes: [end])
        }
        let used = state.carried + state.lastTickUse
        let text = "Used \(NightcoreFormat.duration(used)) of \(NightcoreFormat.duration(limit)) since your last break"
        let progress = ConditionProgress(name: "Used", value: used, limit: limit)
        return answer(condition, used >= limit ? .met : .notMet, text, progress: progress)
    }

    private func night(_ condition: Condition) -> Evaluated {
        if clock.isNight {
            let end = clock.nightEnds(for: now)
            let text = "Night until you wake, or \(NightcoreFormat.time(end, calendar: calendar))"
            return answer(condition, .met, text, changes: [end])
        }
        let start = calendar.next(settings.bedtime, after: now)
        let text = "Night starts at \(NightcoreFormat.time(start, calendar: calendar))"
        return answer(condition, .notMet, text, changes: [start])
    }

    private func place(_ condition: Condition, kind: PlaceKind) -> Evaluated {
        guard let isThere = facts.isAtPlace(kind) else {
            return answer(condition, .unknown, "Location not known yet")
        }
        let text = isThere ? "At a \(kind.rawValue) place" : "Away from your \(kind.rawValue) places"
        return answer(condition, isThere ? .met : .notMet, text)
    }

    private func awake(_ condition: Condition, limit: TimeInterval) -> Evaluated {
        let awakeFor = now.timeIntervalSince(clock.wakeTime)
        let isMet = awakeFor < limit
        let joiner = isMet ? "of" : "past the first"
        let text = "Awake for \(NightcoreFormat.duration(awakeFor)) \(joiner) \(NightcoreFormat.duration(limit))"
        let changes = [clock.wakeTime.addingTimeInterval(limit), clock.nightEnds(for: now)]
        let progress = ConditionProgress(name: "Awake", value: awakeFor, limit: limit)
        return answer(condition, isMet ? .met : .notMet, text, progress: progress, changes: changes)
    }

    private func health(_ condition: Condition, name: String, total: TimeInterval?, limit: TimeInterval) -> Evaluated {
        let changes = [clock.nightEnds(for: now)]
        guard let total, let readAt = facts.healthReadAt else {
            return answer(condition, .unknown, "No \(name) data yet", changes: changes)
        }
        // A total read for an earlier window may include yesterday's.
        let windowWhenRead = WakingClock(recordedWaking: facts.recordedWaking, now: readAt, calendar: calendar)
        guard windowWhenRead.healthWindowStart == clock.healthWindowStart else {
            return answer(condition, .unknown, "No \(name) data since waking", changes: changes)
        }
        let label = name.prefix(1).uppercased() + name.dropFirst()
        let text = "\(label) \(NightcoreFormat.duration(total)) of \(NightcoreFormat.duration(limit)) since waking"
        let progress = ConditionProgress(name: label, value: total, limit: limit)
        return answer(condition, total < limit ? .met : .notMet, text, progress: progress, changes: changes)
    }
}
