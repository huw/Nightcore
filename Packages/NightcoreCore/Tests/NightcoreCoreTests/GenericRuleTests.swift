import Foundation
import NightcoreCore
import XCTest

final class GenericRuleTests: XCTestCase {
    private func day(from start: Int, to end: Int, on days: Set<Int> = Hours.everyDay) -> Condition {
        .hours(Hours(start: start * 60, end: end * 60, days: days))
    }

    /// Eye breaks only during the day, at a particular place.
    func testEyeBreaksByDayAtAPlace() {
        let limit = UseLimit(limit: minutes(20), breakLength: 30, counting: nil)
        let clauses = [Clause(.used(limit)), .not(.night), Clause(.atPlace(["library"]))]
        var facts = setUpFacts(readAt: at(10, 14))
        facts.recordedWaking = at(10, 7)
        facts.eyes.dueAt = at(10, 14)
        XCTAssertEqual(evaluate(clauses, facts, at(10, 14)).status, .clear)
        XCTAssertFalse(evaluate(clauses, facts, at(10, 14)).countsUse)
        facts.set("library", isInside: true)
        XCTAssertEqual(evaluate(clauses, facts, at(10, 14)).status, .blocking)
        XCTAssertTrue(evaluate(clauses, facts, at(10, 14)).countsUse)
        facts.eyes.dueAt = at(10, 23)
        XCTAssertEqual(evaluate(clauses, facts, at(10, 23)).status, .clear)
        facts.eyes = EyesState()
        XCTAssertEqual(evaluate(clauses, facts, at(10, 14)).status, .clear)
        XCTAssertTrue(evaluate(clauses, facts, at(10, 14)).countsUse)
    }

    func testTheRulesOwnNumbersReachTheUseCounter() {
        var setup = standardSetup
        setup.rules[0].clauses = [Clause(.used(UseLimit(limit: minutes(20), breakLength: 60, counting: nil)))]
        XCTAssertEqual(setup.settings.useBeforeBreak, minutes(20))
        XCTAssertEqual(setup.settings.breakLength, 60)
        XCTAssertEqual(setup.useRule?.id, "eyes")
        XCTAssertEqual(standardSetup.settings.useBeforeBreak, minutes(30))
    }

    func testLoweringTheLimitMakesABreakDueThatCanBeTaken() {
        var settings = RuleSettings.current
        settings.useBeforeBreak = minutes(20)
        let used = EyesState(countingSince: at(10, 9), lastTickAt: at(10, 9, 25), lastTickUse: minutes(25))
        let due = EyesTracker.limitCheck(used, now: at(10, 9, 27), settings: settings)
        XCTAssertEqual(due.dueAt, at(10, 9, 27))
        XCTAssertNotNil(EyesTracker.startBreak(due, now: at(10, 9, 27), settings: settings).state.breakEndsAt)
        // Long enough ago for there to have been a rest.
        let rested = EyesTracker.limitCheck(used, now: at(10, 11), settings: settings)
        XCTAssertNil(rested.dueAt)
        XCTAssertEqual(rested.carried + rested.lastTickUse, 0)
        XCTAssertEqual(EyesTracker.limitCheck(used, now: at(10, 9, 27)), used)
    }

    func testWaitingOnlyWorksForPickedAppsWithoutAUseLimit() {
        var rule = standardSetup.rule("slowFeeds")!
        XCTAssertTrue(rule.isVisitable)
        rule.coverage = .everythingExcept
        XCTAssertFalse(rule.isVisitable)
        rule.coverage = .only
        rule.clauses = [Clause(.used(UseLimit(limit: minutes(20), breakLength: 30, counting: nil)))]
        XCTAssertFalse(rule.isVisitable)
    }

    func testAListOfOnlyCategoriesCantBeTheExceptions() {
        var setup = standardSetup
        setup.rules[0].lists = ["x"]
        setup.rules[0].coverage = .everythingExcept
        setup.lists.append(AppList(id: "x", name: "X", count: 1, singles: 0))
        let result = evaluate("eyes", setUpFacts(readAt: at(10, 9)), at(10, 9), setup: setup)
        XCTAssertEqual(result.status, .needsSetup)
    }

    func testHoursOnWeekdays() {
        let clauses = [Clause(day(from: 9, to: 17, on: Hours.weekdays))]
        let facts = setUpFacts(readAt: at(10, 9))
        // The 13th of March 2026 is a Friday.
        XCTAssertEqual(evaluate(clauses, facts, at(13, 8, 59)).status, .clear)
        XCTAssertEqual(evaluate(clauses, facts, at(13, 8, 59)).startsAt, at(13, 9))
        XCTAssertEqual(evaluate(clauses, facts, at(13, 9)).status, .blocking)
        XCTAssertEqual(evaluate(clauses, facts, at(13, 9)).nextChange, at(13, 17))
        let after = evaluate(clauses, facts, at(13, 17))
        XCTAssertEqual(after.status, .clear)
        XCTAssertEqual(after.startsAt, at(16, 9))
        XCTAssertEqual(after.conditions[0].explanation, "Starts on Mon at 9:00 am: 9:00 am to 5:00 pm on weekdays")
        XCTAssertEqual(evaluate(clauses, facts, at(14, 12)).status, .clear)
    }

