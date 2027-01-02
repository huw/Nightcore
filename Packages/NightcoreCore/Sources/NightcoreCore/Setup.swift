import Foundation

/// A named list of apps, categories and websites. What's in it is kept apart from this, because
/// only the Screen Time frameworks can read it.
public struct AppList: Codable, Identifiable, Hashable, Sendable {
    public var id: ListID
    public var name: String
    /// How many things are in it. Nil until it has been picked for the first time.
    public var count: Int?
    /// How many of those are single apps or websites. Only they can be exceptions. Nil if it isn't known.
    public var singles: Int?

    public init(id: ListID, name: String, count: Int? = nil, singles: Int? = nil) {
        self.id = id
        self.name = name
        self.count = count
        self.singles = singles
    }
}

/// Everything that is set by hand: the lists and the rules. Only the app changes it.
public struct Setup: Codable, Hashable, Sendable {
    public var lists: [AppList]
    public var rules: [Rule]

    public init(lists: [AppList] = [], rules: [Rule] = []) {
        self.lists = lists
        self.rules = rules
    }

    public func list(_ id: ListID) -> AppList? {
        lists.first { $0.id == id }
    }

    public func rule(_ id: RuleID) -> Rule? {
        rules.first { $0.id == id }
    }

    /// The rule that the use counter works for.
    public var useRule: Rule? {
        rules.first { $0.useLimit != nil }
    }

    public var settings: RuleSettings {
        var settings = RuleSettings.current
        if let limit = useRule?.useLimit {
            settings.useBeforeBreak = limit.limit
            settings.breakLength = limit.breakLength
        }
        return settings
    }

    public func rules(using list: ListID) -> [Rule] {
        rules.filter { $0.lists.contains(list) || $0.useLimit?.counting == list }
    }
}
