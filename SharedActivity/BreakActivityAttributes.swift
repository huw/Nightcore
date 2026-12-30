import ActivityKit
import Foundation

/// The Live Activity for an eye break.
struct BreakActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var endsAt: Date
    }
}
