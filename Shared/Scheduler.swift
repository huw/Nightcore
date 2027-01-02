import DeviceActivity
import FamilyControls
import Foundation
import NightcoreCore

/// The only code that touches `DeviceActivityCenter`.
///
/// Starting an activity can call the monitor extension straight back, which refreshes,
/// which comes here again. So each activity has a record of what it was started with, and
/// is only started again when that changes.
enum Scheduler {
    enum Activity: String, CaseIterable {
        case heartbeat, night, eyes, eyesRest, eyesBreak, eyesRetry, visit, nextChange, pause

        var name: DeviceActivityName { DeviceActivityName(rawValue) }

        var isOneShot: Bool {
            switch self {
            case .heartbeat, .night, .eyes: return false
            case .eyesRest, .eyesBreak, .eyesRetry, .visit, .nextChange, .pause: return true
            }
        }
    }

    struct Scheduled: Identifiable {
        let name: String
        /// When a one-shot ends, or when the `eyes` counter started. Nil for the others.
        let date: Date?
        let detail: String
        var id: String { name }
    }

    private struct Record: Codable {
        var date: Date?
        var signature: String
        var startedAt: Date
    }

    private static let recordsKey = "scheduledActivities"
    /// Intervals must be at least 15 minutes long, so one-shots start in the past.
    private static let backdate: TimeInterval = 16 * 60
    /// An activity this new may not be listed yet.
    private static let settleTime: TimeInterval = 10
    private static let earlyCallbackWindow: TimeInterval = 90
    /// How long one run of the use counter lasts before a new one replaces it.
    private static let eyesLength: TimeInterval = 24 * 60 * 60

    static func scheduled() -> [Scheduled] {
        let records = loadRecords()
        return DeviceActivityCenter().activities.map { activity in
            let record = records[self.activity(for: activity)?.rawValue ?? activity.rawValue]
            return Scheduled(name: activity.rawValue, date: record?.date, detail: record?.signature ?? "no record")
        }
        .sorted { $0.name < $1.name }
    }

    static func reconcileRepeating(now: Date) {
        let settings = RuleSettings.current
        // Only minutes, so that it repeats every hour.
        startRepeating(
            .heartbeat,
            from: DateComponents(minute: 0),
            to: DateComponents(minute: 59),
            signature: "hourly",
            now: now
        )
        let bedtime = settings.bedtime
        let wake = settings.assumedWake
        startRepeating(
            .night,
            from: bedtime,
            to: wake,
            signature: "\(bedtime.hour ?? 0):\(bedtime.minute ?? 0) to \(wake.hour ?? 0):\(wake.minute ?? 0)",
            now: now
        )
    }

    /// The use counter has a new name every time, so that iOS can't carry use over.
    private static func eyesName(_ record: Record) -> DeviceActivityName {
        DeviceActivityName("eyes.\(Int(record.startedAt.timeIntervalSince1970))")
    }

    private static func activity(for name: DeviceActivityName) -> Activity? {
        name.rawValue.hasPrefix("eyes.") ? .eyes : Activity(rawValue: name.rawValue)
    }

    static func isCurrentEyes(_ name: DeviceActivityName) -> Bool {
        loadRecords()[Activity.eyes.rawValue].map { eyesName($0) == name } ?? false
    }

    /// Starting or stopping an activity calls the monitor extension back, and waits for it. Those
    /// callbacks must return at once, or both sides hang until iOS gives up after 30 seconds.
    static func isRealStart(_ name: DeviceActivityName, now: Date) -> Bool {
        guard let activity = Self.activity(for: name), !activity.isOneShot, activity != .eyes,
              let record = loadRecords()[activity.rawValue]
        else {
            return false
        }
        return now.timeIntervalSince(record.startedAt) > settleTime
    }

    static func isRealEnd(_ name: DeviceActivityName, now: Date) -> Bool {
        guard let activity = Self.activity(for: name), let record = loadRecords()[activity.rawValue] else {
            return false
        }
        let isSettled = now.timeIntervalSince(record.startedAt) > settleTime
        if activity == .eyes {
            return isSettled && eyesName(record) == name
        }
        guard activity.isOneShot, let date = record.date else {
            return isSettled
        }
        let early = date.timeIntervalSince(now)
        return early <= 0 || (isSettled && early < earlyCallbackWindow)
    }

