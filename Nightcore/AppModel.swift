import Foundation
import NightcoreCore
import Observation
import UIKit

/// What the screens show, reloaded from the shared state.
@MainActor
@Observable
final class AppModel {
    struct CheckResult {
        let title: String
        let message: String
    }

    static let shared = AppModel()

    private(set) var facts: Facts = StateStore.read()
    private(set) var results: [RuleResult] = ShieldEngine.results()
    var checkResult: CheckResult?
    var isShowingCheckResult = false
    @ObservationIgnored private var healthChanges = 0

    func result(for id: RuleID) -> RuleResult? {
        results.first { $0.rule.id == id }
    }

    /// The rule to show first: one blocking most apps, or else one blocking picked apps.
    /// "Slow the feeds" is always blocking, so it never counts.
    var mainBlocker: RuleResult? {
        let order: [RuleID] = [.night, .eyes, .morning, .focus, .focusMode, .earnFeeds]
        return order.compactMap { self.result(for: $0) }.first { $0.status == .blocking }
    }

    /// Every rule apart from the one shown first.
    var otherResults: [RuleResult] {
        let main = mainBlocker?.rule.id
        return results.filter { $0.rule.id != main }
    }

    /// When night starts, unless it already has or its rule is off.
    var nextNight: Date? {
        guard let night = result(for: .night), night.status == .clear,
              night.conditions.contains(where: { $0.condition == .night && $0.check == .notMet })
        else {
            return nil
        }
        return night.nextChange
    }

    func reload() {
        facts = StateStore.read()
        results = ShieldEngine.results()
    }

    /// Reloads, and brings the shields up to date if time alone has changed a rule.
    func tick() {
        let before = results.map(\.status)
        reload()
        if results.map(\.status) != before {
            refresh(reason: "status changed in app")
        }
        BreakController.shared.sync()
    }

    /// Returns straight away. The shields follow, and the app is kept running until they have.
    func refresh(reason: String) {
        reload()
        Task { await refreshAndWait(reason: reason) }
    }

    func refreshAndWait(reason: String) async {
        let task = UIApplication.shared.beginBackgroundTask(withName: "refresh")
        await ShieldEngine.refreshAndWait(reason: reason)
        reload()
        UIApplication.shared.endBackgroundTask(task)
    }

    func becameActive() {
        let action = PendingAction.take()
        refresh(reason: "app active")

        switch action?.kind {
        case .startBreak:
            BreakController.shared.show()
        case .checkNow:
            Task { await checkNow(rule: action?.rule) }
        case .open, nil:
            BreakController.shared.sync()
        }

        PlaceService.shared.checkLocation()
        Task {
            if await FocusModeFilter.readCurrent() {
                await refreshAndWait(reason: "Focus read")
            }
        }
        if action?.kind != .checkNow {
            Task { await readHealth(reason: "app active") }
        }
    }

    func readHealth(reason: String) async {
        await HealthService.shared.read(reason: reason)
        await refreshAndWait(reason: reason)
    }

    /// Health reports changes in bursts of dozens, so only the last of a burst is read.
    func healthChanged(reason: String) async {
        healthChanges += 1
        let change = healthChanges
        try? await Task.sleep(for: .milliseconds(500))
        if change == healthChanges {
            await readHealth(reason: reason)
        }
    }

    private func checkNow(rule id: RuleID?) async {
        let didRead = await HealthService.shared.read(reason: "check now")
        await refreshAndWait(reason: "check now")

        // "Slow the feeds" is always blocking; its shield has its own way through.
        let blocking = results.filter { $0.status == .blocking && $0.rule.id != .slowFeeds }
        var lines = blocking.map { result in
            let missing = result.conditions.filter { $0.check != .notMet }.map(\.explanation)
            return "\(result.rule.name): \(missing.joined(separator: ". "))."
        }
        if !didRead, let error = HealthService.shared.lastError {
            lines.append(error)
        }

        let asked = id.flatMap { result(for: $0) }
        let title: String
        if blocking.isEmpty {
            title = "Unlocked"
        } else if let asked, asked.status != .blocking {
            title = "\(asked.rule.name) is unlocked"
            lines.insert("Still blocking:", at: 0)
        } else {
            title = "Still blocked"
        }
        checkResult = CheckResult(title: title, message: lines.joined(separator: "\n"))
        isShowingCheckResult = true
    }
}
