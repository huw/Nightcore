import NightcoreCore
import SwiftUI

/// The kinds of condition that can be added to a rule.
enum ConditionKind: String, CaseIterable, Identifiable {
    case night, hours, place, awake, daylight, workout, meditation, focusMode, use

    var id: String { rawValue }

    init(_ condition: Condition) {
        switch condition {
        case .night: self = .night
        case .hours: self = .hours
        case .atPlace: self = .place
        case .awake: self = .awake
        case .health(.daylight, _): self = .daylight
        case .health(.workout, _): self = .workout
        case .health(.meditation, _): self = .meditation
        case .focusMode: self = .focusMode
        case .used: self = .use
        }
    }

    var name: String {
        switch self {
        case .night: return "Night or day"
        case .hours: return "Hours and days"
        case .place: return "Place"
        case .awake: return "Time since waking"
        case .daylight: return "Daylight"
        case .workout: return "Workouts"
        case .meditation: return "Meditation"
        case .focusMode: return "Focus"
        case .use: return "Use without a break"
        }
    }

    var symbol: String {
        switch self {
        case .night: return "moon.fill"
        case .hours: return "clock"
        case .place: return "mappin.and.ellipse"
        case .awake: return "alarm"
        case .daylight: return "sun.max"
        case .workout: return "figure.run"
        case .meditation: return "figure.mind.and.body"
        case .focusMode: return "moon.zzz"
        case .use: return "eye"
        }
    }

    /// What a new one starts as.
    var clause: Clause {
        switch self {
        case .night: return Clause(.night)
        case .hours: return Clause(.hours(Hours(start: 9 * 60, end: 17 * 60)))
        case .place: return Clause(.atPlace([]))
        case .awake: return Clause(.awake(lessThan: 60 * 60))
        case .daylight: return Clause(.health(.daylight, lessThan: 20 * 60))
        case .workout: return Clause(.health(.workout, lessThan: 30 * 60))
        case .meditation: return Clause(.health(.meditation, lessThan: 10 * 60))
        case .focusMode: return Clause(.focusMode)
        case .use: return Clause(.used(UseLimit(limit: 30 * 60, breakLength: 30, counting: nil)))
        }
    }
}

struct ClauseEditorView: View {
    @Binding var clause: Clause

    private var model: AppModel { .shared }
    private var kind: ConditionKind { ConditionKind(clause.condition) }

    var body: some View {
        Form {
            if let choices {
                Section {
                    Picker("True when", selection: $clause.isNegated) {
                        Text(choices.normal).tag(false)
                        Text(choices.negated).tag(true)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } footer: {
                    Text(footer)
                }
            }
            details
        }
        .navigationTitle(kind.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The condition and its opposite. Nil where the opposite makes no sense.
    private var choices: (normal: String, negated: String)? {
        switch kind {
        case .night: return ("It's night", "It's day")
        case .hours: return ("During these hours", "Outside these hours")
        case .place: return ("At any of these places", "Away from all of these places")
        case .awake: return ("Recently awake", "Awake for a while")
        case .focusMode: return ("A Focus with Nightcore's filter is on", "No Focus with the filter is on")
        case .daylight, .workout, .meditation: return ("Less than this since waking", "At least this since waking")
        case .use: return nil
        }
    }

    private var footer: String {
        switch kind {
        case .night: return "Night is from 10:30 pm until you wake, or 9:00 am if there's no sleep data."
        case .focusMode: return "Add Nightcore's filter to a Focus in the Settings app, under Focus."
        default: return ""
        }
    }

    @ViewBuilder private var details: some View {
        switch clause.condition {
        case .night, .focusMode:
            EmptyView()
        case let .hours(hours):
            HoursSection(hours: Binding(get: { hours }, set: { clause.condition = .hours($0) }))
        case let .atPlace(places):
            PlacesSection(places: Binding(get: { places }, set: { clause.condition = .atPlace($0) }))
        case let .awake(limit):
            amount("Time since waking", limit, [15, 30, 45, 60, 90, 120, 180, 240]) { .awake(lessThan: $0) }
        case let .health(measure, limit):
            amount(kind.name, limit, [5, 10, 15, 20, 30, 45, 60, 90]) { .health(measure, lessThan: $0) }
        case let .used(limit):
            UseSections(limit: Binding(get: { limit }, set: { clause.condition = .used($0) }))
        }
    }

    private func amount(
        _ title: String,
        _ current: TimeInterval,
        _ minutes: [Double],
        _ condition: @escaping (TimeInterval) -> Condition
    ) -> some View {
        Section {
            Picker(title, selection: Binding(get: { current }, set: { clause.condition = condition($0) })) {
                durations(minutes.map { $0 * 60 }, including: current)
            }
        }
    }
}

private struct HoursSection: View {
    @Binding var hours: Hours

    /// Monday first.
    private let order = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        Section {
            DatePicker("From", selection: time(\.start), displayedComponents: .hourAndMinute)
            DatePicker("To", selection: time(\.end), displayedComponents: .hourAndMinute)
        } footer: {
            if hours.end <= hours.start {
                Text("Ends the next day.")
            }
        }
        Section("Days it starts on") {
            ForEach(order, id: \.self) { day in
                Toggle(Calendar.current.standaloneWeekdaySymbols[day - 1], isOn: $hours.days.contains(day))
            }
        }
    }

    private func time(_ path: WritableKeyPath<Hours, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minutes = hours[keyPath: path]
                let midnight = Calendar.current.startOfDay(for: Date())
                return Calendar.current.date(
                    bySettingHour: minutes / 60,
                    minute: minutes % 60,
                    second: 0,
                    of: midnight
                ) ?? midnight
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                hours[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}

private struct PlacesSection: View {
    @Binding var places: Set<PlaceID>

    var body: some View {
        Section {
            ForEach(PlaceService.shared.places) { place in
                Toggle(place.name, isOn: $places.contains(place.placeID))
            }
            if PlaceService.shared.places.isEmpty {
                Text("No places yet")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Add places from Nightcore's main screen, under Places.")
        }
    }
}

private struct UseSections: View {
    @Binding var limit: UseLimit

    var body: some View {
        Section {
            Picker("Use", selection: $limit.limit) {
                // The use counter works in steps of five minutes, up to an hour.
                durations(stride(from: 5, through: 60, by: 5).map { $0 * 60 }, including: limit.limit)
            }
            Picker("Break", selection: $limit.breakLength) {
                durations([20, 30, 60, 120, 300], including: limit.breakLength)
            }
        } footer: {
            Text("Putting the device down for about 5 minutes counts as a break too.")
        }
        Section {
            Picker("Use that counts", selection: $limit.counting) {
                Text("Everything").tag(ListID?.none)
                ForEach(AppModel.shared.setup.lists) { list in
                    Text(list.name).tag(ListID?.some(list.id))
                }
            }
        } footer: {
            Text("An empty list counts everything. Only one rule can have this condition.")
        }
    }
}
