import FamilyControls
import Foundation
import NightcoreCore

/// The apps picked for each rule, and the ones that count towards an eye break.
///
/// Saving does not refresh the shields: call `ShieldEngine.refresh` afterwards.
enum SelectionStore {
    /// These rules share one list, stored as the one for `earnFeeds`.
    static let feedRules: Set<RuleID> = [.earnFeeds, .focus, .slowFeeds]

    static func selection(for id: RuleID) -> FamilyActivitySelection {
        load(key: key(for: id))
    }

    static func save(_ selection: FamilyActivitySelection, for id: RuleID) {
        store(selection, key: key(for: id))
        StateStore.update { facts in
            // An empty allowlist is a real choice, but an empty list of apps to block isn't.
            let isAllowlist = nightcoreRules.first { $0.id == id }?.coverage == .everythingExcept
            let sharing = feedRules.contains(id) ? feedRules : [id]
            if selection.isEmpty && !isAllowlist {
                facts.rulesWithSelection.subtract(sharing)
            } else {
                facts.rulesWithSelection.formUnion(sharing)
            }
        }
        EventLog.write("SelectionStore: \(id.rawValue) now has \(selection.summary)")
    }

    /// Empty means everything counts.
    static var countedForEyes: FamilyActivitySelection {
        get { load(key: "selection.countedForEyes") }
        set {
            store(newValue, key: "selection.countedForEyes")
            EventLog.write("SelectionStore: counted for eyes now has \(newValue.summary)")
        }
    }

    /// Morning used to be an allowlist. Its old list must never be read as apps to block.
    private static func key(for id: RuleID) -> String {
        if id == .morning {
            return "selection.morning.blocked"
        }
        let owner = feedRules.contains(id) ? RuleID.earnFeeds : id
        return "selection.\(owner.rawValue)"
    }

    private static func load(key: String) -> FamilyActivitySelection {
        guard
            let data = AppGroup.defaults.data(forKey: key),
            let selection = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data)
        else {
            return FamilyActivitySelection(includeEntireCategory: true)
        }
        return selection
    }

    private static func store(_ selection: FamilyActivitySelection, key: String) {
        do {
            AppGroup.defaults.set(try PropertyListEncoder().encode(selection), forKey: key)
        } catch {
            EventLog.write("SelectionStore: saving \(key) failed: \(error)")
        }
    }
}

extension FamilyActivitySelection {
    var isEmpty: Bool {
        applicationTokens.isEmpty && categoryTokens.isEmpty && webDomainTokens.isEmpty
    }

    var summary: String {
        "\(applicationTokens.count) apps, \(categoryTokens.count) categories, \(webDomainTokens.count) websites"
    }
}