    func testHoursPastMidnightBelongToTheDayTheyStart() {
        let friday = [Clause(day(from: 22, to: 2, on: [6]))]
        let facts = setUpFacts(readAt: at(10, 9))
        XCTAssertEqual(evaluate(friday, facts, at(13, 1)).status, .clear)
        XCTAssertEqual(evaluate(friday, facts, at(13, 23)).status, .blocking)
        XCTAssertEqual(evaluate(friday, facts, at(14, 1)).status, .blocking)
        XCTAssertEqual(evaluate(friday, facts, at(14, 1)).nextChange, at(14, 2))
        XCTAssertEqual(evaluate(friday, facts, at(14, 2)).status, .clear)
        XCTAssertEqual(evaluate(friday, facts, at(14, 23)).status, .clear)
    }

    func testHoursOverADaylightSavingChange() {
        let clauses = [Clause(day(from: 9, to: 17))]
        let facts = setUpFacts(readAt: at(28, 9))
        XCTAssertEqual(evaluate(clauses, facts, at(28, 18)).startsAt, at(29, 9))
    }

    func testNotReversesAnAnswerButUnknownStillBlocks() {
        var facts = setUpFacts(readAt: at(10, 14))
        XCTAssertEqual(evaluate([.not(.atPlace(["home"]))], facts, at(10, 14)).status, .clear)
        facts.set("home", isInside: false)
        let away = evaluate([.not(.atPlace(["home"]))], facts, at(10, 14))
        XCTAssertEqual(away.status, .blocking)
        XCTAssertEqual(away.conditions[0].change, "when you get to Home")
        facts.set("home", isInside: nil)
        XCTAssertEqual(evaluate([.not(.atPlace(["home"]))], facts, at(10, 14)).status, .blocking)
    }

    func testAnyOneOfSeveralPlacesCounts() {
        let both = [Clause(.atPlace(["home", "library"]))]
        var facts = setUpFacts(readAt: at(10, 14))
        facts.set("library", isInside: nil)
        XCTAssertEqual(evaluate(both, facts, at(10, 14)).status, .blocking)
        XCTAssertEqual(evaluate(both, facts, at(10, 14)).conditions[0].explanation, "At Home")
        facts.set("home", isInside: false)
        XCTAssertEqual(evaluate(both, facts, at(10, 14)).conditions[0].check, .unknown)
        facts.set("library", isInside: false)
        XCTAssertEqual(evaluate(both, facts, at(10, 14)).status, .clear)
        XCTAssertEqual(evaluate(both, facts, at(10, 14)).conditions[0].explanation, "Away from Home or Library")
    }

    func testNoConditionsMeansAlways() {
        XCTAssertEqual(evaluate([], setUpFacts(readAt: at(10, 14)), at(10, 14)).status, .blocking)
    }

    func testAnAllowlistCanBeEmptyButHasToBeConfirmed() {
        let facts = setUpFacts(readAt: at(10, 23))
        var setup = standardSetup
        let night = setup.lists.firstIndex { $0.id == "night" }!
        setup.lists[night].count = 0
        XCTAssertEqual(evaluate("night", facts, at(10, 23), setup: setup).status, .blocking)
        setup.lists[night].count = nil
        XCTAssertEqual(evaluate("night", facts, at(10, 23), setup: setup).status, .needsSetup)
    }

    func testSetupSurvivesEncoding() throws {
        var setup = standardSetup
        setup.rules[0].clauses += [
            .not(.night),
            Clause(.hours(Hours(start: 540, end: 1020, days: [2, 3]))),
            Clause(.atPlace(["home"]), isNegated: true),
        ]
        XCTAssertEqual(try JSONDecoder().decode(Setup.self, from: JSONEncoder().encode(setup)), setup)
    }

    func testSentences() {
        let places = setUpFacts(readAt: at(10, 9)).places
        func sentence(_ id: RuleID) -> String {
            standardSetup.rule(id)!.sentence(setup: standardSetup, places: places)
        }
        XCTAssertEqual(sentence("redditAtHome"), "Blocks Reddit while you're at Home.")
        XCTAssertEqual(
            sentence("night"),
            "Blocks everything except Allowed at night while it's night and you're at Home."
        )
        XCTAssertEqual(
            sentence("slowFeeds"),
            "Blocks Feeds all the time. Waiting 15s opens one app for 5 min."
        )
        let hours = Clause.not(.hours(Hours(start: 540, end: 1050, days: Hours.weekdays)))
        XCTAssertEqual(hours.words(places: places), "it isn't 9:00 am to 5:30 pm on weekdays")
    }

