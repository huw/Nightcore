import NightcoreCore
import SwiftUI

struct HomeView: View {
    @AppStorage("hasSeenSetup") private var hasSeenSetup = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var isSetupPresented = false

    var body: some View {
        @Bindable var model = AppModel.shared
        @Bindable var breaks = BreakController.shared

        NavigationStack {
            List {
                Section {
                    ForEach(model.results, id: \.rule.id) { result in
                        NavigationLink {
                            RuleView(id: result.rule.id)
                        } label: {
                            RuleRow(result: result)
                        }
                    }
                } header: {
                    Text("Rules")
                } footer: {
                    Text("An app is blocked if any rule covering it is blocking.")
                }

                Section {
                    NavigationLink("Places") { PlacesView() }
                    NavigationLink("Set-up") { SetupView() }
                    NavigationLink("Diagnostics") { DiagnosticsView() }
                }
            }
            .navigationTitle(Bundle.main.displayName)
            .refreshable {
                PlaceService.shared.checkLocation()
                await model.readHealth(reason: "pulled to refresh")
            }
        }
        .sheet(isPresented: $isSetupPresented) {
            NavigationStack {
                SetupView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isSetupPresented = false }
                        }
                    }
            }
        }
        .fullScreenCover(isPresented: $breaks.isPresented) {
            BreakView()
        }
        .alert(
            model.checkResult?.title ?? "",
            isPresented: $model.isShowingCheckResult,
            presenting: model.checkResult
        ) { _ in
            Button("OK") {}
        } message: { result in
            Text(result.message)
        }
        .onAppear {
            if !hasSeenSetup {
                hasSeenSetup = true
                isSetupPresented = true
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                model.becameActive()
            }
        }
        .task(id: scenePhase) {
            while scenePhase == .active && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                model.tick()
            }
        }
    }
}

private struct RuleRow: View {
    let result: RuleResult

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(result.rule.name)
                .font(.headline)
            Label(result.status.words, systemImage: result.status.symbol)
                .font(.subheadline)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// What will change the status next.
    private var detail: String {
        if result.status == .needsSetup {
            if !AppModel.shared.facts.rulesWithSelection.contains(result.rule.id) {
                return result.rule.coverage == .only
                    ? "Pick the apps to block."
                    : "Confirm which apps are always allowed."
            }
            return result.rule.id == .focus ? "Add a focus place." : "Add a night place."
        }
        if case .paused = result.status {
            return "Turns itself back on."
        }
        // A blocking rule needs one condition to stop holding. A clear one is waiting on the first that doesn't.
        let wanted: Check = result.status == .blocking ? .met : .notMet
        let condition = result.conditions.first { $0.check == wanted || $0.check == .unknown }
        let text = condition?.explanation ?? ""
        // The night explanation already gives its time.
        guard let next = result.nextChange, result.rule.id != .night else {
            return text
        }
        return "\(text) · Next change by time at \(NightcoreFormat.time(next, calendar: .current))"
    }
}

extension RuleStatus {
    var words: String {
        switch self {
        case .blocking: return "Blocking"
        case .clear: return "Clear"
        case let .paused(until): return "Paused until \(NightcoreFormat.time(until, calendar: .current))"
        case .needsSetup: return "Needs setup"
        }
    }

    var symbol: String {
        switch self {
        case .blocking: return "lock.fill"
        case .clear: return "lock.open"
        case .paused: return "pause.circle"
        case .needsSetup: return "exclamationmark.triangle"
        }
    }
}

#Preview {
    HomeView()
}
