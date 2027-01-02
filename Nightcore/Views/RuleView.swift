import NightcoreCore
import SwiftUI

struct RuleView: View {
    let id: RuleID

    @Environment(\.dismiss) private var dismiss
    @State private var editing: Rule?

    private var model: AppModel { .shared }

    var body: some View {
        List {
            if let result = model.result(for: id) {
                statusSection(result)
                conditionsSection(result)
                listsSection(result.rule)
                if result.rule.clauses.contains(where: { $0.condition == .focusMode }) {
                    focusFilterSection
                }
                pauseSection(result)
            }
        }
        .navigationTitle(model.result(for: id)?.rule.name ?? "Rule")
        .toolbar {
            Button("Edit") { editing = model.setup.rule(id) }
        }
        .sheet(item: $editing) { rule in
            RuleEditorView(rule: rule, isNew: false) { dismiss() }
        }
        .onAppear { model.reload() }
    }

    private func statusSection(_ result: RuleResult) -> some View {
        Section {
            Label(result.status.words, systemImage: result.status.symbol)
            if let missing = result.missingSetup {
                Text(missing)
            }
            if result.rule.useLimit != nil, model.facts.eyes.dueAt != nil {
                Button("Start break") {
                    if ShieldEngine.startBreak() != nil {
                        BreakController.shared.show()
                    }
                    model.reload()
                }
            }
        } header: {
            Text("Status")
        } footer: {
            Text(result.rule.sentence(setup: model.setup, places: model.facts.places))
        }
    }

    @ViewBuilder private func conditionsSection(_ result: RuleResult) -> some View {
        if !result.conditions.isEmpty {
            Section {
                ForEach(result.conditions, id: \.self) { condition in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(condition.explanation)
                        Label(words(for: condition.check), systemImage: symbol(for: condition.check))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Conditions now")
            } footer: {
                Text("The rule blocks while all of these hold. Anything unknown counts as holding.")
            }
        }
    }

    private func listsSection(_ rule: Rule) -> some View {
        Section(rule.coverage == .only ? "Blocks" : "Blocks everything except") {
            ForEach(rule.lists.compactMap { model.setup.list($0) }) { list in
                NavigationLink {
                    ListDetailView(id: list.id)
                } label: {
                    ListRow(list: list)
                }
            }
        }
    }

    private var focusFilterSection: some View {
        Section {
            Text("1. In the Settings app, open Focus and choose one, such as Work.")
            Text("2. Under Focus Filters, tap Add Filter, then Nightcore.")
            Text("3. Check that Block apps is on, then tap Add.")
        } header: {
            Text("Choose which Focuses count")
        } footer: {
            Text("Do this for each Focus that should count.")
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
