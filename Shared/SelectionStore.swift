import FamilyControls
import Foundation
import ManagedSettings
import NightcoreCore

typealias TokenPicks = Picks<ApplicationToken, WebDomainToken, ActivityCategoryToken>

/// What is in each list. Their names and ids are in `Setup`.
///
/// Saving does not refresh the shields: call `ShieldEngine.refresh` afterwards.
enum SelectionStore {
    static func selection(for id: ListID) -> FamilyActivitySelection {
        guard
            let data = AppGroup.defaults.data(forKey: key(for: id)),
            let selection = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data)
        else {
            return FamilyActivitySelection()
        }
        return selection
    }

    /// Nil if the list has never been picked.
    static func count(of id: ListID) -> Int? {
        AppGroup.defaults.data(forKey: key(for: id)) == nil ? nil : selection(for: id).count
    }

    static func save(_ selection: FamilyActivitySelection, for id: ListID) {
        do {
            AppGroup.defaults.set(try PropertyListEncoder().encode(selection), forKey: key(for: id))
        } catch {
            EventLog.write("SelectionStore: saving \(id) failed: \(error)")
            return
        }
        SetupStore.update { setup in
            if let index = setup.lists.firstIndex(where: { $0.id == id }) {
                setup.lists[index].count = selection.count
                setup.lists[index].singles = selection.singles
            }
        }
        EventLog.write("SelectionStore: \(id) now has \(selection.summary)")
    }

    static func delete(_ id: ListID) {
        AppGroup.defaults.removeObject(forKey: key(for: id))
    }

    /// The lists added together, always in the same order. A set's order changes every time a process starts.
    static func picks(in ids: [ListID]) -> TokenPicks {
        var picks = TokenPicks()
        for id in ids {
            let selection = selection(for: id)
            picks.apps += sorted(selection.applicationTokens)
            picks.sites += sorted(selection.webDomainTokens)
            picks.categories += sorted(selection.categoryTokens)
        }
        return picks
    }

    private static func sorted<T>(_ tokens: Set<Token<T>>) -> [Token<T>] {
        tokens
            .map { (token: $0, key: TokenKey.key($0, prefix: "")) }
            .sorted { $0.key < $1.key }
            .map(\.token)
    }

    private static func key(for id: ListID) -> String { "selection.\(id)" }
}

extension FamilyActivitySelection {
    /// Single apps and websites.
    var singles: Int { applicationTokens.count + webDomainTokens.count }

    var count: Int { applicationTokens.count + categoryTokens.count + webDomainTokens.count }

    var summary: String {
        "\(applicationTokens.count) apps, \(categoryTokens.count) categories, \(webDomainTokens.count) websites"
    }
}
