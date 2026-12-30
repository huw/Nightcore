import Foundation

/// When the person last woke, and whether it is night, as of `now`.
///
/// Each night starts at bedtime and ends with a recorded waking, or with the assumed
/// waking if none has been recorded by then.
public struct WakingClock: Sendable {
    /// The latest waking, recorded or assumed, at or before `now`.
    public let wakeTime: Date
    /// False when `wakeTime` is assumed.
    public let isRecorded: Bool
    /// What health totals count from.
    public let healthWindowStart: Date
    public let isNight: Bool

    private let recordedWaking: Date?
    private let calendar: Calendar
    private let settings: RuleSettings

    public init(recordedWaking: Date?, now: Date, calendar: Calendar, settings: RuleSettings = .current) {
        self.recordedWaking = recordedWaking
        self.calendar = calendar
        self.settings = settings

        let recorded = recordedWaking.flatMap { $0 <= now ? $0 : nil }
        let bedtime = calendar.latest(settings.bedtime, atOrBefore: now)
        let assumed = calendar.next(settings.assumedWake, after: bedtime)
        let wokeSinceBedtime = recorded.map { $0 > bedtime } ?? false
        isNight = !wokeSinceBedtime && now < assumed

        // While it is night, the latest waking is the one that ended the night before.
        let lastBedtime = isNight
            ? calendar.latest(settings.bedtime, atOrBefore: bedtime.addingTimeInterval(-1))
            : bedtime
        if let recorded, recorded > lastBedtime {
            wakeTime = recorded
            isRecorded = true
            healthWindowStart = recorded
        } else {
            wakeTime = calendar.next(settings.assumedWake, after: lastBedtime)
            isRecorded = false
            healthWindowStart = calendar.time(settings.healthWindowFloor, onDayOf: wakeTime)
        }
    }

    /// When the night at `now` ends if no waking is recorded, or the next night's end if
    /// it isn't night. This is also the next time an assumed waking can happen.
    public func nightEnds(for now: Date) -> Date {
        let bedtime = calendar.latest(settings.bedtime, atOrBefore: now)
        let assumed = calendar.next(settings.assumedWake, after: bedtime)
        let wokeSinceBedtime = recordedWaking.map { $0 > bedtime && $0 <= now } ?? false
        if !wokeSinceBedtime && now < assumed {
            return assumed
        }
        let nextBedtime = calendar.next(settings.bedtime, after: now)
        return calendar.next(settings.assumedWake, after: nextBedtime)
    }
}

extension Calendar {
    /// Wall-clock arithmetic, so that days with a daylight saving change come out right.
    func time(_ time: DateComponents, onDayOf date: Date) -> Date {
        var components = dateComponents([.era, .year, .month, .day], from: date)
        components.hour = time.hour ?? 0
        components.minute = time.minute ?? 0
        components.second = 0
        return self.date(from: components) ?? date
    }

    func latest(_ time: DateComponents, atOrBefore date: Date) -> Date {
        let sameDay = self.time(time, onDayOf: date)
        if sameDay <= date {
            return sameDay
        }
        return self.time(time, onDayOf: self.date(byAdding: .day, value: -1, to: date) ?? date)
    }

    func next(_ time: DateComponents, after date: Date) -> Date {
        let sameDay = self.time(time, onDayOf: date)
        if sameDay > date {
            return sameDay
        }
        return self.time(time, onDayOf: self.date(byAdding: .day, value: 1, to: date) ?? date)
    }
}
