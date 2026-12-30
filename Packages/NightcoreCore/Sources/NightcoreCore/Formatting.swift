import Foundation

/// Plain English for durations and times of day.
public enum NightcoreFormat {
    /// "1 h 12 min", "2 h", "12 min" or "15 s". Whole minutes are rounded down.
    public static func duration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        if seconds > 0 && seconds < 60 {
            return "\(seconds) s"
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
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        let paddedMinute = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(hour % 12 == 0 ? 12 : hour % 12):\(paddedMinute) \(hour < 12 ? "am" : "pm")"
    }
}