    func testDifficultyPutsTheHardestFirst() {
        let order = standardSetup.rules.sorted { $0.difficulty < $1.difficulty }.map(\.id)
        XCTAssertEqual(order, [
            "night", "focus", "focusMode", "redditAtHome", "morning", "earnFeeds", "eyes", "slowFeeds",
        ])
    }
}

final class ShieldPlanTests: XCTestCase {
    private typealias Plan = ShieldPlan<String, String, String>
    private typealias Tokens = Picks<String, String, String>

    private func numbers(_ range: Range<Int>) -> [String] {
        range.map { String(format: "%03d", $0) }
    }

    func testRulesSharingAListCountOnce() {
        let feeds = Tokens(apps: ["a"], sites: numbers(0..<50))
        let plan = Plan([
            .init(coverage: .only, picks: feeds, visiting: nil),
            .init(coverage: .only, picks: feeds, visiting: Tokens()),
        ])
        XCTAssertEqual(plan.sites.count, 50)
        XCTAssertEqual(plan.leftOut, 0)
    }

    func testTheLimitCoversEveryRuleAndKeepsTheFirst() {
        let plan = Plan([
            .init(coverage: .only, picks: Tokens(sites: numbers(0..<40)), visiting: nil),
            .init(coverage: .only, picks: Tokens(sites: numbers(30..<70)), visiting: nil),
        ])
        XCTAssertEqual(plan.sites, Set(numbers(0..<50)))
        XCTAssertEqual(plan.leftOut, 20)
    }

    func testAVisitOpensTheAppAndTheWebsitesOfItsOwnRuleOnly() {
        let feeds = Tokens(apps: ["a", "b"], sites: ["a.com", "b.com"])
        let slow = Plan.Blocker(coverage: .only, picks: feeds, visiting: Tokens(apps: ["a"]))
        XCTAssertEqual(Plan([slow]).apps, ["b"])
        XCTAssertEqual(Plan([slow]).sites, [])

        let hard = Plan([slow, .init(coverage: .only, picks: Tokens(apps: ["a"], sites: ["a.com"]), visiting: nil)])
        XCTAssertEqual(hard.apps, ["a", "b"])
        XCTAssertEqual(hard.sites, ["a.com"])
    }

    func testAWebsiteVisitOpensOnlyThatWebsite() {
        let feeds = Tokens(apps: ["a"], sites: ["a.com", "b.com"])
        let plan = Plan([.init(coverage: .only, picks: feeds, visiting: Tokens(sites: ["a.com"]))])
        XCTAssertEqual(plan.apps, ["a"])
        XCTAssertEqual(plan.sites, ["b.com"])
    }

    func testAVisitInACategoryIsAnExceptionOnlyForItsOwnRule() {
        let social = Tokens(categories: ["social"])
        let visited = Plan.Blocker(coverage: .only, picks: social, visiting: Tokens(apps: ["a"]))
        XCTAssertEqual(Plan([visited]).appsOpenInCategories, ["a"])
        let hard = Plan.Blocker(coverage: .only, picks: Tokens(categories: ["social"]), visiting: nil)
        // Still blocked by the harder rule, which has no exceptions.
        XCTAssertEqual(Plan([visited, hard]).categories, ["social"])

        // Another rule's categories don't get in the way.
        let games = Plan.Blocker(coverage: .only, picks: Tokens(categories: ["games"]), visiting: nil)
        let plan = Plan([games, visited])
        XCTAssertEqual(plan.categories, ["games"])
        XCTAssertEqual(plan.visitableCategories, ["social"])
        XCTAssertEqual(plan.appsOpenInCategories, ["a"])
    }

    func testEverythingExceptKeepsOnlyWhatAllOfThemAllow() {
        let plan = Plan([
            .init(coverage: .everythingExcept, picks: Tokens(apps: ["a", "b"]), visiting: nil),
            .init(coverage: .everythingExcept, picks: Tokens(apps: ["b", "c"]), visiting: nil),
            .init(coverage: .only, picks: Tokens(apps: ["b"]), visiting: nil),
        ])
        XCTAssertTrue(plan.isEverything)
        XCTAssertEqual(plan.allowedApps, ["b"])
        // Shielded by itself as well, which wins over being allowed.
        XCTAssertEqual(plan.apps, ["b"])
        XCTAssertFalse(Plan([]).isEverything)
    }
}
