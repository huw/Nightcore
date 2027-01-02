import FamilyControls
import ManagedSettings
import NightcoreCore
import SwiftUI

/// The lists of apps that rules are made from.
struct ListsView: View {
    @State private var isAdding = false
    @State private var newName = ""

    private var model: AppModel { .shared }

    var body: some View {
        List {
            Section {
                ForEach(model.setup.lists) { list in
                    NavigationLink {
                        ListDetailView(id: list.id)
                    } label: {
                        ListRow(list: list)
                    }
                }
            } footer: {
                Text("A rule can use several lists, and several rules can use the same one.")
            }
            Section {
                Button("Add a list") {
                    newName = ""
                    isAdding = true
                }
            }
        }
        .navigationTitle("Lists")
        .newListAlert(isPresented: $isAdding, name: $newName) { _ in }
    }
}

struct ListRow: View {
    let list: AppList

    var body: some View {
        VStack(alignment: .leading) {
            Text(list.name)
            Text(contents)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var contents: String {
        list.count == nil ? "Not picked yet" : SelectionStore.selection(for: list.id).summary
    }
}

extension View {
    /// Asks for a name and makes an empty list, then hands back its id.
    func newListAlert(
        isPresented: Binding<Bool>,
        name: Binding<String>,
        onAdd: @escaping (ListID) -> Void
    ) -> some View {
        alert("New list", isPresented: isPresented) {
            TextField("Name", text: name)
            Button("Add") {
                let trimmed = name.wrappedValue.trimmingCharacters(in: .whitespaces)
                onAdd(AppModel.shared.addList(named: trimmed.isEmpty ? "New list" : trimmed))
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct ListDetailView: View {
    let id: ListID

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var selection: FamilyActivitySelection
    @State private var isPicking = false

    private var model: AppModel { .shared }

    init(id: ListID) {
        self.id = id
        _name = State(initialValue: AppModel.shared.setup.list(id)?.name ?? "")
        _selection = State(initialValue: SelectionStore.selection(for: id))
    }

    private var rules: [Rule] { model.setup.rules(using: id) }

    /// Exceptions and counted apps have to be single apps, so there a category is expanded into them.
    private var needsSingleApps: Bool {
        rules.contains { $0.useLimit?.counting == id || ($0.coverage == .everythingExcept && $0.lists.contains(id)) }
    }

    var body: some View {
        List {
            Section {
                TextField("Name", text: $name)
                    .onSubmit(saveName)
            }
            Section {
                Button("Choose apps") { isPicking = true }
                    .sheet(isPresented: $isPicking) {
                        AppPickerSheet(title: name, selection: draft) { picked in
                            selection = picked
                            SelectionStore.save(picked, for: id)
                            model.refresh(reason: "apps picked")
                        }
                    }
                SelectionSummary(selection: selection)
                if needsSingleApps && !selection.categoryTokens.isEmpty {
                    warning("Categories don't work as exceptions. Choose the apps one by one.")
                }
                if isOverLimit {
                    warning(
                        "iOS allows \(limit) apps and \(limit) websites, across all the rules blocking at once. "
                            + "The rest are left out."
                    )
                }
            } footer: {
                Text(
                    needsSingleApps
                        ? "Ticking a category adds each of its apps and websites."
                        : "Ticking a whole category counts as one thing, so it's the way to cover lots of websites."
                )
            }
            Section("Used by") {
                ForEach(rules) { rule in
                    Text(rule.name)
                }
                if rules.isEmpty {
                    Text("No rules")
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Button("Delete list", role: .destructive) {
                    model.deleteList(id)
                    dismiss()
                }
                .disabled(!rules.isEmpty)
            } footer: {
                if !rules.isEmpty {
                    Text("Take it out of the rules above before deleting it.")
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear(perform: saveName)
    }

    private var limit: Int { ShieldEngine.Plan.limit }

    private var isOverLimit: Bool {
        selection.applicationTokens.count > limit || selection.webDomainTokens.count > limit
            || selection.categoryTokens.count > limit
    }

    /// The same things, in a picker that treats categories the right way for how the list is used.
    private var draft: FamilyActivitySelection {
        var draft = FamilyActivitySelection(includeEntireCategory: needsSingleApps)
        draft.applicationTokens = selection.applicationTokens
        draft.categoryTokens = selection.categoryTokens
        draft.webDomainTokens = selection.webDomainTokens
        return draft
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle")
    }

    private func saveName() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        // It's gone if the list has just been deleted.
        guard let list = model.setup.list(id), !trimmed.isEmpty, trimmed != list.name else {
            return
        }
        model.renameList(id, to: trimmed)
    }
}

/// The system picker, which only hands back its choice on Done. It is known to crash now
/// and then, and can simply be opened again.
private struct AppPickerSheet: View {
    let title: String
    let onDone: (FamilyActivitySelection) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: FamilyActivitySelection

    init(title: String, selection: FamilyActivitySelection, onDone: @escaping (FamilyActivitySelection) -> Void) {
        self.title = title
        self.onDone = onDone
        _draft = State(initialValue: selection)
    }

    var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $draft)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            onDone(draft)
                            dismiss()
                        }
                    }
                }
        }
    }
}

private struct SelectionSummary: View {
    let selection: FamilyActivitySelection

    var body: some View {
        if selection.count == 0 {
            Text("Nothing chosen")
        } else {
            DisclosureGroup(selection.summary) {
                ForEach(Array(selection.applicationTokens), id: \.self) { token in
                    Label(token)
                }
                ForEach(Array(selection.categoryTokens), id: \.self) { token in
                    Label(token)
                }
                ForEach(Array(selection.webDomainTokens), id: \.self) { token in
                    Label(token)
                }
            }
        }
    }
}
