import Foundation

public enum Evaluator {
    public static func evaluate(
        _ rule: Rule,
        setup: Setup,
        facts: Facts,
        now: Date,
        calendar: Calendar
    ) -> RuleResult {
        let context = Context(
            facts: facts,
            now: now,
            calendar: calendar,
            settings: setup.settings,
            clock: WakingClock(recordedWaking: facts.recordedWaking, now: now, calendar: calendar)
        )
        let evaluated = rule.clauses.map { context.evaluate($0) }
        let results = evaluated.map(\.result)

        func result(
            _ status: RuleStatus,
            nextChange: Date? = nil,
            startsAt: Date? = nil,
            missingSetup: String? = nil
        ) -> RuleResult {
            RuleResult(
                rule: rule,
                status: status,
                conditions: results,
                nextChange: nextChange,
                startsAt: startsAt,
                missingSetup: missingSetup
            )
        }

        if let until = facts.pausedUntil[rule.id], until > now {
            return result(.paused(until: until), nextChange: until)
        }
        if let missing = missingSetup(rule, setup: setup, facts: facts) {
            return result(.needsSetup, missingSetup: missing)
        }
        let nextChange = evaluated.flatMap(\.changes).filter { $0 > now }.min()
        let inTheWay = results.filter { $0.check == .notMet }
        if inTheWay.isEmpty {
            return result(.blocking, nextChange: nextChange)
        }
        let startsAt = inTheWay.count == 1 ? inTheWay[0].changesAt : nil
        return result(.clear, nextChange: nextChange, startsAt: startsAt)
    }

    private static func missingSetup(_ rule: Rule, setup: Setup, facts: Facts) -> String? {
        let lists = rule.lists.compactMap { setup.list($0) }
        guard let first = lists.first else {
            return "Choose a list."
        }
        switch rule.coverage {
        case .only:
            if lists.allSatisfy({ ($0.count ?? 0) == 0 }) {
                return "Choose the apps in \(first.name)."
            }
        case .everythingExcept:
            // A list that was never picked is empty, and would leave nearly everything blocked.
            if let unpicked = lists.first(where: { $0.count == nil }) {
                return "Choose the apps in \(unpicked.name)."
            }
            // Whole categories can't be exceptions, so nothing in it would be allowed.
            if let unusable = lists.first(where: { $0.singles == 0 && ($0.count ?? 0) > 0 }) {
                return "Choose single apps in \(unusable.name)."
            }
        }
        let known = Set(facts.places.map(\.id))
        for clause in rule.clauses {
            if case let .atPlace(places) = clause.condition, places.isDisjoint(with: known) {
                return "Choose a place."
            }
        }
        return nil
    }
}

private struct Context {
    let facts: Facts
    let now: Date
    let calendar: Calendar
    let settings: RuleSettings
    let clock: WakingClock

    /// `isTrue` is about the condition itself, before any "not". Nil is unknown.
    struct Reading {
        var isTrue: Bool?
        var explanation: String
        var change: String
        var changesAt: Date?
        var progress: ConditionProgress?
        /// Moments to look again.
        var changes: [Date] = []
    }

    func evaluate(_ clause: Clause) -> (result: ConditionResult, changes: [Date]) {
        let reading = read(clause.condition)
        let check: Check
        switch reading.isTrue {
        case nil: check = .unknown
        case .some(let isTrue): check = isTrue != clause.isNegated ? .met : .notMet
        }
        let result = ConditionResult(
            clause: clause,
            check: check,
            explanation: reading.explanation,
            change: reading.change,
            changesAt: reading.changesAt,
            progress: clause.isNegated ? nil : reading.progress
        )
        return (result, reading.changes)
    }

    private func read(_ condition: Condition) -> Reading {
        switch condition {
        case let .used(limit): return use(limit)
        case .night: return night()
        case let .hours(hours): return self.hours(hours)
        case let .atPlace(places): return place(places)
        case let .awake(limit): return awake(limit: limit)
        case let .health(measure, limit): return health(measure, limit: limit)
        case .focusMode: return focusMode()
        }
    }

    private func use(_ use: UseLimit) -> Reading {
        let state = facts.eyes
        let limit = NightcoreFormat.duration(use.limit)
        let change = "after a \(NightcoreFormat.duration(use.breakLength)) break"
        if EyesTracker.isRested(state, now: now, settings: settings) {
            return Reading(isTrue: false, explanation: "You have had your break", change: change)
        }
        if let due = state.dueAt {
            let end = state.breakEndsAt ?? due.addingTimeInterval(settings.naturalRest)
            let text = "\(limit) of use since your last break"
            return Reading(isTrue: true, explanation: text, change: change, changes: [end])
        }
        let used = max(0, state.carried + state.lastTickUse)
        return Reading(
            isTrue: used >= use.limit,
            explanation: "Used \(NightcoreFormat.duration(used)) of \(limit) since your last break",
            change: change,
            progress: ConditionProgress(name: "Used", value: used, limit: use.limit)
        )
    }

