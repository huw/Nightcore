import FamilyControls
import HealthKit
import HealthKitUI
import ManagedSettings
import SwiftUI

struct ContentView: View {
    @State private var isHealthAccessPresented = false
    @State private var isAuthenticated = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        ManagedSettingsStore.shared.shield.applicationCategories = .all()
                    } label: {
                        Text("Shield apps")
                    }
                    Button {
                        ManagedSettingsStore.shared.clearAllSettings()
                    } label: {
                        Text("Unshield apps")
                    }
                } header: {
                    Text("Shields")
                }
            }
            .navigationTitle(Bundle.main.displayName)
        }
        .onAppear {
            Task {
                do {
                    try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                    isHealthAccessPresented = true
                } catch {
                    fatalError("*** An error occurred while requesting FamilyControls authentication: \(error) ***")
                }
            }
        }
        .healthDataAccessRequest(
            store: healthStore,
            shareTypes: [],
            readTypes: [HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!],
            trigger: isHealthAccessPresented
        ) { result in
            switch result {
            case .success:
                isAuthenticated = true
            case let .failure(error):
                fatalError("*** An error occurred while requesting HealthKit authentication: \(error) ***")
            }
        }
    }
}

#Preview {
    ContentView()
}
