import FamilyControls
import ManagedSettings
import NightcoreCore
import SwiftUI

/// Apple's cap on shielded tokens and on exceptions.
private let tokenLimit = 50

/// The apps a rule blocks, or the ones it always allows.
struct RuleSelectionSection: View {
    let rule: Rule

    @State private var selection: FamilyActivitySelection
    @State private var isPicking = false

    init(rule: Rule) {
        self.rule = rule
        var saved = SelectionStore.selection(for: rule.id)
        // A blocked category is shielded as one, so expanding it into apps would only use up the limit.
        if rule.coverage == .only && saved.isEmpty {
            saved = FamilyActivitySelection(includeEntireCategory: false)
        }
        _selection = State(initialValue: saved)
    }

    private var title: String {
        rule.coverage == .only ? "Apps to block" : "Always allowed"
    }

    var body: some View {
        Section {
            Button("Choose apps") { isPicking = true }
                .sheet(isPresented: $isPicking) {
                    AppPickerSheet(title: title, selection: selection) { picked in
                        selection = picked
                        SelectionStore.save(picked, for: rule.id)
                        AppModel.shared.refresh(reason: "apps picked for \(rule.id.rawValue)")
                    }
                }
            SelectionSummary(selection: selection)
            if rule.coverage == .everythingExcept && !selection.categoryTokens.isEmpty {
                Label(
                    "Categories can't be exceptions. Choose the apps one by one.",
                    systemImage: "exclamationmark.triangle"
                )
            }
            if isOverLimit {
                Label(
                    "iOS allows \(tokenLimit) of each. The rest are ignored.",
                    systemImage: "exclamationmark.triangle"
                )
            }
        } header: {
            Text(title)
        } footer: {
            Text(footer)
        }
    }

    private var isOverLimit: Bool {
        let counts = [selection.applicationTokens.count, selection.webDomainTokens.count]
        let categories = rule.coverage == .only ? selection.categoryTokens.count : 0
        return counts.contains { $0 > tokenLimit } || categories > tokenLimit
    }

    private var footer: String {
        switch rule.coverage {
        case .only where SelectionStore.feedRules.contains(rule.id):
            return """
            Earn the feeds, Slow the feeds and Focus share this list, so a change here changes all three. \
            They do nothing until you choose something.
            """
        case .only:
            return "This rule blocks only what you choose here. It does nothing until you choose something."
        case .everythingExcept:
            return """
            This rule blocks everything except what you choose here. It stays off until you have opened \
            this list and tapped Done, even with nothing chosen. Only single apps and websites work as \
            exceptions, not categories.
            """
        }
    }
}

/// Which use counts towards an eye break.
struct CountedAppsSection: View {
    @State private var selection = SelectionStore.countedForEyes
    @State private var isPicking = false

    var body: some View {
        Section {
            Button("Choose apps") { isPicking = true }
                .sheet(isPresented: $isPicking) {
                    AppPickerSheet(title: "Apps that count", selection: selection) { picked in
                        selection = picked
                        SelectionStore.countedForEyes = picked
                        AppModel.shared.refresh(reason: "apps that count picked")
                    }
                }
            if selection.applicationTokens.isEmpty && selection.webDomainTokens.isEmpty {
                Text("Everything counts")
            } else {
                SelectionSummary(selection: selection)
            }
        } header: {
            Text("Apps that count")
        } footer: {
            Text("Only time in these apps counts towards a break. Choose none to count everything.")
        }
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
        if selection.isEmpty {
            Text("Nothing chosen")
        } else {
            DisclosureGroup(
                "\(selection.applicationTokens.count) apps, \(selection.categoryTokens.count) categories, "
                    + "\(selection.webDomainTokens.count) websites"
            ) {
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
