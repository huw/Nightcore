import NightcoreCore
import SwiftUI

/// Makes or changes a rule. Nothing is saved until Save.
struct RuleEditorView: View {
    let isNew: Bool
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rule: Rule
    @State private var isAddingList = false
    @State private var newListName = ""
    @State private var isConfirmingDelete = false

    private var model: AppModel { .shared }

    private static let symbols = [
        "star", "eye", "moon.fill", "sunrise", "figure.run", "books.vertical", "moon.zzz", "house", "hourglass",
        "briefcase", "bed.double", "fork.knife", "newspaper", "bubble.left.and.bubble.right", "gamecontroller",
    ]

    init(rule: Rule, isNew: Bool, onDelete: @escaping () -> Void = {}) {
        _rule = State(initialValue: rule)
        self.isNew = isNew
        self.onDelete = onDelete
    }

    static func newRule() -> Rule {
        Rule(id: UUID().uuidString, name: "", symbol: "star", coverage: .only, lists: [], clauses: [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $rule.name)
                    Picker("Symbol", selection: $rule.symbol) {
                        ForEach(Self.symbols, id: \.self) { symbol in
                            Image(systemName: symbol).tag(symbol)
                        }
                    }
                } footer: {
                    Text(rule.sentence(setup: model.setup, places: model.facts.places))
                }
                listsSection
                conditionsSection
                openingSection
                if !isNew {
                    Section {
                        Button("Delete rule", role: .destructive) { isConfirmingDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "New rule" : "Edit rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.save(rule)
                        dismiss()
                    }
                    .disabled(rule.name.trimmingCharacters(in: .whitespaces).isEmpty || rule.lists.isEmpty)
                }
            }
            .newListAlert(isPresented: $isAddingList, name: $newListName) { rule.lists.append($0) }
            .confirmationDialog("Delete this rule?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.deleteRule(rule.id)
                    dismiss()
                    onDelete()
                }
            } message: {
                Text("Its lists are kept.")
            }
        }
    }

    private var listsSection: some View {
        Section {
            Picker("Block", selection: $rule.coverage) {
                Text("Only these lists").tag(Coverage.only)
                Text("Everything except these lists").tag(Coverage.everythingExcept)
            }
            ForEach(model.setup.lists) { list in
                Toggle(isOn: isUsing(list.id)) {
                    ListRow(list: list)
                }
            }
            Button("New list") {
                newListName = ""
                isAddingList = true
            }
        } header: {
            Text("What to block")
        } footer: {
            Text("Choose at least one list. Pick the apps in a new list from the rule's own screen, once it's saved.")
        }
    }

    private var conditionsSection: some View {
        Section {
            ForEach(rule.clauses.indices, id: \.self) { index in
                NavigationLink {
                    ClauseEditorView(clause: clause(at: index))
                } label: {
                    Text(sentenceCase(rule.clauses[index].words(places: model.facts.places)))
                }
            }
            .onDelete { rule.clauses.remove(atOffsets: $0) }
            Menu("Add a condition") {
                ForEach(addable) { kind in
                    Button(kind.name, systemImage: kind.symbol) { rule.clauses.append(kind.clause) }
                }
            }
        } header: {
            Text("When all of these are true")
        } footer: {
            Text(conditionsFooter)
        }
    }

    private var conditionsFooter: String {
        if rule.clauses.isEmpty {
            return "With no conditions, it always blocks."
        }
        if rule.useLimit != nil {
            return "Use only counts while the other conditions are true. Swipe to remove a condition."
        }
        return "For \"or\", make a second rule. Swipe to remove a condition."
    }

    @ViewBuilder private var openingSection: some View {
        // A use limit already has its own way through: a break.
        if rule.useLimit == nil {
            Section {
                Toggle("Waiting opens an app", isOn: allowsVisits)
                if case let .visit(wait, length) = rule.opening {
                    Picker("Wait", selection: visitBinding(length: length, wait: nil)) {
                        durations([5, 10, 15, 30, 60, 120, 300], including: wait)
                    }
                    Picker("Then open for", selection: visitBinding(length: nil, wait: wait)) {
                        durations([60, 120, 300, 600, 900, 1800], including: length)
                    }
                }
            } header: {
                Text("Way through")
            } footer: {
                Text("Otherwise the only way through is for a condition to end.")
            }
        }
    }

    private var addable: [ConditionKind] {
        let used = Set(rule.clauses.map { ConditionKind($0.condition) })
        let otherUseRule = model.setup.rules.contains { $0.id != rule.id && $0.useLimit != nil }
        return ConditionKind.allCases.filter { kind in
            switch kind {
            case .place, .hours: return true
            case .use: return !used.contains(kind) && !otherUseRule
            default: return !used.contains(kind)
            }
        }
    }

    private func isUsing(_ list: ListID) -> Binding<Bool> {
        Binding(
            get: { rule.lists.contains(list) },
            set: { isOn in
                rule.lists.removeAll { $0 == list }
                if isOn {
                    rule.lists.append(list)
                }
            }
        )
    }

    /// Safe after the condition has been removed, which SwiftUI can read once more on the way out.
    private func clause(at index: Int) -> Binding<Clause> {
        Binding(
            get: { rule.clauses.indices.contains(index) ? rule.clauses[index] : Clause(.night) },
            set: { clause in
                if rule.clauses.indices.contains(index) {
                    rule.clauses[index] = clause
                }
            }
        )
    }

    private var allowsVisits: Binding<Bool> {
        Binding(
            get: { rule.isVisitable },
            set: { rule.opening = $0 ? .visit(wait: 15, length: 5 * 60) : .none }
        )
    }

    /// Changes whichever of the two is nil.
    private func visitBinding(length: TimeInterval?, wait: TimeInterval?) -> Binding<TimeInterval> {
        Binding(
            get: {
                guard case let .visit(currentWait, currentLength) = rule.opening else {
                    return 0
                }
                return wait == nil ? currentWait : currentLength
            },
            set: { rule.opening = .visit(wait: wait ?? $0, length: length ?? $0) }
        )
    }

    private func sentenceCase(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Picker rows for some lengths of time, with the current one added if it isn't among them.
@ViewBuilder func durations(_ choices: [TimeInterval], including current: TimeInterval) -> some View {
    ForEach(Set(choices + [current]).sorted(), id: \.self) { choice in
        Text(NightcoreFormat.duration(choice)).tag(choice)
    }
}
