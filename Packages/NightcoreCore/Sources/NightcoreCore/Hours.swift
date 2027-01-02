import Foundation

extension Hours {
    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        spans(around: date, calendar: calendar).contains { $0.start <= date && date < $0.end }
    }

    /// The next time it starts or ends. Nil if no days are chosen.
    public func nextChange(after date: Date, calendar: Calendar) -> Date? {
        let spans = spans(around: date, calendar: calendar)
        let isInside = contains(date, calendar: calendar)
        // Spans that touch have no change between them.
        return spans
            .flatMap { [$0.start, $0.end] }
            .filter { $0 > date && contains($0, calendar: calendar) != isInside }
            .min() ?? spans.map(\.end).filter { $0 > date }.min()
    }

    /// The occurrences that began between yesterday and a week from now.
    private func spans(around date: Date, calendar: Calendar) -> [(start: Date, end: Date)] {
        (-1...8).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: date),
                  days.contains(calendar.component(.weekday, from: day)),
                  let dayAfter = calendar.date(byAdding: .day, value: 1, to: day)
            else {
                return nil
            }
            let from = calendar.time(DateComponents(hour: start / 60, minute: start % 60), onDayOf: day)
            let to = calendar.time(
                DateComponents(hour: end / 60, minute: end % 60),
                onDayOf: end > start ? day : dayAfter
            )
            return (from, to)
        }
    }

    /// "9:00 am to 5:30 pm on weekdays".
    public var description: String {
        let times = "\(NightcoreFormat.time(minutes: start)) to \(NightcoreFormat.time(minutes: end))"
        switch days {
        case Self.everyDay: return "\(times) every day"
        case Self.weekdays: return "\(times) on weekdays"
        case Self.everyDay.subtracting(Self.weekdays): return "\(times) at weekends"
        default: return "\(times) on \(dayNames)"
        }
    }

    private var dayNames: String {
        // Monday first.
        let order = [2, 3, 4, 5, 6, 7, 1]
        return order.filter(days.contains).map { NightcoreFormat.dayNames[$0 - 1] }.joined(separator: ", ")
    }
}
