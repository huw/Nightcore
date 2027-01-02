import Foundation

/// Plain English for durations and times of day.
public enum NightcoreFormat {
    /// "1 h 12 min", "2 h", "12 min" or "15s". Whole minutes are rounded down.
    public static func duration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        if seconds > 0 && seconds < 60 {
            return "\(seconds)s"
        }
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        if hours == 0 {
            return "\(minutes) min"
        }
        return minutes == 0 ? "\(hours) h" : "\(hours) h \(minutes) min"
    }

    /// "10:30 pm".
    public static func time(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return time(minutes: (components.hour ?? 0) * 60 + (components.minute ?? 0))
    }

    /// The same, from minutes after midnight.
    public static func time(minutes: Int) -> String {
        let hour = minutes / 60 % 24
        let minute = minutes % 60
        let paddedMinute = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(hour % 12 == 0 ? 12 : hour % 12):\(paddedMinute) \(hour < 12 ? "am" : "pm")"
    }

    /// "at 9:00 am", or "on Mon at 9:00 am" if that is more than a day away.
    static func moment(_ date: Date, now: Date, calendar: Calendar) -> String {
        let time = "at \(time(date, calendar: calendar))"
        guard date.timeIntervalSince(now) >= 24 * 60 * 60 else {
            return time
        }
        return "on \(dayNames[calendar.component(.weekday, from: date) - 1]) \(time)"
    }

    static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    /// "Home", "Home or Flat", "Home, Flat or Library".
    public static func either(_ names: [String]) -> String {
        names.isEmpty ? "your places" : joined(names, "or")
    }

    /// The same with "and".
    public static func both(_ names: [String]) -> String {
        joined(names, "and")
    }

    private static func joined(_ names: [String], _ word: String) -> String {
        guard let last = names.last, names.count > 1 else {
            return names.first ?? ""
        }
        return "\(names.dropLast().joined(separator: ", ")) \(word) \(last)"
    }
}
