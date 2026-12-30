import Foundation

/// A visit starts by itself when its wait ends, so the clock alone says whether one is in progress.
public enum VisitTracker {
    /// A tap on the shield. Starts a wait, or keeps the wait or visit there already is.
    public static func tap(on visit: Visit?, now: Date, settings: RuleSettings = .current) -> Visit {
        if let visit, let end = visit.endsAt, now < end {
            return visit
        }
        let opens = now.addingTimeInterval(settings.waitBeforeVisit)
        return Visit(waitEndsAt: opens, endsAt: opens.addingTimeInterval(settings.visitLength))
    }

    public static func isInProgress(_ visit: Visit?, now: Date) -> Bool {
        guard let visit, let end = visit.endsAt else {
            return false
        }
        return visit.waitEndsAt <= now && now < end
    }

    /// When the shield next has to change: the end of the wait, then the end of the visit.
    public static func nextChange(_ visit: Visit, now: Date) -> Date? {
        [visit.waitEndsAt, visit.endsAt].compactMap { $0 }.first { $0 > now }
    }
}
