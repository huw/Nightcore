import Foundation
import NightcoreCore

/// The lists and rules, as one JSON file in the App Group. The extensions only read it.
enum SetupStore {
    private static var url: URL { AppGroup.containerURL.appendingPathComponent("setup.json") }

    /// Nil until the app has made it, and if it can't be read.
    static func read() -> Setup? {
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        do {
            return try JSONDecoder().decode(Setup.self, from: data)
        } catch {
            EventLog.write("SetupStore: setup.json could not be decoded: \(error)")
            return nil
        }
    }

    /// Only for the app. Doesn't refresh the shields.
    @discardableResult
    static func update(_ body: (inout Setup) -> Void) -> Setup? {
        FileLock.withLock("setup", timeout: 2) {
            guard var setup = read() else {
                return nil
            }
            let before = setup
            body(&setup)
            if setup != before {
                save(setup)
            }
            return setup
        }
    }

    /// Makes the starting rules the first time. Lists picked in versions that had fixed rules are kept,
    /// because the starting lists have the ids those were saved under.
    static func createIfMissing(nightPlaces: Set<PlaceID>, focusPlaces: Set<PlaceID>) {
        FileLock.withLock("setup", timeout: 2) {
            if let data = try? Data(contentsOf: url) {
                guard (try? JSONDecoder().decode(Setup.self, from: data)) == nil else {
                    return
                }
                // Kept, so that nothing is lost for good.
                let kept = url.deletingLastPathComponent().appendingPathComponent("setup-unreadable.json")
                try? data.write(to: kept, options: [.atomic])
                EventLog.write("SetupStore: setup.json is unreadable, starting again from the standard rules")
            } else if FileManager.default.fileExists(atPath: url.path) {
                // There, but locked until the device is first unlocked.
                return
            }
            var setup = Setup.standard(nightPlaces: nightPlaces, focusPlaces: focusPlaces)
            for index in setup.lists.indices {
                let id = setup.lists[index].id
                setup.lists[index].count = SelectionStore.count(of: id)
                setup.lists[index].singles = setup.lists[index].count.map { _ in
                    SelectionStore.selection(for: id).singles
                }
            }
            save(setup)
            EventLog.write("SetupStore: made \(setup.rules.count) rules and \(setup.lists.count) lists")
        }
    }

    private static func save(_ setup: Setup) {
        do {
            let data = try JSONEncoder().encode(setup)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            EventLog.write("SetupStore: save failed: \(error)")
        }
    }
}
