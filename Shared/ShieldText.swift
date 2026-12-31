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
            return nothingBlocking(name: name)
        }
        let others = results.dropFirst().map(\.rule.name)
        let also = others.isEmpty ? "" : "\n\nAlso blocked by \(others.joined(separator: ", "))."
        let title = "\(name ?? "This") is blocked: \(result.rule.name)"

        switch result.rule.id {
        case .night:
            let end = result.nextChange.map { NightcoreFormat.time($0, calendar: calendar) } ?? "morning"
            return Content(
                title: title,
                subtitle: "It's night. Opens when you wake, or at \(end). Also opens away from your night places."
                    + also,
                primary: "OK",
                secondary: nil
            )
        case .focus:
            return Content(
                title: title,
                subtitle: "Opens when you leave this focus place." + also,
                primary: "OK",
                secondary: nil
            )
        case .focusMode:
            return Content(
                title: title,
                subtitle: "Opens when you turn off this Focus." + also,
                primary: "OK",
                secondary: nil
            )
        case .morning:
            let end = result.nextChange.map { ", or at \(NightcoreFormat.time($0, calendar: calendar))" } ?? ""
            return Content(
                title: title,
                subtitle: "Opens after time in daylight\(end).\n\(progress(result))" + also,
                primary: "Check now",
                secondary: "OK"
            )
        case .earnFeeds:
            return Content(
                title: title,
                subtitle: "Opens after a workout or meditation.\n\(progress(result))" + also,
                primary: "Check now",
                secondary: "OK"
            )
        case .eyes:
            return Content(
                title: title,
                subtitle: eyesSubtitle(facts.eyes, now: now, calendar: calendar) + also,
                primary: "Start break",
                secondary: nil
            )
        case .slowFeeds:
            return visitContent(title: title, visit: visit, now: now, calendar: calendar)
        }
    }

    private static func nothingBlocking(name: String?) -> Content {
        Content(
            title: "Nightcore",
            subtitle: "Nothing should be blocking \(name ?? "this") now.",
            primary: "Check now",
            secondary: "OK"
        )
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

    private static func progress(_ result: RuleResult) -> String {
        result.conditions.map(\.explanation).joined(separator: "\n")
    }

    private static func eyesSubtitle(_ eyes: EyesState, now: Date, calendar: Calendar) -> String {
        if let end = eyes.breakEndsAt {
            return "Break under way. Opens by itself at \(exactTime(end, calendar: calendar)). "
                + "If it's still here after that, tap Start break."
        }
        let length = NightcoreFormat.duration(RuleSettings.current.breakLength)
        var text = "Look at something far away for \(length)."
        if let due = eyes.dueAt {
            let rested = due.addingTimeInterval(RuleSettings.current.naturalRest)
            text += " Or leave it: it counts as a break from \(exactTime(rested, calendar: calendar))."
        }
        return text
    }

    private static func visitContent(title: String, visit: Visit?, now: Date, calendar: Calendar) -> Content {
        let settings = RuleSettings.current
        let length = NightcoreFormat.duration(settings.visitLength)
        if let visit, now < visit.waitEndsAt {
            let subtitle = "Opens by itself at \(exactTime(visit.waitEndsAt, calendar: calendar)) "
                + "for a \(length) visit. If it's still here after that, tap Open."
            return Content(title: title, subtitle: subtitle, primary: "Open", secondary: "OK")
        }
        let wait = NightcoreFormat.duration(settings.waitBeforeVisit)
        return Content(
            title: title,
            subtitle: "Do you want to? A visit lasts \(length).",
            primary: "Wait \(wait)",
            secondary: "OK"
        )
    }
}
