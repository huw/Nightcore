import Foundation
import ManagedSettings
import NightcoreCore

/// Turns facts into shields and wake-ups. Safe to call from any process.
enum ShieldEngine {
    typealias Plan = ShieldPlan<ApplicationToken, WebDomainToken, ActivityCategoryToken>

    private static let queue = DispatchQueue(label: "cool.huw.nightcore.refresh", qos: .userInitiated)

    /// Waits for locks and for iOS, so on the main thread it is handed to a queue instead.
    static func refresh(reason: String) {
        if Thread.isMainThread && EventLog.Source.current == .app {
            queue.async { refreshNow(reason: reason) }
        } else {
            refreshNow(reason: reason)
        }
    }

    /// Returns once the shields are up to date, without blocking the caller's thread.
    static func refreshAndWait(reason: String) async {
        await withCheckedContinuation { continuation in
            queue.async {
                refreshNow(reason: reason)
                continuation.resume()
            }
        }
    }

    private static func refreshNow(reason: String) {
        let started = Date()
        defer {
            let took = Date().timeIntervalSince(started)
            if took > 1 {
                EventLog.write("refresh (\(reason)): slow, took \(String(format: "%.1f", took)) s")
            }
        }
        FileLock.withLock("refresh", timeout: 3) {
            guard let setup = SetupStore.read() else {
                // Only the app can make the rules. Until then, whatever is shielded stays so.
                EventLog.write("refresh (\(reason)): no rules yet, open Nightcore")
                return
            }
            let now = Date()
            let calendar = Calendar.current
            clearOldStores()
            tidy(setup: setup, now: now, calendar: calendar)
            Scheduler.reconcileRepeating(now: now)
            Scheduler.reconcileEyes(setup: setup, now: now)

            let facts = StateStore.read()
            let results = evaluateAll(setup: setup, facts: facts, now: now, calendar: calendar)
            apply(plan(for: results, facts: facts, now: now))
            Scheduler.reconcileOneShots(targets(facts: facts, results: results, now: now), now: now, calendar: calendar)

            let summary = results.map { "\($0.rule.id)=\($0.status.logName)" }.joined(separator: " ")
            EventLog.write("refresh (\(reason)): \(summary)")
        }
    }

    /// Every rule's current result, in the order the rules are in.
    static func results(now: Date = Date()) -> [RuleResult] {
        guard let setup = SetupStore.read() else {
            return []
        }
        return evaluateAll(setup: setup, facts: StateStore.read(), now: now, calendar: .current)
    }

    /// Doesn't refresh the shields. Returns whether anything changed.
    static func setFocusMode(_ isOn: Bool) -> Bool {
        var changed = false
        StateStore.update { facts in
            changed = facts.isFocusModeOn != isOn
            facts.isFocusModeOn = isOn
        }
        return changed
    }

    static func pause(_ id: RuleID) {
        let until = Date().addingTimeInterval(RuleSettings.current.pauseLength)
        StateStore.update { $0.pausedUntil[id] = until }
        refresh(reason: "paused \(id)")
    }

    static func resume(_ id: RuleID) {
        StateStore.update { $0.pausedUntil[id] = nil }
        refresh(reason: "resumed \(id)")
    }

    /// Starts an eye break, or clears it at once if enough time has passed already.
    /// Returns when the break ends, or nil if there is none to take.
    @discardableResult
    static func startBreak() -> Date? {
        let now = Date()
        let settings = SetupStore.read()?.settings ?? .current
        var effect = EyesTracker.Effect.none
        let facts = StateStore.update { facts in
            let transition = EyesTracker.startBreak(facts.eyes, now: now, settings: settings)
            facts.eyes = transition.state
            effect = transition.effect
        }
        EventLog.write("startBreak: \(effect)")
        refresh(reason: "start break")
        return facts.eyes.breakEndsAt
    }

    /// For trying a break without the use first.
    static func requireBreak() {
        StateStore.update { facts in
            facts.eyes.dueAt = Date()
            facts.eyes.breakEndsAt = nil
        }
        refresh(reason: "break asked for")
    }

