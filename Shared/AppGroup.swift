import Foundation

enum AppGroup {
    static let id = "group.cool.huw.nightcore"

    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }

    static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) ?? .temporaryDirectory
    }
}
