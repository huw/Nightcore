import FamilyControls
import Foundation
import ManagedSettings
import NightcoreCore

/// Turns facts into shields and wake-ups. Safe to call from any process.
enum ShieldEngine {
    private static let displayOrder: [RuleID] = [.night, .focus, .focusMode, .morning, .earnFeeds, .eyes, .slowFeeds]
    /// Apple's cap on shielded tokens and on exceptions.
    private static let tokenLimit = 50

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
            let now = Date()
            let calendar = Calendar.current
            clearDefaultStore()
            resetMorningSelection()
            shareFeedSelection()
            tidy(now: now)
            Scheduler.reconcileRepeating(now: now)
            Scheduler.reconcileEyes(now: now)

            let facts = StateStore.read()
            let results = evaluateAll(facts: facts, now: now, calendar: calendar)
            for result in results {
                apply(result, facts: facts, now: now)
            }
            Scheduler.reconcileOneShots(targets(facts: facts, results: results, now: now), now: now, calendar: calendar)

            let summary = results.map { "\($0.rule.id.rawValue)=\($0.status.logName)" }.joined(separator: " ")
            EventLog.write("refresh (\(reason)): \(summary)")
        }
    }

    /// Every rule's current result, in the order of `nightcoreRules`.
    static func results(now: Date = Date()) -> [RuleResult] {
        evaluateAll(facts: StateStore.read(), now: now, calendar: .current)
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
        refresh(reason: "paused \(id.rawValue)")
    }

    static func resume(_ id: RuleID) {
        StateStore.update { $0.pausedUntil[id] = nil }
        refresh(reason: "resumed \(id.rawValue)")
    }

    /// Starts an eye break, or clears it at once if enough time has passed already.
    /// Returns when the break ends, or nil if there is none to take.
    @discardableResult
    static func startBreak() -> Date? {
        let now = Date()
        var effect = EyesTracker.Effect.none
        let facts = StateStore.update { facts in
            let transition = EyesTracker.startBreak(facts.eyes, now: now)
            facts.eyes = transition.state
            effect = transition.effect
        }
        EventLog.write("startBreak: \(effect)")
        refresh(reason: "start break")
        return facts.eyes.breakEndsAt
    }

    /// For trying a break without 30 minutes of use first.
    static func requireBreak() {
        StateStore.update { facts in
            facts.eyes.dueAt = Date()
            facts.eyes.breakEndsAt = nil
        }
        refresh(reason: "break asked for")
    }

    /// `use` is the threshold iOS says has been reached.
    static func eyesTick(use: TimeInterval) {
        let now = Date()
        var effect = EyesTracker.Effect.none
        StateStore.update { facts in
            let transition = EyesTracker.tick(facts.eyes, use: use, now: now)
            facts.eyes = transition.state
            effect = transition.effect
        }
        EventLog.write("eyesTick \(Int(use / 60)) min: \(effect)")
        refresh(reason: "eyes tick")
    }

    /// A tap on the "Slow the feeds" shield. Returns when it opens, which has passed if it is open.
    static func tapVisit(_ target: ShieldTarget) -> Date? {
        guard let key = target.keys.first else {
            return nil
        }
        let now = Date()
        var opens = now
        StateStore.update { facts in
            let visit = VisitTracker.tap(on: facts.visits[key], now: now)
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

    /// The rules blocking what a shield is covering, the hardest to clear first.
    static func rules(blocking target: ShieldTarget, now: Date = Date()) -> [RuleResult] {
        let facts = StateStore.read()
        return evaluateAll(facts: facts, now: now, calendar: .current)
            .filter { $0.status == .blocking && covers($0.rule, target: target, facts: facts, now: now) }
            .sorted { order($0.rule.id) < order($1.rule.id) }
    }

    static func rules(blocking application: ApplicationToken) -> [RuleResult] {
        rules(blocking: ShieldTarget(application: application))
    }

    static func rules(blocking category: ActivityCategoryToken) -> [RuleResult] {
        rules(blocking: ShieldTarget(category: category))
    }

    static func rules(blocking webDomain: WebDomainToken) -> [RuleResult] {
        rules(blocking: ShieldTarget(webDomain: webDomain))
    }

    private static func order(_ id: RuleID) -> Int {
        displayOrder.firstIndex(of: id) ?? displayOrder.count
    }

    private static func evaluateAll(facts: Facts, now: Date, calendar: Calendar) -> [RuleResult] {
        nightcoreRules.map { Evaluator.evaluate($0, facts: facts, now: now, calendar: calendar) }
    }

    private static func covers(_ rule: Rule, target: ShieldTarget, facts: Facts, now: Date) -> Bool {
        let selection = SelectionStore.selection(for: rule.id)
        let isPickedApp = target.application.map { selection.applicationTokens.contains($0) } ?? false
        let isPickedSite = target.webDomain.map { selection.webDomainTokens.contains($0) } ?? false
        switch rule.coverage {
        case .everythingExcept:
            return !isPickedApp && !isPickedSite
        case .only:
            let isPickedCategory = target.category.map { selection.categoryTokens.contains($0) } ?? false
            guard isPickedApp || isPickedSite || isPickedCategory else {
                return false
            }
            guard rule.conditions.contains(.noVisitInProgress) else {
                return true
            }
            // Something picked by itself is only lifted by its own visit, not its category's.
            let keys = isPickedApp || isPickedSite
                ? [target.applicationKey, target.webDomainKey].compactMap { $0 }
                : target.keys
            return !keys.contains { VisitTracker.isInProgress(facts.visits[$0], now: now) }
        }
    }

    /// Brings stored facts up to date with the clock.
    private static func tidy(now: Date) {
        StateStore.update { facts in
            facts.pausedUntil = facts.pausedUntil.filter { $0.value > now }
            facts.visits = facts.visits.filter { ($0.value.endsAt ?? .distantPast) > now }
            let transition = EyesTracker.checkBreak(facts.eyes, now: now)
            if transition.effect == .clear {
                EventLog.write("eyes: break taken, clearing")
            }
            facts.eyes = transition.state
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
        // Eyes and pauses have their own activities.
        targets[.nextChange] = results
            .filter { $0.rule.id != .eyes && facts.pausedUntil[$0.rule.id] == nil }
            .compactMap(\.nextChange)
            .filter { $0 > now }
            .min()
        return targets
    }

    private static func apply(_ result: RuleResult, facts: Facts, now: Date) {
        let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("nightcore.\(result.rule.id.rawValue)"))
        guard result.status == .blocking else {
            store.shield.applications = nil
            store.shield.applicationCategories = nil
            store.shield.webDomains = nil
            store.shield.webDomainCategories = nil
            return
        }
        let selection = SelectionStore.selection(for: result.rule.id)
        switch result.rule.coverage {
        case .everythingExcept:
            store.shield.applications = nil
            store.shield.webDomains = nil
            store.shield.applicationCategories = .all(except: capped(selection.applicationTokens, "exceptions"))
            store.shield.webDomainCategories = .all(except: capped(selection.webDomainTokens, "exceptions"))
        case .only:
            let isVisitable = result.rule.conditions.contains(.noVisitInProgress)
            let open = facts.visits.filter { isVisitable && VisitTracker.isInProgress($0.value, now: now) }
            let openApps: Set<ApplicationToken> = tokens(in: open, prefix: TokenKey.application)
            let openSites: Set<WebDomainToken> = tokens(in: open, prefix: TokenKey.webDomain)
            let openCategories: Set<ActivityCategoryToken> = tokens(in: open, prefix: TokenKey.category)

            let apps = capped(selection.applicationTokens.subtracting(openApps), "apps")
            let sites = capped(selection.webDomainTokens.subtracting(openSites), "websites")
            let categories = capped(selection.categoryTokens.subtracting(openCategories), "categories")

            store.shield.applications = apps.isEmpty ? nil : apps
            store.shield.webDomains = sites.isEmpty ? nil : sites
            store.shield.applicationCategories = categories.isEmpty
                ? nil
                : .specific(categories, except: capped(openApps, "exceptions"))
            store.shield.webDomainCategories = categories.isEmpty
                ? nil
                : .specific(categories, except: capped(openSites, "exceptions"))
        }
    }

    private static func tokens<T>(in visits: [String: Visit], prefix: String) -> Set<Token<T>> {
        Set(visits.keys.compactMap { TokenKey.token(from: $0, prefix: prefix) })
    }

    /// Over the cap iOS can silently shield nothing, so the extras are dropped.
    /// Always the same ones: a set's order changes every time the process starts.
    private static func capped<T: Hashable & Encodable>(_ tokens: Set<T>, _ label: String) -> Set<T> {
        guard tokens.count > tokenLimit else {
            return tokens
        }
        EventLog.write("ShieldEngine: \(tokens.count) \(label), only \(tokenLimit) are used")
        let encoder = JSONEncoder()
        let ordered = tokens
            .map { (token: $0, key: (try? encoder.encode($0))?.base64EncodedString() ?? "") }
            .sorted { $0.key < $1.key }
        return Set(ordered.prefix(tokenLimit).map(\.token))
    }

    /// Morning became a blocklist, so its apps have to be picked again before it can block.
    private static func resetMorningSelection() {
        let key = "resetMorningSelection"
        guard !AppGroup.defaults.bool(forKey: key) else {
            return
        }
        if SelectionStore.selection(for: .morning).isEmpty {
            StateStore.update { $0.rulesWithSelection.remove(.morning) }
        }
        AppGroup.defaults.set(true, forKey: key)
    }

    /// Focus and Slow the feeds used to have lists of their own.
    private static func shareFeedSelection() {
        let key = "sharedFeedSelection"
        guard !AppGroup.defaults.bool(forKey: key) else {
            return
        }
        let isEmpty = SelectionStore.selection(for: .earnFeeds).isEmpty
        StateStore.update { facts in
            if isEmpty {
                facts.rulesWithSelection.subtract(SelectionStore.feedRules)
            } else {
                facts.rulesWithSelection.formUnion(SelectionStore.feedRules)
            }
        }
        AppGroup.defaults.set(true, forKey: key)
    }

    /// The first version of the app shielded through the unnamed store, which nothing else would clear.
    private static func clearDefaultStore() {
        let key = "clearedDefaultStore"
        guard !AppGroup.defaults.bool(forKey: key) else {
            return
        }
        ManagedSettingsStore().clearAllSettings()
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
