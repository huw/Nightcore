import Foundation

/// Rules in plain English, for the screens where they are edited.
extension Rule {
    /// "Blocks Feeds and Reddit while you're at Home and it isn't night."
    public func sentence(setup: Setup, places: [PlaceFact]) -> String {
        let names = lists.compactMap { setup.list($0)?.name }
        let what: String
        switch coverage {
        case .only: what = names.isEmpty ? "nothing yet" : NightcoreFormat.both(names)
        case .everythingExcept: what = "everything except \(names.isEmpty ? "nothing" : NightcoreFormat.both(names))"
        }
        let when = clauses.isEmpty
            ? "all the time"
            : "while \(NightcoreFormat.both(clauses.map { $0.words(places: places) }))"
        var text = "Blocks \(what) \(when)."
        if case let .visit(wait, length) = opening, useLimit == nil {
            text += " Waiting \(NightcoreFormat.duration(wait)) opens one app for \(NightcoreFormat.duration(length))."
        }
        return text
    }
}

extension Clause {
    /// To follow "while", such as "you're at Home".
    public func words(places: [PlaceFact]) -> String {
        switch condition {
        case let .used(limit):
            let used = NightcoreFormat.duration(limit.limit)
            return "you've had \(used) of use without a \(NightcoreFormat.duration(limit.breakLength)) break"
        case .night:
            return isNegated ? "it isn't night" : "it's night"
        case let .hours(hours):
            return isNegated ? "it isn't \(hours.description)" : "it's \(hours.description)"
        case let .atPlace(ids):
            let names = places.filter { ids.contains($0.id) }.map(\.name)
            let place = names.isEmpty ? "a place you haven't chosen" : NightcoreFormat.either(names)
            return isNegated ? "you're away from \(place)" : "you're at \(place)"
        case let .awake(limit):
            return "you've been awake for \(isNegated ? "at least" : "less than") \(NightcoreFormat.duration(limit))"
        case let .health(measure, limit):
            let amount = "\(NightcoreFormat.duration(limit)) of \(measure.rawValue)"
            return "you've had \(isNegated ? "at least" : "less than") \(amount) since waking"
        case .focusMode:
            return "\(isNegated ? "no" : "a") Focus with Nightcore's filter is on"
        }
    }
}