    /// Restarting resets iOS's count of use, so this only happens when the monitor is
    /// missing, the counted apps change, or `EyesTracker` has set a new `countingSince`.
    static func reconcileEyes(setup: Setup, now: Date) {
        guard let limit = setup.useRule?.useLimit else {
            stopEyes()
            return
        }
        var state = StateStore.read().eyes
        // While a break is due nothing needs counting.
        guard state.dueAt == nil else {
            return
        }
        let counted = limit.counting.map { SelectionStore.selection(for: $0) } ?? FamilyActivitySelection()
        let signature = countedSignature(counted)
        let record = loadRecords()[Activity.eyes.rawValue]
        let age = now.timeIntervalSince(record?.startedAt ?? .distantPast)
        let isListed = record.map { DeviceActivityCenter().activities.contains(eyesName($0)) } ?? false
        let isMissing = !isListed && age > settleTime
        let selectionChanged = record.map { $0.signature != signature } ?? false
        let isRestartDue = state.restartAt.map { $0 <= now } ?? false

        if isMissing || selectionChanged || isRestartDue || age >= eyesLength - 60 || state.countingSince == nil {
            state = StateStore.update { facts in
                facts.eyes = EyesTracker.start(facts.eyes, now: now, settings: setup.settings).state
            }.eyes
            guard state.dueAt == nil else {
                EventLog.write("Scheduler: eyes is already due, not counting")
                return
            }
        } else if let since = state.countingSince, let date = record?.date, abs(date.timeIntervalSince(since)) < 1 {
            return
        }
        startEyes(state, counted: counted, signature: signature, now: now)
    }

    /// For when no rule has a use limit.
    private static func stopEyes() {
        var records = loadRecords()
        if records[Activity.eyes.rawValue] != nil {
            records[Activity.eyes.rawValue] = nil
            saveRecords(records)
        }
        let center = DeviceActivityCenter()
        let running = center.activities.filter { activity(for: $0) == .eyes }
        if !running.isEmpty {
            center.stopMonitoring(running)
            EventLog.write("Scheduler: stopped counting use")
        }
    }

    /// `targets` holds when each one-shot should end. A missing or past date stops it.
    static func reconcileOneShots(_ targets: [Activity: Date], now: Date, calendar: Calendar) {
        let center = DeviceActivityCenter()
        let listed = center.activities
        var records = loadRecords()
        for activity in Activity.allCases where activity.isOneShot {
            let record = records[activity.rawValue]
            guard let target = targets[activity], target > now else {
                if listed.contains(activity.name) {
                    records[activity.rawValue] = nil
                    saveRecords(records)
                    center.stopMonitoring([activity.name])
                    records = loadRecords()
                    EventLog.write("Scheduler: stopped \(activity.rawValue)")
                } else if record != nil {
                    records[activity.rawValue] = nil
                    saveRecords(records)
                }
                continue
            }
            if let record, let date = record.date, abs(date.timeIntervalSince(target)) < 1,
               listed.contains(activity.name) || now.timeIntervalSince(record.startedAt) <= settleTime {
                continue
            }
            startOneShot(activity, endingAt: target, now: now, calendar: calendar)
            records = loadRecords()
        }
    }

    /// Call from `intervalDidEnd`. If a one-shot ended early, forgets it so it is started again.
    static func activityEnded(_ name: DeviceActivityName, now: Date) {
        guard let activity = Self.activity(for: name), activity.isOneShot else {
            return
        }
        var records = loadRecords()
        guard let record = records[activity.rawValue], let date = record.date else {
            return
        }
        let early = date.timeIntervalSince(now)
        // Starting an activity again can also report an end, hence the age check.
        if early > 0, early < earlyCallbackWindow, now.timeIntervalSince(record.startedAt) > settleTime {
            EventLog.write("Scheduler: \(activity.rawValue) ended \(Int(early.rounded(.up))) s early")
            records[activity.rawValue] = nil
            saveRecords(records)
        }
    }
}

// MARK: - Starting and recording

extension Scheduler {
    private static func startRepeating(
        _ activity: Activity,
        from start: DateComponents,
        to end: DateComponents,
        signature: String,
        now: Date
    ) {
        let record = loadRecords()[activity.rawValue]
        if let record, record.signature == signature,
           DeviceActivityCenter().activities.contains(activity.name)
            || now.timeIntervalSince(record.startedAt) <= settleTime {
            return
        }
        let schedule = DeviceActivitySchedule(intervalStart: start, intervalEnd: end, repeats: true)
        let started = Record(date: nil, signature: signature, startedAt: now)
        begin(activity.name, activity, schedule: schedule, record: started)
    }

