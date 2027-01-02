import NightcoreCore
import SwiftUI

struct HomeView: View {
    @AppStorage("hasSeenSetup") private var hasSeenSetup = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var isSetupPresented = false
    @State private var newRule: Rule?

    var body: some View {
        @Bindable var model = AppModel.shared
        @Bindable var breaks = BreakController.shared

        NavigationStack {
            List {
                Section {
                    if let main = model.mainBlocker {
                        NavigationLink {
                            RuleView(id: main.rule.id)
                        } label: {
                            BlockingCard(result: main)
                        }
                        .listRowBackground(BlockingCard.Background())
                    } else {
                        OpenCard(next: model.nextToStart)
                    }
                }

                Section {
                    ForEach(model.otherResults, id: \.rule.id) { result in
                        NavigationLink {
                            RuleView(id: result.rule.id)
                        } label: {
                            RuleRow(result: result)
                        }
                    }
                    Button("Add a rule", systemImage: "plus") { newRule = RuleEditorView.newRule() }
                } header: {
                    Text(model.mainBlocker == nil ? "Rules" : "Other rules")
                } footer: {
                    Text("An app is blocked if any rule covering it is blocking.")
                }

                Section {
                    NavigationLink {
                        ListsView()
                    } label: {
                        Label("Lists", systemImage: "square.stack.3d.up")
                            .badge(model.setup.lists.count)
                    }
                    NavigationLink {
                        PlacesView()
                    } label: {
                        Label("Places", systemImage: "mappin.and.ellipse")
                            .badge(PlaceService.shared.places.count)
                    }
                    NavigationLink {
                        SetupView()
                    } label: {
                        Label("Set-up", systemImage: "slider.horizontal.3")
                    }
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        Label("Diagnostics", systemImage: "waveform.path.ecg")
                    }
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
        .sheet(item: $newRule) { rule in
            RuleEditorView(rule: rule, isNew: true)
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