    private func night() -> Reading {
        if clock.isNight {
            let end = clock.nightEnds(for: now)
            let time = NightcoreFormat.time(end, calendar: calendar)
            return Reading(
                isTrue: true,
                explanation: "Night until you wake, or \(time)",
                change: "when you wake, or at \(time)",
                changesAt: end,
                changes: [end]
            )
        }
        let start = calendar.next(settings.bedtime, after: now)
        let time = NightcoreFormat.time(start, calendar: calendar)
        return Reading(
            isTrue: false,
            explanation: "Night starts at \(time)",
            change: "when night starts, at \(time)",
            changesAt: start,
            changes: [start]
        )
    }

    private func hours(_ hours: Hours) -> Reading {
        let isInside = hours.contains(now, calendar: calendar)
        guard let next = hours.nextChange(after: now, calendar: calendar) else {
            return Reading(isTrue: isInside, explanation: "No days chosen", change: "when you choose some days")
        }
        let end = NightcoreFormat.time(next, calendar: calendar)
        let moment = NightcoreFormat.moment(next, now: now, calendar: calendar)
        return Reading(
            isTrue: isInside,
            explanation: isInside ? "Until \(end): \(hours.description)" : "Starts \(moment): \(hours.description)",
            change: moment,
            changesAt: next,
            changes: [next]
        )
    }

    private func place(_ ids: Set<PlaceID>) -> Reading {
        let places = facts.places.filter { ids.contains($0.id) }
        let names = NightcoreFormat.either(places.map(\.name))
        guard let isThere = facts.isAtAny(ids) else {
            return Reading(explanation: "Location not known yet", change: "once your location is known")
        }
        if isThere {
            let here = NightcoreFormat.either(places.filter { $0.isInside == true }.map(\.name))
            return Reading(isTrue: true, explanation: "At \(here)", change: "when you leave \(here)")
        }
        return Reading(isTrue: false, explanation: "Away from \(names)", change: "when you get to \(names)")
    }

    private func awake(limit: TimeInterval) -> Reading {
        let awakeFor = now.timeIntervalSince(clock.wakeTime)
        let isInside = awakeFor < limit
        let end = clock.wakeTime.addingTimeInterval(limit)
        let length = NightcoreFormat.duration(limit)
        let joiner = isInside ? "of" : "past the first"
        return Reading(
            isTrue: isInside,
            explanation: "Awake for \(NightcoreFormat.duration(awakeFor)) \(joiner) \(length)",
            change: isInside
                ? "\(length) after waking, at \(NightcoreFormat.time(end, calendar: calendar))"
                : "when you next wake",
            changesAt: isInside ? end : nil,
            progress: ConditionProgress(name: "Awake", value: awakeFor, limit: limit),
            changes: [end, clock.nightEnds(for: now)]
        )
    }

    private func health(_ measure: Measure, limit: TimeInterval) -> Reading {
        let name = measure.rawValue
        let changes = [clock.nightEnds(for: now)]
        let length = NightcoreFormat.duration(limit)
        let needed = "after \(length) of \(name)"
        guard let total = facts.total(measure), let readAt = facts.healthReadAt else {
            return Reading(explanation: "No \(name) data yet", change: needed, changes: changes)
        }
        // A total read for an earlier window may include yesterday's.
        let windowWhenRead = WakingClock(recordedWaking: facts.recordedWaking, now: readAt, calendar: calendar)
        guard windowWhenRead.healthWindowStart == clock.healthWindowStart else {
            return Reading(explanation: "No \(name) data since waking", change: needed, changes: changes)
        }
        let label = name.prefix(1).uppercased() + name.dropFirst()
        let isShort = total < limit
        return Reading(
            isTrue: isShort,
            explanation: "\(label) \(NightcoreFormat.duration(total)) of \(length) since waking",
            change: isShort ? needed : "when you next wake",
            progress: ConditionProgress(name: label, value: total, limit: limit),
            changes: changes
        )
    }

    private func focusMode() -> Reading {
        facts.isFocusModeOn
            ? Reading(
                isTrue: true,
                explanation: "A Focus with Nightcore's filter is on",
                change: "when you turn off this Focus"
            )
            : Reading(
                isTrue: false,
                explanation: "No Focus with Nightcore's filter is on",
                change: "when you turn on a Focus with Nightcore's filter"
            )
    }
}
