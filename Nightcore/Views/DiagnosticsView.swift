import FamilyControls
import NightcoreCore
import SwiftUI

struct DiagnosticsView: View {
    private struct Entry: Identifiable {
        let id: String
        let value: String
    }

    @State private var scheduled: [Scheduler.Scheduled] = []
    @State private var log: [String] = []
    @State private var report = ""

    private static let shownEvents = 200

    var body: some View {
        List {
            Section {
                Button("Refresh") { Task { await refresh() } }
                ShareLink("Share report", item: report)
            } footer: {
                Text("The report has these facts, the scheduled activities and the whole log.")
            }

            Section {
                Button("Make an eye break due now") {
                    ShieldEngine.requireBreak()
                    AppModel.shared.reload()
                }
            } footer: {
                Text("For testing. Open a blocked app to see the shield. It clears after a break, or after 5 minutes.")
            }

            Section("Facts") {
                ForEach(facts) { entry in
                    LabeledContent(entry.id, value: entry.value)
                }
            }

            Section("Scheduled activities") {
                ForEach(scheduled) { activity in
                    VStack(alignment: .leading) {
                        Text(activity.name)
                        Text(describe(activity))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if scheduled.isEmpty {
                    Text("None")
                }
            }

            Section("Event log, newest first") {
                ForEach(Array(log.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                Button("Clear log", role: .destructive) {
                    EventLog.clear()
                    load()
                }
            }
        }
        .navigationTitle("Diagnostics")
        .onAppear { load() }
    }

    private func answer(_ value: Bool?) -> String {
        value.map { $0 ? "Yes" : "No" } ?? "Unknown"
    }

    private var facts: [Entry] {
        let facts = AppModel.shared.facts
        let eyes = facts.eyes
        var entries = [
            Entry(id: "Recorded waking", value: moment(facts.recordedWaking)),
            Entry(id: "Daylight", value: total(facts.daylight)),
            Entry(id: "Workouts", value: total(facts.workout)),
            Entry(id: "Meditation", value: total(facts.meditation)),
            Entry(id: "Health read", value: moment(facts.healthReadAt)),
            Entry(id: "At a night place", value: answer(facts.isAtNightPlace)),
            Entry(id: "At a focus place", value: answer(facts.isAtFocusPlace)),
            Entry(id: "Place read", value: moment(facts.placeReadAt)),
            Entry(id: "Night places", value: "\(facts.nightPlaceCount)"),
            Entry(id: "Focus places", value: "\(facts.focusPlaceCount)"),
            Entry(id: "Focus mode on", value: answer(facts.isFocusModeOn)),
            Entry(id: "Eyes counting since", value: moment(eyes.countingSince)),
            Entry(id: "Eyes use carried", value: NightcoreFormat.duration(eyes.carried)),
            Entry(id: "Eyes use since counting", value: NightcoreFormat.duration(eyes.lastTickUse)),
            Entry(id: "Eyes last tick", value: moment(eyes.lastTickAt)),
            Entry(id: "Eyes count restarts", value: moment(eyes.restartAt)),
            Entry(id: "Break due", value: moment(eyes.dueAt)),
            Entry(id: "Break ends", value: moment(eyes.breakEndsAt)),
            Entry(
                id: "Rules with a confirmed app list",
                value: facts.rulesWithSelection.map(\.rawValue).sorted().joined(separator: ", ")
            ),
            Entry(id: "Screen Time status", value: "\(AuthorizationCenter.shared.authorizationStatus)"),
        ]
        for (index, key) in facts.visits.keys.sorted().enumerated() {
            guard let visit = facts.visits[key] else {
                continue
            }
            let value = visit.waitEndsAt > Date()
                ? "waiting until \(moment(visit.waitEndsAt))"
                : "ends \(moment(visit.endsAt ?? visit.waitEndsAt))"
            entries.append(Entry(id: "Visit \(index + 1)", value: value))
        }
        for (rule, until) in facts.pausedUntil.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            entries.append(Entry(id: "Paused \(rule.rawValue)", value: "until \(moment(until))"))
        }
        return entries
    }

    /// A time of day and how long ago or ahead it is.
    private func moment(_ date: Date?) -> String {
        guard let date else {
            return "Never"
        }
        let time = date.formatted(.dateTime.day().month().hour().minute().second())
        let age = Date().timeIntervalSince(date)
        let distance = NightcoreFormat.duration(abs(age))
        return "\(time) (\(age < 0 ? "in \(distance)" : "\(distance) ago"))"
    }

    private func total(_ interval: TimeInterval?) -> String {
        interval.map { NightcoreFormat.duration($0) } ?? "Never read"
    }

    private func describe(_ activity: Scheduler.Scheduled) -> String {
        activity.date.map { "\(moment($0)), \(activity.detail)" } ?? activity.detail
    }

    private func load() {
        AppModel.shared.reload()
        scheduled = Scheduler.scheduled()
        let full = EventLog.read()
        log = full.split(separator: "\n").suffix(Self.shownEvents).reversed().map(String.init)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        var lines = ["Nightcore \(version) (\(build)), iOS \(UIDevice.current.systemVersion)", "", "Facts"]
        lines += facts.map { "\($0.id): \($0.value)" }
        lines += ["", "Rules"]
        lines += AppModel.shared.results.map { result -> String in
            let conditions = result.conditions.map(\.explanation).joined(separator: "; ")
            return "\(result.rule.name): \(result.status.words). \(conditions)"
        }
        lines += ["", "Scheduled"]
        lines += scheduled.map { "\($0.name): \(describe($0))" }
        lines += ["", "Log", full]
        report = lines.joined(separator: "\n")
    }

    private func refresh() async {
        PlaceService.shared.checkLocation()
        await AppModel.shared.readHealth(reason: "diagnostics")
        load()
    }
}
