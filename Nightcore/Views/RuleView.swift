import NightcoreCore
import SwiftUI

struct RuleView: View {
    let id: RuleID

    private var model: AppModel { .shared }

    var body: some View {
        List {
            if let result = model.result(for: id) {
                statusSection(result)
                conditionsSection(result)
                RuleSelectionSection(rule: result.rule)
                if id == .eyes {
                    CountedAppsSection()
                }
                pauseSection(result)
            }
        }
        .navigationTitle(model.result(for: id)?.rule.name ?? "Rule")
        .onAppear { model.reload() }
    }

    private func statusSection(_ result: RuleResult) -> some View {
        Section {
            Label(result.status.words, systemImage: result.status.symbol)
            if id == .eyes, model.facts.eyes.dueAt != nil {
                Button("Start break") {
                    if ShieldEngine.startBreak() != nil {
                        BreakController.shared.show()
                    }
                    model.reload()
                }
            }
        } header: {
            Text("Status")
        }
    }

    private func conditionsSection(_ result: RuleResult) -> some View {
        Section {
            ForEach(result.conditions, id: \.condition) { condition in
                VStack(alignment: .leading, spacing: 4) {
                    Text(condition.explanation)
                    Label(words(for: condition.check), systemImage: symbol(for: condition.check))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Conditions")
        } footer: {
            Text("The rule blocks while all of these hold. Anything unknown counts as holding.")
        }
    }

    private func pauseSection(_ result: RuleResult) -> some View {
        Section {
            if case .paused = result.status {
                Button("Turn back on") {
                    ShieldEngine.resume(id)
                    model.reload()
                }
            } else {
                Button("Turn off for 1 hour") {
                    ShieldEngine.pause(id)
                    model.reload()
                }
            }
        } footer: {
            Text("A rule that is turned off comes back on by itself.")
        }
    }

    private func words(for check: Check) -> String {
        switch check {
        case .met: return "Holds"
        case .notMet: return "Doesn't hold"
        case .unknown: return "Unknown, so counts as holding"
        }
    }

    private func symbol(for check: Check) -> String {
        switch check {
        case .met: return "checkmark.circle"
        case .notMet: return "circle"
        case .unknown: return "questionmark.circle"
        }
    }
}
