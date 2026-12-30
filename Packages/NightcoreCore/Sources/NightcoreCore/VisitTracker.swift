import Foundation

public enum VisitTracker {
    /// A tap on the shield. When `isOpen` is true the app can be opened until `endsAt`.
    public static func tap(
        on visit: Visit?,
        now: Date,
        settings: RuleSettings = .current
    ) -> (Visit, isOpen: Bool) {
        if let visit {
            if let end = visit.endsAt {
                if now < end {
                    return (visit, isOpen: true)
                }
            } else if now < visit.waitEndsAt {
                return (visit, isOpen: false)
            } else if now.timeIntervalSince(visit.waitEndsAt) < settings.waitExpiry {
                let open = Visit(waitEndsAt: visit.waitEndsAt, endsAt: now.addingTimeInterval(settings.visitLength))
                return (open, isOpen: true)
            }
        }
        return (Visit(waitEndsAt: now.addingTimeInterval(settings.waitBeforeVisit)), isOpen: false)
    }

    public static func isInProgress(_ visit: Visit?, now: Date) -> Bool {
        guard let end = visit?.endsAt else {
            return false
        }
        return now < end
    }
}
