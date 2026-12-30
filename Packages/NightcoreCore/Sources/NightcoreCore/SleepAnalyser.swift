import Foundation

public enum SleepAnalyser {
    /// The end of the latest sleep that counts as a night's sleep.
    ///
    /// Pass asleep samples only, from any number of sources; they may overlap.
    public static func latestWaking(
        in samples: [DateInterval],
        now: Date,
        calendar: Calendar,
        settings: RuleSettings = .current
    ) -> Date? {
        var sessions: [(end: Date, asleep: TimeInterval)] = []
        for sample in samples.sorted(by: { $0.start < $1.start }) {
            if let last = sessions.last, sample.start.timeIntervalSince(last.end) <= settings.sleepGap {
                // Only the part not already counted, so two sources don't add up twice.
                let added = max(0, sample.end.timeIntervalSince(max(sample.start, last.end)))
                sessions[sessions.count - 1] = (max(last.end, sample.end), last.asleep + added)
            } else {
                sessions.append((sample.end, sample.duration))
            }
        }

        return sessions.last { session in
            session.asleep >= settings.minimumSleep
                && session.end <= now
                && session.end >= calendar.time(settings.healthWindowFloor, onDayOf: session.end)
        }?.end
    }
}
