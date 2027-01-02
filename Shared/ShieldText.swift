import Foundation
import NightcoreCore

/// Words for a shield. Shields can't count down, so waits are given as clock times.
enum ShieldText {
    struct Content {
        let title: String
        let subtitle: String
        let primary: String
        let secondary: String?
    }

    /// `results` are the rules blocking `name`, the one to show first.
    static func content(
        for results: [RuleResult],
        name: String?,
        facts: Facts,
        visit: Visit?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Content {
        guard let result = results.first else {
            return Content(
                title: "Nightcore",
                subtitle: "Nothing should be blocking \(name ?? "this") now.",
                primary: "Check now",
                secondary: "OK"
            )
        }
        let others = results.dropFirst().map(\.rule.name)
        let also = others.isEmpty ? "" : "\n\nAlso blocked by \(others.joined(separator: ", "))."
        let title = "\(name ?? "This") is blocked: \(result.rule.name)"

        if let limit = result.rule.useLimit {
            return Content(
                title: title,
                subtitle: breakText(facts.eyes, limit: limit, now: now, calendar: calendar) + also,
                primary: "Start break",
                secondary: nil
            )
        }
        if let terms = ShieldEngine.visitTerms(results), result.rule.isVisitable {
            return visitContent(title: title, visit: visit, terms: terms, now: now, calendar: calendar)
        }
        let isChecking = result.rule.usesHealth
        return Content(
            title: title,
            subtitle: conditionText(result) + also,
            primary: isChecking ? "Check now" : "OK",
            secondary: isChecking ? "OK" : nil
        )
    }

    /// "Opens when you wake, or at 9:00 am, or when you leave Home."
    private static func conditionText(_ result: RuleResult) -> String {
        guard !result.conditions.isEmpty else {
            return "This is always blocked."
        }
        let changes = result.conditions.map(\.change).joined(separator: ", or ")
        let progress = result.conditions.filter { $0.progress != nil }.map { "\n\($0.explanation)" }.joined()
        return "Opens \(changes).\(progress)"
    }

    /// "9:41:15 am".
    static func exactTime(_ date: Date, calendar: Calendar) -> String {
        // Rounded up, so that the time shown is never too soon.
        let rounded = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.up))
        let parts = calendar.dateComponents([.hour, .minute, .second], from: rounded)
        let hour = parts.hour ?? 0
        let twelveHour = hour % 12 == 0 ? 12 : hour % 12
        return String(
            format: "%d:%02d:%02d %@",
            twelveHour,
            parts.minute ?? 0,
            parts.second ?? 0,
            hour < 12 ? "am" : "pm"
        )
    }

    private static func breakText(_ eyes: EyesState, limit: UseLimit, now: Date, calendar: Calendar) -> String {
        if let end = eyes.breakEndsAt {
            return "Break under way. Opens by itself at \(exactTime(end, calendar: calendar)). "
                + "If it's still here after that, tap Start break."
        }
        var text = "Look at something far away for \(NightcoreFormat.duration(limit.breakLength))."
        if let due = eyes.dueAt {
            let rested = due.addingTimeInterval(RuleSettings.current.naturalRest)
            text += " Or leave it: it counts as a break from \(exactTime(rested, calendar: calendar))."
        }
        return text
    }

    private static func visitContent(
        title: String,
        visit: Visit?,
        terms: (wait: TimeInterval, length: TimeInterval),
        now: Date,
        calendar: Calendar
    ) -> Content {
        let length = NightcoreFormat.duration(terms.length)
        if let visit, now < visit.waitEndsAt {
            let subtitle = "Opens by itself at \(exactTime(visit.waitEndsAt, calendar: calendar)) "
                + "for a \(length) visit. If it's still here after that, tap Open."
            return Content(title: title, subtitle: subtitle, primary: "Open", secondary: "OK")
        }
        return Content(
            title: title,
            subtitle: "Do you want to? A visit lasts \(length).",
            primary: "Wait \(NightcoreFormat.duration(terms.wait))",
            secondary: "OK"
        )
    }
}
