import Foundation

/// Apps, websites and categories, in a fixed order so that the same ones are left out every time.
public struct Picks<App: Hashable, Site: Hashable, Category: Hashable> {
    public var apps: [App]
    public var sites: [Site]
    public var categories: [Category]

    public init(apps: [App] = [], sites: [Site] = [], categories: [Category] = []) {
        self.apps = apps
        self.sites = sites
        self.categories = categories
    }
}

/// What every blocking rule adds up to.
///
/// iOS counts its limit of 50 across everything an app shields, not per rule, and goes wrong without
/// saying so above it. So the rules are added together here rather than each shielding its own.
public struct ShieldPlan<App: Hashable, Site: Hashable, Category: Hashable> {
    public typealias Tokens = Picks<App, Site, Category>

    public struct Blocker {
        public let coverage: Coverage
        public let picks: Tokens
        /// What is being visited. Nil if the rule doesn't allow visits.
        public let visiting: Tokens?

        public init(coverage: Coverage, picks: Tokens, visiting: Tokens?) {
            self.coverage = coverage
            self.picks = picks
            self.visiting = visiting
        }
    }

    public static var limit: Int { 50 }

    /// Shielded by themselves.
    public private(set) var apps: Set<App> = []
    public private(set) var sites: Set<Site> = []
    public private(set) var categories: Set<Category> = []
    /// Left open in `categories`.
    public private(set) var appsOpenInCategories: Set<App> = []
    public private(set) var sitesOpenInCategories: Set<Site> = []
    /// Whether everything is shielded, apart from the two below.
    public private(set) var isEverything = false
    public private(set) var allowedApps: Set<App> = []
    public private(set) var allowedSites: Set<Site> = []
    /// How many were over the limit.
    public private(set) var leftOut = 0

    /// Put the most important rules first. They are the last to lose anything to the limit.
    public init(_ blockers: [Blocker]) {
        var apps: [App] = []
        var sites: [Site] = []
        var categories: [Category] = []
        for blocker in blockers where blocker.coverage == .only {
            let visiting = blocker.visiting ?? Tokens()
            apps += blocker.picks.apps.filter { !visiting.apps.contains($0) }
            categories += blocker.picks.categories.filter { !visiting.categories.contains($0) }
            // iOS can't say which website belongs to an app, and may keep an app covered because of
            // its website. So a visit to an app opens the websites too.
            if visiting.apps.isEmpty {
                sites += blocker.picks.sites.filter { !visiting.sites.contains($0) }
            }
        }
        self.apps = limited(apps)
        self.sites = limited(sites)
        self.categories = limited(categories)

        // An exception would also open the app for a rule that allows no visits, so then there are none.
        let withCategories = blockers.filter { $0.coverage == .only && !$0.picks.categories.isEmpty }
        if withCategories.allSatisfy({ $0.visiting != nil }) {
            appsOpenInCategories = limited(withCategories.flatMap { $0.visiting?.apps ?? [] })
            sitesOpenInCategories = limited(withCategories.flatMap { $0.visiting?.sites ?? [] })
        }

        let allowing = blockers.filter { $0.coverage == .everythingExcept }
        guard let first = allowing.first else {
            return
        }
        isEverything = true
        // Only what every one of them allows stays open.
        allowedApps = limited((first.picks.apps + (first.visiting?.apps ?? [])).filter { app in
            allowing.allSatisfy { $0.picks.apps.contains(app) || $0.visiting?.apps.contains(app) == true }
        })
        allowedSites = limited((first.picks.sites + (first.visiting?.sites ?? [])).filter { site in
            allowing.allSatisfy { $0.picks.sites.contains(site) || $0.visiting?.sites.contains(site) == true }
        })
    }

    private mutating func limited<T: Hashable>(_ tokens: [T]) -> Set<T> {
        var kept: Set<T> = []
        var extra: Set<T> = []
        for token in tokens where !kept.contains(token) {
            if kept.count < Self.limit {
                kept.insert(token)
            } else {
                extra.insert(token)
            }
        }
        leftOut += extra.count
        return kept
    }
}
