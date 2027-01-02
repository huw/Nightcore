import Foundation
import NightcoreCore

/// `Facts` as one JSON file in the App Group. It is all read again or counted again if it's lost.
enum StateStore {
    private static var url: URL { AppGroup.containerURL.appendingPathComponent("state.json") }

    /// Writes are atomic, so reading needs no lock.
    static func read() -> Facts {
        load().facts
    }

    @discardableResult
    static func update(_ body: (inout Facts) -> Void) -> Facts {
        // iOS can suspend a process that holds the lock, so never wait for good.
        FileLock.withLock("facts", timeout: 2) {
            let loaded = load()
            var facts = loaded.facts
            let before = facts
            body(&facts)
            if loaded.isWritable, facts != before || !FileManager.default.fileExists(atPath: url.path) {
                save(facts)
            }
            return facts
        }
    }

    private static func load() -> (facts: Facts, isWritable: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return (Facts(), true)
        }
        // A file that exists but can't be read must not be overwritten with defaults.
        guard let data = try? Data(contentsOf: url) else {
            EventLog.write("StateStore: state.json could not be read")
            return (Facts(), false)
        }
        guard let facts = try? JSONDecoder().decode(Facts.self, from: data) else {
            EventLog.write("StateStore: state.json could not be decoded, using defaults")
            return (Facts(), true)
        }
        return (facts, true)
    }

    private static func save(_ facts: Facts) {
        do {
            let data = try JSONEncoder().encode(facts)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            EventLog.write("StateStore: save failed: \(error)")
        }
    }
}