    /// `use` is the threshold iOS says has been reached.
    static func eyesTick(use: TimeInterval) {
        guard let setup = SetupStore.read() else {
            return
        }
        let now = Date()
        var effect = EyesTracker.Effect.none
        var counts = false
        StateStore.update { facts in
            counts = countsUse(setup: setup, facts: facts, now: now, calendar: .current)
            let transition = EyesTracker.tick(facts.eyes, use: use, now: now, counts: counts, settings: setup.settings)
            facts.eyes = transition.state
            effect = transition.effect
        }
        EventLog.write("eyesTick \(Int(use / 60)) min: \(effect)\(counts ? "" : ", doesn't count now")")
        refresh(reason: "eyes tick")
    }

    /// A tap to wait for a visit. Returns when it opens, which has passed if it is open.
    static func tapVisit(_ target: ShieldTarget) -> Date? {
        guard let key = target.keys.first, let terms = visitTerms(rules(blocking: target)) else {
            return nil
        }
        let now = Date()
        var opens = now
        StateStore.update { facts in
            let visit = VisitTracker.tap(on: facts.visits[key], now: now, wait: terms.wait, length: terms.length)
            facts.visits[key] = visit
            opens = visit.waitEndsAt
        }
        EventLog.write("visit tap on \(target.kind): \(opens > now ? "waiting" : "open")")
        refresh(reason: "visit tap")
        return opens
    }

    /// Ends every visit in progress, for when the app being visited is closed.
    static func endVisits() {
        StateStore.update { $0.visits = [:] }
        refresh(reason: "visits ended")
    }

    /// The visit or wait for whatever a shield is covering, if any.
    static func visit(for target: ShieldTarget) -> Visit? {
        let visits = StateStore.read().visits
        return target.keys.lazy.compactMap { visits[$0] }.first
    }

    /// A visit opens an app for every rule that allows visits, so it goes by the strictest of them.
    static func visitTerms(_ results: [RuleResult]) -> (wait: TimeInterval, length: TimeInterval)? {
        let terms = results.compactMap { result -> (wait: TimeInterval, length: TimeInterval)? in
            guard result.rule.isVisitable, case let .visit(wait, length) = result.rule.opening else {
                return nil
            }
            return (wait, length)
        }
        guard let wait = terms.map(\.wait).max(), let length = terms.map(\.length).min() else {
            return nil
        }
        return (wait, length)
    }

    /// The rules blocking what a shield is covering, the hardest to clear first.
    static func rules(blocking target: ShieldTarget, now: Date = Date()) -> [RuleResult] {
        let facts = StateStore.read()
        return hardestFirst(results(now: now).filter { result in
            result.status == .blocking && covers(result.rule, target: target, facts: facts, now: now)
        })
    }

    static func hardestFirst(_ results: [RuleResult]) -> [RuleResult] {
        results.enumerated()
            .sorted { ($0.element.rule.difficulty, $0.offset) < ($1.element.rule.difficulty, $1.offset) }
            .map(\.element)
    }

    private static func evaluateAll(setup: Setup, facts: Facts, now: Date, calendar: Calendar) -> [RuleResult] {
        setup.rules.map { Evaluator.evaluate($0, setup: setup, facts: facts, now: now, calendar: calendar) }
    }

    private static func countsUse(setup: Setup, facts: Facts, now: Date, calendar: Calendar) -> Bool {
        setup.useRule.map {
            Evaluator.evaluate($0, setup: setup, facts: facts, now: now, calendar: calendar).countsUse
        } ?? false
    }

    private static func covers(_ rule: Rule, target: ShieldTarget, facts: Facts, now: Date) -> Bool {
        let picks = SelectionStore.picks(in: rule.lists)
        let isPickedApp = target.application.map { picks.apps.contains($0) } ?? false
        let isPickedSite = target.webDomain.map { picks.sites.contains($0) } ?? false
        func isOpen(_ key: String?) -> Bool {
            rule.isVisitable && key.map { VisitTracker.isInProgress(facts.visits[$0], now: now) } ?? false
        }
        switch rule.coverage {
        case .everythingExcept:
            return !isPickedApp && !isPickedSite
        case .only:
            let isPickedCategory = target.category.map { picks.categories.contains($0) } ?? false
            guard isPickedApp || isPickedSite || isPickedCategory else {
                return false
            }
            if isOpen(target.applicationKey) || isOpen(target.webDomainKey) {
                return false
            }
            // A visit to an app opens the websites too. See `ShieldPlan`.
            if isPickedSite, rule.isVisitable, !visiting(facts, now: now).apps.isEmpty {
                return false
            }
            // Something picked by itself is only lifted by its own visit, not its category's.
            return isPickedApp || isPickedSite || !isOpen(target.categoryKey)
        }
    }

    /// Brings stored facts up to date with the clock.
    private static func tidy(setup: Setup, now: Date, calendar: Calendar) {
        StateStore.update { facts in
            facts.pausedUntil = facts.pausedUntil.filter { $0.value > now }
            facts.visits = facts.visits.filter { ($0.value.endsAt ?? .distantPast) > now }
            let transition = EyesTracker.checkBreak(facts.eyes, now: now, settings: setup.settings)
            if transition.effect == .clear {
                EventLog.write("eyes: break taken, clearing")
            }
            facts.eyes = transition.state
            // With nothing blocked, time passing is no longer a rest, so the count starts again instead.
            if facts.eyes.dueAt != nil, !countsUse(setup: setup, facts: facts, now: now, calendar: calendar) {
                EventLog.write("eyes: the rule's other conditions don't hold now, clearing")
                facts.eyes = EyesTracker.reset(now: now)
            }
            if setup.useRule == nil {
                // Or the next rule to count use would start with this one's.
                facts.eyes = EyesState()
            } else if countsUse(setup: setup, facts: facts, now: now, calendar: calendar) {
                facts.eyes = EyesTracker.limitCheck(facts.eyes, now: now, settings: setup.settings)
            }
        }
    }

    private static func targets(facts: Facts, results: [RuleResult], now: Date) -> [Scheduler.Activity: Date] {
        var targets: [Scheduler.Activity: Date] = [:]
        if let due = facts.eyes.dueAt {
            if let end = facts.eyes.breakEndsAt {
                targets[.eyesBreak] = end
            }
            targets[.eyesRest] = due.addingTimeInterval(RuleSettings.current.naturalRest)
        } else {
            targets[.eyesRetry] = facts.eyes.restartAt
        }
        targets[.visit] = facts.visits.values.compactMap { VisitTracker.nextChange($0, now: now) }.min()
        targets[.pause] = facts.pausedUntil.values.filter { $0 > now }.min()
        // Pauses have their own activity, and so does a break that is due.
        targets[.nextChange] = results
            .filter { facts.pausedUntil[$0.rule.id] == nil }
            .filter { $0.rule.useLimit == nil || facts.eyes.dueAt == nil }
            .compactMap(\.nextChange)
            .filter { $0 > now }
            .min()
        return targets
    }
}

// MARK: - Shields

extension ShieldEngine {
    private static func plan(for results: [RuleResult], facts: Facts, now: Date) -> Plan {
        let visiting = visiting(facts, now: now)
        return Plan(hardestFirst(results.filter { $0.status == .blocking }).map { result in
            Plan.Blocker(
                coverage: result.rule.coverage,
                picks: SelectionStore.picks(in: result.rule.lists),
                visiting: result.rule.isVisitable ? visiting : nil
            )
        })
    }

