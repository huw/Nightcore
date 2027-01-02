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
    private(set) var setup = SetupStore.read() ?? Setup()
    private(set) var results: [RuleResult] = ShieldEngine.results()
    var checkResult: CheckResult?
    var isShowingCheckResult = false
    @ObservationIgnored private var healthChanges = 0

    func result(for id: RuleID) -> RuleResult? {
        results.first { $0.rule.id == id }
    }

    var settings: RuleSettings { setup.settings }

    /// The rule to show first: one blocking most apps, or else one blocking picked apps.
    /// A rule that a wait gets past doesn't count.
    var mainBlocker: RuleResult? {
        let blocking = ShieldEngine.hardestFirst(results).filter { $0.status == .blocking && !$0.rule.isVisitable }
        return blocking.first { $0.rule.coverage == .everythingExcept } ?? blocking.first
    }

    /// Every rule apart from the one shown first.
    var otherResults: [RuleResult] {
        let main = mainBlocker?.rule.id
        return results.filter { $0.rule.id != main }
    }

    /// The next rule that the clock alone will start.
    var nextToStart: (name: String, date: Date)? {
        results
            .compactMap { result in result.startsAt.map { (name: result.rule.name, date: $0) } }
            .min { $0.date < $1.date }
    }

    func save(_ rule: Rule) {
        change(reason: "rule saved") { setup in
            if let index = setup.rules.firstIndex(where: { $0.id == rule.id }) {
                setup.rules[index] = rule
            } else {
                setup.rules.append(rule)
            }
        }
    }

    func deleteRule(_ id: RuleID) {
        StateStore.update { $0.pausedUntil[id] = nil }
        change(reason: "rule deleted") { $0.rules.removeAll { $0.id == id } }
    }

    /// Returns the new list's id.
    func addList(named name: String) -> ListID {
        let list = AppList(id: UUID().uuidString, name: name)
        change(reason: "list added") { $0.lists.append(list) }
        return list.id
    }

    func renameList(_ id: ListID, to name: String) {
        change(reason: "list renamed") { setup in
            if let index = setup.lists.firstIndex(where: { $0.id == id }) {
                setup.lists[index].name = name
            }
        }
    }

    /// Does nothing while a rule uses it.
    func deleteList(_ id: ListID) {
        guard setup.rules(using: id).isEmpty else {
            return
        }
        change(reason: "list deleted") { $0.lists.removeAll { $0.id == id } }
        SelectionStore.delete(id)
    }

    func change(reason: String, _ body: (inout Setup) -> Void) {
        SetupStore.update(body)
        // Siri only knows the rules' names if it's told.
        NightcoreShortcuts.updateAppShortcutParameters()
        refresh(reason: reason)
    }

    func reload() {
        facts = StateStore.read()
        setup = SetupStore.read() ?? Setup()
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

        // The shield of a rule that allows visits has its own way through.
        let blocking = results.filter { $0.status == .blocking && !$0.rule.isVisitable }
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
