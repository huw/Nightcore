import ActivityKit
import Foundation

/// The Live Activity for an eye break.
struct BreakActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var endsAt: Date

        /// Dates that have been through the push service can differ by a tiny amount.
        func ends(at date: Date) -> Bool { abs(endsAt.timeIntervalSince(date)) < 1 }
    }
}