    private static func visiting(_ facts: Facts, now: Date) -> TokenPicks {
        let keys = facts.visits.filter { VisitTracker.isInProgress($0.value, now: now) }.keys.sorted()
        return TokenPicks(
            apps: keys.compactMap { TokenKey.token(from: $0, prefix: TokenKey.application) },
            sites: keys.compactMap { TokenKey.token(from: $0, prefix: TokenKey.webDomain) },
            categories: keys.compactMap { TokenKey.token(from: $0, prefix: TokenKey.category) }
        )
    }

    /// Separate stores, so that an app allowed in one can still be shielded by another.
    private static func apply(_ plan: Plan) {
        let picked = ManagedSettingsStore(named: ManagedSettingsStore.Name("nightcore.picked"))
        picked.shield.applications = plan.apps.isEmpty ? nil : plan.apps
        picked.shield.webDomains = plan.sites.isEmpty ? nil : plan.sites
        picked.shield.applicationCategories = plan.categories.isEmpty
            ? nil
            : .specific(plan.categories)
        picked.shield.webDomainCategories = plan.categories.isEmpty
            ? nil
            : .specific(plan.categories)

        let visitable = ManagedSettingsStore(named: ManagedSettingsStore.Name("nightcore.visitable"))
        visitable.shield.applicationCategories = plan.visitableCategories.isEmpty
            ? nil
            : .specific(plan.visitableCategories, except: plan.appsOpenInCategories)
        visitable.shield.webDomainCategories = plan.visitableCategories.isEmpty
            ? nil
            : .specific(plan.visitableCategories, except: plan.sitesOpenInCategories)

        let everything = ManagedSettingsStore(named: ManagedSettingsStore.Name("nightcore.everything"))
        everything.shield.applicationCategories = plan.isEverything ? .all(except: plan.allowedApps) : nil
        everything.shield.webDomainCategories = plan.isEverything ? .all(except: plan.allowedSites) : nil
        log(plan)
    }

    /// Only when it has changed.
    private static func log(_ plan: Plan) {
        let categories = plan.categories.union(plan.visitableCategories).count
        var text = "\(plan.apps.count) apps, \(plan.sites.count) websites, \(categories) categories"
        if plan.isEverything {
            text += ", everything except \(plan.allowedApps.count) apps and \(plan.allowedSites.count) websites"
        }
        if plan.leftOut > 0 {
            text += ", \(plan.leftOut) left out over the limit"
        }
        let key = "lastShields"
        if AppGroup.defaults.string(forKey: key) != text {
            AppGroup.defaults.set(text, forKey: key)
            EventLog.write("shielding \(text)")
        }
    }

    /// Earlier versions had a store for each rule, and before that the unnamed one.
    private static func clearOldStores() {
        let key = "clearedStoresPerRule"
        guard !AppGroup.defaults.bool(forKey: key) else {
            return
        }
        ManagedSettingsStore().clearAllSettings()
        for rule in ["eyes", "night", "morning", "earnFeeds", "focus", "focusMode", "slowFeeds"] {
            ManagedSettingsStore(named: ManagedSettingsStore.Name("nightcore.\(rule)")).clearAllSettings()
        }
        AppGroup.defaults.set(true, forKey: key)
    }
}

extension RuleStatus {
    var logName: String {
        switch self {
        case .blocking: return "blocking"
        case .clear: return "clear"
        case .paused: return "paused"
        case .needsSetup: return "needsSetup"
        }
    }
}
