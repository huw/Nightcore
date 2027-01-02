import Foundation

extension Setup {
    /// The rules Nightcore starts with. They are ordinary rules, so all of them can be changed in the app.
    ///
    /// - Parameters:
    ///   - nightPlaces: where you sleep, such as home.
    ///   - focusPlaces: where you concentrate, such as a library.
    ///   - counts: how many things are in each list already, by id.
    public static func standard(
        nightPlaces: Set<PlaceID>,
        focusPlaces: Set<PlaceID>,
        counts: [ListID: Int] = [:]
    ) -> Setup {
        let lists = [
            ("earnFeeds", "Feeds"),
            ("reddit", "Reddit"),
            ("morning.blocked", "Morning apps"),
            ("focusMode", "Focus mode apps"),
            ("eyes", "Allowed during eye breaks"),
            ("night", "Allowed at night"),
            ("countedForEyes", "Counts towards eye breaks"),
        ]
        return Setup(
            lists: lists.map { AppList(id: $0.0, name: $0.1, count: counts[$0.0]) },
            rules: standardRules(nightPlaces: nightPlaces, focusPlaces: focusPlaces)
        )
    }

    private static func standardRules(nightPlaces: Set<PlaceID>, focusPlaces: Set<PlaceID>) -> [Rule] {
        [
            Rule(
                id: "eyes",
                name: "Eyes",
                symbol: "eye",
                coverage: .everythingExcept,
                lists: ["eyes"],
                clauses: [
                    Clause(.used(UseLimit(limit: 30 * 60, breakLength: 30, counting: "countedForEyes"))),
                ]
            ),
            Rule(
                id: "night",
                name: "Night",
                symbol: "moon.fill",
                coverage: .everythingExcept,
                lists: ["night"],
                clauses: [Clause(.night), Clause(.atPlace(nightPlaces))]
            ),
            Rule(
                id: "morning",
                name: "Morning",
                symbol: "sunrise",
                coverage: .only,
                lists: ["morning.blocked"],
                clauses: [
                    Clause(.awake(lessThan: 60 * 60)),
                    Clause(.health(.daylight, lessThan: 20 * 60)),
                ]
            ),
            Rule(
                id: "earnFeeds",
                name: "Earn the feeds",
                symbol: "figure.run",
                coverage: .only,
                lists: ["earnFeeds"],
                clauses: [
                    Clause(.health(.workout, lessThan: 30 * 60)),
                    Clause(.health(.meditation, lessThan: 10 * 60)),
                ]
            ),
            Rule(
                id: "focus",
                name: "Focus",
                symbol: "books.vertical",
                coverage: .only,
                lists: ["earnFeeds"],
                clauses: [Clause(.atPlace(focusPlaces))]
            ),
            Rule(
                id: "focusMode",
                name: "Focus mode",
                symbol: "moon.zzz",
                coverage: .only,
                lists: ["focusMode"],
                clauses: [Clause(.focusMode)]
            ),
            Rule(
                id: "redditAtHome",
                name: "No Reddit at home",
                symbol: "house",
                coverage: .only,
                lists: ["reddit"],
                clauses: [Clause(.atPlace(nightPlaces))]
            ),
            Rule(
                id: "slowFeeds",
                name: "Slow the feeds",
                symbol: "hourglass",
                coverage: .only,
                lists: ["earnFeeds"],
                clauses: [],
                opening: .visit(wait: 15, length: 5 * 60)
            ),
        ]
    }
}

extension RuleSettings {
    /// The numbers that aren't part of a rule. Durations are in seconds.
    public static let current = RuleSettings(
        // Times of day
        bedtime: DateComponents(hour: 22, minute: 30),
        assumedWake: DateComponents(hour: 9, minute: 0), // when there is no sleep data
        healthWindowFloor: DateComponents(hour: 4, minute: 0), // earlier wake-ups don't count

        // Sleep
        minimumSleep: 3 * 60 * 60, // anything shorter is a nap
        sleepGap: 60 * 60, // being up for less than this doesn't end a sleep

        // Use. `Setup.settings` replaces the first two with the rule's own.
        useBeforeBreak: 30 * 60,
        breakLength: 30,
        tick: 5 * 60,
        naturalRest: 5 * 60,

        // Turning a rule off
        pauseLength: 60 * 60
    )
}