    private static func startOneShot(_ activity: Activity, endingAt target: Date, now: Date, calendar: Calendar) {
        // A whole second at or after the target, so the callback is never a fraction early.
        let end = Date(timeIntervalSinceReferenceDate: max(target, now.addingTimeInterval(2))
            .timeIntervalSinceReferenceDate.rounded(.up))
        let schedule = Self.schedule(from: now.addingTimeInterval(-backdate), to: end, calendar: calendar)
        let seconds = Int(end.timeIntervalSince(now))
        let record = Record(date: target, signature: "ends \(seconds) s after being set", startedAt: now)
        begin(activity.name, activity, schedule: schedule, record: record)
    }

    /// Runs once, between two exact times.
    private static func schedule(from start: Date, to end: Date, calendar: Calendar) -> DeviceActivitySchedule {
        let units: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        var startComponents = calendar.dateComponents(units, from: start)
        var endComponents = calendar.dateComponents(units, from: end)
        startComponents.calendar = calendar
        startComponents.timeZone = calendar.timeZone
        endComponents.calendar = calendar
        endComponents.timeZone = calendar.timeZone
        return DeviceActivitySchedule(intervalStart: startComponents, intervalEnd: endComponents, repeats: false)
    }

    private static func startEyes(
        _ state: EyesState,
        counted: FamilyActivitySelection,
        signature: String,
        now: Date
    ) {
        let tick = RuleSettings.current.tick
        let thresholds = stride(from: tick, through: EyesTracker.longestCount, by: tick)
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for threshold in thresholds {
            let minutes = max(1, Int((threshold / 60).rounded(.up)))
            events[DeviceActivityEvent.Name("tick\(minutes)")] = DeviceActivityEvent(
                applications: counted.applicationTokens,
                categories: [],
                webDomains: counted.webDomainTokens,
                threshold: DateComponents(hour: minutes / 60, minute: minutes % 60),
                includesPastActivity: false
            )
        }
        // Starts now rather than at midnight, so that use from earlier today is outside it.
        let schedule = Self.schedule(from: now, to: now.addingTimeInterval(eyesLength), calendar: .current)
        let record = Record(date: state.countingSince, signature: signature, startedAt: now)
        let name = eyesName(record)
        begin(name, .eyes, schedule: schedule, record: record, events: events)

        let center = DeviceActivityCenter()
        let old = center.activities.filter { activity(for: $0) == .eyes && $0 != name }
        if !old.isEmpty {
            center.stopMonitoring(old)
        }
    }

    /// The record is written first, so that a callback arriving during the start sees it.
    private static func begin(
        _ name: DeviceActivityName,
        _ activity: Activity,
        schedule: DeviceActivitySchedule,
        record: Record,
        events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
    ) {
        var records = loadRecords()
        records[activity.rawValue] = record
        saveRecords(records)
        do {
            try DeviceActivityCenter().startMonitoring(name, during: schedule, events: events)
            EventLog.write("Scheduler: started \(name.rawValue), \(record.signature)")
        } catch {
            var records = loadRecords()
            records[activity.rawValue] = nil
            saveRecords(records)
            EventLog.write("Scheduler: starting \(activity.rawValue) failed: \(error)")
        }
    }

    /// Changes when the counted apps do.
    private static func countedSignature(_ selection: FamilyActivitySelection) -> String {
        let keys = selection.applicationTokens.map { TokenKey.key($0, prefix: TokenKey.application) }
            + selection.webDomainTokens.map { TokenKey.key($0, prefix: TokenKey.webDomain) }
        if keys.isEmpty {
            return "counting everything"
        }
        // FNV-1a, because `hashValue` differs between processes.
        let hash = keys.sorted().joined().utf8.reduce(UInt64(14_695_981_039_346_656_037)) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        return "counting \(keys.count) picked, \(String(hash, radix: 16))"
    }

    private static func loadRecords() -> [String: Record] {
        guard let data = AppGroup.defaults.data(forKey: recordsKey) else {
            return [:]
        }
        return (try? JSONDecoder().decode([String: Record].self, from: data)) ?? [:]
    }

    private static func saveRecords(_ records: [String: Record]) {
        AppGroup.defaults.set(try? JSONEncoder().encode(records), forKey: recordsKey)
    }
}
